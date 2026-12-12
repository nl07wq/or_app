import { decryptSecret, encryptSecret, notificationPayload, secretDigest, type ProjectionInput } from './core';

export const googleScope = 'https://www.googleapis.com/auth/calendar.app.created';
export const googleRedirect = 'https://or-app-notifications.or-app-notifications.workers.dev/v1/google/callback';
export const googleTimeZone = 'Asia/Tokyo';

export interface GoogleConfig {
  GOOGLE_CLIENT_ID?: string;
  GOOGLE_CLIENT_SECRET?: string;
  GOOGLE_CREDENTIAL_KEY?: string;
}
export function googleConfigured(env: GoogleConfig): boolean {
  return Boolean(env.GOOGLE_CLIENT_ID && env.GOOGLE_CLIENT_SECRET &&
    /^[0-9a-f]{64}$/i.test(env.GOOGLE_CREDENTIAL_KEY ?? ''));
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
  constructor(readonly reason: string, readonly retry = false, readonly retryAfter = 0) {
    super(reason);
  }
}
function retryAfterMs(value: string | null): number {
  if (!value) return 0;
  return Math.max(0, /^\d+$/.test(value) ? Number(value) * 1000 : Date.parse(value) - Date.now()) || 0;
}
async function transport(url: string, init: RequestInit) {
  try {
    return await fetch(url, { ...init, redirect: 'error', signal: AbortSignal.timeout(10_000) });
  } catch {
    throw new GoogleFailure('network', true);
  }
}
async function token(env: GoogleConfig, params: Record<string, string>, currentRefresh?: string): Promise<GoogleCredentials> {
  const response = await transport('https://oauth2.googleapis.com/token', {
    method: 'POST', body: new URLSearchParams({
      client_id: env.GOOGLE_CLIENT_ID!, client_secret: env.GOOGLE_CLIENT_SECRET!, ...params,
    }),
  });
  const result = await response.json<Record<string, unknown>>().catch((): Record<string, unknown> => ({}));
  if (!response.ok) {
    if (response.status === 429 || response.status >= 500) throw new GoogleFailure('token_temporarily_unavailable', true, retryAfterMs(response.headers.get('retry-after')));
    throw new GoogleFailure(result.error === 'invalid_grant' ? 'auth_required'
      : result.error === 'invalid_client' ? 'oauth_invalid_client' : 'oauth_configuration');
  }
  const refresh = result.refresh_token ?? currentRefresh;
  if (typeof refresh !== 'string' || !refresh || typeof result.access_token !== 'string' ||
      typeof result.expires_in !== 'number' || result.expires_in <= 0 ||
      (typeof result.scope === 'string' && result.scope.trim() !== googleScope)) {
    throw new GoogleFailure('oauth_scope_or_offline_access');
  }
  return { refresh, access: result.access_token, expires: Date.now() + result.expires_in * 1000 };
}
export const exchangeGoogleCode = (env: GoogleConfig, code: string, verifier: string) =>
  token(env, { grant_type: 'authorization_code', redirect_uri: googleRedirect, code, code_verifier: verifier });
export const renewGoogleToken = (env: GoogleConfig, refresh: string) =>
  token(env, { grant_type: 'refresh_token', refresh_token: refresh }, refresh);
export async function revokeGoogleToken(refresh: string) {
  const result = await transport('https://oauth2.googleapis.com/revoke', {
    method: 'POST', body: new URLSearchParams({ token: refresh }),
  });
  if (!result.ok && result.status !== 400) throw new GoogleFailure('revoke_failed', true, retryAfterMs(result.headers.get('retry-after')));
}

export function googleEventId(profile: string, occurrence: string, incarnation = 0) {
  return secretDigest(JSON.stringify([occurrence, incarnation]), 'or-app-google-event-v1:' + profile);
}
type EventTime = { dateTime?: string; timeZone?: string };
export interface GoogleEvent {
  id?: string; status?: string; etag?: string; summary?: string; description?: string;
  start?: EventTime; end?: EventTime; attendees?: unknown[];
  reminders?: { useDefault?: boolean; overrides?: Array<{ method: string; minutes: number }> };
  extendedProperties?: { private?: Record<string, string> };
}
export function eventBody(p: ProjectionInput, id: string, namespace: string, revision: string, diagnostic = false): GoogleEvent {
  const content = JSON.parse(notificationPayload(p)) as { title: string; body: string };
  return {
    id, summary: diagnostic ? 'OR-APP GOOGLE CALENDAR LINK TEST' : content.title,
    description: diagnostic ? 'OR-APP Google Calendar notification test' : content.body,
    start: { dateTime: p.triggerAt, timeZone: googleTimeZone },
    end: { dateTime: new Date(Date.parse(p.triggerAt) + 60_000).toISOString(), timeZone: googleTimeZone },
    reminders: { useDefault: false, overrides: [{ method: 'popup', minutes: 0 }] },
    extendedProperties: { private: { orApp: namespace, occurrence: id, revision } },
  };
}
export function ownsEvent(actual: GoogleEvent, desired: GoogleEvent) {
  const a = actual.extendedProperties?.private;
  const d = desired.extendedProperties!.private!;
  return actual.id === desired.id && a?.orApp === d.orApp && a?.occurrence === d.occurrence && !actual.attendees?.length;
}
export function matchesEvent(actual: GoogleEvent, desired: GoogleEvent): boolean {
  return ownsEvent(actual, desired) && actual.status !== 'cancelled' &&
    actual.extendedProperties?.private?.revision === desired.extendedProperties?.private?.revision &&
    actual.summary === desired.summary && (actual.description ?? '') === desired.description &&
    Date.parse(actual.start?.dateTime ?? '') === Date.parse(desired.start!.dateTime!) &&
    Date.parse(actual.end?.dateTime ?? '') === Date.parse(desired.end!.dateTime!) &&
    actual.reminders?.useDefault === false && actual.reminders.overrides?.length === 1 &&
    actual.reminders.overrides[0].method === 'popup' && actual.reminders.overrides[0].minutes === 0;
}

export class GoogleApi {
  constructor(private readonly access: () => Promise<string>, private readonly renew: () => Promise<string>) {}
  async request<T>(path: string, method = 'GET', body?: unknown, etag?: string): Promise<{ status: number; data: T }> {
    const send = (access: string) => transport('https://www.googleapis.com/calendar/v3' + path, {
      method, headers: {
        authorization: 'Bearer ' + access,
        ...(body ? { 'content-type': 'application/json' } : {}),
        ...(etag ? { 'if-match': etag } : {}),
      }, body: body ? JSON.stringify(body) : undefined,
    });
    let response = await send(await this.access());
    if (response.status === 401) response = await send(await this.renew());
    const data = response.status === 204 ? {} : await response.json().catch(() => ({}));
    if (!response.ok && ![404, 409, 410].includes(response.status)) {
      const reasons = (data as { error?: { errors?: Array<{ reason: string }> } }).error?.errors;
      const retry = [412, 429].includes(response.status) || response.status >= 500 ||
        (response.status === 403 && reasons?.some(e => ['rateLimitExceeded', 'userRateLimitExceeded', 'quotaExceeded'].includes(e.reason)));
      throw new GoogleFailure(response.status === 401 ? 'auth_required' : retry ? 'provider_retry' : 'provider_rejected',
        Boolean(retry), retryAfterMs(response.headers.get('retry-after')));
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
      if (insert.status === 409 && current.data.status === 'cancelled' && ownsEvent(current.data, desired)) {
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
    if ([404, 410].includes(current.status) || current.data.status === 'cancelled') return;
    if (!ownsEvent(current.data, desired) || !current.data.etag) throw new GoogleFailure('event_identity_conflict');
    const result = await this.request(path + '?sendUpdates=none', 'DELETE', undefined, current.data.etag);
    if (result.status === 409) throw new GoogleFailure('event_delete_conflict', true);
  }
}

export function nextGoogleRetry(attempts: number, now: number, retryAfter: number, random = Math.random()) {
  const backoff = Math.min(3_600_000, 15_000 * 2 ** Math.min(10, attempts));
  return now + Math.max(retryAfter, Math.round(backoff * (.75 + .5 * random)));
}
