import type { ProjectionInput } from './core';

const minute = 60_000;
const day = 1440 * minute;
export const googleNativeReminderLimit = 5;
export const googleNativeOffsetLimit = 40320;

export type ProjectionKind = 'original_schedule_v2' | 'original_timed_v21' | 'supplemental_notification_v2' | 'legacy_notification_v1';
export type OriginalSchedule = {
  start: string;
  end: string;
  allDay: boolean;
  endCompatibility?: 'missing_end' | 'equal_end';
  reminders: Array<{ minutes: number; projection: ProjectionInput }>;
};
export type GoogleProjection = ProjectionInput & {
  googleKind?: ProjectionKind;
  original?: OriginalSchedule;
};

const key = (stamp: number) => new Date(stamp).toISOString().slice(0, 10);
const tokyo = (date: string, time: string) => Date.parse(date + 'T' + time + ':00+09:00');
export const googleOccurrenceKey = (p: ProjectionInput) =>
  (p.entityType === 'schedule' ? 'original:' : 'original-reminder:') + p.entityId;

export function isPointTimeUpgrade(p: GoogleProjection) {
  const interval = originalInterval(p);
  return !p.original && interval !== undefined &&
    (p.entityType === 'reminder' || interval.endCompatibility !== undefined);
}

function originalInterval(p: ProjectionInput): Omit<OriginalSchedule, 'reminders'> | undefined {
  if (p.privacyMode !== 'titleVisible' ||
      p.timeZone !== 'Asia/Tokyo' || !p.title) return;
  const date = p.occurrenceLocalDate;
  if (p.allDay) {
    if (p.entityType !== 'schedule') return;
    const end = p.endDate ?? date;
    if (end < date || !Number.isFinite(Date.parse(end))) return;
    return { start: date, end: key(Date.parse(end) + day), allDay: true };
  }
  if (!p.startTime) return;
  const start = tokyo(date, p.startTime);
  if (!Number.isFinite(start)) return;
  // Google requires an end in its timed event payload. Keep compatibility
  // timestamps here, separate from the source boundaries in ProjectionInput.
  if (!p.endTime) return {
    start: new Date(start).toISOString(), end: new Date(start + minute).toISOString(),
    allDay: false, endCompatibility: 'missing_end',
  };
  let end = tokyo(p.endDate ?? date, p.endTime);
  if (!p.endDate && end < start) end += day;
  if (!Number.isFinite(end) || end < start) return;
  if (end === start) return {
    start: new Date(start).toISOString(), end: new Date(start + minute).toISOString(),
    allDay: false, endCompatibility: 'equal_end',
  };
  return { start: new Date(start).toISOString(), end: new Date(end).toISOString(), allDay: false };
}

/**
 * Partition only after occurrence resolution. Due times are authoritative for
 * notification delivery. Event boundaries come from the original civil dates.
 * The equivalent start-relative offset works for any exact due time.
 */
export function googleProjections(rows: ProjectionInput[]): GoogleProjection[] {
  const output: GoogleProjection[] = [];
  const groups = new Map<string, ProjectionInput[]>();
  for (const row of rows) {
    if (!originalInterval(row)) {
      output.push({ ...row, googleKind: 'supplemental_notification_v2' });
      continue;
    }
    const id = googleOccurrenceKey(row);
    const group = groups.get(id) ?? [];
    group.push(row);
    groups.set(id, group);
  }
  for (const [id, group] of groups) {
    group.sort((a, b) => Date.parse(a.triggerAt) - Date.parse(b.triggerAt) || a.id.localeCompare(b.id));
    const first = group[0];
    const interval = originalInterval(first)!;
    const reminders: OriginalSchedule['reminders'] = [];
    const due = new Set<number>();
    for (const row of group) {
      const trigger = Date.parse(row.triggerAt);
      if (due.has(trigger)) continue;
      due.add(trigger);
      const minutes = (Date.parse(interval.start) - trigger) / minute;
      if (!interval.allDay && Number.isInteger(minutes) && minutes >= 0 &&
          minutes <= googleNativeOffsetLimit && reminders.length < googleNativeReminderLimit) {
        reminders.push({ minutes, projection: row });
      } else {
        output.push({ ...row, googleKind: 'supplemental_notification_v2' });
      }
    }
    const googleKind = first.entityType === 'reminder' || interval.endCompatibility
      ? 'original_timed_v21' : 'original_schedule_v2';
    output.push({ ...first, id, googleKind, original: { ...interval, reminders } });
  }
  return output;
}

export function googleProjectionExpiry(item: GoogleProjection): number {
  const date = item.original?.end;
  return (date ? Date.parse(date) : Date.parse(item.triggerAt)) + day;
}
