import { test, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { diagnosticPayload } from '../src/diagnostics';
import { notificationPayload } from '../src/core';

const worker = readFileSync(new URL('../../../web/or_app_push_sw.js', import.meta.url), 'utf8');
const id = 'dc91d092-7472-4276-a683-d9225bd97ed7';
const triggerAt = '2026-12-09T12:30:00Z';
const production = {
  id: 'diagnostic-' + id, entityType: 'reminder', entityId: id,
  occurrenceLocalDate: '2026-12-09', triggerAt, timeZone: 'Asia/Tokyo',
  privacyMode: 'titleVisible', title: 'OR-APP NOTIFICATION TEST A',
};

function harness(rejectDisplay = false) {
  const listeners = {};
  const receipts = new Map();
  let shown;
  runInNewContext(worker, {
    self: {
      addEventListener: (name, listener) => listeners[name] = listener,
      registration: {
        scope: 'https://example.com/or_app/',
        showNotification: async (title, options) => {
          shown = { title, options };
          if (rejectDisplay) throw Error('rejected');
        },
      },
    },
    caches: { open: async () => ({ put: (key, value) => receipts.set(key, value) }) },
    URL, Response,
  });
  return {
    receipts,
    async push(payload) {
      let task;
      listeners.push({ data: { json: () => JSON.parse(payload) }, waitUntil: result => task = result });
      expect(task).toBeDefined();
      await task;
      return shown;
    },
  };
}

test('A uses the normal REMINDER notification options', async () => {
  const { push } = harness();
  const expected = await push(notificationPayload(production));
  expect(await push(diagnosticPayload('A', id, Date.parse(triggerAt)))).toEqual(expected);
  expect(expected.options).toEqual({
    body: 'リマインダー', tag: 'diagnostic-' + id, icon: 'icons/Icon-192.png',
    badge: 'icons/Icon-192.png', data: { url: '/or_app/' },
  });
});

test('B/C/D send distinct options and store a receipt for each', async () => {
  const { push, receipts } = harness();
  const body = 'Watch forwarding test.';
  for (const [variant, options] of [
    ['B', { body }], ['C', { body, tag: 'diagnostic-' + id }],
    ['D', { body, silent: false }],
  ]) {
    expect(await push(diagnosticPayload(variant, id, Date.parse(triggerAt)))).toEqual({
      title: 'OR-APP NOTIFICATION TEST ' + variant, options,
    });
    const saved = await receipts.get('https://example.com/or_app/.notification-diagnostics/' + variant).json();
    expect(saved).toMatchObject({ id, result: 'showNotification resolved', options });
  }
});

test('a Service Worker rejection is recorded separately from HTTP acceptance', async () => {
  const { push, receipts } = harness(true);
  await expect(push(diagnosticPayload('B', id, Date.parse(triggerAt)))).rejects.toThrow('rejected');
  const saved = await receipts.get('https://example.com/or_app/.notification-diagnostics/B').json();
  expect(saved).toMatchObject({ id, result: 'showNotification rejected' });
});

test('ordinary notifications retain the occurrence tag and leave no diagnostic receipt', async () => {
  const { push, receipts } = harness();
  const expected = await push(notificationPayload({ ...production, id: 'occurrence', entityType: 'schedule' }));
  expect(expected.options.tag).toBe('occurrence');
  expect(receipts.size).toBe(0);
});

test('diagnostics only target standard HTTPS push providers', async () => {
  const { isDiagnosticPushEndpoint } = await import('../src/diagnostics');
  for (const endpoint of ['https://web.push.apple.com/path', 'https://fcm.googleapis.com/fcm/send/x']) {
    expect(isDiagnosticPushEndpoint(endpoint)).toBe(true);
  }
  for (const endpoint of ['https://web.push.apple.com.example.com/', 'https://example.com/', 'http://web.push.apple.com/', 'https://web.push.apple.com:42/']) {
    expect(isDiagnosticPushEndpoint(endpoint)).toBe(false);
  }
});
