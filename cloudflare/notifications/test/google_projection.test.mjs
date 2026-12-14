import { describe, expect, it } from 'vitest';
import { eventBody, matchesEvent } from '../src/google_api';
import { googleProjections } from '../src/google_projection';
import { extendGoogleProjections, validateGoogleRules } from '../src/google_rules';

const day = '2026-12-14';
const start = '2026-12-14T02:00:00.000Z';
const make = (offset, change = {}) => ({
  id: 'schedule:work@' + day + ':' + offset,
  entityType: 'schedule', entityId: 'work', occurrenceLocalDate: day,
  title: '勤務', privacyMode: 'titleVisible', timeZone: 'Asia/Tokyo',
  startTime: '11:00', endTime: '18:00',
  triggerAt: new Date(Date.parse(start) - offset * 60_000).toISOString(),
  ...change,
});
function original(rows) {
  return googleProjections(rows).find(p => p.googleKind === 'original_schedule_v2');
}
describe('original schedule projection', () => {
  for (const [offset, due] of [
    [0, '2026-12-14T02:00:00.000Z'], [10, '2026-12-14T01:50:00.000Z'],
    [30, '2026-12-14T01:30:00.000Z'], [60, '2026-12-14T01:00:00.000Z'],
    [420, '2026-12-13T19:00:00.000Z'], [660, '2026-12-13T15:00:00.000Z'],
    [720, '2026-12-13T14:00:00.000Z'], [1440, '2026-12-13T02:00:00.000Z'],
    [17, '2026-12-14T01:43:00.000Z'],
  ]) {
    it('keeps 11:00–18:00 JST with offset ' + offset, () => {
      const p = original([make(offset)]);
      const event = eventBody(p, 'id', 'owner', 'revision');
      expect(event.summary).toBe('勤務');
      expect(event.start).toEqual({ dateTime: start, timeZone: 'Asia/Tokyo' });
      expect(event.end.dateTime).toBe('2026-12-14T09:00:00.000Z');
      expect(p.original.reminders[0].projection.triggerAt).toBe(due);
      expect(event.reminders).toEqual({ useDefault: false, overrides: [{ method: 'popup', minutes: offset }] });
      expect(matchesEvent(event, event)).toBe(true);
      expect(matchesEvent({ ...event, reminders: { useDefault: false, overrides: [] } }, event)).toBe(false);
    });
  }

  it('deduplicates equal due instants, preserves explicit overnight, and partitions native limits', () => {
    const rows = [0, 10, 17, 420, 660, 720, 40320, 40321, -5].map(offset =>
      make(offset, { endTime: '00:00', endDate: '2026-12-15' }));
    rows.push({ ...rows[0], id: 'same-due' });
    const projections = googleProjections(rows);
    const native = projections.find(p => p.original);
    expect(native.original.end).toBe('2026-12-14T15:00:00.000Z');
    expect(native.original.reminders.map(r => r.minutes)).toEqual([40320, 720, 660, 420, 17]);
    expect(projections.filter(p => !p.original)).toHaveLength(4);
  });

  it('uses exclusive all-day ends and preserves private carriers', () => {
    const allDay = make(0, { allDay: true, endDate: '2026-12-31' });
    const event = eventBody(original([allDay]), 'id', 'owner', 'rev');
    expect(event.start).toEqual({ date: '2026-12-14' });
    expect(event.end).toEqual({ date: '2027-01-01' });
    expect(event.reminders).toEqual({ useDefault: false, overrides: [] });
    expect(googleProjections([allDay])).toHaveLength(2);
    for (const row of [make(10, { privacyMode: 'contentHidden' }), make(10, { entityType: 'reminder', allDay: true })]) {
      const [result] = googleProjections([row]);
      expect(result.googleKind).toBe('supplemental_notification_v2');
      expect(eventBody(result, 'id','owner','rev').start.dateTime).toBe(row.triggerAt);
    }
  });

  for (const [entityType, title, offset, due] of [
    ['reminder', 'コピー機売上入金', 5, '2026-12-14T22:55:00.000Z'],
    ['schedule', '可燃ごみ収集日', 10, '2026-12-14T22:50:00.000Z'],
  ]) {
    it('keeps the original 08:00 JST point time for ' + entityType, () => {
      const row = make(offset, { entityType, entityId: 'fixture', title, occurrenceLocalDate: '2026-12-15',
        triggerAt: due, startTime: '08:00', endTime: null });
      const [projected] = googleProjections([row]);
      const event = eventBody(projected, 'id', 'owner', 'revision');
      expect(projected.googleKind).toBe('original_timed_v21');
      expect(projected.endTime).toBeNull();
      expect(projected.original.reminders[0].projection.triggerAt).toBe(due);
      expect(event.summary).toBe(title);
      expect(event.start.dateTime).toBe('2026-12-14T23:00:00.000Z');
      expect(event.end.dateTime).toBe('2026-12-14T23:01:00.000Z');
      expect(event.description).toContain('08:00');
      expect(event.description).not.toContain('08:01');
      expect(event.reminders).toEqual({ useDefault: false, overrides: [{ method: 'popup', minutes: offset }] });
      expect(event.extendedProperties.private.endCompatibility).toBe('missing_end');
      expect(matchesEvent(event, event)).toBe(true);
    });
  }

  it('partitions point-time reminders without rounding and separates schedule and reminder identity', () => {
    const input = [0, 17, 420, 660, 720, 1440, 40320, 40321, -1, .5]
      .map(offset => make(offset, { endTime: '11:00', entityType: 'reminder' }));
    const [schedule] = googleProjections([make(10, { endTime: null })]);
    const result = googleProjections(input);
    const original = result.find(item => item.original);
    expect(original.id).not.toBe(schedule.id);
    expect(original.original.endCompatibility).toBe('equal_end');
    expect(original.original.reminders.map(row => row.minutes)).toEqual([40320, 1440, 720, 660, 420]);
    expect(result.filter(item => !item.original)).toHaveLength(5);
  });

  it('projects a far-away occurrence by due date and preserves exclusions and overrides', () => {
    const snapshot = validateGoogleRules({
      v: 2, privacy: 'titleVisible', through: '2027-04-13', blocked: [], reminders: [],
      schedules: [
        { id:'future', date:'2027-12-14', time:'11:00', endTime:'18:00', recurrence:'none', offsets:[525600] },
        { id:'series', date:'2026-12-31', until:'2027-01-14', recurrence:'weekly', time:'15:00', endTime:'00:00',
          endDate:'2027-01-01', offsets:[0] },
        { id:'series@2027-01-07', series:'series', original:'2027-01-07', date:'2027-01-07',
          recurrence:'none', excluded:true, offsets:[] },
        { id:'series@2027-01-14', series:'series', original:'2027-01-14', date:'2027-01-15',
          recurrence:'none', time:'12:00', endTime:'18:00', offsets:[10] },
      ],
    });
    const items = extendGoogleProjections(snapshot, Date.parse('2026-12-13T00:00:00Z'));
    expect(items.map(p => p.entityId)).toEqual(['future','series@2026-12-31','series@2027-01-14']);
    expect(items[0].triggerAt).toBe('2026-12-14T02:00:00.000Z');
    expect(items[1].endDate).toBe('2027-01-01');
    expect(items[2].occurrenceLocalDate).toBe('2027-01-15');
  });
});
