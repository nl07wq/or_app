'use strict';

const diagnosticCache = 'or-app-notification-diagnostics-v1';
const uuid = /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/;

self.addEventListener('message', (event) => {
  if (event.data === 'activate-notification-diagnostics-v1') {
    event.waitUntil(self.skipWaiting());
  }
  if (event.data === 'notification-diagnostics-v1') event.ports[0]?.postMessage(true);
});

self.addEventListener('push', (event) => {
  let payload = { title: 'OR-APP', body: '通知があります。', tag: 'or-app', url: '/or_app/' };
  try {
    if (event.data) payload = Object.assign(payload, event.data.json());
  } catch (_) {}
  const title = payload.title || 'OR-APP';
  const options = {
    body: payload.body || '通知があります。',
    tag: payload.tag || 'or-app',
    icon: 'icons/Icon-192.png',
    badge: 'icons/Icon-192.png',
    data: { url: payload.url || '/or_app/' },
  };
  const test = payload.diagnostic;
  if (!test || !uuid.test(test.id) || !['A', 'B', 'C', 'D'].includes(test.variant)) {
    event.waitUntil(self.registration.showNotification(title, options));
    return;
  }
  const diagnosticOptions = test.variant === 'A' ? options : { body: options.body };
  if (test.variant === 'C') diagnosticOptions.tag = 'diagnostic-' + test.id;
  if (test.variant === 'D') diagnosticOptions.silent = false;
  event.waitUntil(showDiagnostic(title, diagnosticOptions, test));
});

async function showDiagnostic(title, options, test) {
  let error;
  try {
    await self.registration.showNotification(title, options);
  } catch (failure) {
    error = failure;
  }
  try {
    const cache = await caches.open(diagnosticCache);
    // Keep only the latest receipt per variant on this installation.
    const key = new URL('.notification-diagnostics/' + test.variant, self.registration.scope);
    await cache.put(key.href, new Response(JSON.stringify({
      id: test.id,
      handledAt: Date.now(),
      result: error ? 'showNotification rejected' : 'showNotification resolved',
      title,
      options,
    })));
  } catch (_) {
    // A cache failure must not prevent the actual notification.
  }
  if (error) throw error;
}

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const destination = new URL(event.notification.data?.url || '/or_app/', self.location.origin).href;
  event.waitUntil((async () => {
    const windows = await clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const client of windows) {
      if (new URL(client.url).origin === self.location.origin) {
        await client.focus();
        if ('navigate' in client && client.url !== destination) await client.navigate(destination);
        return;
      }
    }
    await clients.openWindow(destination);
  })());
});
