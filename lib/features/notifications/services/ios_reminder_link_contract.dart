import 'dart:convert';

import 'notification_projection.dart';

const reminderLinkStorageKey = 'or_app_ios_reminder_link_v1';
const reminderLinkShortcut = 'OR-APP Reminder Link';
const reminderLinkMaximumBatch = 4;
const reminderLinkMaximumUrl = 7500;

Map<String, dynamic> nativeOccurrence(NotificationProjection projection) => {
  'sourceType': projection.entityType,
  'sourceId': projection.entityId,
  'occurrenceId': projection.id,
  'title': projection.title ?? 'OR-APP',
  'body': projection.title == null
      ? '通知があります。'
      : [
          projection.entityType == 'schedule' ? 'スケジュール' : 'リマインダー',
          if (projection.allDay)
            '終日'
          else if (projection.startTime != null)
            projection.endTime == null
                ? projection.startTime!
                : '${projection.startTime} 〜 ${projection.endDate != null && projection.endDate != projection.occurrenceLocalDate ? '${projection.endDate} ' : ''}${projection.endTime}',
        ].join('\n'),
  'dueAt': projection.triggerAt.toUtc().toIso8601String(),
};

Uri reminderLinkUrl({
  required Uri appBase,
  required String requestId,
  required List<Map<String, dynamic>> operations,
}) {
  if ((appBase.scheme != 'https' &&
          appBase.host != 'localhost' &&
          appBase.host != '127.0.0.1') ||
      operations.isEmpty ||
      operations.length > reminderLinkMaximumBatch) {
    throw ArgumentError('Invalid Shortcut batch size.');
  }
  if (!RegExp(r'^[A-Za-z0-9_-]{20,100}$').hasMatch(requestId)) {
    throw ArgumentError('Invalid Shortcut request ID.');
  }
  final seen = <String>{};
  for (final item in operations) {
    final sourceType = item['sourceType'];
    final occurrenceId = item['occurrenceId'];
    final action = item['action'];
    final due = item['dueAt'];
    if (!['schedule', 'reminder', 'diagnostic'].contains(sourceType) ||
        !['upsert', 'remove', 'test'].contains(action) ||
        (action == 'test' && sourceType != 'diagnostic') ||
        item['sourceId'] is! String ||
        (item['sourceId'] as String).isEmpty ||
        occurrenceId is! String ||
        occurrenceId.isEmpty ||
        occurrenceId.contains(RegExp(r'[\x00-\x1f]')) ||
        !seen.add(occurrenceId) ||
        item['title'] is! String ||
        item['body'] is! String ||
        due is! String ||
        !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(due) ||
        DateTime.tryParse(due) == null) {
      throw ArgumentError('Invalid reminder operation.');
    }
  }
  String callback(String status) => appBase
      .resolve('reminder-link-return.html')
      .replace(queryParameters: {'requestId': requestId, 'status': status})
      .toString();
  final parameters = {
    'name': reminderLinkShortcut,
    'input': 'text',
    'text': jsonEncode({
      'version': 1,
      'requestId': requestId,
      'operations': operations,
    }),
    'x-success': callback('success'),
    'x-error': callback('error'),
    'x-cancel': callback('cancel'),
  };
  final url = Uri.parse(
    'shortcuts://x-callback-url/run-shortcut?${parameters.entries.map((entry) => '${entry.key}=${Uri.encodeComponent(entry.value)}').join('&')}',
  );
  if (url.toString().length > reminderLinkMaximumUrl) {
    throw const FormatException('Shortcut payload exceeds the URL limit.');
  }
  return url;
}

/// Returns one verified outcome per operation. Callbacks are correlated with a
/// single persisted batch and may never acknowledge only a subset of it.
Map<String, String>? reminderLinkOutcomes(
  String raw,
  String requestId,
  List<Map<String, dynamic>> operations,
) {
  if (raw.length > 12000) return null;
  try {
    final receipt = jsonDecode(raw);
    if (receipt is! Map ||
        receipt['version'] != 1 ||
        receipt['requestId'] != requestId ||
        receipt['results'] is! List) {
      return null;
    }
    final results = receipt['results'] as List;
    if (results.length != operations.length) return null;
    final expected = {
      for (final operation in operations)
        operation['occurrenceId']: operation['action'],
    };
    final outcomes = <String, String>{};
    for (final result in results) {
      if (result is! Map ||
          result['requestId'] != requestId ||
          result['occurrenceId'] is! String ||
          result['outcome'] is! String) {
        return null;
      }
      final id = result['occurrenceId'] as String;
      final outcome = result['outcome'] as String;
      if (!expected.containsKey(id) || outcomes.containsKey(id)) return null;
      final valid = switch (expected[id]) {
        'remove' => ['removed', 'missing'],
        'upsert' || 'test' => ['created', 'updated'],
        _ => <String>[],
      };
      if (!valid.contains(outcome) &&
          ![
            'conflict',
            'invalid_date',
            'invalid_payload',
            'failed',
          ].contains(outcome)) {
        return null;
      }
      outcomes[id] = outcome;
    }
    return outcomes;
  } catch (_) {
    return null;
  }
}
