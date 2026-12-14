import { DatabaseSync } from 'node:sqlite';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { GoogleCalendarLink, googleCompletion } from '../src/google_calendar';
import { eventBody, googleEventId, googleRedirect, googleScope, openCredentials, sealCredentials } from '../src/google_api';
import { extendGoogleProjections, validateGoogleRules } from '../src/google_rules';

const profile = 'authorized-profile-example';
const env = { GOOGLE_CLIENT_ID: 'test-client.apps.googleusercontent.com', GOOGLE_CLIENT_SECRET: 'test-secret', GOOGLE_CREDENTIAL_KEY: 'a'.repeat(64) };
const origin = new Date('2026-12-11T03:00:00Z').getTime();
const schedule = vi.fn(async () => {});
const callback = (url, cookie) => new Request(url, { headers: { cookie } });
const request = (method, body) => new Request('https://profile.internal/', {
  method, ...(body ? { body: JSON.stringify(body) } : {}),
});
const through = '2027-04-10';
const rules = { v: 1, through, privacy: 'titleVisible', schedules: [], reminders: [], blocked: [] };
const occurrence = {
  id: 'schedule:work@2026-12-15:10', entityId: 'work', entityType: 'schedule',
  occurrenceLocalDate: '2026-12-15', triggerAt: '2026-12-15T02:50:00.000Z',
  timeZone: 'Asia/Tokyo', title: 'Shift', privacyMode: 'titleVisible', startTime: '12:00', endTime: '18:00',
};

function database() {
  const db = new DatabaseSync(':memory:');
  db.exec("CREATE TABLE profile(profile_id TEXT); INSERT INTO profile VALUES ('" + profile + "')");
  db.exec('CREATE TABLE native_reminder_handoff(trigger_at INTEGER)');
  const storage = {
    sql: { exec(q, ...args) {
      const statement = db.prepare(q);
      if (/^\s*(SELECT|PRAGMA)/i.test(q)) return statement.all(...args);
      statement.run(...args);
      return [];
    } },
    transactionSync(fn) {
      db.exec('BEGIN');
      try { const result = fn(); db.exec('COMMIT'); return result; }
      catch (error) { db.exec('ROLLBACK'); throw error; }
    },
  };
  const link = new GoogleCalendarLink(storage, env);
  link.initialize();
  return { db, storage, link };
}

function googleStub() {
  const events = new Map(), calendar = new Map(), calls = [];
  let lostDeleteResponse = false;
  let fail = 0, refresh = 0, revoke = 0, inserts = 0, tombstones = new Set(), expired = false, refreshError = null;
  vi.stubGlobal('fetch', vi.fn(async (input, options) => {
    const url = new URL(input), method = options.method;
    expect(options.redirect).toBe('manual');
    const body = options.body && (url.hostname === 'oauth2.googleapis.com'
      ? new URLSearchParams(await options.text()) : await options.text());
    calls.push([url.pathname, method]);
    if (url.hostname === 'oauth2.googleapis.com') {
      if (url.pathname === '/revoke') { revoke++; return new Response(null, { status: 200 }); }
      if (body.get('grant_type') === 'refresh_token') {
        refresh++;
        if (refreshError) return Response.json({ error: refreshError }, {
          status: refreshError === 'invalid_client' ? 401 : 400,
        });
        expired = false;
      } else {
        expect(body.get('redirect_uri')).toBe(googleRedirect);
        expect(body.get('code_verifier')).toMatch(/^[0-9a-f]{64}$/);
      }
      return Response.json({ access_token: 'test-access', refresh_token: 'test-refresh', expires_in: 3600, scope: googleScope });
    }
    if (expired) return Response.json({}, { status: 401 });
    if (fail && url.pathname.includes('/events') && method !== 'GET') {
      return Response.json({}, { status: fail, headers: { 'retry-after': '90' } });
    }
    const parts = url.pathname.split('/');
    if (parts.length === 4) {
      inserts++;
      const data = { ...JSON.parse(body), id: 'protected-calendar' };
      calendar.set(data.id, data);
      return Response.json(data);
    }
    if (!calendar.has(parts[4])) return Response.json({}, { status: 404 });
    if (parts.length === 5) return Response.json(calendar.get(parts[4]));
    if (parts.length === 6 && method === 'POST') {
      const data = JSON.parse(body);
      if (events.has(data.id) || tombstones.has(data.id)) return Response.json({}, { status: 409 });
      events.set(data.id, { ...data, etag: 'one', status: 'confirmed' });
      return Response.json(events.get(data.id));
    }
    const id = parts[6];
    if (!events.has(id)) return Response.json({}, { status: 404 });
    if (method === 'DELETE') {
      events.delete(id);
      tombstones.add(id);
      if (lostDeleteResponse) { lostDeleteResponse = false; throw new TypeError('fixture connection interrupted'); }
      return new Response(null, { status: 204 });
    }
    if (method === 'PUT') {
      expect(options.headers.get('if-match')).toBeTruthy();
      events.set(id, { ...JSON.parse(body), etag: 'two', status: 'confirmed' });
    }
    return Response.json(events.get(id));
  }));
  return { events, calls, loseDeleteResponse: () => { lostDeleteResponse = true; }, fail: status => fail = status, expire: () => expired = true,
    revokeAccess: () => { expired = true; refreshError = 'invalid_grant'; },
    rejectClient: () => { expired = true; refreshError = 'invalid_client'; }, refresh: () => refresh,
    inserts: () => inserts, revoked: () => revoke };
}

async function connect(link, { arm = schedule, provision = true } = {}) {
  const start = await link.authenticated(request('POST'), '/google/connect', schedule);
  expect(start.status).toBe(200);
  const ticket = new URL((await start.json()).url).pathname.split('/').pop();
  const launched = await link.launch(ticket);
  expect(launched.status).toBe(303);
  expect((await link.launch(ticket)).status).toBe(400);
  const auth = new URL(launched.headers.get('location'));
  expect(auth.searchParams.get('scope')).toBe(googleScope);
  expect(auth.searchParams.get('access_type')).toBe('offline');
  expect(auth.searchParams.get('code_challenge_method')).toBe('S256');
  expect(auth.searchParams.get('redirect_uri')).toBe(googleRedirect);
  const state = auth.searchParams.get('state');
  const url = googleRedirect + '?code=fixture-code&state=' + state;
  const cookie = launched.headers.get('set-cookie').split(';')[0];
  expect((await link.callback(callback(url, 'wrong'), schedule)).status).toBe(400);
  const completed = await link.callback(callback(url, cookie), arm);
  expect(completed.status).toBe(303);
  expect(completed.headers.get('location')).toBe('/v1/google/complete/authorized');
  expect(link.status().authorization.phase).toBe('authorized');
  expect((await link.callback(callback(url, cookie), schedule)).status).toBe(400);
  if (provision) {
    await link.alarm(async () => {});
    expect(link.status().calendarReady).toBe(true);
  }
}

describe('Google Calendar SQLite outbox and OAuth', () => {
  beforeEach(() => vi.spyOn(Date, 'now').mockReturnValue(origin));
  afterEach(() => { vi.restoreAllMocks(); vi.unstubAllGlobals(); });

  it('recovers the provisioning alarm on authenticated status after a callback scheduling failure', async () => {
    const provider = googleStub();
    const { link, storage } = database();
    await connect(link, { arm: async () => { throw new Error('alarm unavailable'); }, provision: false });
    const restarted = new GoogleCalendarLink(storage, env);
    expect(restarted.status()).toMatchObject({ connected: true, calendarReady: false,
      failure: { category: 'google_calendar_alarm_failed', retryable: true } });
    const retry = vi.fn(async () => {});
    await restarted.authenticated(request('GET'), '/google/status', retry);
    expect(retry).toHaveBeenCalledTimes(1);
    await restarted.alarm(async () => {});
    expect(restarted.status()).toMatchObject({ calendarReady: true, error: null });
    expect(provider.inserts()).toBe(1);
    await restarted.authenticated(request('GET'), '/google/status', retry);
    expect(retry).toHaveBeenCalledTimes(1);
  });

  it('does not arm event jobs while Calendar creation awaits readback', async () => {
    googleStub();
    const { link, db } = database();
    await connect(link);
    await link.authenticated(request('PUT', { mode: 'google' }), '/google/mode', schedule);
    await link.reconcile([occurrence], rules, 1);
    db.exec("UPDATE google_link SET provisioning=1, retry_at=NULL, roll_at=NULL, error='calendar_identity_conflict'");
    expect(link.alarmDue()).toBeNull();
    expect(link.status().calendarReady).toBe(false);
  });

  it('reports a diagnostic that missed its deadline without dereferencing a removed job', async () => {
    googleStub();
    const { link } = database();
    await connect(link);
    const arm = vi.fn(async () => Date.now.mockReturnValue(origin + 120_001));
    const reply = await link.authenticated(request('POST'), '/google/test', arm);
    expect(reply.status).toBe(200);
    expect(await reply.json()).toMatchObject({ state: 'FAILED', verified: false });
    expect(link.status().error).toBe('notification_deadline_too_close');
  });

  it('uses one-time expiring browser-bound state, encrypted refresh and one dedicated calendar', async () => {
    const provider = googleStub();
    const { link, db, storage } = database();
    const preliminary = await link.authenticated(request('POST'), '/google/connect', schedule);
    const ticket = new URL((await preliminary.json()).url).pathname.split('/').pop();
    Date.now.mockReturnValue(origin + 601_000);
    expect((await link.launch(ticket)).status).toBe(400);
    Date.now.mockReturnValue(origin);
    await connect(link);
    const restarted = new GoogleCalendarLink(storage, env);
    expect((await restarted.authenticated(request('POST'), '/google/connect', schedule)).status).toBe(409);
    expect(provider.inserts()).toBe(1);
    const { cipher } = db.prepare('SELECT cipher FROM google_link').get();
    expect(cipher).not.toContain('test-refresh');
    expect((await openCredentials(env, profile, cipher)).refresh).toBe('test-refresh');
    await expect(openCredentials(env, profile + '-other', cipher)).rejects.toThrow();
    const same = await sealCredentials(env, profile, { access: 'test-access', refresh: 'test-refresh', expires: 1 });
    expect(same).not.toBe(cipher);
  });

  it('resumes one prepared attempt after restart, then persists cancellation and expiry without leaking tickets', async () => {
    const { link, storage } = database();
    const created = await (await link.authenticated(request('POST'), '/google/connect', schedule)).json();
    const restarted = new GoogleCalendarLink(storage, env);
    const progress = restarted.status().authorization;
    expect(progress).toEqual(created.authorization);
    expect(JSON.stringify(progress)).not.toContain(new URL(created.url).pathname.split('/').pop());
    expect(await (await restarted.authenticated(request('POST'), '/google/connect', schedule)).json()).toEqual(created);
    const launch = await restarted.launch(new URL(created.url).pathname.split('/').pop());
    expect(launch.status).toBe(303);
    expect(restarted.status().authorization.phase).toBe('authorizing');
    expect((await restarted.authenticated(request('POST'), '/google/connect', schedule)).status).toBe(409);
    expect((await restarted.authenticated(request('POST', { attemptId: 'stale' }), '/google/cancel', schedule)).status).toBe(409);
    const consent = new URL(launch.headers.get('location'));
    const state = consent.searchParams.get('state');
    const cookie = launch.headers.get('set-cookie').split(';')[0];
    const denied = await restarted.callback(callback(googleRedirect + '?error=access_denied&state=' + state, cookie), schedule);
    expect(denied.headers.get('location')).toBe('/v1/google/complete/failed');
    expect(restarted.status().authorization.phase).toBe('cancelled');
    const next = await (await restarted.authenticated(request('POST'), '/google/connect', schedule)).json();
    Date.now.mockReturnValue(origin + 601_000);
    expect(restarted.status().authorization.phase).toBe('expired');
    expect((await restarted.launch(new URL(next.url).pathname.split('/').pop())).status).toBe(400);
    const again = await (await restarted.authenticated(request('POST'), '/google/connect', schedule)).json();
    const cancelled = await restarted.authenticated(request('POST', { attemptId: again.authorization.id }), '/google/cancel', schedule);
    expect((await cancelled.json()).authorization.phase).toBe('cancelled');
    expect((await restarted.launch(new URL(again.url).pathname.split('/').pop())).status).toBe(400);
  });

  it('rejects a callback after OAuth client rotation without sending a token request', async () => {
    const { link, storage } = database();
    const provider = vi.fn();
    vi.stubGlobal('fetch', provider);
    const started = await (await link.authenticated(request('POST'), '/google/connect', schedule)).json();
    const launched = await link.launch(new URL(started.url).pathname.split('/').pop());
    const state = new URL(launched.headers.get('location')).searchParams.get('state');
    const cookie = launched.headers.get('set-cookie').split(';')[0];
    const rotated = new GoogleCalendarLink(storage, { ...env, GOOGLE_CLIENT_SECRET: 'rotated' });
    const req = () => callback(googleRedirect + '?code=fixture&state=' + state, cookie);
    expect((await rotated.callback(req(), schedule)).headers.get('location')).toBe('/v1/google/complete/failed');
    expect((await rotated.callback(req(), schedule)).status).toBe(400);
    expect(provider).not.toHaveBeenCalled();
    expect(rotated.status().failure.category).toBe('oauth_configuration_changed');
    const fresh = await (await rotated.authenticated(request('POST'), '/google/connect', schedule)).json();
    expect(fresh.authorization.id).not.toBe(started.authorization.id);
  });

  it('blocks malformed bindings and returns only safe issue codes', async () => {
    const { storage } = database();
    const malformed = new GoogleCalendarLink(storage, {
      ...env, GOOGLE_CLIENT_ID: 'bad-id', GOOGLE_CLIENT_SECRET: ' example-private-value\n',
      GOOGLE_CREDENTIAL_KEY: 'invalid-key',
    });
    expect(malformed.status().configuration).toEqual({
      GOOGLE_CLIENT_ID: ['client_id_format'],
      GOOGLE_CLIENT_SECRET: ['surrounding_whitespace', 'line_break'],
      GOOGLE_CREDENTIAL_KEY: ['key_format'],
    });
    expect(JSON.stringify(malformed.status())).not.toMatch(/example-private-value|invalid-key|bad-id/);
    expect((await malformed.authenticated(request('POST'), '/google/connect', schedule)).status).toBe(503);
  });

  it('persists a sanitized failed exchange and leaves the account disconnected', async () => {
    const { link, storage } = database();
    vi.stubGlobal('fetch', vi.fn(async () => Response.json({
      error: 'invalid_grant', error_description: 'private fixture value',
    }, { status: 400 })));
    const started = await (await link.authenticated(request('POST'), '/google/connect', schedule)).json();
    const launch = await link.launch(new URL(started.url).pathname.split('/').pop());
    const state = new URL(launch.headers.get('location')).searchParams.get('state');
    const cookie = launch.headers.get('set-cookie').split(';')[0];
    const failed = await link.callback(callback(googleRedirect + '?code=fixture&state=' + state, cookie), schedule);
    expect(failed.headers.get('location')).toBe('/v1/google/complete/failed');
    const status = new GoogleCalendarLink(storage, env).status();
    expect(status).toMatchObject({ connected: false, calendarReady: false, failure: {
      attemptId: started.authorization.id, operation: 'token_exchange', category: 'oauth_invalid_grant',
      httpStatus: 400, providerCode: 'invalid_grant', retryable: false,
    } });
    expect(JSON.stringify(status)).not.toContain('private fixture value');
  });

  it('serves a passive completion page without redirects, scripts or authorization information', async () => {
    const page = googleCompletion(true);
    expect(page.headers.get('location')).toBeNull();
    expect(page.headers.get('cache-control')).toBe('no-store');
    expect(page.headers.get('content-security-policy')).toContain("frame-ancestors 'none'");
    const body = await page.text();
    expect(body).toContain('認証が完了');
    expect(body).not.toMatch(/<script|http|refresh|token|href/i);
    expect(await googleCompletion(false).text()).toContain('接続できません');
  });

  it('verifies before suppression, retries after restart, supersedes an old event and cleans up before revoking', async () => {
    const provider = googleStub();
    const { link, storage } = database();
    await connect(link);
    expect((await link.authenticated(request('PUT', { mode: 'google' }), '/google/mode', schedule)).status).toBe(200);
    await link.reconcile([occurrence], rules, 1);
    expect(link.suppresses(occurrence)).toBe(false);
    provider.expire();
    provider.fail(429);
    await link.alarm(async () => {});
    expect(provider.refresh()).toBe(1);
    expect(link.status().state).toBe('PENDING');
    expect(link.alarmDue()).toBe(origin + 90_000);
    expect(link.suppresses(occurrence)).toBe(false);
    const restarted = new GoogleCalendarLink(storage, env);
    Date.now.mockReturnValue(origin + 91_000);
    provider.fail(0);
    await restarted.alarm(async () => {});
    expect(provider.events.size).toBe(1);
    expect(restarted.suppresses(occurrence)).toBe(true);
    const moved = { ...occurrence, id: 'schedule:work@2026-12-15:60', triggerAt: '2026-12-15T02:00:00Z' };
    await restarted.reconcile([moved], rules, 2);
    expect(restarted.rejectsRevision(1)).toBe(true);
    await restarted.alarm(async () => {});
    await restarted.alarm(async () => {});
    expect([...provider.events.keys()]).toEqual([await googleEventId(profile, moved.id)]);
    const unrelated = { id: 'personal', etag: 'personal', summary: 'Personal' };
    provider.events.set(unrelated.id, unrelated);
    await restarted.authenticated(request('POST'), '/google/disconnect', schedule);
    expect(provider.revoked()).toBe(0);
    await restarted.alarm(async () => {});
    expect(provider.revoked()).toBe(1);
    expect([...provider.events.values()]).toEqual([unrelated]);
    expect(restarted.status().mode).toBe('push');
  });

  it('stops auth failures, preserves fallback, and refuses to overwrite unrelated events', async () => {
    const provider = googleStub();
    const { link } = database();
    await connect(link);
    await link.authenticated(request('PUT', { mode: 'google' }), '/google/mode', schedule);
    await link.reconcile([occurrence], rules, 1);
    const eventId = await googleEventId(profile, occurrence.id);
    provider.events.set(eventId, { id: eventId, summary: 'Unrelated' });
    await link.alarm(async () => {});
    expect(link.status().error).toBe('event_identity_conflict');
    expect(provider.events.get(eventId).summary).toBe('Unrelated');
    await link.authenticated(request('POST'), '/google/retry', schedule);
    provider.revokeAccess();
    await link.alarm(async () => {});
    expect(link.status().state).toBe('AUTH_REQUIRED');
    expect(link.alarmDue()).toBeNull();
    expect(link.suppresses(occurrence)).toBe(false);
  });

  it('keeps Web Push fallback and stops Google retries when client authentication fails on refresh', async () => {
    const provider = googleStub();
    const { link } = database();
    await connect(link);
    await link.authenticated(request('PUT', { mode: 'google' }), '/google/mode', schedule);
    await link.reconcile([occurrence], rules, 1);
    const second = { ...occurrence, id: occurrence.id + '-second', triggerAt: '2026-12-15T03:00:00Z' };
    await link.alarm(async () => {});
    expect(link.suppresses(occurrence)).toBe(true);
    await link.reconcile([occurrence, second], rules, 2);
    provider.rejectClient();
    await link.alarm(async () => {});
    expect(link.status()).toMatchObject({ state: 'AUTH_REQUIRED',
      failure: { operation: 'token_refresh', category: 'oauth_invalid_client', retryable: false } });
    expect(link.alarmDue()).toBeNull();
    expect(link.suppresses(second)).toBe(false);
  });

  it('migrates verified legacy carriers after staging an original, then preserves event identity on edits', async () => {
    const provider = googleStub();
    const { link, storage } = database();
    await connect(link);
    await link.authenticated(request('PUT', { mode: 'google' }), '/google/mode', schedule);
    await link.reconcile([occurrence], rules, 1);
    await link.alarm(async () => {});
    const legacy = await googleEventId(profile, occurrence.id);
    expect(provider.events.get(legacy).start.dateTime).toBe(occurrence.triggerAt);
    const next = { ...occurrence, id: 'schedule:work@2026-12-15:420', triggerAt: '2026-12-14T20:00:00Z' };
    const v2 = { ...rules, v: 2 };
    await link.reconcile([occurrence, next], v2, 2);
    expect(link.suppresses(occurrence)).toBe(true);
    expect(link.suppresses(next)).toBe(false);
    provider.fail(429);
    await link.alarm(async () => {});
    expect(provider.events.has(legacy)).toBe(true);
    expect(link.suppresses(occurrence)).toBe(true);
    const restarted = new GoogleCalendarLink(storage, env);
    Date.now.mockReturnValue(origin + 91_000);
    provider.fail(0);
    await restarted.alarm(async () => {});
    const original = await googleEventId(profile, 'original:work');
    expect([...provider.events.keys()]).toEqual([original]);
    expect(provider.events.get(original)).toMatchObject({
      start: { dateTime: '2026-12-15T03:00:00.000Z' },
      end: { dateTime: '2026-12-15T09:00:00.000Z' },
      reminders: { useDefault: false, overrides: [
        { method: 'popup', minutes: 420 }, { method: 'popup', minutes: 10 },
      ] },
    });
    expect(restarted.suppresses(occurrence)).toBe(true);
    expect(restarted.suppresses(next)).toBe(true);
    await restarted.reconcile([{ ...next, title: 'Changed' }], v2, 3);
    await restarted.alarm(async () => {});
    expect([...provider.events.keys()]).toEqual([original]);
    expect(provider.events.get(original).reminders.overrides).toEqual([{ method: 'popup', minutes: 420 }]);
    await restarted.reconcile([], v2, 4);
    await restarted.alarm(async () => {});
    expect(provider.events.size).toBe(0);
  });

  for (const version of [1, 2]) {
    it('repairs unchanged point-time carriers from stored rules after an alarm, v' + version, async () => {
      const provider = googleStub();
      const { link, storage, db } = database();
      await connect(link);
      await link.authenticated(request('PUT', { mode: 'google' }), '/google/mode', schedule);
      const point = {
        ...occurrence, entityType: 'reminder', entityId: 'deposit@2026-12-15',
        id: 'reminder:deposit@2026-12-15@2026-12-15:5', startTime: '08:00',
        endTime: null, title: 'Deposit', triggerAt: '2026-12-14T22:55:00.000Z',
      };
      // Seed through the legacy transport, then persist the V2 rules and
      // fallback job shape that an already upgraded profile would hold.
      await link.reconcile([point], rules, 1);
      await link.alarm(async () => {});
      const legacy = await googleEventId(profile, point.id);
      expect(provider.events.get(legacy).start.dateTime).toBe(point.triggerAt);
      if (version === 2) {
        const saved = validateGoogleRules({ ...rules, v: 2,
          reminders: [{ id: 'deposit', date: '2026-12-15', time: '08:00',
            title: 'Deposit', recurrence: 'daily', until: '2026-12-16', offsets: [5] }],
        });
        db.prepare(`UPDATE google_link SET projection_version=2, rules=?`).run(JSON.stringify(saved));
        db.exec(`UPDATE google_jobs SET payload=json_set(payload, '$.googleKind', 'supplemental_notification_v2')`);
      }
      const restarted = new GoogleCalendarLink(storage, env);
      const wake = origin + (version === 1 ? 86_400_000 : 0) + 1000;
      Date.now.mockReturnValue(wake);
      expect(restarted.suppresses(point)).toBe(true);
      provider.loseDeleteResponse();
      await restarted.alarm(async () => {});
      const id = await googleEventId(profile, 'original-reminder:' + point.entityId);
      expect(provider.events.get(id).reminders.overrides).toEqual([]);
      expect(provider.events.has(legacy)).toBe(false);
      Date.now.mockReturnValue(wake + 120_000);
      const retry = new GoogleCalendarLink(storage, env);
      await retry.alarm(async () => {});
      expect(provider.events.get(id)).toMatchObject({
        start: { dateTime: '2026-12-14T23:00:00.000Z' },
        end: { dateTime: '2026-12-14T23:01:00.000Z' },
        reminders: { useDefault: false, overrides: [{ method: 'popup', minutes: 5 }] },
      });
      expect(retry.suppresses(point)).toBe(true);
      await retry.alarm(async () => {});
      if (version === 2) {
        const next = await googleEventId(profile, 'original-reminder:deposit@2026-12-16');
        expect(provider.events.get(next).start.dateTime).toBe('2026-12-15T23:00:00.000Z');
      }
      expect(db.prepare('SELECT projection_version FROM google_link').get().projection_version).toBe(3);
    });
  }

  it('recovers an ambiguous legacy delete without activating both Google paths', async () => {
    const provider = googleStub();
    const { link, storage, db } = database();
    await connect(link);
    await link.authenticated(request('PUT', { mode: 'google' }), '/google/mode', schedule);
    await link.reconcile([occurrence], rules, 1);
    await link.alarm(async () => {});
    await link.reconcile([occurrence], { ...rules, v: 2 }, 2);
    provider.loseDeleteResponse();
    await link.alarm(async () => {});
    const original = await googleEventId(profile, 'original:work');
    expect([...provider.events.keys()]).toEqual([original]);
    expect(provider.events.get(original).reminders.overrides).toEqual([]);
    expect(db.prepare("SELECT staged_revision FROM google_jobs WHERE id='original:work'").get().staged_revision).toBeTruthy();
    const restarted = new GoogleCalendarLink(storage, env);
    Date.now.mockReturnValue(origin + 120_000);
    await restarted.alarm(async () => {});
    expect([...provider.events.keys()]).toEqual([original]);
    expect(provider.events.get(original).reminders.overrides).toEqual([{ method: 'popup', minutes: 10 }]);
    expect(restarted.suppresses(occurrence)).toBe(true);
  });

  it('keeps an imminent carrier active and resumes the native transition after its due time', async () => {
    const provider = googleStub();
    const { link } = database();
    await connect(link);
    await link.authenticated(request('PUT', { mode: 'google' }), '/google/mode', schedule);
    await link.reconcile([occurrence], rules, 1);
    await link.alarm(async () => {});
    const due = Date.parse(occurrence.triggerAt);
    Date.now.mockReturnValue(due - 2 * 60_000);
    const future = { ...occurrence, id: 'later', triggerAt: '2026-12-15T03:00:00Z' };
    await link.reconcile([occurrence, future], { ...rules, v: 2 }, 2);
    await link.alarm(async () => {});
    expect(link.status().error).toBe('migration_deferred');
    expect(provider.events.size).toBe(1);
    expect(link.suppresses(occurrence)).toBe(true);
    Date.now.mockReturnValue(due + 31_000);
    await link.alarm(async () => {});
    const original = provider.events.get(await googleEventId(profile, 'original:work'));
    expect(original.reminders.overrides).toEqual([{ method: 'popup', minutes: 0 }]);
    expect(link.suppresses(future)).toBe(true);
  });

  it('keeps a carrier due inside activation lead time and retires it normally', async () => {
    const provider = googleStub();
    const { link } = database();
    await connect(link);
    await link.authenticated(request('PUT', { mode: 'google' }), '/google/mode', schedule);
    const startOnly = { ...occurrence, endTime: null };
    await link.reconcile([startOnly], rules, 1);
    await link.alarm(async () => {});
    const due = Date.parse(startOnly.triggerAt);
    Date.now.mockReturnValue(due - 10_000);
    await link.reconcile([startOnly], { ...rules, v: 2 }, 2);
    await link.alarm(async () => {});
    expect(link.status().error).toBe('migration_deferred');
    expect(provider.events.size).toBe(1);
    expect(link.suppresses(startOnly)).toBe(true);
    Date.now.mockReturnValue(due + 31_000);
    await link.alarm(async () => {});
    const migrated = provider.events.get(await googleEventId(profile, 'original:work'));
    expect(migrated.start.dateTime).toBe('2026-12-15T03:00:00.000Z');
    expect(migrated.reminders.overrides).toEqual([]);
  });

  it('automatically extends the horizon after restart and keeps hidden notification content private', async () => {
    const provider = googleStub();
    const { link, storage } = database();
    await connect(link);
    await link.authenticated(request('PUT', { mode: 'google' }), '/google/mode', schedule);
    await link.reconcile([], validateGoogleRules({ ...rules, privacy: 'contentHidden', schedules: [
      { id: 'daily', date: '2027-04-10', recurrence: 'daily', time: '12:00', offsets: [20], title: 'Private' },
    ] }), 1);
    const restarted = new GoogleCalendarLink(storage, env);
    Date.now.mockReturnValue(origin + 86_400_000);
    const added = [];
    await restarted.alarm(async items => added.push(...items));
    expect(added).toHaveLength(1);
    expect(added[0]).toMatchObject({ occurrenceLocalDate: '2027-04-11', triggerAt: '2027-04-11T02:40:00.000Z' });
    expect(added[0].title).toBeNull();
    expect(added[0].startTime).toBeFalsy();
    expect(restarted.suppresses(added[0])).toBe(true);
    expect([...provider.events.values()][0].summary).toBe('OR-APP');
    expect(restarted.status().through).toBe('2027-04-11');
  });

  it('updates and removes the same mapped event, then recreates without reusing a deleted Google ID', async () => {
    const provider = googleStub();
    const { link } = database();
    await connect(link);
    await link.authenticated(request('PUT', { mode: 'google' }), '/google/mode', schedule);
    await link.reconcile([occurrence], rules, 1);
    await link.alarm(async () => {});
    const original = [...provider.events.keys()][0];
    const changed = { ...occurrence, title: 'Updated shift', triggerAt: '2026-12-15T04:00:00Z' };
    await link.reconcile([changed], rules, 2);
    expect(link.suppresses(changed)).toBe(false);
    await link.alarm(async () => {});
    expect([...provider.events.keys()]).toEqual([original]);
    expect(provider.events.get(original).summary).toBe('Updated shift');
    expect(link.suppresses(changed)).toBe(true);
    await link.reconcile([], rules, 3);
    await link.alarm(async () => {});
    expect(provider.events.size).toBe(0);
    await link.reconcile([occurrence], rules, 2);
    await link.alarm(async () => {});
    expect(provider.events.size).toBe(0);
    await link.reconcile([occurrence], rules, 4);
    await link.alarm(async () => {});
    expect([...provider.events.keys()]).toEqual([await googleEventId(profile, occurrence.id, 1)]);
  });

  it('creates a read-back verified diagnostic and removes it by managed ID after its deadline', async () => {
    const provider = googleStub();
    const { link } = database();
    await connect(link);
    const result = await link.authenticated(request('POST'), '/google/test', schedule);
    const test = await result.json();
    expect(test.verified).toBe(true);
    expect(test.calendarId).toBe('protected-calendar');
    expect(Date.parse(test.dueAt) - origin).toBe(120_000);
    expect(provider.events.get(test.id).summary).toBe('OR-APP GOOGLE CALENDAR LINK TEST');
    expect(provider.events.get(test.id).reminders).toEqual({ useDefault: false, overrides: [{ method: 'popup', minutes: 0 }] });
    Date.now.mockReturnValue(origin + 430_000);
    await link.alarm(async () => {});
    expect(provider.events.size).toBe(0);
  });
});

describe('Google Calendar event representation and horizon rules', () => {
  it('maps a due instant to a deterministic timed popup respecting privacy', async () => {
    const id = await googleEventId(profile, occurrence.id);
    expect(id).toMatch(/^[a-v0-9]{5,1024}$/);
    expect(await googleEventId('other-profile', occurrence.id)).not.toBe(id);
    const event = eventBody({ ...occurrence, privacyMode: 'contentHidden' }, id, 'marker', 'revision');
    expect(event.summary).toBe('OR-APP');
    expect(event.start.dateTime).toBe(occurrence.triggerAt);
    expect(Date.parse(event.end.dateTime) - Date.parse(event.start.dateTime)).toBe(60_000);
    expect(event.attendees).toBeUndefined();
    expect(event.reminders).toEqual({ useDefault: false, overrides: [{ method: 'popup', minutes: 0 }] });
  });

  it('rolls forward Tokyo due times with moved, excluded and completed occurrences', () => {
    const now = Date.parse('2026-12-11T03:00:00Z');
    const snapshot = validateGoogleRules({ ...rules, through: '2027-04-06',
      schedules: [
        { id: 's', date: '2027-04-07', recurrence: 'daily', time: '12:00', offsets: [10], title: 'Base' },
        { id: 's@2027-04-07', series: 's', original: '2027-04-07', date: '2027-04-07', recurrence: 'none', excluded: true, offsets: [] },
        { id: 's@2027-04-08', series: 's', original: '2027-04-08', date: '2027-04-09', recurrence: 'none', time: '13:00', offsets: [60], title: 'Moved' },
      ],
      reminders: [{ id: 'r', date: '2027-04-07', recurrence: 'daily', time: '11:00', offsets: [30] }],
      blocked: ['r@2027-04-09'],
    });
    const rows = extendGoogleProjections(snapshot, now).map(p => [p.entityId, p.occurrenceLocalDate, p.triggerAt]);
    expect(rows).not.toContainEqual(expect.arrayContaining(['s@2027-04-07']));
    expect(rows).not.toContainEqual(expect.arrayContaining(['r@2027-04-09']));
    expect(rows).toContainEqual(['s@2027-04-08', '2027-04-09', '2027-04-09T03:00:00.000Z']);
    expect(rows).toContainEqual(['r@2027-04-10', '2027-04-10', '2027-04-10T01:30:00.000Z']);
  });
});
