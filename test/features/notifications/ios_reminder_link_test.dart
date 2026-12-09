import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/notifications/models/notification_configuration.dart';
import 'package:or_app/features/notifications/services/ios_reminder_link.dart';
import 'package:or_app/features/notifications/services/ios_reminder_link_contract.dart';
import 'package:or_app/features/notifications/services/notification_projection.dart';
import 'package:shared_preferences/shared_preferences.dart';

final base = Uri.parse(
  'https://nl07wq.github.io/or_app/#/system/device-settings',
);
const token = 'request_012345678901234567890';
final tomorrow = DateTime.now().toUtc().add(const Duration(days: 1));
Future<void> handoff(String id, String due, bool suppress) async {}

String receipt(IosReminderLink link, String outcome) {
  final request = link.flight!['requestId'];
  return jsonEncode({
    'version': 1,
    'requestId': request,
    'results': [
      for (final item in link.flight!['operations'])
        {
          'requestId': request,
          'occurrenceId': item['occurrenceId'],
          'outcome': outcome,
        },
    ],
  });
}

NotificationProjection projection(String type, {String? title}) =>
    NotificationProjection(
      id: '$type:record@2026-12-10:10',
      entityType: type,
      entityId: 'record',
      occurrenceLocalDate: '2026-12-10',
      triggerAt: tomorrow,
      timeZone: 'Asia/Tokyo',
      privacyMode: title == null
          ? NotificationPrivacyMode.contentHidden
          : NotificationPrivacyMode.titleVisible,
      title: title,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var requests = 0;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requests = 0;
  });
  IosReminderLink fresh() => IosReminderLink(
    SharedPreferences.getInstance,
    () => '${token}_${++requests}',
  );
  Future<IosReminderLink> ready() async {
    final link = fresh();
    await link.prepare(base, test: true);
    expect(await link.acknowledge(receipt(link, 'created'), handoff), isTrue);
    await link.enable('example-profile');
    return link;
  }

  test(
    'URL preserves Unicode, callback scope and two-minute test due date',
    () async {
      final link = fresh();
      final now = DateTime.now().toUtc();
      final url = await link.prepare(base, test: true);
      final query = url.queryParameters;
      final payload = jsonDecode(query['text']!);
      expect(url.scheme, 'shortcuts');
      expect(url.host, 'x-callback-url');
      expect(query['name'], 'OR-APP Reminder Link');
      expect(
        query['x-success'],
        contains('/or_app/reminder-link-return.html?'),
      );
      expect(query['x-error'], contains('status=error'));
      expect(query['x-cancel'], contains('status=cancel'));
      final operation = payload['operations'].single;
      expect(operation['title'], 'OR-APP REMINDER LINK TEST');
      expect(
        DateTime.parse(operation['dueAt']).difference(now).inSeconds,
        inInclusiveRange(120, 122),
      );
      expect(link.setupVerified, isFalse);
      final encoded = reminderLinkUrl(
        appBase: base,
        requestId: token,
        operations: [
          {
            ...nativeOccurrence(projection('schedule', title: '会議 & 雨 + 50%')),
            'action': 'upsert',
          },
        ],
      );
      expect(
        jsonDecode(
          encoded.queryParameters['text']!,
        )['operations'].single['title'],
        '会議 & 雨 + 50%',
      );
    },
  );

  test(
    'pending requests persist, rejects partial/stale/wrong callbacks, and applies one receipt once',
    () async {
      final original = await ready();
      await original.project([projection('schedule'), projection('reminder')]);
      await original.prepare(base);
      final result = receipt(original, 'created');
      final again = fresh();
      await again.initialize();
      expect(again.pending, hasLength(2));
      final seen = <String>[];
      Future<void> record(String id, String due, bool suppressed) async {
        expect(suppressed, isTrue);
        expect(DateTime.parse(due), tomorrow);
        seen.add(id);
      }

      expect(
        await again.acknowledge(
          result.replaceAll(token, 'other_request_identifier_000'),
          record,
        ),
        isFalse,
      );
      final bad = jsonDecode(result);
      bad['results'].removeLast();
      expect(await again.acknowledge(jsonEncode(bad), record), isFalse);
      expect(seen, isEmpty);
      expect(await again.acknowledge(result, record), isTrue);
      expect(
        seen,
        containsAll([
          'schedule:record@2026-12-10:10',
          'reminder:record@2026-12-10:10',
        ]),
      );
      expect(await again.acknowledge(result, record), isFalse);
      expect(again.pending, isEmpty);
    },
  );

  test(
    'edit keeps identity and returning to Web Push waits for native removal',
    () async {
      final link = await ready();
      await link.project([projection('schedule', title: 'Before')]);
      await link.prepare(base);
      await link.acknowledge(receipt(link, 'created'), handoff);
      final originalId = projection('schedule').id;
      await link.project([projection('schedule', title: 'After')]);
      expect(link.pending.single['occurrenceId'], originalId);
      await link.prepare(base);
      await link.acknowledge(receipt(link, 'updated'), handoff);
      expect(link.pending, isEmpty);
      await link.returnToPush();
      expect(link.enabled, isTrue);
      expect(link.returningToPush, isTrue);
      expect(link.pending.single['action'], 'remove');
      await link.prepare(base);
      await link.acknowledge(receipt(link, 'missing'), (id, _, suppress) async {
        expect(id, originalId);
        expect(suppress, isFalse);
        expect(link.enabled, isTrue);
      });
      expect(link.enabled, isFalse);
    },
  );

  test(
    'failed handoff, native conflict, cancellation and stale projection remain unsynced',
    () async {
      final link = await ready();
      await link.project([projection('reminder', title: 'Before')]);
      await link.prepare(base);
      await link.project([
        projection('reminder', title: 'Changed while running'),
      ]);
      var attempts = 0;
      Future<void> unavailable(String id, String due, bool suppress) async {
        attempts++;
        throw StateError('offline');
      }

      await link.acknowledge(receipt(link, 'created'), unavailable);
      expect(attempts, 0);
      await link.prepare(base);
      await link.acknowledge(receipt(link, 'conflict'), unavailable);
      expect(attempts, 0);
      await link.prepare(base);
      final id = link.flight!['requestId'] as String;
      expect(await link.acknowledgeFailure(id, 'cancel'), isTrue);
      expect(link.status, startsWith('CANCELLED'));
      await link.prepare(base);
      await link.acknowledge(receipt(link, 'updated'), unavailable);
      expect(attempts, 1);
      expect(link.pending, hasLength(1));
      expect(link.status, startsWith('FAILED'));
    },
  );

  test('rejects unbounded batches and timestamps without offsets', () {
    final operation = {
      ...nativeOccurrence(projection('schedule')),
      'action': 'upsert',
    };
    expect(
      () => reminderLinkUrl(
        appBase: base,
        requestId: token,
        operations: List.filled(5, operation),
      ),
      throwsArgumentError,
    );
    expect(
      () => reminderLinkUrl(
        appBase: base,
        requestId: token,
        operations: [
          {...operation, 'dueAt': '2026-12-10T12:00:00'},
        ],
      ),
      throwsArgumentError,
    );
  });
}
