import { secretDigest, type ProjectionInput } from './core';
import { projectionSetFingerprint } from './reconciliation';
import {
  eventBody, exchangeGoogleCode, GoogleApi, GoogleFailure, googleAuthorization, googleConfigured, googleConfiguration, googleAttemptBinding,
  googleEventId, googleRedirect, googleTimeZone, nextGoogleRetry, nonce, openCredentials,
  renewGoogleToken, revokeGoogleToken, sealCredentials, type GoogleConfig,
} from './google_api';
import { googleOccurrenceKey, googleProjectionExpiry, googleProjections, isPointTimeUpgrade, type GoogleProjection } from './google_projection';
import { extendGoogleProjections, googleHorizon, type GoogleRules } from './google_rules';

const day = 86_400_000;
const lead = 30_000;
const migrationSafetyWindow = 15 * 60_000;
const pointTimeProjectionVersion = 3;
const oauthTtl = 600_000;
const maxAttempts = 12;
type State = 'PENDING' | 'SYNCING' | 'SYNCED' | 'FAILED' | 'AUTH_REQUIRED';
type Mode = 'push' | 'google' | 'draining';
type Link = {
  mode: Mode; cipher: string | null; calendar: string | null; provisioning: number;
  error: string | null; last_success: number | null; roll_at: number | null;
  revision: number; rules: string | null; rolled_through: string | null; retry_at: number | null; retry_count: number; projection_version: number;
};
type Job = {
  id: string; event_id: string; revision: string; confirmed: string | null; attempted: number;
  due_at: number; previous_due: number | null; payload: string; deleted: number; diagnostic: number; state: State;
  attempts: number; next_at: number | null; incarnation: number;
  staged_revision: string | null; verified_native: string | null;
};
type OAuth = { stage: string; hash: string; verifier: string; browser: string; expires: number; config_binding: string | null };

const response = (body: unknown, status = 200) => Response.json(body, { status, headers: { 'cache-control': 'no-store' } });
const first = <T>(cursor: Iterable<unknown>): T | undefined => [...cursor][0] as T | undefined;
const cookieName = '__Host-or-app-google-oauth';
type OAuthProgress = { id: string; phase: string; expires: number; reason: string | null };

export function googleCompletion(ok: boolean) {
  const message = ok
    ? 'Google アカウントの認証が完了しました。専用カレンダーの状態は OR-APP で確認できます。'
    : 'Google アカウントを接続できませんでした。OR-APP で接続状況を確認してください。';
  return new Response(`<!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>OR-APP Google Calendar Link</title><main><h1>Google Calendar Link</h1><p>${message}</p><p>このブラウザ画面を閉じるか、App スイッチャーから元の OR-APP に戻ってください。</p></main></html>`, {
    headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store',
      'referrer-policy': 'no-referrer', 'content-security-policy': "default-src 'none'; frame-ancestors 'none'; base-uri 'none'",
      'x-content-type-options': 'nosniff' },
  });
}

export class GoogleCalendarLink {
  private jobs = Promise.resolve();
  constructor(private readonly storage: DurableObjectStorage, private readonly env: GoogleConfig) {}
  private get sql() { return this.storage.sql; }
  private get link() { return first<Link>(this.sql.exec('SELECT * FROM google_link WHERE singleton=1')); }
  private get profile() { return first<{ profile_id: string }>(this.sql.exec('SELECT profile_id FROM profile'))!.profile_id; }

  initialize() {
    this.sql.exec(`CREATE TABLE IF NOT EXISTS google_link (
      singleton INTEGER PRIMARY KEY CHECK(singleton=1), mode TEXT NOT NULL DEFAULT 'push',
      cipher TEXT, calendar TEXT, provisioning INTEGER NOT NULL DEFAULT 0, error TEXT,
      last_success INTEGER, roll_at INTEGER, revision INTEGER NOT NULL DEFAULT 0, rules TEXT,
      retry_at INTEGER, retry_count INTEGER NOT NULL DEFAULT 0, rolled_through TEXT)`);
    if (![...this.sql.exec('PRAGMA table_info(google_link)')].some(row => row.name === 'projection_version')) {
      this.sql.exec('ALTER TABLE google_link ADD COLUMN projection_version INTEGER NOT NULL DEFAULT 1');
    }
    this.sql.exec(`CREATE TABLE IF NOT EXISTS google_oauth (
      singleton INTEGER PRIMARY KEY CHECK(singleton=1), stage TEXT NOT NULL, hash TEXT NOT NULL,
      verifier TEXT NOT NULL, browser TEXT NOT NULL, expires INTEGER NOT NULL)`);
    if (![...this.sql.exec('PRAGMA table_info(google_oauth)')].some(column => column.name === 'config_binding')) {
      this.sql.exec('ALTER TABLE google_oauth ADD COLUMN config_binding TEXT');
    }
    this.sql.exec(`CREATE TABLE IF NOT EXISTS google_oauth_progress (
      singleton INTEGER PRIMARY KEY CHECK(singleton=1), id TEXT NOT NULL, phase TEXT NOT NULL,
      expires INTEGER NOT NULL, reason TEXT)`);
    this.sql.exec(`CREATE TABLE IF NOT EXISTS google_failure_diagnostic (
      singleton INTEGER PRIMARY KEY CHECK(singleton=1), data TEXT NOT NULL)`);
    this.sql.exec(`CREATE TABLE IF NOT EXISTS google_jobs (
      id TEXT PRIMARY KEY, event_id TEXT NOT NULL, revision TEXT NOT NULL, confirmed TEXT,
      attempted INTEGER NOT NULL DEFAULT 0, due_at INTEGER NOT NULL, payload TEXT NOT NULL,
      deleted INTEGER NOT NULL DEFAULT 0, diagnostic INTEGER NOT NULL DEFAULT 0, state TEXT NOT NULL,
      attempts INTEGER NOT NULL DEFAULT 0, next_at INTEGER, incarnation INTEGER NOT NULL DEFAULT 0, previous_due INTEGER)`);
    const jobColumns = [...this.sql.exec('PRAGMA table_info(google_jobs)')];
    for (const column of ['staged_revision', 'verified_native']) {
      if (!jobColumns.some(row => row.name === column)) this.sql.exec('ALTER TABLE google_jobs ADD COLUMN ' + column + ' TEXT');
    }
    this.sql.exec('CREATE INDEX IF NOT EXISTS google_job_due ON google_jobs(next_at)');
    this.sql.exec('CREATE TABLE IF NOT EXISTS google_event_tombstones (id TEXT PRIMARY KEY, incarnation INTEGER NOT NULL, expires_at INTEGER NOT NULL)');
    this.sql.exec('CREATE INDEX IF NOT EXISTS google_event_tombstones_due ON google_event_tombstones(expires_at)');
  }

  serialize<T>(action: () => Promise<T>): Promise<T> {
    const work = this.jobs.then(action);
    this.jobs = work.then(() => undefined, () => undefined);
    return work;
  }

  isSelected() { return googleConfigured(this.env) && this.link?.mode === 'google'; }
  blocksNative() { return ['google', 'draining'].includes(this.link?.mode ?? 'push'); }
  rejectsRevision(revision: number) {
    return this.isSelected() && revision < this.link!.revision;
  }

  private oauthProgress() {
    const row = first<OAuthProgress>(this.sql.exec('SELECT id,phase,expires,reason FROM google_oauth_progress'));
    if (row && ['prepared', 'authorizing', 'exchanging'].includes(row.phase) && row.expires <= Date.now()) {
      return { ...row, phase: 'expired', reason: null };
    }
    return row ?? null;
  }

  private oauthDiagnostic(phase: string, reason?: string) {
    const attempt = this.oauthProgress();
    if (attempt) console.info('google_oauth', { attempt: attempt.id, phase, ...(reason ? { reason } : {}) });
  }

  private recordFailure(failure: GoogleFailure, operation: string) {
    const data = {
      attemptId: this.oauthProgress()?.id ?? null,
      operation: failure.operation ?? operation,
      category: failure.reason,
      httpStatus: failure.httpStatus ?? null,
      providerCode: failure.providerCode ?? null,
      retryable: failure.retry,
    };
    this.sql.exec('INSERT OR REPLACE INTO google_failure_diagnostic VALUES(1,?)', JSON.stringify(data));
    console.info('google_failure', data);
  }

  private async encryptCredentials(creds: Awaited<ReturnType<typeof exchangeGoogleCode>>) {
    try {
      return await sealCredentials(this.env, this.profile, creds);
    } catch {
      throw new GoogleFailure('google_credential_encryption_failed', false, 0, 'credential_encryption');
    }
  }

  status() {
    const configuration = googleConfiguration(this.env);
    const workerVersion = this.env.WORKER_VERSION?.id ?? null;
    if (!googleConfigured(this.env)) return {
      configuration, workerVersion, configured: false, connected: false, calendarReady: false, mode: 'push',
      pending: 0, failed: 0, lastSuccess: null, state: 'PENDING', error: null,
      conflictRisk: false, test: null, through: null, authorization: null, failure: null,
    };
    const link = this.link;
    const jobs = first<{ pending: number; failures: number; auth: number }>(this.sql.exec(`
      SELECT COUNT(CASE WHEN state IN ('PENDING', 'SYNCING') THEN 1 END) AS pending,
        COUNT(CASE WHEN state='FAILED' THEN 1 END) AS failures,
        COUNT(CASE WHEN state='AUTH_REQUIRED' THEN 1 END) AS auth FROM google_jobs`))!;
    const deliveries = first<{ original: number; native: number; supplemental: number; legacy: number }>(
      this.sql.exec(`SELECT
        COUNT(CASE WHEN json_extract(payload,'$.googleKind') IN ('original_schedule_v2','original_timed_v21') THEN 1 END) AS original,
        COALESCE(SUM(CASE WHEN deleted=0 THEN json_array_length(verified_native) END),0) AS native,
        COUNT(CASE WHEN json_extract(payload,'$.googleKind')='supplemental_notification_v2' THEN 1 END) AS supplemental,
        COUNT(CASE WHEN json_extract(payload,'$.googleKind') IS NULL THEN 1 END) AS legacy
        FROM google_jobs WHERE diagnostic=0 AND deleted=0`))!;
    const error = link?.error ?? null;
    const diagnostic = error ? first<{data: string}>(this.sql.exec('SELECT data FROM google_failure_diagnostic')) : undefined;
    const test = first<Job>(this.sql.exec('SELECT * FROM google_jobs WHERE diagnostic=1 ORDER BY due_at DESC LIMIT 1'));
    return {
      configuration, workerVersion, configured: true, connected: Boolean(link?.cipher), calendarReady: Boolean(link?.calendar && link.cipher && link.provisioning === 0), projectionVersion: this.projectionVersion(),
      mode: link?.mode ?? 'push', pending: jobs.pending, failed: jobs.failures, lastSuccess: link?.mode === 'google' ? link.last_success : null,
      state: error === 'auth_required' || jobs.auth ? 'AUTH_REQUIRED'
        : jobs.failures ? 'FAILED' : jobs.pending || link?.retry_at != null ? 'PENDING' : error ? 'FAILED' : link?.mode === 'draining' ? 'PENDING'
        : link?.last_success ? 'SYNCED' : 'PENDING',
      error, conflictRisk: this.conflictRisk(), deliveries,
      test: test ? { dueAt: new Date(test.due_at).toISOString(), state: test.state,
        verified: test.state === 'SYNCED' && test.confirmed === test.revision } : null,
      through: link?.rolled_through ?? null, authorization: this.oauthProgress(), failure: diagnostic ? JSON.parse(diagnostic.data) : null,
    };
  }
  private projectionVersion(): number | null {
    const snapshot = this.link?.rules;
    return snapshot ? (JSON.parse(snapshot) as GoogleRules).v : null;
  }

  private conflictRisk() {
    return Boolean(first(this.sql.exec(`SELECT 1 FROM google_jobs
      WHERE attempted=1 AND COALESCE(previous_due,due_at)>? AND (deleted=1 OR revision IS NOT confirmed)
      AND (COALESCE(previous_due,due_at)<=? OR state IN ('FAILED','AUTH_REQUIRED')) LIMIT 1`, Date.now(), Date.now() + lead)));
  }
  private useLink() { this.sql.exec('INSERT OR IGNORE INTO google_link(singleton) VALUES(1)'); }

  async authenticated(request: Request, path: string, scheduleAlarm: () => Promise<unknown>): Promise<Response> {
    if (request.method === 'GET' && path === '/google/status') {
      if (this.link?.error === 'google_calendar_alarm_failed') {
        await this.serialize(async () => {
          if (this.link?.error !== 'google_calendar_alarm_failed') return;
          try {
            await scheduleAlarm();
            this.sql.exec('UPDATE google_link SET error=NULL');
          } catch {
            // Preserve the diagnostic and pending work for the next status refresh.
          }
        });
      }
      return response(this.status());
    }
    if (!googleConfigured(this.env)) return response({ error: 'google_not_configured' }, 503);
    return this.serialize(async () => {
      try {
        this.useLink();
        const link = this.link!;
        if (path === '/google/connect' && request.method === 'POST') {
          if (link.cipher && link.error !== 'auth_required') return response({ error: 'google_already_connected' }, 409);
          const active = this.oauthProgress();
          const binding = active ? await googleAttemptBinding(this.env, active.id) : null;
          const stored = first<OAuth>(this.sql.exec('SELECT * FROM google_oauth'));
          const same = stored?.config_binding === binding;
          if (same && active && ['authorizing', 'exchanging'].includes(active.phase)) {
            return response({ error: 'google_authorization_in_progress' }, 409);
          }
          const reusable = same && active?.phase === 'prepared';
          const attempt = reusable && active
            ? active
            : { id: crypto.randomUUID(), phase: 'prepared', expires: Date.now() + oauthTtl, reason: null };
          const ticket = await this.oauthHash('launch-v11:' + this.profile + ':' + attempt.id);
          if (!reusable) {
            const configBinding = await googleAttemptBinding(this.env, attempt.id);
            const hash = await this.oauthHash(ticket);
            this.storage.transactionSync(() => {
              this.sql.exec(`INSERT OR REPLACE INTO google_oauth VALUES(1, 'launch', ?, '', '', ?, ?)`, hash, attempt.expires, configBinding);
              this.sql.exec(`INSERT OR REPLACE INTO google_oauth_progress VALUES(1, ?, 'prepared', ?, NULL)`,
                attempt.id, attempt.expires);
            });
            this.sql.exec('DELETE FROM google_failure_diagnostic');
            this.oauthDiagnostic('prepared');
          }
          return response({ authorization: attempt, url: new URL('/v1/google/authorize/' + this.profile + '/' + ticket,
            new URL(googleRedirect).origin).href });
        }
        if (path === '/google/cancel' && request.method === 'POST') {
          const { attemptId } = await request.json<{attemptId?: string}>();
          const attempt = this.oauthProgress();
          if (!attempt || attempt.id !== attemptId || !['prepared','authorizing'].includes(attempt.phase)) {
            return response({ error: 'google_authorization_changed' }, 409);
          }
          this.storage.transactionSync(() => {
            this.sql.exec('DELETE FROM google_oauth');
            this.sql.exec("UPDATE google_oauth_progress SET phase='cancelled'");
          });
          this.oauthDiagnostic('cancelled');
          return response(this.status());
        }
        if (path === '/google/mode' && request.method === 'PUT') {
          const { mode } = await request.json<{ mode?: string }>();
          if (mode === 'google') {
            if (!link.cipher || !link.calendar || link.provisioning !== 0 || link.error === 'auth_required' || link.mode === 'draining') return response({ error: 'google_connection_required' }, 409);
            if (first(this.sql.exec('SELECT 1 FROM native_reminder_handoff WHERE trigger_at>? LIMIT 1', Date.now()))) {
              return response({ error: 'native_cleanup_required' }, 409);
            }
            if (link.mode !== 'google') this.sql.exec(`UPDATE google_link SET mode='google', rules=NULL, roll_at=NULL,
              revision=0, last_success=NULL, error='awaiting_initial_sync' WHERE singleton=1`);
          } else if (mode === 'push') {
            if (link.mode === 'google') this.beginCleanup(false);
          } else return response({ error: 'invalid_google_mode' }, 400);
        } else if (path === '/google/disconnect' && request.method === 'POST') {
          this.sql.exec('DELETE FROM google_oauth');
          this.sql.exec("UPDATE google_oauth_progress SET phase='cancelled' WHERE phase IN ('prepared','authorizing')");
          if (link.provisioning === 1 && !link.calendar) return response({ error: 'calendar_creation_uncertain' }, 409);
          if (link.cipher) this.beginCleanup(true);
        } else if (path === '/google/retry' && request.method === 'POST') {
          if (link.error === 'auth_required') return response({ error: 'auth_required' }, 409);
          this.sql.exec(`UPDATE google_jobs SET state='PENDING', attempts=0, next_at=? WHERE state='FAILED'`, Date.now());
          this.sql.exec('UPDATE google_link SET error=NULL, retry_at=?, retry_count=0', Date.now());
        } else if (path === '/google/test' && request.method === 'POST') {
          if (!link.cipher || !link.calendar || link.provisioning !== 0 || link.mode === 'draining' || link.error === 'auth_required') {
            return response({ error: 'google_connection_required' }, 409);
          }
          if (first(this.sql.exec('SELECT 1 FROM google_jobs WHERE diagnostic=1 AND due_at>? LIMIT 1', Date.now()))) {
            return response({ error: 'google_test_already_pending' }, 429);
          }
          const triggerAt = new Date(Date.now() + 120_000).toISOString();
          const p: ProjectionInput = { id: 'diagnostic:' + nonce(), entityType: 'schedule', entityId: 'diagnostic',
            occurrenceLocalDate: triggerAt.slice(0, 10), triggerAt, timeZone: googleTimeZone, privacyMode: 'contentHidden' };
          await this.enqueue(p, true);
          await scheduleAlarm();
          await this.processOne(p.id);
          await scheduleAlarm();
          const job = first<Job>(this.sql.exec('SELECT * FROM google_jobs WHERE id=?', p.id));
          return response({ id: job?.event_id ?? null, calendarId: link.calendar, dueAt: p.triggerAt,
            state: job?.state ?? 'FAILED', verified: job?.state === 'SYNCED' && job.confirmed === job.revision });
        } else return response({ error: 'not_found' }, 404);
        await scheduleAlarm();
        return response(this.status());
      } catch (error) {
        return response({ error: error instanceof GoogleFailure ? error.reason : 'google_operation_failed' }, 400);
      }
    });
  }

  private invalidateStaleAttempt() {
    this.storage.transactionSync(() => {
      this.sql.exec('DELETE FROM google_oauth');
      this.sql.exec("UPDATE google_oauth_progress SET phase='failed', reason='oauth_configuration_changed'");
      this.sql.exec("UPDATE google_link SET error='oauth_configuration_changed' WHERE error IS NOT 'auth_required'");
    });
    this.recordFailure(new GoogleFailure('oauth_configuration_changed'), 'authorization_launch');
  }

  private oauthHash(value: string) { return secretDigest(value, this.env.GOOGLE_CREDENTIAL_KEY!); }

  async launch(ticket: string): Promise<Response> {
    return this.serialize(async () => {
      if (!googleConfigured(this.env)) return response({ error: 'google_not_configured' }, 503);
      const claim = first<OAuth>(this.sql.exec('SELECT * FROM google_oauth WHERE singleton=1'));
      if (claim?.stage !== 'launch' || claim.expires <= Date.now() || claim.hash !== await this.oauthHash(ticket)) {
        return response({ error: 'invalid_google_launch' }, 400);
      }
      const progress = this.oauthProgress();
      if (!progress || claim.config_binding !== await googleAttemptBinding(this.env, progress.id)) {
        this.invalidateStaleAttempt();
        return googleCompletion(false);
      }
      const state = this.profile + '.' + nonce(), browser = nonce(), verifier = nonce();
      const expires = Date.now() + oauthTtl;
      const stateHash = await this.oauthHash(state), browserHash = await this.oauthHash(browser);
      this.storage.transactionSync(() => {
        this.sql.exec(`UPDATE google_oauth SET stage='callback', hash=?, verifier=?, browser=?, expires=?`,
          stateHash, verifier, browserHash, expires);
        this.sql.exec("UPDATE google_oauth_progress SET phase='authorizing', expires=?", expires);
      });
      this.oauthDiagnostic('authorizing');
      return new Response(null, { status: 303, headers: {
        location: await googleAuthorization(this.env, state, verifier), 'cache-control': 'no-store',
        'referrer-policy': 'no-referrer',
        'set-cookie': cookieName + '=' + browser + '; Path=/; Max-Age=600; Secure; HttpOnly; SameSite=Lax',
      } });
    });
  }

  async callback(request: Request, scheduleAlarm: () => Promise<unknown>): Promise<Response> {
    return this.serialize(async () => {
      if (!googleConfigured(this.env)) return response({ error: 'google_not_configured' }, 503);
      const url = new URL(request.url);
      const state = url.searchParams.get('state') ?? '';
      const browser = (request.headers.get('cookie') ?? '').match(new RegExp('(?:^|; *)' + cookieName + '=([0-9a-f]{64})(?:;|$)'))?.[1] ?? '';
      const claim = first<OAuth>(this.sql.exec('SELECT * FROM google_oauth WHERE singleton=1'));
      if (claim?.stage !== 'callback' || claim.expires <= Date.now() || !browser ||
          claim.hash !== await this.oauthHash(state) || claim.browser !== await this.oauthHash(browser)) {
        return response({ error: 'invalid_google_state' }, 400);
      }
      const progress = this.oauthProgress();
      const isCurrent = progress && claim.config_binding === await googleAttemptBinding(this.env, progress.id);
      this.storage.transactionSync(() => {
        this.sql.exec('DELETE FROM google_oauth');
        this.sql.exec("UPDATE google_oauth_progress SET phase='exchanging'");
      });
      this.oauthDiagnostic('callback_received');
      let ok = false;
      try {
        if (!isCurrent) throw new GoogleFailure('oauth_configuration_changed', false, 0, 'callback_validation');
        const code = url.searchParams.get('code');
        const providerError = url.searchParams.get('error');
        if (providerError === 'access_denied') {
          throw new GoogleFailure('authorization_cancelled', false, 0, 'authorization', undefined, 'access_denied');
        }
        if (providerError && ['redirect_uri_mismatch','unauthorized_client','invalid_scope','client_user_mismatch'].includes(providerError)) {
          throw new GoogleFailure('oauth_' + providerError, false, 0, 'authorization', undefined, providerError);
        }
        if (providerError || !code || code.length > 4096) throw new GoogleFailure('google_authorization_invalid', false, 0, 'authorization');
        const creds = await exchangeGoogleCode(this.env, code, claim.verifier);
        const link = this.link!;
        if (link.calendar) await this.verifyCalendar(new GoogleApi(async () => creds.access, async () => creds.access), link.calendar);
        const encrypted = await this.encryptCredentials(creds);
        const now = Date.now();
        this.storage.transactionSync(() => {
          this.sql.exec('UPDATE google_link SET cipher=?, error=NULL, retry_at=?, retry_count=0', encrypted, now);
          this.sql.exec(`UPDATE google_jobs SET state='PENDING', attempts=0, next_at=? WHERE state='AUTH_REQUIRED'`, now);
          this.sql.exec("UPDATE google_oauth_progress SET phase='authorized', reason=NULL");
        });
        ok = true;
        this.oauthDiagnostic('authorized');
        await scheduleAlarm();
      } catch (error) {
        const failure = error instanceof GoogleFailure ? error
          : new GoogleFailure(ok ? 'google_calendar_alarm_failed' : 'oauth_configuration', ok);
        const reason = failure.reason;
        this.recordFailure(failure, ok ? 'calendar_provisioning' : 'token_exchange');
        if (ok) {
          this.sql.exec("UPDATE google_link SET error='google_calendar_alarm_failed'");
        } else {
          this.sql.exec('UPDATE google_oauth_progress SET phase=?, reason=?',
            reason === 'authorization_cancelled' ? 'cancelled' : 'failed', reason);
          this.sql.exec('UPDATE google_link SET error=?',
            this.link?.error === 'auth_required' ? 'auth_required' : reason);
        }
        this.oauthDiagnostic(ok ? 'calendar_alarm_failed' : 'exchange_failed', reason);
      }
      return new Response(null, { status: 303, headers: {
        location: '/v1/google/complete/' + (ok ? 'authorized' : 'failed'),
        'cache-control': 'no-store', 'referrer-policy': 'no-referrer',
        'set-cookie': cookieName + '=; Path=/; Max-Age=0; Secure; HttpOnly; SameSite=Lax',
      } });
    });
  }

  private async credentials(force: boolean) {
    const cipher = this.link?.cipher;
    if (!cipher) throw new GoogleFailure('auth_required');
    let creds;
    try {
      creds = await openCredentials(this.env, this.profile, cipher);
    } catch {
      throw new GoogleFailure('google_credential_read_failed', false, 0, 'credential_read');
    }
    if (force || creds.expires < Date.now() + 60_000) {
      creds = await renewGoogleToken(this.env, creds.refresh);
      this.sql.exec('UPDATE google_link SET cipher=?', await this.encryptCredentials(creds));
    }
    return creds;
  }

  private api() { return new GoogleApi(async () => (await this.credentials(false)).access,
    async () => (await this.credentials(true)).access); }
  private namespace() { return secretDigest(this.profile, 'or-app-calendar-owner-v1'); }
  private async verifyCalendar(api: GoogleApi, calendar: string) {
    const result = await api.request<{ id?: string; description?: string }>(
      '/calendars/' + encodeURIComponent(calendar));
    if (result.status === 404 || result.status === 410) throw new GoogleFailure('calendar_missing', false, 0, 'calendar_readback', result.status);
    if (result.data?.id !== calendar || result.data.description !== 'OR-APP ' + await this.namespace()) {
      throw new GoogleFailure('calendar_identity_conflict');
    }
  }
  private async provision() {
    const link = this.link!;
    if (link.provisioning) throw new GoogleFailure('calendar_creation_uncertain');
    const api = this.api();
    // Refresh before claiming the non-idempotent calendars.insert operation.
    await this.credentials(false);
    this.sql.exec('UPDATE google_link SET provisioning=1');
    let result;
    try {
      result = await api.request<{ id?: string; description?: string }>('/calendars', 'POST', {
        summary: 'O.R.L.O.', timeZone: googleTimeZone, description: 'OR-APP ' + await this.namespace(),
      });
    } catch (error) {
      if (error instanceof GoogleFailure &&
          (!error.retry || [401, 403, 412, 429].includes(error.httpStatus ?? 0) ||
            error.operation !== 'calendar_provisioning')) {
        // Known rejection, or a failure before Calendar creation was attempted.
        this.sql.exec('UPDATE google_link SET provisioning=0');
        throw error;
      }
      throw new GoogleFailure('calendar_creation_uncertain', false, 0, 'calendar_provisioning',
        error instanceof GoogleFailure ? error.httpStatus : undefined,
        error instanceof GoogleFailure ? error.providerCode : undefined);
    }
    if (!result.data?.id) throw new GoogleFailure('calendar_creation_uncertain', false, 0,
      'calendar_provisioning', result.status);
    this.sql.exec('UPDATE google_link SET calendar=?', result.data.id);
    await this.verifyCalendar(api, result.data.id);
    this.sql.exec('UPDATE google_link SET provisioning=0, error=NULL, retry_count=0');
    this.oauthDiagnostic('calendar_ready');
  }

  private beginCleanup(disconnect: boolean) {
    this.storage.transactionSync(() => {
      this.sql.exec(`UPDATE google_link SET mode='draining', rules=NULL, rolled_through=NULL, roll_at=NULL, retry_at=?, retry_count=0,
        error=CASE WHEN error='auth_required' THEN error ELSE NULL END,
        provisioning=CASE WHEN ? THEN 2 ELSE provisioning END`, Date.now(), disconnect ? 1 : 0);
      this.sql.exec(`UPDATE google_jobs SET deleted=1, state='PENDING', next_at=? WHERE deleted=0`, Date.now());
    });
  }

  async reconcile(projections: ProjectionInput[], rules: GoogleRules, revision: number) {
    if (!this.isSelected() || revision < this.link!.revision) return [];
    if (revision === this.link!.revision) {
      const saved = this.link!.rules;
      return saved ? extendGoogleProjections(JSON.parse(saved), Date.now()) : [];
    }
    const now = Date.now();
    const desired = new Map(projections.filter(p => Date.parse(p.triggerAt) > now).map(p => [p.id, p]));
    const additional = extendGoogleProjections(rules, now);
    for (const item of additional) if (!desired.has(item.id)) desired.set(item.id, item);
    if (desired.size > 2000) throw new GoogleFailure('google_projection_limit');
    const version = Math.max(rules.v, this.link!.projection_version);
    const grouped = version >= 2 ? googleProjections([...desired.values()]) : [...desired.values()] as GoogleProjection[];
    const desiredJobs = new Map(grouped.map(item => [item.id, item]));
    const nativeIds = this.nativeProjectionIds(grouped);
    const prepared = await this.prepare(grouped);
    this.storage.transactionSync(() => {
      for (const job of this.sql.exec('SELECT * FROM google_jobs WHERE diagnostic=0 AND deleted=0') as Iterable<unknown> as Iterable<Job>) {
        if (nativeIds.has(job.id)) continue;
        // Retain a verified original event through its interval if its last
        // reminder just passed and the source itself is still eligible.
        if (!desiredJobs.has(job.id) && rules.v === 2 && job.state === 'SYNCED' &&
            this.retainsOriginal(JSON.parse(job.payload) as GoogleProjection, rules, now)) continue;
        if (!desiredJobs.has(job.id)) {
          this.sql.exec(`UPDATE google_jobs SET deleted=1, state='PENDING', next_at=?, attempts=0 WHERE id=?`,
            Date.now(), job.id);
        }
      }
      this.writeJobs(prepared, false);
      // Keep an already scheduled rollover even while the PWA sends updates.
      this.sql.exec(`UPDATE google_link SET rules=?, revision=?, projection_version=?, rolled_through=?, roll_at=COALESCE(roll_at,?),
        last_success=CASE WHEN ?=0 THEN COALESCE(last_success, ?) ELSE last_success END,
        error=CASE WHEN error='awaiting_initial_sync' THEN NULL ELSE error END`,
        JSON.stringify(rules), revision, rules.v === 2 ? pointTimeProjectionVersion : version, googleHorizon(now), now + day, desired.size, now);
    });
    return additional;
  }

  private nativeProjectionIds(items: GoogleProjection[]): Set<string> {
    return new Set(items.flatMap(item => item.original?.reminders.map(r => r.projection.id) ?? []));
  }

  private retainsOriginal(p: GoogleProjection, rules: GoogleRules, now: number): boolean {
    if (!p.original || googleProjectionExpiry(p) <= now || rules.privacy !== 'titleVisible') return false;
    const direct = p.entityType === 'schedule'
      ? rules.schedules.find(rule => rule.id === p.entityId) : undefined;
    if (direct) return !direct.excluded && direct.offsets.length > 0 &&
      direct.date === p.occurrenceLocalDate && direct.time === p.startTime &&
      (direct.endTime ?? null) === (p.endTime ?? null) && (direct.endDate ?? null) === (p.endDate ?? null) && direct.title === p.title;
    // A recurring occurrence can disappear via either a parent edit or an
    // exception. Keep it only when the current resolver returns that identity.
    return extendGoogleProjections(rules, now, undefined, p.occurrenceLocalDate)
      .some(row => row.entityType === p.entityType && row.entityId === p.entityId &&
        row.occurrenceLocalDate === p.occurrenceLocalDate && row.title === p.title &&
        row.startTime === p.startTime && row.endTime === p.endTime && row.endDate === p.endDate);
  }

  private async prepare(items: GoogleProjection[]) {
    const previous = new Map([...this.sql.exec('SELECT id,event_id,payload,deleted,incarnation FROM google_jobs')]
      .map(row => [String(row.id), row]));
    const tombstones = new Map([...this.sql.exec('SELECT id,incarnation FROM google_event_tombstones')]
      .map(row => [String(row.id), Number(row.incarnation)]));
    const profile = this.profile;
    return Promise.all(items.flatMap(item => {
      const payload = JSON.stringify(item);
      const old = previous.get(item.id);
      if (old?.payload === payload && !old.deleted) return [];
      const incarnation = old ? Number(old.incarnation) : (tombstones.get(item.id) ?? 0);
      return [(async () => ({
        item, payload, incarnation,
        eventId: old?.event_id ? String(old.event_id) : await googleEventId(profile, item.id, incarnation),
        revision: await projectionSetFingerprint([item]),
      }))()];
    }));
  }

  private writeJobs(items: Awaited<ReturnType<GoogleCalendarLink['prepare']>>, diagnostic: boolean) {
    for (const { item, payload, eventId, revision, incarnation } of items) {
      this.sql.exec(`INSERT INTO google_jobs(id,event_id,revision,payload,due_at,diagnostic,state,next_at,incarnation)
        VALUES(?,?,?,?,?,?,'PENDING',?,?)
        ON CONFLICT(id) DO UPDATE SET previous_due=CASE WHEN attempted=1 THEN COALESCE(previous_due,due_at) END,
        revision=excluded.revision, payload=excluded.payload, due_at=excluded.due_at, staged_revision=NULL,
        deleted=0, state='PENDING', next_at=excluded.next_at, attempts=0`,
        item.id, eventId, revision, payload, Date.parse(item.triggerAt), diagnostic ? 1 : 0, Date.now(), incarnation);
    }
  }

  private async enqueue(item: ProjectionInput, diagnostic = false) {
    this.writeJobs(await this.prepare([item]), diagnostic);
  }

  suppresses(projection: ProjectionInput) {
    if (!googleConfigured(this.env) || !this.blocksNative() || this.link?.error === 'auth_required') return false;
    // During cleanup, a still-confirmed event can still fire.
    const job = first<Job>(this.sql.exec(`SELECT * FROM google_jobs WHERE id=? AND due_at=? AND confirmed=revision
      AND diagnostic=0 AND (deleted=0 AND state='SYNCED' OR
      deleted=1 AND (SELECT mode FROM google_link WHERE singleton=1)='draining' AND state <> 'AUTH_REQUIRED')`,
      projection.id, Date.parse(projection.triggerAt)));
    if (job && this.sameDelivery(JSON.parse(job.payload), projection)) return true;
    const original = first<Job>(this.sql.exec(`SELECT * FROM google_jobs WHERE id=? AND
      (deleted=0 OR (SELECT mode FROM google_link WHERE singleton=1)='draining')
      AND state <> 'AUTH_REQUIRED'`, googleOccurrenceKey(projection)));
    if (!original?.verified_native) return false;
    return (JSON.parse(original.verified_native) as ProjectionInput[])
      .some(saved => this.sameDelivery(saved, projection));
  }

  private sameDelivery(saved: ProjectionInput, projection: ProjectionInput) {
    return saved.id === projection.id && Date.parse(saved.triggerAt) === Date.parse(projection.triggerAt) &&
      saved.entityId === projection.entityId && saved.entityType === projection.entityType &&
      saved.occurrenceLocalDate === projection.occurrenceLocalDate && saved.timeZone === projection.timeZone &&
      saved.privacyMode === projection.privacyMode && (saved.title ?? null) === (projection.title ?? null) &&
      Boolean(saved.allDay) === Boolean(projection.allDay) &&
      (saved.startTime ?? null) === (projection.startTime ?? null) &&
      (saved.endTime ?? null) === (projection.endTime ?? null) &&
      (saved.endDate ?? null) === (projection.endDate ?? null);
  }

  alarmDue(): number | null {
    if (!googleConfigured(this.env)) return null;
    const link = this.link;
    if (!link?.cipher || link.error === 'auth_required') return null;
    if (!link.calendar && link.mode !== 'draining') return link.retry_at;
    return first<{ due: number | null }>(this.sql.exec(`SELECT MIN(due) AS due FROM (
      SELECT next_at AS due FROM google_jobs WHERE state IN ('PENDING','SYNCING','SYNCED') AND ? <> 1
      UNION ALL SELECT roll_at FROM google_link WHERE mode='google'
      UNION ALL SELECT retry_at FROM google_link
    )`, link.provisioning))?.due ?? null;
  }

  async alarm(extendPush: (items: ProjectionInput[]) => Promise<void>) {
    const link = this.link;
    if (!link?.cipher || !googleConfigured(this.env) || link.error === 'auth_required') return;
    try {
      this.sql.exec('DELETE FROM google_event_tombstones WHERE expires_at<=?', Date.now());
      if (link.retry_at != null && link.retry_at <= Date.now()) {
        this.sql.exec('UPDATE google_link SET retry_at=NULL');
        if (link.mode !== 'draining') {
          if (!link.calendar) await this.provision();
          else if (link.provisioning === 1) {
            await this.verifyCalendar(this.api(), link.calendar);
            this.sql.exec('UPDATE google_link SET provisioning=0, error=NULL');
            this.oauthDiagnostic('calendar_ready');
          }
        }
      }
      const upgrading = link.projection_version < pointTimeProjectionVersion;
      if (link.mode === 'google' && link.rules &&
          (link.projection_version === 2 || (link.roll_at != null && link.roll_at <= Date.now()))) {
        const snapshot = JSON.parse(link.rules) as GoogleRules;
        const now = Date.now();
        const items = extendGoogleProjections(snapshot, now, link.rolled_through ?? undefined);
        await extendPush(items);
        const dueById = new Map(items.map(item => [item.id, item]));
        if (upgrading) {
          for (const row of this.sql.exec(`SELECT payload FROM google_jobs WHERE diagnostic=0 AND deleted=0 AND due_at>?`, now)) {
            const item = JSON.parse(String(row.payload)) as GoogleProjection;
            if (isPointTimeUpgrade(item) && !dueById.has(item.id)) dueById.set(item.id, item);
          }
        }
        const grouped = googleProjections([...dueById.values()]);
        const prepared = await this.prepare(grouped);
        this.storage.transactionSync(() => {
          this.writeJobs(prepared, false);
          this.sql.exec('UPDATE google_link SET roll_at=?, rolled_through=?, projection_version=?',
            now + day, googleHorizon(now), pointTimeProjectionVersion);
        });
      }
      await this.processOne();
      if (link.mode === 'draining' &&
          (link.retry_at == null || link.retry_at <= Date.now()) &&
          !first(this.sql.exec('SELECT 1 FROM google_jobs LIMIT 1'))) {
        if (link.provisioning === 2) {
          await revokeGoogleToken((await openCredentials(this.env, this.profile, link.cipher)).refresh);
          this.sql.exec(`UPDATE google_link SET mode='push', cipher=NULL, provisioning=0, retry_at=NULL, error=NULL`);
        } else this.sql.exec(`UPDATE google_link SET mode='push', retry_at=NULL, error=NULL`);
      }
    } catch (error) {
      const failure = error instanceof GoogleFailure ? error : new GoogleFailure('sync_failed');
      this.recordFailure(failure, link.mode === 'draining' ? 'credential_revocation' : 'calendar_provisioning');
      const auth = failure.reason === 'auth_required' ||
        failure.operation === 'token_refresh' && failure.reason === 'oauth_invalid_client';
      const retry = failure.retry && link.retry_count < maxAttempts;
      this.sql.exec('UPDATE google_link SET error=?, retry_at=?, retry_count=retry_count+1, roll_at=?',
        auth ? 'auth_required' : failure.reason, retry ? nextGoogleRetry(link.retry_count, Date.now(), failure.retryAfter) : null,
        link.rules && !auth ? Date.now() + day : null);
    }
  }

  private async processOne(only?: string): Promise<boolean> {
    const link = this.link!;
    if (!link.calendar || link.error === 'auth_required' || link.provisioning === 1) return false;
    const now = Date.now();
    const job = first<Job>(this.sql.exec(`SELECT * FROM google_jobs WHERE next_at<=?
      AND state IN ('PENDING','SYNCING','SYNCED') AND (? IS NULL OR id=?)
      ORDER BY deleted DESC, due_at, id LIMIT 1`, now, only ?? null, only ?? null));
    if (!job) return false;
    const p = JSON.parse(job.payload) as GoogleProjection;
    const namespace = await this.namespace();
    const desired = eventBody(p, job.event_id, namespace, job.revision, Boolean(job.diagnostic));
    const remove = Boolean(job.deleted) || job.state === 'SYNCED' ||
      (p.original ? googleProjectionExpiry(p) <= now : job.due_at < now + lead);
    try {
      this.sql.exec(`UPDATE google_jobs SET state='SYNCING', deleted=? WHERE id=?`, remove ? 1 : 0, job.id);
      if (remove) {
        if (job.attempted) await this.api().remove(link.calendar, desired);
        this.storage.transactionSync(() => {
          // Google may retain a deleted event ID. Preserve the next
          // incarnation while this occurrence can still be rescheduled.
          if (job.attempted && !job.diagnostic && (p.original || job.due_at > now)) {
            this.sql.exec('INSERT OR REPLACE INTO google_event_tombstones VALUES(?,?,?)',
              job.id, job.incarnation + 1, Math.max(now + day, googleProjectionExpiry(p)));
          }
          this.sql.exec('DELETE FROM google_jobs WHERE id=?', job.id);
        });
        if (!job.deleted && job.state !== 'SYNCED') this.sql.exec('UPDATE google_link SET error=?', 'notification_deadline_too_close');
      } else {
        if (p.original) {
          await this.syncOriginal(link.calendar, job, p, namespace, now);
          return true;
        }
        const old = first<Job>(this.sql.exec('SELECT * FROM google_jobs WHERE id=?', googleOccurrenceKey(p)));
        const native = old?.verified_native ? JSON.parse(old.verified_native) as ProjectionInput[] : [];
        if (native.some(item => Date.parse(item.triggerAt) === job.due_at)) {
          throw new GoogleFailure('superseded_event_cleanup_pending', true);
        }
        const pendingRemoval = first(this.sql.exec(`SELECT 1 FROM google_jobs WHERE deleted=1 AND attempted=1
          AND json_extract(payload,'$.entityId')=? AND json_extract(payload,'$.entityType')=? LIMIT 1`,
          p.entityId, p.entityType));
        if (pendingRemoval) throw new GoogleFailure('superseded_event_cleanup_pending', true);
        this.sql.exec('UPDATE google_jobs SET attempted=1 WHERE id=?', job.id);
        await this.api().upsert(link.calendar, desired);
        this.sql.exec(`UPDATE google_jobs SET state='SYNCED', confirmed=revision, previous_due=NULL, next_at=? WHERE id=?`,
          job.diagnostic ? job.due_at + 300_000 : googleProjectionExpiry(p), job.id);
        this.sql.exec(`UPDATE google_link SET last_success=?, error=CASE WHEN error='notification_deadline_too_close' THEN error ELSE NULL END`, Date.now());
      }
    } catch (error) {
      const failure = error instanceof GoogleFailure ? error : new GoogleFailure('sync_failed');
      if (!remove && failure.reason === 'event_id_tombstone' && job.attempts < 3) {
        const incarnation = job.incarnation + 1;
        this.sql.exec(`UPDATE google_jobs SET incarnation=?, event_id=?, confirmed=NULL, staged_revision=NULL, verified_native=NULL, attempted=0, attempts=attempts+1, state='PENDING', next_at=? WHERE id=?`,
          incarnation, await googleEventId(this.profile, job.id, incarnation), Date.now() + 1000, job.id);
        return true;
      }
      this.recordFailure(failure, remove ? 'calendar_event_delete' : 'calendar_event_sync');
      const auth = failure.reason === 'auth_required' ||
        failure.operation === 'token_refresh' && failure.reason === 'oauth_invalid_client';
      const retry = !auth && failure.retry && job.attempts < maxAttempts;
      this.sql.exec(`UPDATE google_jobs SET state=?, attempts=attempts+1, next_at=? WHERE id=?`,
        auth ? 'AUTH_REQUIRED' : retry ? 'PENDING' : 'FAILED',
        retry ? nextGoogleRetry(job.attempts, now, failure.retryAfter) : null, job.id);
      this.sql.exec('UPDATE google_link SET error=?', auth ? 'auth_required' : failure.reason);
    }
    return true;
  }
  private async syncOriginal(calendar: string, job: Job, p: GoogleProjection, namespace: string, now: number) {
    const original = p.original!;
    const api = this.api();
    const obsolete = first(this.sql.exec(`SELECT 1 FROM google_jobs WHERE deleted=1 AND
      attempted=1 AND id<>? AND json_extract(payload,'$.entityType')='schedule'
      AND json_extract(payload,'$.entityId')=? LIMIT 1`, job.id, p.entityId));
    if (obsolete) throw new GoogleFailure('superseded_event_cleanup_pending', true);
    const carriers = original.reminders.flatMap(({ projection }) => {
      const prior = first<Job>(this.sql.exec('SELECT * FROM google_jobs WHERE id=?', projection.id));
      return prior && prior.due_at > now ? [prior] : [];
    });
    // Delay switching the complete reminder set where Google or an already
    // synchronized carrier may be about to deliver. Push remains eligible for
    // reminders without a confirmed carrier.
    const staging = carriers.length > 0 && job.staged_revision !== job.revision;
    const verified = staging && job.verified_native
      ? JSON.parse(job.verified_native) as ProjectionInput[] : [];
    const imminent = [
      ...carriers.filter(old => old.attempted).map(old => old.due_at),
      ...verified.map(item => Date.parse(item.triggerAt)),
    ].filter(due => due > now && due <= now + migrationSafetyWindow);
    if (imminent.length) {
      const resume = Math.min(...imminent) + lead;
      this.sql.exec("UPDATE google_jobs SET state='PENDING',next_at=? WHERE id=?", resume, job.id);
      this.sql.exec("UPDATE google_link SET error='migration_deferred'");
      return;
    }
    this.sql.exec('UPDATE google_jobs SET attempted=1 WHERE id=?', job.id);
    if (staging) {
      // Verify the original interval with reminders disabled before retiring
      // the old carriers. Persist this phase before issuing a separate delete.
      await api.upsert(calendar, eventBody(p, job.event_id, namespace, job.revision + '-stage', false, true));
      this.sql.exec('UPDATE google_jobs SET staged_revision=?, verified_native=NULL WHERE id=?', job.revision, job.id);
    }
    // A restart after an ambiguous delete must re-read the carrier before
    // activation. GoogleApi.remove verifies identity and treats absence as success.
    for (const old of carriers) {
      if (old.attempted) {
        const payload = JSON.parse(old.payload) as GoogleProjection;
        await api.remove(calendar, eventBody(payload, old.event_id, namespace, old.revision));
      }
      this.storage.transactionSync(() => {
        if (old.attempted) this.sql.exec('INSERT OR REPLACE INTO google_event_tombstones VALUES(?,?,?)',
          old.id, old.incarnation + 1, googleProjectionExpiry(p));
        this.sql.exec('DELETE FROM google_jobs WHERE id=?', old.id);
      });
    }
    const ready = original.reminders.filter(({ projection }) => Date.parse(projection.triggerAt) >= Date.now() + lead);
    await api.upsert(calendar, eventBody({ ...p, original: { ...original, reminders: ready } },
      job.event_id, namespace, job.revision));
    this.sql.exec(`UPDATE google_jobs SET state='SYNCED', confirmed=revision, previous_due=NULL,
      verified_native=?, next_at=? WHERE id=?`,
      JSON.stringify(ready.map(row => row.projection)), googleProjectionExpiry(p), job.id);
    this.sql.exec("UPDATE google_link SET last_success=?, error=NULL", Date.now());
  }

}
