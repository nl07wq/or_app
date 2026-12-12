import { afterEach, expect, it, vi } from 'vitest';
import { exchangeGoogleCode, GoogleApi, googleConfiguration, googleRedirect, googleScope, renewGoogleToken, revokeGoogleToken } from '../src/google_api';

const config = { GOOGLE_CLIENT_ID: 'fixture-client', GOOGLE_CLIENT_SECRET: 'fixture-secret' };
const exchange = () => exchangeGoogleCode(config, 'fixture-code', 'fixture-verifier');
const stub = (fetcher) => {
  const fetch = vi.fn(fetcher);
  vi.stubGlobal('fetch', fetch);
  return fetch;
};
afterEach(() => { vi.unstubAllGlobals(); vi.restoreAllMocks(); });

it.each([301, 302, 303, 304, 307, 308])('rejects HTTP %i with no second request or credential forwarding', async (status) => {
  const fetch = stub(async () => new Response(null, { status, headers: { location: 'https://example.invalid' } }));
  await expect(exchange()).rejects.toMatchObject({ reason: 'google_unexpected_redirect', httpStatus: status, retry: false });
  expect(fetch).toHaveBeenCalledTimes(1);
  const [url, request] = fetch.mock.calls[0];
  expect(url).toBe('https://oauth2.googleapis.com/token');
  expect(request.redirect).toBe('manual');
});

it.each([
  [401, 'invalid_client', 'oauth_invalid_client', false],
  [400, 'invalid_grant', 'oauth_invalid_grant', false],
  [400, 'unrecognized-provider-secret', 'google_token_rejected', false],
  [429, 'temporarily_unavailable', 'token_temporarily_unavailable', true],
  [503, 'server_error', 'token_temporarily_unavailable', true],
])('classifies token HTTP %i and omits arbitrary provider data', async (status, error, reason, retry) => {
  stub(async () => Response.json({ error, error_description: 'do not expose' }, {
    status, headers: { 'retry-after': '42' },
  }));
  await expect(exchange()).rejects.toMatchObject({
    reason, retry, operation: 'token_exchange', httpStatus: status, retryAfter: 42000,
    providerCode: error.startsWith('unrecognized') ? undefined : error,
  });
});

it('distinguishes timeout, runtime rejection and network failure', async () => {
  const network = stub(async () => { throw new Error('sensitive connection details'); });
  await expect(exchange()).rejects.toMatchObject({ reason: 'network', retry: true });
  network.mockRejectedValue(new TypeError('Invalid redirect value'));
  await expect(exchange()).rejects.toMatchObject({ reason: 'google_runtime_rejected', retry: false });
  vi.spyOn(AbortSignal, 'timeout').mockReturnValue(AbortSignal.abort());
  network.mockRejectedValue(new DOMException('timed out', 'TimeoutError'));
  await expect(exchange()).rejects.toMatchObject({ reason: 'google_timeout', retry: true });
});

it('validates offline permission and scope, and preserves refresh/revocation semantics', async () => {
  const fetch = stub(async () => Response.json({ access_token: 'access', expires_in: 3600, scope: googleScope }));
  await expect(exchange()).rejects.toMatchObject({ reason: 'oauth_offline_access_missing' });
  await expect(renewGoogleToken(config, 'existing')).resolves.toMatchObject({ refresh: 'existing' });
  fetch.mockImplementation(async () => Response.json({ refresh_token: 'refresh', access_token: 'access', expires_in: 3600, scope: 'wrong' }));
  await expect(exchange()).rejects.toMatchObject({ reason: 'oauth_scope_mismatch' });
  fetch.mockImplementation(async () => Response.json({ error: 'invalid_grant' }, { status: 400 }));
  await expect(renewGoogleToken(config, 'existing')).rejects.toMatchObject({ reason: 'auth_required', operation: 'token_refresh' });
  fetch.mockImplementation(async () => Response.json({ error: 'invalid_token' }, { status: 400 }));
  await expect(revokeGoogleToken('revoked')).resolves.toBeUndefined();
  expect(fetch.mock.calls.at(-1)[0]).toBe('https://oauth2.googleapis.com/revoke');
});

it('reports Calendar rejection with the specific operation and safe provider code', async () => {
  stub(async () => Response.json({ error: { errors: [{ reason: 'rateLimitExceeded' }] } }, { status: 403 }));
  const api = new GoogleApi(async () => 'fixture', async () => 'fixture');
  await expect(api.request('/calendars', 'POST', { summary: 'test' })).rejects.toMatchObject({
    reason: 'provider_retry', retry: true, operation: 'calendar_provisioning', httpStatus: 403,
    providerCode: 'rateLimitExceeded',
  });
});

it('constructs the documented OAuth Web token request with form authentication and PKCE', async () => {
  const fetch = stub(async () => Response.json({ access_token: 'access', refresh_token: 'refresh', expires_in: 3600, scope: googleScope }));
  await exchange();
  const [url, request] = fetch.mock.calls[0];
  expect(url).toBe('https://oauth2.googleapis.com/token');
  expect(request.method).toBe('POST');
  expect(request.headers.get('content-type')).toBe('application/x-www-form-urlencoded');
  expect(Object.fromEntries(new URLSearchParams(await request.text()))).toEqual({
    client_id: config.GOOGLE_CLIENT_ID, client_secret: config.GOOGLE_CLIENT_SECRET,
    code: 'fixture-code', code_verifier: 'fixture-verifier', grant_type: 'authorization_code', redirect_uri: googleRedirect,
  });
});

it('rejects embedded whitespace and hidden characters without exposing the binding value', () => {
  const valid = { ...config, GOOGLE_CLIENT_ID: 'fixture.apps.googleusercontent.com', GOOGLE_CREDENTIAL_KEY: 'a'.repeat(64) };
  expect(googleConfiguration(valid).GOOGLE_CLIENT_SECRET).toEqual([]);
  const malformed = googleConfiguration({ ...valid, GOOGLE_CLIENT_SECRET: 'abc def\u200b' });
  expect(malformed.GOOGLE_CLIENT_SECRET).toEqual(['embedded_whitespace', 'hidden_character']);
  expect(JSON.stringify(malformed)).not.toContain('abc def');
});
