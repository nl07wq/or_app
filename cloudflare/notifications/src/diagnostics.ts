import { notificationPayload } from './core';

export type DiagnosticVariant = 'A' | 'B' | 'C' | 'D';

export function isDiagnosticVariant(value: unknown): value is DiagnosticVariant {
  return value === 'A' || value === 'B' || value === 'C' || value === 'D';
}

export const diagnosticCooldownMs = 15_000;
export const diagnosticRetentionMs = 86_400_000;
export const diagnosticMaxLatenessMs = 300_000;

export function diagnosticPayload(
  variant: DiagnosticVariant, id: string, scheduledAt: number,
): string {
  const title = 'OR-APP NOTIFICATION TEST ' + variant;
  const common = { diagnostic: { variant, id } };
  if (variant !== 'A') {
    return JSON.stringify({ ...common, title, body: 'Watch forwarding test.' });
  }
  const triggerAt = new Date(scheduledAt).toISOString();
  return JSON.stringify({
    ...JSON.parse(notificationPayload({
      id: 'diagnostic-' + id,
      entityType: 'reminder',
      entityId: id,
      occurrenceLocalDate: triggerAt.slice(0, 10),
      triggerAt,
      timeZone: 'Asia/Tokyo',
      privacyMode: 'titleVisible',
      title,
    })),
    ...common,
  });
}

export function isDiagnosticPushEndpoint(endpoint: string): boolean {
  try {
    const url = new URL(endpoint);
    if (url.protocol !== 'https:' || url.port || url.username || url.password) return false;
    const host = url.hostname;
    return host === 'web.push.apple.com' || host.endsWith('.push.apple.com') ||
      host === 'fcm.googleapis.com' || host === 'updates.push.services.mozilla.com' ||
      host.endsWith('.notify.windows.com');
  } catch {
    return false;
  }
}

const providerReasons = new Set([
  'badauthorizationheader', 'badexpirationdate', 'badjwt', 'badrequest',
  'badvapidpublickey', 'badvapidpublickeyencoding', 'badvapidtoken',
  'devicetokennotfortopic', 'expiredprovidertoken', 'forbidden', 'invalidregistration',
  'invalidprovidertoken', 'messagetoobig', 'missingauthorizationheader',
  'notregistered', 'payloadtoolarge', 'ratelimited', 'subscriptiongone',
  'toomanyrequests', 'unregistered', 'vapidpublickeymismatch',
  'baddevicetoken', 'invalidtoken', 'unsupportedcontentencoding',
]);

// Only fixed provider codes leave this function. Provider free text can
// include identifiers, endpoints or other request details.
export async function diagnosticProviderReason(response: Response): Promise<string | null> {
  if (response.status >= 300 && response.status < 400) return 'redirect_not_followed';
  if (!response.body) return null;
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let text = '';
  let length = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      length += value.byteLength;
      if (length > 4096) return null;
      text += decoder.decode(value, { stream: true });
    }
    text += decoder.decode();
    const body = JSON.parse(text);
    for (const reason of [
      body?.reason, body?.error?.status, body?.error?.details?.[0]?.errorCode,
      body?.error,
    ]) {
      if (typeof reason !== 'string') continue;
      const code = reason.toLowerCase().replaceAll('_', '');
      if (providerReasons.has(code)) return code;
    }
    return null;
  } catch {
    return null;
  } finally {
    void reader.cancel().catch(() => {});
  }
}

export function diagnosticPushRequest(init: RequestInit): RequestInit {
  // workerd supports manual and follow. Inspect redirects as HTTP responses
  // without forwarding a VAPID header or encrypted body to another origin.
  return { ...init, redirect: 'manual', signal: AbortSignal.timeout(10_000) };
}

export function diagnosticTransportReason(error: unknown): string {
  const name = error instanceof Error ? error.name : '';
  if (name === 'TimeoutError' || name === 'AbortError') return 'request_timeout';
  return 'outbound_request_failed';
}
