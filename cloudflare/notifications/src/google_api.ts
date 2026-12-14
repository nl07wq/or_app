import { decryptSecret, encryptSecret, notificationPayload, secretDigest } from './core';

import type { GoogleProjection } from './google_projection';

export const googleScope = 'https://www.googleapis.com/auth/calendar.app.created';
export const googleRedirect = 'https://or-app-notifications.or-app-notifications.workers.dev/v1/google/callback';
export const googleTimeZone = 'Asia/Tokyo';

export interface GoogleConfig {
  GOOGLE_CLIENT_ID?: string;
  GOOGLE_CLIENT_SECRET?: string;
  GOOGLE_CREDENTIAL_KEY?: string;
  WORKER_VERSION?: { id: string };
}
const bindingNames = ['GOOGLE_CLIENT_ID', 'GOOGLE_CLIENT_SECRET', 'GOOGLE_CREDENTIAL_KEY'] as const;
function bindingIssues(name: typeof bindingNames[number], value: string | undefined) {
  if (value === undefined) return ['missing'];
  if (!value.trim()) return ['empty'];
  const issues = [];
  if (value !== value.trim()) issues.push('surrounding_whitespace');
  if (/[\r\n]/.test(value)) issues.push('line_break');
  const inner = value.trim();
  if (/\s/u.test(inner.replace(/[\r\n]/g, ''))) issues.push('embedded_whitespace');
  if (/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/u.test(value.replace(/[\r\n]/g, ''))) issues.push('hidden_character');
  const trimmed = value.trim();
  if (/^["']|["']$/.test(trimmed)) issues.push('quotation');
  if (/^[{\[]/.test(trimmed)) issues.push('json_wrapper');
  if (/^(?:export\s+)?(?:GOOGLE_\w+|client_id|client_secret)\s*=/i.test(trimmed)) issues.push('assignment');
  if (name === 'GOOGLE_CLIENT_ID' && !/^[A-Za-z0-9_-]+\.apps\.googleusercontent\.com$/.test(value)) {
    issues.push('client_id_format');
  }
  if (name === 'GOOGLE_CREDENTIAL_KEY' && !/^[0-9a-f]{64}$/i.test(value)) issues.push('key_format');
  return issues;
}
export function googleConfiguration(env: GoogleConfig) {
  return Object.fromEntries(bindingNames.map(name => [name, bindingIssues(name, env[name])]));
}
export function googleConfigured(env: GoogleConfig): boolean {
  return bindingNames.every(name => !bindingIssues(name, env[name]).length);
}

// Bind the one-time attempt to the exact OAuth configuration. The per-attempt
// HMAC stays in Durable Object storage; no reusable secret fingerprint is exposed.
export async function googleAttemptBinding(env: GoogleConfig, attemptId: string) {
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey('raw', encoder.encode(env.GOOGLE_CREDENTIAL_KEY!),
    { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const bound = JSON.stringify(['or-app-google-oauth-v13', attemptId, env.GOOGLE_CLIENT_ID,
    env.GOOGLE_CLIENT_SECRET, googleRedirect, googleScope]);
  const signed = await crypto.subtle.sign('HMAC', key, encoder.encode(bound));
  return [...new Uint8Array(signed)].map(byte => byte.toString(16).padStart(2, '0')).join('');
}
export function nonce(): string {
  return [...crypto.getRandomValues(new Uint8Array(32))].map(b => b.toString(16).padStart(2, '0')).join('');
}
export async function googleAuthorization(env: GoogleConfig, state: string, verifier: string) {
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(verifier)));
  const challenge = btoa(String.fromCharCode(...digest)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  const query = new URLSearchParams({
    client_id: env.GOOGLE_CLIENT_ID!, redirect_uri: googleRedirect, response_type: 'code',
    scope: googleScope, state, code_challenge: challenge, code_challenge_method: 'S256',
    access_type: 'offline', prompt: 'consent',
  });
  return 'https://accounts.google.com/o/oauth2/v2/auth?' + query;
}

export interface GoogleCredentials { refresh: string; access: string; expires: number }
function credentialContext(env: GoogleConfig, profile: string) {
  return env.GOOGLE_CREDENTIAL_KEY! + '\0google-credentials-v1\0' + profile;
}
export const sealCredentials = (env: GoogleConfig, profile: string, value: GoogleCredentials) =>
  encryptSecret(JSON.stringify(value), credentialContext(env, profile));
export async function openCredentials(env: GoogleConfig, profile: string, ciphertext: string) {
  return JSON.parse(await decryptSecret(ciphertext, credentialContext(env, profile))) as GoogleCredentials;
}

export class GoogleFailure extends Error {
  constructor(readonly reason: string, readonly retry = false, readonly retryAfter = 0,
    readonly operation?: string, readonly httpStatus?: number, readonly providerCode?: string) {
    super(reason);
  }
}
function retryAfterMs(value: string | null): number {
  if (!value) return 0;
  return Math.max(0, /^\d+$/.test(value) ? Number(value) * 1000 : Date.parse(value) - Date.now()) || 0;
}
// Provider codes can be displayed or logged only when explicitly recognized.
const safeProviderCodes = new Set([
  'invalid_client', 'invalid_grant', 'invalid_request', 'invalid_scope', 'invalid_token',
  'unauthorized_client', 'redirect_uri_mismatch', 'access_denied', 'client_user_mismatch', 'unsupported_grant_type', 'temporarily_unavailable', 'server_error',
  'authError', 'forbidden', 'notFound', 'rateLimitExceeded', 'userRateLimitExceeded',
  'quotaExceeded', 'dailyLimitExceeded', 'backendError', 'insufficientPermissions',
  'UNAUTHENTICATED', 'PERMISSION_DENIED', 'RESOURCE_EXHAUSTED', 'UNAVAILABLE',
]);
const safeProviderCode = (value: unknown) =>
  typeof value === 'string' && safeProviderCodes.has(value) ? value : undefined;

async function transport(operation: string, url: string, init: RequestInit) {
  let signal: AbortSignal;
  let request: Request;
  try {
    signal = AbortSignal.timeout(10_000);
    request = new Request(url, { ...init, redirect: 'manual', signal });
  } catch (error) {
    const runtime = error instanceof TypeError && /redirect/i.test(error.message);
    throw new GoogleFailure(runtime ? 'google_runtime_rejected' : 'google_request_construction_failed',
      false, 0, operation);
  }
  let result: Response;
  try {
    result = await fetch(request.url, request);
  } catch (error) {
    const reason = signal.aborted ? 'google_timeout'
      : error instanceof TypeError && /invalid redirect|unsupported.*redirect/i.test(error.message)
        ? 'google_runtime_rejected' : 'network';
    throw new GoogleFailure(reason, reason !== 'google_runtime_rejected', 0, operation);
  }
  if (result.status >= 300 && result.status < 400) {
    await result.body?.cancel().catch(() => undefined);
    throw new GoogleFailure('google_unexpected_redirect', false, 0, operation, result.status);
  }
  // The same abort signal covers downloading the response body after headers.
  async function json<T>(fallback: T): Promise<T> {
    try {
      return await result.json<T>();
    } catch (error) {
      if (signal.aborted) throw new GoogleFailure('google_timeout', true, 0, operation, result.status);
      if (error instanceof SyntaxError) return fallback;
      throw new GoogleFailure('network', true, 0, operation, result.status);
    }
  }
  return { result, json };
}

async function token(env: GoogleConfig, params: Record<string, string>, currentRefresh?: string): Promise<GoogleCredentials> {
  const operation = currentRefresh ? 'token_refresh' : 'token_exchange';
  const { result: response, json } = await transport(operation, 'https://oauth2.googleapis.com/token', {
    method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      client_id: env.GOOGLE_CLIENT_ID!, client_secret: env.GOOGLE_CLIENT_SECRET!, ...params,
    }),
  });
  const result = await json<Record<string, unknown>>({}) ?? {};
  const failure = (reason: string, retry = false) => new GoogleFailure(reason, retry,
    retryAfterMs(response.headers.get('retry-after')), operation, response.status, safeProviderCode(result.error));
  if (!response.ok) {
    if (response.status === 429 || response.status >= 500) throw failure('token_temporarily_unavailable', true);
    throw failure(result.error === 'invalid_grant' ? (currentRefresh ? 'auth_required' : 'oauth_invalid_grant')
      : result.error === 'invalid_client' ? 'oauth_invalid_client'
      : ['unauthorized_client','redirect_uri_mismatch','invalid_scope'].includes(String(result.error))
        ? 'oauth_' + result.error : 'google_token_rejected');
  }
  const refresh = result.refresh_token ?? currentRefresh;
  if (typeof refresh !== 'string' || !refresh) throw failure('oauth_offline_access_missing');
  if (typeof result.scope === 'string' && result.scope.trim() !== googleScope ||
      !currentRefresh && typeof result.scope !== 'string') throw failure('oauth_scope_mismatch');
  if (typeof result.access_token !== 'string' || !result.access_token ||
      typeof result.expires_in !== 'number' || !Number.isFinite(result.expires_in) || result.expires_in <= 0) {
    throw failure('google_token_response_invalid');
  }
  return { refresh, access: result.access_token, expires: Date.now() + result.expires_in * 1000 };
}
export const exchangeGoogleCode = (env: GoogleConfig, code: string, verifier: string) =>
  token(env, { grant_type: 'authorization_code', redirect_uri: googleRedirect, code, code_verifier: verifier });
export const renewGoogleToken = (env: GoogleConfig, refresh: string) =>
  token(env, { grant_type: 'refresh_token', refresh_token: refresh }, refresh);
export async function revokeGoogleToken(refresh: string) {
  const operation = 'credential_revocation';
  const { result, json } = await transport(operation, 'https://oauth2.googleapis.com/revoke', {
    method: 'POST', body: new URLSearchParams({ token: refresh }),
  });
  if (result.ok) { await result.body?.cancel(); return; }
  const data = await json<{ error?: unknown }>({}) ?? {};
  if (result.status === 400 && data.error === 'invalid_token') return; // Already revoked.
  const retry = result.status === 429 || result.status >= 500;
  throw new GoogleFailure('revoke_failed', retry, retryAfterMs(result.headers.get('retry-after')),
    operation, result.status, safeProviderCode(data.error));
}

export function googleEventId(profile: string, occurrence: string, incarnation = 0) {
  return secretDigest(JSON.stringify([occurrence, incarnation]), 'or-app-google-event-v1:' + profile);
}
type EventTime = { date?: string; dateTime?: string; timeZone?: string };
export interface GoogleEvent {
  id?: string; status?: string; etag?: string; summary?: string; description?: string;
  start?: EventTime; end?: EventTime; attendees?: unknown[];
  reminders?: { useDefault?: boolean; overrides?: Array<{ method: string; minutes: number }> };
  extendedProperties?: { private?: Record<string, string> };
}
export function eventBody(p: GoogleProjection, id: string, namespace: string, revision: string, diagnostic = false, staged = false): GoogleEvent {
  const content = JSON.parse(notificationPayload(p)) as { title: string; body: string };
  const original = p.original;
  const boundary = (date: string): EventTime =>
    original?.allDay ? { date } : { dateTime: date, timeZone: googleTimeZone };
  return {
    id, summary: diagnostic ? 'OR-APP GOOGLE CALENDAR LINK TEST' : content.title,
    description: diagnostic ? 'OR-APP Google Calendar notification test' : content.body,
    start: original ? boundary(original.start) : { dateTime: p.triggerAt, timeZone: googleTimeZone },
    end: original ? boundary(original.end) : { dateTime: new Date(Date.parse(p.triggerAt) + 60_000).toISOString(), timeZone: googleTimeZone },
    reminders: { useDefault: false, overrides: original
      ? (staged ? [] : original.reminders.map(reminder => ({ method: 'popup', minutes: reminder.minutes })))
      : [{ method: 'popup', minutes: 0 }] },
    extendedProperties: { private: { orApp: namespace, occurrence: id, revision,
      ...(p.googleKind ? { projection: p.googleKind } : {}),
      ...(original?.endCompatibility ? { endCompatibility: original.endCompatibility } : {}) } },
  };
}
export function ownsEvent(actual: GoogleEvent, desired: GoogleEvent) {
  const a = actual?.extendedProperties?.private;
  const d = desired.extendedProperties!.private!;
  return actual?.id === desired.id && a?.orApp === d.orApp && a?.occurrence === d.occurrence && !actual.attendees?.length;
}
export function matchesEvent(actual: GoogleEvent, desired: GoogleEvent): boolean {
  const timeMatches = (a: EventTime | undefined, d: EventTime | undefined) =>
    d?.date ? a?.date === d.date && !a.dateTime
      : Boolean(d?.dateTime) && !a?.date && Date.parse(a?.dateTime ?? '') === Date.parse(d!.dateTime!);
  const reminderKey = (event: GoogleEvent) => (event.reminders?.overrides ?? [])
    .map(value => value.method + ':' + value.minutes).sort().join(',');
  return ownsEvent(actual, desired) && actual.status !== 'cancelled' &&
    actual.extendedProperties?.private?.revision === desired.extendedProperties?.private?.revision &&
    actual.extendedProperties?.private?.projection === desired.extendedProperties?.private?.projection &&
    actual.extendedProperties?.private?.endCompatibility === desired.extendedProperties?.private?.endCompatibility &&
    actual.summary === desired.summary && (actual.description ?? '') === desired.description &&
    timeMatches(actual.start, desired.start) && timeMatches(actual.end, desired.end) &&
    actual.reminders?.useDefault === false && reminderKey(actual) === reminderKey(desired);
}

export class GoogleApi {
  constructor(private readonly access: () => Promise<string>, private readonly renew: () => Promise<string>) {}
  async request<T>(path: string, method = 'GET', body?: unknown, etag?: string): Promise<{ status: number; data: T }> {
    const operation = path.includes('/events') ? 'calendar_event_' + method.toLowerCase()
      : method === 'POST' ? 'calendar_provisioning' : 'calendar_readback';
    const send = (access: string) => transport(operation, 'https://www.googleapis.com/calendar/v3' + path, {
      method, headers: {
        authorization: 'Bearer ' + access,
        ...(body ? { 'content-type': 'application/json' } : {}),
        ...(etag ? { 'if-match': etag } : {}),
      }, body: body ? JSON.stringify(body) : undefined,
    });
    let exchange = await send(await this.access());
    if (exchange.result.status === 401) {
      await exchange.result.body?.cancel().catch(() => undefined);
      exchange = await send(await this.renew());
    }
    const response = exchange.result;
    const data = response.status === 204 ? {} : await exchange.json<unknown>({});
    if (!response.ok && ![404, 409, 410].includes(response.status)) {
      const provider = (data as { error?: { status?: string; errors?: Array<{ reason: string }> } } | null)?.error;
      const reasons = Array.isArray(provider?.errors) ? provider.errors : [];
      const retry = [412, 429].includes(response.status) || response.status >= 500 ||
        (response.status === 403 && reasons.some(e => ['rateLimitExceeded', 'userRateLimitExceeded', 'quotaExceeded'].includes(e?.reason)));
      throw new GoogleFailure(response.status === 401 ? 'auth_required' : retry ? 'provider_retry' : 'provider_rejected',
        Boolean(retry), retryAfterMs(response.headers.get('retry-after')), operation, response.status,
        safeProviderCode(reasons[0]?.reason) ?? safeProviderCode(provider?.status));
    }
    return { status: response.status, data: data as T };
  }

  async upsert(calendar: string, desired: GoogleEvent) {
    const base = '/calendars/' + encodeURIComponent(calendar) + '/events';
    const path = base + '/' + desired.id;
    let current = await this.request<GoogleEvent>(path);
    if ([404, 410].includes(current.status)) {
      const insert = await this.request<GoogleEvent>(base + '?sendUpdates=none', 'POST', desired);
      if ([404, 410].includes(insert.status)) throw new GoogleFailure('calendar_missing');
      current = await this.request<GoogleEvent>(path);
      if (insert.status === 409 && current.data?.status === 'cancelled' && ownsEvent(current.data, desired)) {
        throw new GoogleFailure('event_id_tombstone');
      }
    }
    if (!ownsEvent(current.data, desired)) throw new GoogleFailure('event_identity_conflict');
    if (!matchesEvent(current.data, desired)) {
      if (!current.data.etag) throw new GoogleFailure('event_verification_failed');
      await this.request(path + '?sendUpdates=none', 'PUT', desired, current.data.etag);
      current = await this.request<GoogleEvent>(path);
    }
    if (!matchesEvent(current.data, desired)) throw new GoogleFailure('event_verification_failed', true);
  }

  async remove(calendar: string, desired: GoogleEvent) {
    const path = '/calendars/' + encodeURIComponent(calendar) + '/events/' + desired.id;
    const current = await this.request<GoogleEvent>(path);
    if ([404, 410].includes(current.status) || current.data?.status === 'cancelled') return;
    if (!ownsEvent(current.data, desired) || !current.data.etag) throw new GoogleFailure('event_identity_conflict');
    const result = await this.request(path + '?sendUpdates=none', 'DELETE', undefined, current.data.etag);
    if (result.status === 409) throw new GoogleFailure('event_delete_conflict', true);
  }
}

export function nextGoogleRetry(attempts: number, now: number, retryAfter: number, random = Math.random()) {
  const backoff = Math.min(3_600_000, 15_000 * 2 ** Math.min(10, attempts));
  return now + Math.max(retryAfter, Math.round(backoff * (.75 + .5 * random)));
}
