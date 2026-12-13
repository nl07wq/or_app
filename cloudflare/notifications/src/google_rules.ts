import { validateProjection, type PrivacyMode, type ProjectionInput } from './core';

const dayMs = 86_400_000;
const tokyoOffset = 9 * 3_600_000;
const rules = ['none', 'daily', 'weekdays', 'weekends', 'weekly', 'biweekly',
  'monthlyWeekday', 'monthly', 'yearly', 'customWeekdays', 'customMonthDays'] as const;
type Rule = typeof rules[number];
interface Source {
  id: string; date: string; recurrence: Rule; until?: string;
  weekdays?: number[]; monthDays?: number[]; monthWeeks?: number[]; monthEnd?: boolean;
  allDay?: boolean; time?: string; endTime?: string; endDate?: string;
  offsets: number[]; title?: string; inactive?: boolean;
  effective?: string; retired?: string; effectiveOffset?: number; retiredOffset?: number;
  series?: string; original?: string; excluded?: boolean;
}
export interface GoogleRules {
  v: 1 | 2;
  through: string;
  privacy: PrivacyMode;
  schedules: Source[];
  reminders: Source[];
  blocked: string[];
}
const idPattern = /^[A-Za-z0-9_.:@-]{1,140}$/;
const date = (value: unknown): value is string =>
  typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value) &&
  Number.isFinite(Date.parse(value)) && new Date(value).toISOString().slice(0, 10) === value;
const time = (value: unknown) => typeof value === 'string' && /^([01]\d|2[0-3]):[0-5]\d$/.test(value);
const dayKey = (ms: number) => new Date(ms).toISOString().slice(0, 10);
const ints = (value: unknown, min: number, max: number, size: number): value is number[] =>
  Array.isArray(value) && value.length <= size && value.every(x => Number.isInteger(x) && x >= min && x <= max);
function source(raw: unknown, privacy: PrivacyMode, version: GoogleRules['v']): Source {
  const v = raw as Source;
  if (!v || typeof v !== 'object' || (typeof v.id !== 'string' || !idPattern.test(v.id)) || !date(v.date) ||
      !rules.includes(v.recurrence) || !ints(v.offsets, 0, version === 2 ? 525_600 * 10_080 : 5_256_000, 2000) ||
      (v.until !== undefined && !date(v.until)) || (v.original !== undefined && !date(v.original)) ||
      (v.series !== undefined && (typeof v.series !== 'string' || !idPattern.test(v.series))) ||
      (v.original !== undefined && !v.series) ||
      (v.time !== undefined && !time(v.time)) || (v.endTime !== undefined && !time(v.endTime)) ||
      (v.endDate !== undefined && !date(v.endDate)) ||
      (v.weekdays !== undefined && !ints(v.weekdays, 1, 7, 7)) ||
      (v.monthDays !== undefined && !ints(v.monthDays, 1, 31, 31)) ||
      (v.monthWeeks !== undefined && !ints(v.monthWeeks, 1, 5, 5)) ||
      (v.effective !== undefined && (typeof v.effective !== 'string' || !Number.isFinite(Date.parse(v.effective)))) ||
      (v.retired !== undefined && (typeof v.retired !== 'string' || !Number.isFinite(Date.parse(v.retired)))) ||
      [v.effectiveOffset, v.retiredOffset].some(x => x !== undefined && (!Number.isInteger(x) || Math.abs(x) > 840))) {
    throw new Error('invalid_google_rules');
  }
  return {
    id: v.id, date: v.date, recurrence: v.recurrence, until: v.until,
    weekdays: v.weekdays, monthDays: v.monthDays, monthWeeks: v.monthWeeks, monthEnd: v.monthEnd === true,
    allDay: v.allDay === true, time: v.time, endTime: privacy === 'titleVisible' ? v.endTime : undefined,
    endDate: privacy === 'titleVisible' ? v.endDate : undefined,
    offsets: [...new Set(v.offsets)], title: privacy === 'titleVisible' && typeof v.title === 'string'
      ? v.title.slice(0, 120) : undefined,
    inactive: v.inactive === true, effective: v.effective, retired: v.retired, effectiveOffset: v.effectiveOffset, retiredOffset: v.retiredOffset,
    series: v.series, original: v.original, excluded: v.excluded === true,
  };
}
export function validateGoogleRules(value: unknown): GoogleRules {
  const v = value as GoogleRules;
  if (!v || (v.v !== 1 && v.v !== 2) || !date(v.through) || !['titleVisible', 'contentHidden'].includes(v.privacy) ||
      !Array.isArray(v.schedules) || !Array.isArray(v.reminders) || !Array.isArray(v.blocked) ||
      v.schedules.length + v.reminders.length > 2000 || v.blocked.length > 4000 ||
      !v.blocked.every(id => typeof id === 'string' && id.length <= 140 && /^[A-Za-z0-9_.:@-]+$/.test(id))) {
    throw new Error('invalid_google_rules');
  }
  return { v: v.v, through: v.through, privacy: v.privacy, blocked: v.blocked,
    schedules: v.schedules.map(x => source(x, v.privacy, v.v)), reminders: v.reminders.map(x => source(x, v.privacy, v.v)) };
}
function occurs(rule: Source, key: string): boolean {
  if (key < rule.date || (rule.until && key > rule.until)) return false;
  const day = new Date(key), anchor = new Date(rule.date);
  const weekday = day.getUTCDay() || 7;
  const ordinal = Math.ceil(day.getUTCDate() / 7);
  switch (rule.recurrence) {
    case 'none': return key === rule.date;
    case 'daily': return true;
    case 'weekdays': return weekday <= 5;
    case 'weekends': return weekday > 5;
    case 'weekly': return day.getUTCDay() === anchor.getUTCDay();
    case 'biweekly': return (day.getTime() - anchor.getTime()) % (14 * dayMs) === 0;
    case 'monthlyWeekday': return day.getUTCDay() === anchor.getUTCDay() &&
      (rule.monthWeeks?.length ? rule.monthWeeks : [Math.ceil(anchor.getUTCDate() / 7)]).includes(ordinal);
    case 'monthly': return day.getUTCDate() === anchor.getUTCDate();
    case 'yearly': return day.getUTCMonth() === anchor.getUTCMonth() && day.getUTCDate() === anchor.getUTCDate();
    case 'customWeekdays': return rule.weekdays?.includes(weekday) === true;
    case 'customMonthDays': return rule.monthDays?.includes(day.getUTCDate()) === true ||
      (rule.monthEnd === true && new Date(day.getTime() + dayMs).getUTCMonth() !== day.getUTCMonth());
  }
}
export function googleHorizon(now: number) { return dayKey(now + tokyoOffset + 120 * dayMs); }

export function extendGoogleProjections(snapshot: GoogleRules, now: number, after?: string, occurrenceDate?: string): ProjectionInput[] {
  if (snapshot.v === 2) return extendByDueDate(snapshot, now, occurrenceDate);
  const horizon = googleHorizon(now);
  const through = after && after > snapshot.through ? after : snapshot.through;
  if (horizon <= through) return [];
  const result: ProjectionInput[] = [];
  const blocked = new Set(snapshot.blocked);
  const series = new Map(snapshot.schedules.filter(x => !x.original && x.recurrence !== 'none').map(x => [x.series ?? x.id, x]));
  const overrides = new Map(snapshot.schedules.filter(x => x.original).map(x => [x.series + '@' + x.original, x]));
  const append = (rule: Source, key: string, entityType: ProjectionInput['entityType'], entityId: string) => {
    if (rule.excluded || !rule.offsets.length || rule.inactive && !rule.retired) return;
    const display = rule.allDay ? '00:00' : rule.time;
    if (!display) return;
    const wall = Date.parse(key + 'T' + display + ':00Z');
    if (entityType === 'reminder') {
      if (blocked.has(entityId)) return;
      // The browser evaluates effective/retired boundaries in its local civil time.
      const authority = Date.parse(key + 'T' + (rule.time ?? '00:00') + ':00Z');
      if ((rule.effective && authority < Date.parse(rule.effective) + (rule.effectiveOffset ?? 540) * 60_000) ||
          (rule.retired && authority >= Date.parse(rule.retired) + (rule.retiredOffset ?? 540) * 60_000)) return;
    }
    const endDate = rule.endDate ? dayKey(Date.parse(key) + Date.parse(rule.endDate) - Date.parse(rule.date)) : undefined;
    for (const offset of rule.offsets) {
      const trigger = wall - tokyoOffset - offset * 60_000;
      if (trigger <= now) continue;
      result.push(validateProjection({
        id: entityType + ':' + entityId + '@' + key + ':' + offset, entityType, entityId,
        occurrenceLocalDate: key, triggerAt: new Date(trigger).toISOString(),
        timeZone: 'Asia/Tokyo', privacyMode: snapshot.privacy, title: rule.title,
        allDay: rule.allDay, startTime: snapshot.privacy === 'titleVisible' ? rule.time : undefined, endTime: rule.endTime, endDate,
      }));
      if (result.length > 2000) throw new Error('google_projection_limit');
    }
  };
  const start = Math.max(Date.parse(through) + dayMs, Date.parse(dayKey(now + tokyoOffset)));
  for (let day = start; day <= Date.parse(horizon); day += dayMs) {
    const key = dayKey(day);
    for (const r of snapshot.schedules) {
      if (r.original) {
        const parent = series.get(r.series!);
        if (r.date === key && parent && occurs(parent, r.original)) append(r, key, 'schedule', r.id);
      } else if (occurs(r, key)) {
        const instance = (r.series ?? r.id) + '@' + key;
        if (!overrides.has(instance)) append(r, key, 'schedule', r.recurrence === 'none' ? r.id : instance);
      }
    }
    for (const r of snapshot.reminders) if (occurs(r, key)) append(r, key, 'reminder', r.id + '@' + key);
  }
  return result;
}

/**
 * A due-date horizon stays bounded even for long offsets. Scan each source's
 * shifted window instead of scanning the intervening calendar years.
 */
function extendByDueDate(snapshot: GoogleRules, now: number, occurrenceDate?: string): ProjectionInput[] {
  const horizon = Date.parse(googleHorizon(now)) + dayMs - tokyoOffset;
  const today = Date.parse(dayKey(now + tokyoOffset));
  const blocked = new Set(snapshot.blocked);
  const parents = new Map(snapshot.schedules.filter(x => !x.original && x.recurrence !== 'none')
    .map(x => [x.series ?? x.id, x]));
  const overrides = new Set(snapshot.schedules.filter(x => x.original)
    .map(x => x.series + '@' + x.original));
  const output: ProjectionInput[] = [];
  const append = (rule: Source, entityType: ProjectionInput['entityType']) => {
    const clock = rule.allDay ? '00:00' : rule.time;
    if (!clock || rule.excluded || rule.inactive && !rule.retired) return;
    const anchor = Date.parse(rule.date);
    const midnightShift = Date.parse('1970-01-01T' + clock + ':00Z') - tokyoOffset;
    for (const offset of rule.offsets) {
      const shift = offset * 60_000;
      const first = occurrenceDate ? Date.parse(occurrenceDate) : Math.max(anchor, today, Math.floor((now + shift - midnightShift) / dayMs) * dayMs);
      const last = Math.min(
        rule.original || rule.recurrence === 'none' ? anchor : Infinity,
        rule.until ? Date.parse(rule.until) : Infinity,
        occurrenceDate ? first : horizon + shift - midnightShift,
        Date.parse('9999-12-30'),
      );
      for (let stamp = first; stamp <= last; stamp += dayMs) {
        const key = dayKey(stamp);
        const trigger = stamp + midnightShift - shift;
        if (!occurrenceDate && (trigger <= now || trigger >= horizon)) continue;
        // Open and closed clients may see different date windows. The same
        // source identity wins for the overlapping occurrences.
        const instance = (rule.series ?? rule.id) + '@' + key;
        let entityId = rule.id;
        if (entityType === 'schedule') {
          if (rule.original) {
            const parent = parents.get(rule.series!);
            if (key !== rule.date || !parent || !occurs(parent, rule.original)) continue;
          } else {
            if (!occurs(rule, key) || overrides.has(instance)) continue;
            if (rule.recurrence !== 'none') entityId = instance;
          }
        } else {
          entityId = rule.id + '@' + key;
          if (!occurs(rule, key) || blocked.has(entityId)) continue;
          const authority = Date.parse(key + 'T' + (rule.time ?? '00:00') + ':00Z');
          if ((rule.effective && authority < Date.parse(rule.effective) + (rule.effectiveOffset ?? 540) * 60_000) ||
              (rule.retired && authority >= Date.parse(rule.retired) + (rule.retiredOffset ?? 540) * 60_000)) continue;
        }
        const end = rule.endDate ? stamp + Date.parse(rule.endDate) - anchor : undefined;
        const endDate = end !== undefined && end <= Date.parse('9999-12-30') ? dayKey(end) : undefined;
        output.push(validateProjection({
          id: entityType + ':' + entityId + '@' + key + ':' + offset,
          entityType, entityId, occurrenceLocalDate: key, triggerAt: new Date(trigger).toISOString(),
          timeZone: 'Asia/Tokyo', privacyMode: snapshot.privacy, title: rule.title,
          allDay: rule.allDay, startTime: rule.time, endTime: rule.endTime, endDate,
        }));
        if (output.length > 2000) throw new Error('google_projection_limit');
      }
    }
  };
  for (const rule of snapshot.schedules) append(rule, 'schedule');
  if (!occurrenceDate) for (const rule of snapshot.reminders) append(rule, 'reminder');
  return output;
}
