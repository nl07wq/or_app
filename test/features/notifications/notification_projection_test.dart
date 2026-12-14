import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/notifications/models/notification_configuration.dart';
import 'package:or_app/features/notifications/services/notification_projection.dart';

int tokyoWallTime(String date, String time, String zone) {
  expect(zone, 'Asia/Tokyo');
  return DateTime.parse('${date}T$time:00+09:00').millisecondsSinceEpoch;
}

void main() {
  const timed = NotificationSourceOccurrence(
    entityType: 'schedule',
    entityId: 'series@2026-10-08',
    localDate: '2026-10-08',
    allDay: false,
    startTime: '09:00',
    endTime: '10:30',
    timeZone: 'Asia/Tokyo',
    offsetsMinutes: [0, 15, 60, 60],
    title: '診察',
  );

  test('Tokyo midnight and noon project twelve hours apart at year end', () {
    final values = const NotificationProjectionPlanner(tokyoWallTime).project(
      [
        for (final (id, type, time) in [
          ('night', 'reminder', '00:15'),
          ('noon', 'schedule', '12:15'),
          ('last', 'schedule', '23:59'),
        ])
          NotificationSourceOccurrence(
            entityType: type,
            entityId: id,
            localDate: '2027-01-01',
            allDay: false,
            startTime: time,
            endTime: type == 'schedule' ? '00:15' : null,
            timeZone: 'Asia/Tokyo',
            offsetsMinutes: [0],
            title: id,
          ),
      ],
      privacyMode: NotificationPrivacyMode.titleVisible,
      now: DateTime.utc(2026, 12, 31),
    );
    expect(values.map((event) => event.toJson()['triggerAt']), [
      '2026-12-31T15:15:00.000Z',
      '2027-01-01T03:15:00.000Z',
      '2027-01-01T14:59:00.000Z',
    ]);
  });

  test('point events keep original time and omit a missing end', () {
    final values = const NotificationProjectionPlanner(tokyoWallTime).project(
      [
        for (final (type, title, offset) in [
          ('reminder', 'Deposit fixture', 5),
          ('schedule', 'Collection fixture', 10),
        ])
          NotificationSourceOccurrence(
            entityType: type,
            entityId: type,
            localDate: '2026-12-15',
            allDay: false,
            startTime: '8:00',
            timeZone: 'Asia/Tokyo',
            offsetsMinutes: [offset],
            title: title,
          ),
      ],
      privacyMode: NotificationPrivacyMode.titleVisible,
      now: DateTime.utc(2026, 12, 14),
    );
    expect(values.map((row) => row.triggerAt), [
      DateTime.utc(2026, 12, 14, 22, 50),
      DateTime.utc(2026, 12, 14, 22, 55),
    ]);
    for (final row in values) {
      expect(row.toJson(), containsPair('startTime', '08:00'));
      expect(row.toJson(), isNot(contains('endTime')));
      expect(row.toJson(), isNot(contains('endDate')));
    }
  });

  test('timed projections use start time and deduplicate offsets', () {
    final values = const NotificationProjectionPlanner(tokyoWallTime).project(
      [timed],
      privacyMode: NotificationPrivacyMode.titleVisible,
      now: DateTime.utc(2026, 10, 1),
    );

    expect(values, hasLength(3));
    expect(values.first.triggerAt, DateTime.utc(2026, 10, 7, 23));
    expect(values.last.triggerAt, DateTime.utc(2026, 10, 8));
    expect(values.last.title, '診察');
    expect(values.last.toJson(), containsPair('startTime', '09:00'));
    expect(values.last.toJson(), containsPair('endTime', '10:30'));
  });

  test('JST 08:00 and each offset retain their own UTC trigger instant', () {
    const occurrence = NotificationSourceOccurrence(
      entityType: 'reminder',
      entityId: 'morning-reminder',
      localDate: '2026-10-22',
      allDay: false,
      startTime: '08:00',
      timeZone: 'Asia/Tokyo',
      offsetsMinutes: [0, 15],
      title: 'morning',
    );
    final values = const NotificationProjectionPlanner(tokyoWallTime).project(
      [occurrence],
      privacyMode: NotificationPrivacyMode.titleVisible,
      now: DateTime.utc(2026, 10, 1),
    );

    expect(values.map((value) => value.triggerAt), [
      DateTime.utc(2026, 10, 21, 22, 45),
      DateTime.utc(2026, 10, 21, 23),
    ]);
  });

  test(
    'planner preserves UTC instants supplied by a DST-aware wall-time bridge',
    () {
      int dstWallTime(String date, String time, String zone) {
        expect(zone, 'America/New_York');
        final offset = date == '2026-03-08' ? '-04:00' : '-05:00';
        return DateTime.parse('${date}T$time:00$offset').millisecondsSinceEpoch;
      }

      final planner = NotificationProjectionPlanner(dstWallTime);
      final values = planner.project(
        const [
          NotificationSourceOccurrence(
            entityType: 'schedule',
            entityId: 'dst-spring',
            localDate: '2026-03-08',
            allDay: false,
            startTime: '09:00',
            timeZone: 'America/New_York',
            offsetsMinutes: [0],
            title: 'spring',
          ),
          NotificationSourceOccurrence(
            entityType: 'schedule',
            entityId: 'dst-fall',
            localDate: '2026-11-01',
            allDay: false,
            startTime: '09:00',
            timeZone: 'America/New_York',
            offsetsMinutes: [0],
            title: 'fall',
          ),
        ],
        privacyMode: NotificationPrivacyMode.contentHidden,
        now: DateTime.utc(2026, 1, 1),
      );

      expect(values.map((value) => value.triggerAt), [
        DateTime.utc(2026, 3, 8, 13),
        DateTime.utc(2026, 11, 1, 14),
      ]);
    },
  );

  test('all-day authority is pinned local midnight', () {
    final values = const NotificationProjectionPlanner(tokyoWallTime).project(
      [
        const NotificationSourceOccurrence(
          entityType: 'reminder',
          entityId: 'daily@2026-10-08',
          localDate: '2026-10-08',
          allDay: true,
          startTime: '19:30',
          timeZone: 'Asia/Tokyo',
          offsetsMinutes: [0],
          title: 'ignored time',
        ),
      ],
      privacyMode: NotificationPrivacyMode.contentHidden,
      now: DateTime.utc(2026, 10, 1),
    );

    expect(values.single.triggerAt, DateTime.utc(2026, 10, 7, 15));
    expect(values.single.title, isNull);
    expect(values.single.toJson(), isNot(contains('title')));
    expect(values.single.toJson(), isNot(contains('allDay')));
    expect(values.single.toJson(), isNot(contains('startTime')));
  });

  test('past projections are cancelled by omission during reconciliation', () {
    final values = const NotificationProjectionPlanner(tokyoWallTime).project(
      [timed],
      privacyMode: NotificationPrivacyMode.titleVisible,
      now: DateTime.utc(2026, 10, 9),
    );
    expect(values, isEmpty);
  });

  test('reminder time edit keeps identity and replaces its trigger', () {
    const planner = NotificationProjectionPlanner(tokyoWallTime);
    final before = planner.project(
      [
        _reminder(time: '09:15', offsets: const [5]),
      ],
      privacyMode: NotificationPrivacyMode.titleVisible,
      now: DateTime.utc(2026, 10, 1),
    );
    final after = planner.project(
      [
        _reminder(time: '09:30', offsets: const [5]),
      ],
      privacyMode: NotificationPrivacyMode.titleVisible,
      now: DateTime.utc(2026, 10, 1),
    );

    expect(after.single.id, before.single.id);
    expect(before.single.triggerAt, DateTime.utc(2026, 10, 8, 0, 10));
    expect(after.single.triggerAt, DateTime.utc(2026, 10, 8, 0, 25));
  });

  test('date and offset edits omit every stale reminder projection', () {
    const planner = NotificationProjectionPlanner(tokyoWallTime);
    final before = planner.project(
      [
        _reminder(time: '09:15', offsets: const [5, 10]),
      ],
      privacyMode: NotificationPrivacyMode.titleVisible,
      now: DateTime.utc(2026, 10, 1),
    );
    final afterDate = planner.project(
      [
        _reminder(
          localDate: '2026-10-09',
          time: '09:15',
          offsets: const [5, 10],
        ),
      ],
      privacyMode: NotificationPrivacyMode.titleVisible,
      now: DateTime.utc(2026, 10, 1),
    );
    final afterOffsets = planner.project(
      [
        _reminder(time: '09:15', offsets: const [5, 15]),
      ],
      privacyMode: NotificationPrivacyMode.titleVisible,
      now: DateTime.utc(2026, 10, 1),
    );

    expect(
      before
          .map((value) => value.id)
          .toSet()
          .intersection(afterDate.map((value) => value.id).toSet()),
      isEmpty,
    );
    expect(
      afterOffsets.map((value) => value.id),
      contains(
        '${before.first.entityType}:${before.first.entityId}@2026-10-08:5',
      ),
    );
    expect(
      afterOffsets.map((value) => value.id),
      isNot(
        contains(
          '${before.first.entityType}:${before.first.entityId}@2026-10-08:10',
        ),
      ),
    );
    expect(afterOffsets, hasLength(2));
  });

  test('privacy mode cannot change reminder projection identity', () {
    const planner = NotificationProjectionPlanner(tokyoWallTime);
    final visible = planner.project(
      [
        _reminder(time: '09:15', offsets: const [5, 10, 10]),
      ],
      privacyMode: NotificationPrivacyMode.titleVisible,
      now: DateTime.utc(2026, 10, 1),
    );
    final hidden = planner.project(
      [
        _reminder(time: '09:15', offsets: const [5, 10, 10]),
      ],
      privacyMode: NotificationPrivacyMode.contentHidden,
      now: DateTime.utc(2026, 10, 1),
    );

    expect(hidden.map((value) => value.id), visible.map((value) => value.id));
    expect(
      hidden.map((value) => value.triggerAt),
      visible.map((value) => value.triggerAt),
    );
    expect(visible.every((value) => value.title == 'テスト'), isTrue);
    expect(hidden.every((value) => value.title == null), isTrue);
    expect(hidden, hasLength(2));
  });

  test('reminder projection reconciliation input is idempotent', () {
    const planner = NotificationProjectionPlanner(tokyoWallTime);
    final occurrence = _reminder(time: '09:30', offsets: const [5, 15, 30]);
    final first = planner
        .project(
          [occurrence],
          privacyMode: NotificationPrivacyMode.titleVisible,
          now: DateTime.utc(2026, 10, 1),
        )
        .map((value) => value.toJson())
        .toList();
    final second = planner
        .project(
          [occurrence],
          privacyMode: NotificationPrivacyMode.titleVisible,
          now: DateTime.utc(2026, 10, 1),
        )
        .map((value) => value.toJson())
        .toList();

    expect(second, first);
  });

  test(
    'display metadata uses event wall time rather than an early trigger',
    () {
      const occurrence = NotificationSourceOccurrence(
        entityType: 'schedule',
        entityId: 'overnight',
        localDate: '2026-10-22',
        allDay: false,
        startTime: '10:00',
        endTime: '00:30',
        endDate: '2026-10-23',
        timeZone: 'Asia/Tokyo',
        offsetsMinutes: [60],
        title: 'トレーニング',
      );
      final projection = const NotificationProjectionPlanner(tokyoWallTime)
          .project(
            [occurrence],
            privacyMode: NotificationPrivacyMode.titleVisible,
            now: DateTime.utc(2026, 10, 1),
          )
          .single;

      expect(projection.triggerAt, DateTime.utc(2026, 10, 22));
      expect(projection.toJson(), containsPair('startTime', '10:00'));
      expect(projection.toJson(), containsPair('endTime', '00:30'));
      expect(projection.toJson(), containsPair('endDate', '2026-10-23'));
    },
  );

  test(
    'legacy time-less visible projection does not invent display metadata',
    () {
      const occurrence = NotificationSourceOccurrence(
        entityType: 'reminder',
        entityId: 'legacy',
        localDate: '2026-10-22',
        allDay: true,
        startTime: null,
        timeZone: 'Asia/Tokyo',
        offsetsMinutes: [0],
        title: '薬を飲む',
      );
      final projection = const NotificationProjectionPlanner(tokyoWallTime)
          .project(
            [occurrence],
            privacyMode: NotificationPrivacyMode.titleVisible,
            now: DateTime.utc(2026, 10, 1),
          )
          .single;
      expect(projection.toJson(), containsPair('allDay', true));
      expect(projection.toJson(), isNot(contains('startTime')));
    },
  );
}

NotificationSourceOccurrence _reminder({
  String localDate = '2026-10-08',
  required String time,
  required List<int> offsets,
  String? endTime,
}) => NotificationSourceOccurrence(
  entityType: 'reminder',
  entityId: 'reminder-id@$localDate',
  localDate: localDate,
  allDay: false,
  startTime: time,
  endTime: endTime,
  timeZone: 'Asia/Tokyo',
  offsetsMinutes: offsets,
  title: 'テスト',
);
