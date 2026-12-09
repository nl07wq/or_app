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
