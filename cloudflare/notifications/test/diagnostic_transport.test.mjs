import { test, expect } from 'vitest';
import { diagnosticProviderReason, diagnosticPushRequest, diagnosticTransportReason } from '../src/diagnostics';

test('outbound diagnostic request keeps the ordinary encrypted transport and refuses to follow redirects', () => {
  const push = {
    body: new Uint8Array([0, 1, 2]),
    method: 'POST',
    headers: { ttl: '300', 'content-encoding': 'aes128gcm' },
  };
  const diagnostic = diagnosticPushRequest(push);
  expect(diagnostic.body).toBe(push.body);
  expect(diagnostic.headers).toBe(push.headers);
  expect(diagnostic.method).toBe(push.method);
  expect(diagnostic.redirect).toBe('manual');
  expect(diagnostic.signal.aborted).toBe(false);
});

test('provider reason only returns fixed codes and caps untrusted bodies', async () => {
  expect(await diagnosticProviderReason(Response.json({ reason: 'BadJwt' }, { status: 403 }))).toBe('badjwt');
  expect(await diagnosticProviderReason(Response.json({ error: {
    status: 'NOT_FOUND', message: 'https://private.example/subscription',
    details: [{ errorCode: 'UNREGISTERED' }],
  } }, { status: 404 }))).toBe('unregistered');
  expect(await diagnosticProviderReason(Response.json({ reason: 'https://private.example/subscription' }, { status: 403 }))).toBeNull();
  expect(await diagnosticProviderReason(new Response('x'.repeat(4200), { status: 400 }))).toBeNull();
  expect(await diagnosticProviderReason(new Response(null, { status: 302 }))).toBe('redirect_not_followed');
});

test('transport exceptions do not retain sensitive exception details', () => {
  expect(diagnosticTransportReason(new Error('authorization: Bearer private'))).toBe('outbound_request_failed');
  expect(diagnosticTransportReason(new DOMException('internal', 'TimeoutError'))).toBe('request_timeout');
});

test('all four payloads produce an encrypted body and a valid VAPID signature for the provider audience', async () => {
  const { generateKeyPairSync, createECDH, randomBytes, verify } = await import('node:crypto');
  const { buildPushPayload } = await import('@block65/webcrypto-web-push');
  const { diagnosticPayload } = await import('../src/diagnostics');
  const { publicKey, privateKey } = generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
  const jwk = privateKey.export({ format: 'jwk' });
  const client = createECDH('prime256v1');
  client.generateKeys();
  const vapid = {
    publicKey: Buffer.concat([Buffer.from([4]), Buffer.from(jwk.x, 'base64url'), Buffer.from(jwk.y, 'base64url')]).toString('base64url'),
    privateKey: jwk.d,
    subject: 'https://example.com',
  };
  const subscription = {
    endpoint: 'https://web.push.apple.com/3/device/synthetic',
    expirationTime: null,
    keys: {
      p256dh: client.getPublicKey().toString('base64url'),
      auth: randomBytes(16).toString('base64url'),
    },
  };
  for (const variant of ['A', 'B', 'C', 'D']) {
    const data = diagnosticPayload(variant, 'b8e70846-e3dd-4a9a-9bb3-59d7222fdc91', Date.now());
    const init = diagnosticPushRequest(await buildPushPayload({
      data, options: { ttl: 300 },
    }, subscription, vapid));
    expect(init.headers['content-encoding']).toBe('aes128gcm');
    expect(init.headers.ttl).toBe('300');
    expect(init.body.byteLength).toBeGreaterThan(Buffer.byteLength(data));
    const [header, claims, signature] = init.headers.authorization.match(/^vapid t=([^,]+),/)[1].split('.');
    expect(JSON.parse(Buffer.from(claims, 'base64url')).aud).toBe('https://web.push.apple.com');
    expect(verify('sha256', Buffer.from(header + '.' + claims), {
      key: publicKey, dsaEncoding: 'ieee-p1363',
    }, Buffer.from(signature, 'base64url'))).toBe(true);
  }
});
