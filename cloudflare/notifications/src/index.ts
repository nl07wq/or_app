import { GoogleCalendarLink, googleCompletion } from './google_calendar';
import { googleRedirect, type GoogleConfig } from './google_api';
import { validateGoogleRules } from './google_rules';
import { DurableObject } from 'cloudflare:workers';
import { buildPushPayload, type PushSubscription, type VapidKeys } from '@block65/webcrypto-web-push';
import {
  bearerToken,
  constantTimeEqual,
  decryptSecret,
  encryptSecret,
  boundedPushRetryAt,
  isPushExpired,
  notificationPayload,
  projectionCorrelationId,
  pushFreshnessToleranceMs,
  retryDelayMs,
  secretDigest,
  validateProjection,
  type ProjectionInput,
} from './core';
import {
  activeProjectionIdsSql,
  cancelProjectionSql,
  installationUpsertSql,
  nextProjectionAlarmSql,
  projectionFingerprintStorageKey,
  projectionSetFingerprint,
  projectionUpsertBindings,
  projectionUpsertSql,
  requiredAlarmMutation,
  subscriptionUpsertSql,
  type AlarmScheduleResult,
} from './reconciliation';

import {
  diagnosticCooldownMs,
  diagnosticMaxLatenessMs,
  diagnosticPayload,
  diagnosticProviderReason,
  diagnosticPushRequest,
  diagnosticTransportReason,
  diagnosticRetentionMs,
  isDiagnosticVariant,
  isDiagnosticPushEndpoint,
  type DiagnosticVariant,
} from './diagnostics';

interface DiagnosticDelivery {
  id: string;
  installation_id: string;
  variant: DiagnosticVariant;
  created_at: number;
  trigger_at: number;
  dispatched_at: number | null;
  result: string | null;
}
interface Env extends GoogleConfig {
  PROFILES: DurableObjectNamespace<NotificationProfile>;
  ALLOWED_ORIGIN: string;
  PROFILE_PEPPER: string;
  VAPID_PUBLIC_KEY: string;
  VAPID_PRIVATE_KEY: string;
  VAPID_SUBJECT: string;
}

interface ProfileSecrets {
  profileId: string;
  profileSecret: string;
  recoverySecret: string;
}

const json = (body: unknown, status = 200, headers: HeadersInit = {}) => new Response(
  JSON.stringify(body),
  { status, headers: { 'content-type': 'application/json; charset=utf-8', ...headers } },
);

function cors(request: Request, env: Env): HeadersInit {
  const origin = request.headers.get('origin');
  return origin === env.ALLOWED_ORIGIN
    ? { 'access-control-allow-origin': origin, 'vary': 'Origin' }
    : {};
}

function validProfileId(value: string): boolean {
  return /^[A-Za-z0-9_-]{20,100}$/.test(value);
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const headers = cors(request, env);
    if (request.method === 'OPTIONS') return new Response(null, {
      status: 204,
      headers: {
        ...headers,
        'access-control-allow-methods': 'GET,POST,PUT,DELETE,OPTIONS',
        'access-control-allow-headers': 'authorization,content-type,idempotency-key',
        'access-control-max-age': '86400',
      },
    });
    if (url.pathname === '/health' && request.method === 'GET') {
      return json({ status: 'ok', service: 'or-app-notifications', planContract: 'free', googleCalendarLink: 2, googlePointTimeProjection: 1, googleOAuthLifecycle: 2, googleTransport: 2, workerVersion: env.WORKER_VERSION?.id ?? null }, 200, headers);
    }
    if (url.pathname === '/v1/vapid-public-key' && request.method === 'GET') {
      return json({ publicKey: env.VAPID_PUBLIC_KEY }, 200, headers);
    }
    const completion = url.pathname.match(/^\/v1\/google\/complete\/(authorized|failed)$/);
    if (completion && request.method === 'GET' && url.origin === new URL(googleRedirect).origin) {
      return googleCompletion(completion[1] === 'authorized');
    }
    const callback = url.pathname === new URL(googleRedirect).pathname;
    const launch = url.pathname.match(/^\/v1\/google\/authorize\/([^/]+)\/([0-9a-f]{64})$/);
    if (callback || launch) {
      if (request.method !== 'GET' || url.origin !== new URL(googleRedirect).origin) {
        return json({ error: 'invalid_google_route' }, 400);
      }
      const state = url.searchParams.get('state') ?? '';
      if (callback && !/^[A-Za-z0-9_-]{20,100}\.[0-9a-f]{64}$/.test(state)) {
        return json({ error: 'invalid_google_state' }, 400, {'cache-control': 'no-store'});
      }
      const profileId = callback ? state.split('.')[0] : launch![1];
      if (!validProfileId(profileId)) return json({ error: 'invalid_google_profile' }, 400);
      const path = callback ? '/google/callback' : '/google/launch/' + launch![2];
      const internal = new Request('https://profile.internal' + path + url.search, request);
      internal.headers.set('x-or-google-oauth', '1');
      return env.PROFILES.get(env.PROFILES.idFromName(profileId)).fetch(internal);
    }
    const match = url.pathname.match(/^\/v1\/profiles\/([^/]+)(\/.*)?$/);
    if (!match || !validProfileId(match[1])) return json({ error: 'not_found' }, 404, headers);
    const profileId = match[1];
    const stub = env.PROFILES.get(env.PROFILES.idFromName(profileId));
    const forwarded = new Request(`https://profile.internal${match[2] || ''}${url.search}`, request);
    forwarded.headers.delete('x-or-google-oauth');
    forwarded.headers.set('x-or-profile-id', profileId);
    const response = await stub.fetch(forwarded);
    const resultHeaders = new Headers(response.headers);
    for (const [key, value] of Object.entries(headers)) resultHeaders.set(key, value);
    return new Response(response.body, { status: response.status, headers: resultHeaders });
  },
};

export class NotificationProfile extends DurableObject<Env> {
  private readonly google: GoogleCalendarLink;
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.google = new GoogleCalendarLink(ctx.storage, env);
    ctx.blockConcurrencyWhile(async () => {
      const sql = ctx.storage.sql;
      this.google.initialize();
      sql.exec(`CREATE TABLE IF NOT EXISTS profile (
        singleton INTEGER PRIMARY KEY CHECK(singleton = 1), profile_id TEXT NOT NULL,
        secret_hash TEXT NOT NULL, secret_cipher TEXT NOT NULL,
        recovery_hash TEXT NOT NULL, created_at INTEGER NOT NULL)`);
      sql.exec(`CREATE TABLE IF NOT EXISTS pairing_codes (
        code_hash TEXT PRIMARY KEY, expires_at INTEGER NOT NULL, used_at INTEGER)`);
      sql.exec(`CREATE TABLE IF NOT EXISTS installations (
        id TEXT PRIMARY KEY, label TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)`);
      sql.exec(`CREATE TABLE IF NOT EXISTS subscriptions (
        installation_id TEXT PRIMARY KEY, endpoint TEXT NOT NULL, p256dh TEXT NOT NULL,
        auth TEXT NOT NULL, updated_at INTEGER NOT NULL, failure_count INTEGER NOT NULL DEFAULT 0,
        last_result TEXT)`);
      sql.exec(`CREATE TABLE IF NOT EXISTS projections (
        id TEXT PRIMARY KEY, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL,
        occurrence_local_date TEXT NOT NULL, trigger_at INTEGER NOT NULL, time_zone TEXT NOT NULL,
        privacy_mode TEXT NOT NULL, title TEXT, all_day INTEGER, start_time TEXT, end_time TEXT,
        end_date TEXT, generation TEXT NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0, delivered_at INTEGER, cancelled_at INTEGER,
        expired_at INTEGER, failed_at INTEGER, retry_at INTEGER, last_attempt_at INTEGER, last_result TEXT)`);
      const projectionColumns = [...sql.exec('PRAGMA table_info(projections)')] as Array<{ name: string }>;
      if (!projectionColumns.some((column) => column.name === 'expired_at')) {
        sql.exec('ALTER TABLE projections ADD COLUMN expired_at INTEGER');
      }
      if (!projectionColumns.some((column) => column.name === 'failed_at')) {
        sql.exec('ALTER TABLE projections ADD COLUMN failed_at INTEGER');
      }
      if (!projectionColumns.some((column) => column.name === 'last_attempt_at')) {
        sql.exec('ALTER TABLE projections ADD COLUMN last_attempt_at INTEGER');
      }
      if (!projectionColumns.some((column) => column.name === 'all_day')) {
        sql.exec('ALTER TABLE projections ADD COLUMN all_day INTEGER');
      }
      if (!projectionColumns.some((column) => column.name === 'start_time')) {
        sql.exec('ALTER TABLE projections ADD COLUMN start_time TEXT');
      }
      if (!projectionColumns.some((column) => column.name === 'end_time')) {
        sql.exec('ALTER TABLE projections ADD COLUMN end_time TEXT');
      }
      if (!projectionColumns.some((column) => column.name === 'end_date')) {
        sql.exec('ALTER TABLE projections ADD COLUMN end_date TEXT');
      }
      sql.exec(`CREATE TABLE IF NOT EXISTS native_reminder_handoff (
        installation_id TEXT NOT NULL, projection_id TEXT NOT NULL,
        trigger_at INTEGER NOT NULL,
        PRIMARY KEY(installation_id, projection_id))`);
      sql.exec(`CREATE TABLE IF NOT EXISTS notification_diagnostics (
        id TEXT PRIMARY KEY, installation_id TEXT NOT NULL, variant TEXT NOT NULL,
        created_at INTEGER NOT NULL, trigger_at INTEGER NOT NULL,
        dispatched_at INTEGER, result TEXT, UNIQUE(installation_id, variant))`);
      const diagnosticColumns = [...sql.exec('PRAGMA table_info(notification_diagnostics)')];
      if (!diagnosticColumns.some((column) => column.name === 'http_status')) {
        sql.exec('ALTER TABLE notification_diagnostics ADD COLUMN http_status INTEGER');
      }
      if (!diagnosticColumns.some((column) => column.name === 'reason')) {
        sql.exec('ALTER TABLE notification_diagnostics ADD COLUMN reason TEXT');
      }
      sql.exec(`CREATE INDEX IF NOT EXISTS projections_due ON projections(trigger_at, retry_at)`);
    });
  }

  async fetch(request: Request): Promise<Response> {
    try {
      const url = new URL(request.url);
      const profileId = request.headers.get('x-or-profile-id') || '';
      if (request.headers.get('x-or-google-oauth') === '1') {
        if (url.pathname === '/google/callback') return this.google.callback(request, () => this.scheduleNextAlarm());
        return this.google.launch(url.pathname.split('/').at(-1)!);
      }
      if (url.pathname === '' || url.pathname === '/') {
        if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
        const body = await request.json<ProfileSecrets>();
        if (body.profileId !== profileId || body.profileSecret?.length < 24 || body.recoverySecret?.length < 24) {
          return json({ error: 'invalid_profile' }, 400);
        }
        const existing = [...this.ctx.storage.sql.exec(
          'SELECT profile_id FROM profile WHERE singleton = 1',
        )][0];
        if (existing) return json({ error: 'profile_exists' }, 409);
        const secretHash = await secretDigest(body.profileSecret, this.env.PROFILE_PEPPER);
        const recoveryHash = await secretDigest(body.recoverySecret, this.env.PROFILE_PEPPER);
        const secretCipher = await encryptSecret(body.profileSecret, this.env.PROFILE_PEPPER);
        this.ctx.storage.sql.exec(
          'INSERT INTO profile(singleton, profile_id, secret_hash, secret_cipher, recovery_hash, created_at) VALUES(1, ?, ?, ?, ?, ?)',
          profileId, secretHash, secretCipher, recoveryHash, Date.now(),
        );
        return json({ profileId, created: true }, 201);
      }
      if (url.pathname === '/recover' && request.method === 'POST') {
        const body = await request.json<{ recoverySecret?: string }>();
        if (!(await this.authorizeRecovery(body.recoverySecret))) return json({ error: 'unauthorized' }, 401);
        const row = this.ctx.storage.sql.exec('SELECT secret_cipher FROM profile WHERE singleton = 1').one() as { secret_cipher: string };
        return json({ verified: true, profileSecret: await decryptSecret(row.secret_cipher, this.env.PROFILE_PEPPER) });
      }
      if (url.pathname === '/pairing/consume' && request.method === 'POST') {
        const body = await request.json<{ code?: string; installationId?: string; label?: string }>();
        if (!body.code || !body.installationId) return json({ error: 'invalid_pairing' }, 400);
        const digest = await secretDigest(body.code, this.env.PROFILE_PEPPER);
        const row = [...this.ctx.storage.sql.exec(
          'SELECT expires_at, used_at FROM pairing_codes WHERE code_hash = ?', digest,
        )][0] as { expires_at: number; used_at: number | null } | undefined;
        if (!row || row.used_at || row.expires_at < Date.now()) return json({ error: 'invalid_pairing' }, 401);
        this.ctx.storage.sql.exec('UPDATE pairing_codes SET used_at = ? WHERE code_hash = ?', Date.now(), digest);
        this.upsertInstallation(body.installationId, body.label);
        const profile = this.ctx.storage.sql.exec('SELECT secret_cipher FROM profile WHERE singleton = 1').one() as { secret_cipher: string };
        return json({ paired: true, profileSecret: await decryptSecret(profile.secret_cipher, this.env.PROFILE_PEPPER) });
      }
      if (!(await this.authorize(request))) return json({ error: 'unauthorized' }, 401);
      if (url.pathname === '/pairing' && request.method === 'POST') {
        const body = await request.json<{ code?: string }>();
        if (!body.code || body.code.length < 24) return json({ error: 'invalid_pairing_code' }, 400);
        const digest = await secretDigest(body.code, this.env.PROFILE_PEPPER);
        this.ctx.storage.sql.exec('DELETE FROM pairing_codes WHERE expires_at < ?', Date.now());
        this.ctx.storage.sql.exec('INSERT OR REPLACE INTO pairing_codes(code_hash, expires_at, used_at) VALUES(?, ?, NULL)', digest, Date.now() + 300_000);
        return json({ expiresInSeconds: 300 });
      }
      const subscription = url.pathname.match(/^\/installations\/([^/]+)\/subscription$/);
      if (subscription) return this.subscription(request, decodeURIComponent(subscription[1]));
      const native = url.pathname.match(/^\/installations\/([^/]+)\/native-reminder$/);
      if (native && request.method === 'PUT') return this.google.serialize(() => this.nativeReminder(request, native[1]));
      const diagnostics = url.pathname.match(/^\/installations\/([^/]+)\/diagnostics$/);
      if (diagnostics) return this.diagnostics(request, diagnostics[1]);
      if (url.pathname === '/projections/reconcile' && request.method === 'PUT') {
        return this.google.serialize(() => this.reconcile(request));
      }
      if (url.pathname.startsWith('/google/')) {
        return this.google.authenticated(request, url.pathname, () => this.scheduleNextAlarm());
      }
      if (url.pathname === '/status' && request.method === 'GET') return this.status();
      return json({ error: 'not_found' }, 404);
    } catch (error) {
      console.error('request_failed', error instanceof Error ? error.message : 'unknown');
      return json({ error: 'request_failed' }, 400);
    }
  }

  private async authorize(request: Request): Promise<boolean> {
    const token = bearerToken(request);
    if (!token) return false;
    const row = [...this.ctx.storage.sql.exec(
      'SELECT secret_hash FROM profile WHERE singleton = 1',
    )][0] as { secret_hash: string } | undefined;
    if (!row) return false;
    return constantTimeEqual(await secretDigest(token, this.env.PROFILE_PEPPER), row.secret_hash);
  }

  private async authorizeRecovery(secret?: string): Promise<boolean> {
    if (!secret) return false;
    const row = [...this.ctx.storage.sql.exec(
      'SELECT recovery_hash FROM profile WHERE singleton = 1',
    )][0] as { recovery_hash: string } | undefined;
    return !!row && constantTimeEqual(await secretDigest(secret, this.env.PROFILE_PEPPER), row.recovery_hash);
  }

  private upsertInstallation(id: string, label?: string): number {
    if (!/^[A-Za-z0-9_-]{20,100}$/.test(id)) throw new Error('invalid_installation');
    const now = Date.now();
    const cursor = this.ctx.storage.sql.exec(
      installationUpsertSql,
      id, typeof label === 'string' ? label.slice(0, 80) : null, now, now,
    );
    return cursor.rowsWritten;
  }

  private async subscription(request: Request, installationId: string): Promise<Response> {
    if (request.method === 'DELETE') {
      this.ctx.storage.sql.exec('DELETE FROM subscriptions WHERE installation_id = ?', installationId);
      this.ctx.storage.sql.exec('DELETE FROM installations WHERE id = ?', installationId);
      this.ctx.storage.sql.exec('DELETE FROM native_reminder_handoff WHERE installation_id = ?', installationId);
      this.ctx.storage.sql.exec('DELETE FROM notification_diagnostics WHERE installation_id = ?', installationId);
      return new Response(null, { status: 204 });
    }
    if (request.method !== 'PUT') return json({ error: 'method_not_allowed' }, 405);
    const body = await request.json<{ endpoint?: string; keys?: { p256dh?: string; auth?: string }; label?: string }>();
    if (!body.endpoint?.startsWith('https://') || !body.keys?.p256dh || !body.keys.auth) {
      return json({ error: 'invalid_subscription' }, 400);
    }
    const installationRowsWritten = this.upsertInstallation(installationId, body.label);
    const subscriptionCursor = this.ctx.storage.sql.exec(
      subscriptionUpsertSql,
      installationId, body.endpoint, body.keys.p256dh, body.keys.auth, Date.now(),
    );
    const alarmSchedule = await this.scheduleNextAlarm();
    return json({
      subscribed: true,
      storageMutation: {
        rowsWritten: installationRowsWritten + subscriptionCursor.rowsWritten,
        alarm: alarmSchedule.mutation.action,
      },
    });
  }

  private async reconcile(request: Request): Promise<Response> {
    const body = await request.json<{ generation?: string; projections?: unknown[]; googleRules?: unknown }>();
    if (!body.generation || !Array.isArray(body.projections) || body.projections.length > 2000) {
      return json({ error: 'invalid_reconciliation' }, 400);
    }
    const projections = body.projections.map(validateProjection);
    const ids = new Set(projections.map((item) => item.id));
    if (ids.size !== projections.length) return json({ error: 'duplicate_projection' }, 400);
    if (this.google.isSelected()) {
      const revision = Number(body.generation);
      if (!/^\d{13,16}$/.test(body.generation) || !Number.isSafeInteger(revision) ||
          Math.floor(revision / 1000) > Date.now() + 300_000) {
        return json({ error: 'invalid_projection_revision' }, 400);
      }
      if (this.google.rejectsRevision(revision)) {
        return json({ generation: body.generation, accepted: 0, stale: true });
      }
      if (body.googleRules === undefined) {
        return json({ error: 'google_rules_required' }, 409);
      }
      const rules = validateGoogleRules(body.googleRules);
      const additional = await this.google.reconcile(projections, rules, revision);
      for (const item of additional) {
        if (!ids.has(item.id)) {
          projections.push(item);
          ids.add(item.id);
        }
      }
    }
    const sql = this.ctx.storage.sql;
    const now = Date.now();
    const fingerprint = await projectionSetFingerprint(projections);
    const previousFingerprint = await this.ctx.storage.get<string>(
      projectionFingerprintStorageKey,
    );
    let sqlRowsRead = 0;
    let projectionRowsWritten = 0;
    let cancelledCount = 0;
    let changedCount = 0;

    if (previousFingerprint !== fingerprint) {
      const activeCursor = sql.exec(activeProjectionIdsSql);
      const activeIds = [...activeCursor] as Array<{ id: string }>;
      sqlRowsRead += activeCursor.rowsRead;
      for (const active of activeIds) {
        if (ids.has(active.id)) continue;
        const cursor = sql.exec(cancelProjectionSql, now, active.id);
        sqlRowsRead += cursor.rowsRead;
        projectionRowsWritten += cursor.rowsWritten;
        if (cursor.rowsWritten > 0) cancelledCount++;
      }
      if (cancelledCount > 0) {
        this.logDeliveryDiagnostic('cancelled', {
          alarmAt: now,
          terminalState: 'cancelled',
          count: cancelledCount,
        });
      }
      for (const item of projections) {
        const cursor = sql.exec(
          projectionUpsertSql,
          ...projectionUpsertBindings(item, body.generation),
        );
        sqlRowsRead += cursor.rowsRead;
        projectionRowsWritten += cursor.rowsWritten;
        if (cursor.rowsWritten === 0) continue;
        changedCount++;
        this.logDeliveryDiagnostic('reconciled', {
          projection: projectionCorrelationId(item.id),
          triggerAt: Date.parse(item.triggerAt),
        });
      }
      await this.ctx.storage.put(projectionFingerprintStorageKey, fingerprint);
    }
    const expiration = this.expireStaleProjections(now);
    sqlRowsRead += expiration.rowsRead;
    projectionRowsWritten += expiration.rowsWritten;
    const alarmSchedule = await this.scheduleNextAlarm();
    sqlRowsRead += alarmSchedule.sqlRowsRead;
    const unchanged = previousFingerprint === fingerprint;
    this.logDeliveryDiagnostic('reconciliation_summary', {
      accepted: projections.length,
      changed: changedCount,
      cancelled: cancelledCount,
      sqlRowsRead,
      storageRowsRead: 1 + alarmSchedule.storageRowsRead,
      projectionRowsWritten,
      metadataRowsWritten: unchanged ? 0 : 1,
      alarmWrites: alarmSchedule.mutation.action === 'none' ? 0 : 1,
    });
    return json({
      generation: body.generation,
      accepted: projections.length,
      unchanged,
      storageMutation: {
        projectionRowsWritten,
        sqlRowsRead,
        storageRowsRead: 1 + alarmSchedule.storageRowsRead,
        metadataRowsWritten: unchanged ? 0 : 1,
        alarm: alarmSchedule.mutation.action,
      },
    });
  }

  private async nativeReminder(request: Request, installationId: string): Promise<Response> {
    if (!validProfileId(installationId)) return json({ error: 'invalid_installation' }, 400);
    const body = await request.json<{ occurrenceId?: unknown; dueAt?: unknown; suppress?: unknown }>();
    if (typeof body.occurrenceId !== 'string' || !/^(schedule|reminder):/.test(body.occurrenceId) ||
        body.occurrenceId.length > 400 || typeof body.dueAt !== 'string' ||
        typeof body.suppress !== 'boolean') {
      return json({ error: 'invalid_native_handoff' }, 400);
    }
    const triggerAt = Date.parse(body.dueAt);
    if (!Number.isFinite(triggerAt)) return json({ error: 'invalid_native_handoff' }, 400);
    const sql = this.ctx.storage.sql;
    if (!body.suppress) {
      sql.exec('DELETE FROM native_reminder_handoff WHERE installation_id=? AND projection_id=?',
        installationId, body.occurrenceId);
      return json({ suppressed: false });
    }
    if (this.google.blocksNative()) return json({ error: 'google_cleanup_required' }, 409);
    if (triggerAt <= Date.now()) return json({ error: 'native_handoff_too_late' }, 409);
    if (![...sql.exec('SELECT 1 FROM installations WHERE id=?', installationId)].length) {
      // No active Web Push subscription exists for this installation.
      return json({ error: 'native_handoff_unknown_installation' }, 409);
    }
    const projection = [...sql.exec(
      'SELECT trigger_at, last_attempt_at FROM projections WHERE id=?', body.occurrenceId,
    )][0];
    if (!projection || projection.trigger_at !== triggerAt || projection.last_attempt_at !== null) {
      return json({ error: 'native_handoff_projection_changed_or_dispatched' }, 409);
    }
    sql.exec(
      `INSERT INTO native_reminder_handoff(installation_id, projection_id, trigger_at)
       VALUES(?, ?, ?) ON CONFLICT(installation_id, projection_id) DO UPDATE SET
       trigger_at=excluded.trigger_at WHERE trigger_at IS NOT excluded.trigger_at`,
      installationId, body.occurrenceId, triggerAt,
    );
    return json({ suppressed: true });
  }

  private async diagnostics(request: Request, installationId: string): Promise<Response> {
    if (!validProfileId(installationId)) return json({ error: 'invalid_installation' }, 400);
    const sql = this.ctx.storage.sql;
    if (request.method === 'GET') {
      const tests = [...sql.exec(
        `SELECT id, variant, trigger_at AS scheduledAt, dispatched_at AS dispatchedAt, result, http_status AS httpStatus, reason
         FROM notification_diagnostics WHERE installation_id = ? AND created_at > ?
         ORDER BY created_at DESC`, installationId, Date.now() - diagnosticRetentionMs,
      )];
      return json({ tests });
    }
    if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
    const body = await request.json<{ variant?: unknown; delaySeconds?: unknown }>();
    if (!isDiagnosticVariant(body.variant) || (body.delaySeconds !== 0 && body.delaySeconds !== 60)) {
      return json({ error: 'invalid_diagnostic' }, 400);
    }
    const subscription = [...sql.exec(
      'SELECT endpoint FROM subscriptions WHERE installation_id = ?', installationId,
    )][0] as { endpoint: string } | undefined;
    if (!subscription || !isDiagnosticPushEndpoint(subscription.endpoint)) {
      return json({ error: 'diagnostic_subscription_required' }, 409);
    }
    const now = Date.now();
    if ([...sql.exec(
      `SELECT 1 FROM notification_diagnostics
       WHERE created_at > ? OR (installation_id = ? AND variant = ? AND result IS NULL) LIMIT 1`,
      now - diagnosticCooldownMs, installationId, body.variant,
    )].length) {
      return json({ error: 'diagnostic_busy' }, 429);
    }
    sql.exec('DELETE FROM notification_diagnostics WHERE created_at <= ?', now - diagnosticRetentionMs);
    const id = crypto.randomUUID();
    const scheduledAt = now + body.delaySeconds * 1000;
    sql.exec(
      `INSERT INTO notification_diagnostics(id, installation_id, variant, created_at, trigger_at)
       VALUES (?, ?, ?, ?, ?) ON CONFLICT(installation_id, variant) DO UPDATE SET
       id=excluded.id, created_at=excluded.created_at, trigger_at=excluded.trigger_at,
       dispatched_at=NULL, result=NULL, http_status=NULL, reason=NULL`,
      id, installationId, body.variant, now, scheduledAt,
    );
    await this.scheduleNextAlarm();
    return json({ id, variant: body.variant, scheduledAt }, 202);
  }

  private async deliverDiagnostic(test: DiagnosticDelivery): Promise<void> {
    const sql = this.ctx.storage.sql;
    const finish = (result: string, status: number | null = null, reason: string | null = null) => sql.exec(
      'UPDATE notification_diagnostics SET result=?, http_status=?, reason=? WHERE id=?',
      result, status, reason, test.id,
    );
    if (Date.now() - test.trigger_at > diagnosticMaxLatenessMs) {
      finish('expired');
      return;
    }
    const row = [...sql.exec(
      'SELECT endpoint, p256dh, auth FROM subscriptions WHERE installation_id=?',
      test.installation_id,
    )][0] as { endpoint: string; p256dh: string; auth: string } | undefined;
    if (!row || !isDiagnosticPushEndpoint(row.endpoint)) {
      finish('subscription_unavailable');
      return;
    }

    // Claim before the outbound request. A retry of the alarm must never
    // send the same diagnostic twice if a response was lost.
    finish('dispatch_interrupted');
    let push;
    try {
      push = await this.buildPush(diagnosticPayload(test.variant, test.id, test.trigger_at), row);
    } catch {
      finish('encryption_signing_failed', null, 'push_request_build_failed');
      return;
    }

    let response: Response;
    try {
      const request = diagnosticPushRequest(push);
      sql.exec('UPDATE notification_diagnostics SET dispatched_at=? WHERE id=?', Date.now(), test.id);
      response = await fetch(row.endpoint, request);
    } catch (error) {
      finish('transport_exception', null, diagnosticTransportReason(error));
      return;
    }
    if (response.ok) {
      finish('provider_accepted', response.status);
      return;
    }
    // Keep the status even when reading a response body fails or is interrupted.
    finish('provider_rejected', response.status);
    const reason = await diagnosticProviderReason(response);
    if (reason) finish('provider_rejected', response.status, reason);
  }

  private buildPush(data: string, value: Record<string, string | number>) {
    const subscription: PushSubscription = {
      endpoint: String(value.endpoint), expirationTime: null,
      keys: { p256dh: String(value.p256dh), auth: String(value.auth) },
    };
    const vapid: VapidKeys = {
      subject: this.env.VAPID_SUBJECT,
      publicKey: this.env.VAPID_PUBLIC_KEY,
      privateKey: this.env.VAPID_PRIVATE_KEY,
    };
    return buildPushPayload({ data, options: { ttl: 300 } }, subscription, vapid);
  }
  private status(): Response {
    const sql = this.ctx.storage.sql;
    const installations = sql.exec('SELECT COUNT(*) AS count FROM installations').one() as { count: number };
    const subscriptions = sql.exec('SELECT COUNT(*) AS count FROM subscriptions').one() as { count: number };
    const pending = sql.exec('SELECT COUNT(*) AS count FROM projections WHERE delivered_at IS NULL AND expired_at IS NULL AND failed_at IS NULL AND cancelled_at IS NULL').one() as { count: number };
    const next = sql.exec('SELECT MIN(COALESCE(retry_at, trigger_at)) AS value FROM projections WHERE delivered_at IS NULL AND expired_at IS NULL AND failed_at IS NULL AND cancelled_at IS NULL').one() as { value: number | null };
    const failed = sql.exec('SELECT COUNT(*) AS count FROM subscriptions WHERE failure_count > 0').one() as { count: number };
    const expired = sql.exec('SELECT COUNT(*) AS count FROM projections WHERE expired_at IS NOT NULL').one() as { count: number };
    const delivered = sql.exec('SELECT COUNT(*) AS count FROM projections WHERE delivered_at IS NOT NULL').one() as { count: number };
    const cancelled = sql.exec('SELECT COUNT(*) AS count FROM projections WHERE cancelled_at IS NOT NULL').one() as { count: number };
    const terminalFailed = sql.exec('SELECT COUNT(*) AS count FROM projections WHERE failed_at IS NOT NULL').one() as { count: number };
    const last = [...sql.exec(
      'SELECT last_result FROM projections WHERE last_result IS NOT NULL ORDER BY COALESCE(delivered_at, expired_at, failed_at, cancelled_at, retry_at, trigger_at) DESC LIMIT 1',
    )][0] as { last_result: string } | undefined;
    return json({
      google: this.google.status(),
      installations: installations.count,
      subscriptions: subscriptions.count,
      pendingProjections: pending.count,
      nextTriggerAt: next.value ? new Date(next.value).toISOString() : null,
      lastPushResult: last?.last_result ?? null,
      failedSubscriptions: failed.count,
      deliveryStates: {
        delivered: delivered.count,
        expired: expired.count,
        failed: terminalFailed.count,
        cancelled: cancelled.count,
      },
      quotaState: 'free-tier-limits-not-exposed-by-runtime',
      freshnessToleranceMs: pushFreshnessToleranceMs,
    });
  }

  async alarm(): Promise<void> {
    await this.google.serialize(() => this.deliverDue());
  }

  private async deliverDue(): Promise<void> {
    const now = Date.now();
    this.ctx.storage.sql.exec(
      'DELETE FROM native_reminder_handoff WHERE trigger_at < ?', now - 86_400_000,
    );
    const expiration = this.expireStaleProjections(now);
    const due = [...this.ctx.storage.sql.exec(
      `SELECT * FROM projections WHERE delivered_at IS NULL AND expired_at IS NULL AND failed_at IS NULL AND cancelled_at IS NULL
       AND COALESCE(retry_at, trigger_at) <= ? ORDER BY COALESCE(retry_at, trigger_at) LIMIT 50`, now,
    )] as unknown as Array<Record<string, string | number | null>>;
    this.logDeliveryDiagnostic('alarm_due', {
      alarmAt: now,
      due: due.length,
      expired: expiration.count,
    });
    for (const row of due) await this.deliver(row);
    const tests = [...this.ctx.storage.sql.exec(
      `SELECT * FROM notification_diagnostics WHERE result IS NULL AND trigger_at <= ?
       ORDER BY trigger_at LIMIT 1`, now,
    )] as unknown as DiagnosticDelivery[];
    for (const test of tests) await this.deliverDiagnostic(test);
    await this.google.alarm(async (items) => {
      const generation = String(Date.now() * 1000);
      for (const item of items) {
        this.ctx.storage.sql.exec(projectionUpsertSql, ...projectionUpsertBindings(item, generation));
      }
    });
    await this.scheduleNextAlarm();
  }

  private async deliver(row: Record<string, string | number | null>): Promise<void> {
    const triggerAt = Number(row.trigger_at);
    const startedAt = Date.now();
    if (this.expireProjectionIfStale(row, startedAt)) return;
    const sql = this.ctx.storage.sql;
    const projection: ProjectionInput = {
      id: String(row.id), entityType: row.entity_type as 'schedule' | 'reminder',
      entityId: String(row.entity_id), occurrenceLocalDate: String(row.occurrence_local_date),
      triggerAt: new Date(Number(row.trigger_at)).toISOString(), timeZone: String(row.time_zone),
      privacyMode: row.privacy_mode as ProjectionInput['privacyMode'], title: row.title ? String(row.title) : null,
      allDay: row.all_day === 1,
      startTime: row.start_time ? String(row.start_time) : null,
      endTime: row.end_time ? String(row.end_time) : null,
      endDate: row.end_date ? String(row.end_date) : null,
    };
    if (this.google.suppresses(projection)) {
      sql.exec('UPDATE projections SET delivered_at=?, retry_at=NULL, last_result=? WHERE id=?',
        startedAt, 'google_calendar_handoff', row.id);
      return;
    }
    const subscriptions = [...sql.exec(`
      SELECT subscriptions.* FROM subscriptions
      WHERE NOT EXISTS (
        SELECT 1 FROM native_reminder_handoff AS native
        WHERE native.installation_id=subscriptions.installation_id
          AND native.projection_id=? AND native.trigger_at=?
      )`, row.id, triggerAt)] as unknown as Array<Record<string, string | number>>;
    if (subscriptions.length === 0) {
      if ([...sql.exec('SELECT 1 FROM subscriptions LIMIT 1')].length) {
        sql.exec('UPDATE projections SET expired_at=?, retry_at=NULL, last_result=? WHERE id=?',
          startedAt, 'native_reminder_handoff', row.id);
        return;
      }
      const retryAt = boundedPushRetryAt(triggerAt, startedAt, startedAt + 3_600_000);
      if (retryAt === null) {
        this.expireProjectionIfStale(row, Date.now());
        return;
      }
      this.ctx.storage.sql.exec(
        'UPDATE projections SET last_result = ?, retry_at = ? WHERE id = ?',
        'no_subscription_deferred', retryAt, row.id,
      );
      this.logDeliveryDiagnostic('deferred_no_subscription', {
        projection: projectionCorrelationId(String(row.id)),
        triggerAt, attemptAt: startedAt, retryAt, latenessMs: startedAt - triggerAt,
        retryCount: Number(row.attempts),
      });
      return;
    }
    let retryable = false;
    let success = 0;
    for (const value of subscriptions) {
      const attemptAt = Date.now();
      if (isPushExpired(triggerAt, attemptAt)) {
        if (success > 0) {
          this.ctx.storage.sql.exec(
            'UPDATE projections SET delivered_at=?, retry_at=NULL, last_result=? WHERE id=?',
            attemptAt, 'delivered_partial_expired', row.id,
          );
        } else {
          this.expireProjectionIfStale(row, attemptAt);
        }
        return;
      }

      sql.exec('UPDATE projections SET last_attempt_at=? WHERE id=?', attemptAt, row.id);
      try {
        const init = await this.buildPush(notificationPayload(projection), value);
        const sendAt = Date.now();
        if (isPushExpired(triggerAt, sendAt)) {
          if (success > 0) {
            this.ctx.storage.sql.exec(
              'UPDATE projections SET delivered_at=?, retry_at=NULL, last_result=? WHERE id=?',
              sendAt, 'delivered_partial_expired', row.id,
            );
          } else {
            this.expireProjectionIfStale(row, sendAt);
          }
          return;
        }
        if ([...sql.exec(
          'SELECT 1 FROM native_reminder_handoff WHERE installation_id=? AND projection_id=? AND trigger_at=?',
          value.installation_id, row.id, triggerAt,
        )].length) continue;
        const response = await fetch(String(value.endpoint), init);
        this.logDeliveryDiagnostic('push_result', {
          projection: projectionCorrelationId(String(row.id)),
          triggerAt, attemptAt: sendAt, latenessMs: sendAt - triggerAt,
          retryCount: Number(row.attempts), resultClass: `${Math.floor(response.status / 100)}xx`,
        });
        if (response.ok) {
          success++;
          this.ctx.storage.sql.exec('UPDATE subscriptions SET failure_count=0, last_result=? WHERE installation_id=?', `ok:${response.status}`, value.installation_id);
        } else if (response.status === 404 || response.status === 410) {
          this.ctx.storage.sql.exec('DELETE FROM subscriptions WHERE installation_id=?', value.installation_id);
        } else {
          retryable = response.status === 429 || response.status >= 500;
          this.ctx.storage.sql.exec('UPDATE subscriptions SET failure_count=failure_count+1, last_result=? WHERE installation_id=?', `http:${response.status}`, value.installation_id);
        }
      } catch {
        retryable = true;
        this.ctx.storage.sql.exec('UPDATE subscriptions SET failure_count=failure_count+1, last_result=? WHERE installation_id=?', 'network_error', value.installation_id);
        this.logDeliveryDiagnostic('push_result', {
          projection: projectionCorrelationId(String(row.id)),
          triggerAt, attemptAt, latenessMs: attemptAt - triggerAt,
          retryCount: Number(row.attempts), resultClass: 'network_error',
        });
      }
    }
    const attempts = Number(row.attempts) + 1;
    if (success > 0 || !retryable || attempts >= 4) {
      const completedAt = Date.now();
      const finalResult = success > 0 ? `delivered:${success}` : 'failed_final';
      this.ctx.storage.sql.exec(
        success > 0
          ? 'UPDATE projections SET delivered_at=?, attempts=?, retry_at=NULL, last_result=? WHERE id=?'
          : 'UPDATE projections SET failed_at=?, attempts=?, retry_at=NULL, last_result=? WHERE id=?',
        completedAt, attempts, finalResult, row.id,
      );
      this.logDeliveryDiagnostic('terminal', {
        projection: projectionCorrelationId(String(row.id)),
        triggerAt, attemptAt: completedAt, latenessMs: completedAt - triggerAt,
        retryCount: attempts, terminalState: success > 0 ? 'delivered' : 'failed',
      });
    } else {
      const retryAt = boundedPushRetryAt(triggerAt, Date.now(), Date.now() + retryDelayMs(attempts));
      if (retryAt === null) {
        this.expireProjectionIfStale(row, Date.now());
      } else {
        this.ctx.storage.sql.exec('UPDATE projections SET attempts=?, retry_at=?, last_result=? WHERE id=?', attempts, retryAt, 'retry_scheduled', row.id);
      }
    }
  }

  private expireStaleProjections(now: number): {
    count: number;
    rowsRead: number;
    rowsWritten: number;
  } {
    const deadline = now - pushFreshnessToleranceMs;
    const countCursor = this.ctx.storage.sql.exec(
      'SELECT COUNT(*) AS count FROM projections WHERE delivered_at IS NULL AND expired_at IS NULL AND failed_at IS NULL AND cancelled_at IS NULL AND trigger_at < ?',
      deadline,
    );
    const before = countCursor.one() as { count: number };
    let rowsRead = countCursor.rowsRead;
    let rowsWritten = 0;
    if (before.count > 0) {
      const updateCursor = this.ctx.storage.sql.exec(
        'UPDATE projections SET expired_at=?, retry_at=NULL, last_result=? WHERE delivered_at IS NULL AND expired_at IS NULL AND failed_at IS NULL AND cancelled_at IS NULL AND trigger_at < ?',
        now, 'expired', deadline,
      );
      rowsRead += updateCursor.rowsRead;
      rowsWritten += updateCursor.rowsWritten;
    }
    return { count: before.count, rowsRead, rowsWritten };
  }

  private expireProjectionIfStale(row: Record<string, string | number | null>, now: number): boolean {
    if (!isPushExpired(Number(row.trigger_at), now)) return false;
    this.ctx.storage.sql.exec(
      'UPDATE projections SET expired_at=?, retry_at=NULL, last_result=? WHERE id=? AND delivered_at IS NULL AND expired_at IS NULL AND failed_at IS NULL AND cancelled_at IS NULL',
      now, 'expired', row.id,
    );
    this.logDeliveryDiagnostic('expired', {
      projection: projectionCorrelationId(String(row.id)),
      triggerAt: Number(row.trigger_at), alarmAt: now, latenessMs: now - Number(row.trigger_at),
      retryCount: Number(row.attempts), terminalState: 'expired',
    });
    return true;
  }

  private logDeliveryDiagnostic(event: string, values: Record<string, string | number>): void {
    console.log(JSON.stringify({ notificationDelivery: event, ...values }));
  }

  private async scheduleNextAlarm(): Promise<AlarmScheduleResult> {
    const nextCursor = this.ctx.storage.sql.exec(`
      SELECT * FROM (${nextProjectionAlarmSql})
      UNION ALL
      SELECT id, trigger_at, trigger_at AS due_at FROM notification_diagnostics WHERE result IS NULL
      ORDER BY due_at LIMIT 1`);
    let row = [...nextCursor][0] as
      { id: string; trigger_at: number; due_at: number } | undefined;
    const googleDue = this.google.alarmDue();
    if (googleDue != null && (!row || googleDue < row.due_at)) {
      row = { id: 'google-calendar', trigger_at: googleDue, due_at: googleDue };
    }
    const currentAlarm = await this.ctx.storage.getAlarm();
    const mutation = requiredAlarmMutation(
      currentAlarm,
      row?.due_at ?? null,
      Date.now(),
    );
    if (mutation.action === 'set' && row != null) {
      this.logDeliveryDiagnostic('alarm_scheduled', {
        projection: projectionCorrelationId(row.id),
        triggerAt: row.trigger_at,
        alarmAt: mutation.scheduledAt,
      });
      await this.ctx.storage.setAlarm(mutation.scheduledAt);
    }
    else if (mutation.action === 'delete') await this.ctx.storage.deleteAlarm();
    return {
      mutation,
      sqlRowsRead: nextCursor.rowsRead,
      storageRowsRead: 1,
    };
  }
}
