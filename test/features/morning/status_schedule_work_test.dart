import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/work_type.dart';
import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/core/theme/app_theme.dart';
import 'package:or_app/core/widgets/presentation_capabilities.dart';
import 'package:or_app/core/widgets/operation_button.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';
import 'package:or_app/features/morning/morning_fact_page.dart';
import 'package:or_app/features/morning/widgets/work_card.dart';
import 'package:or_app/features/reminders/models/reminder_definition.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/schedule/models/schedule_record.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';
import '../operation_date/operation_date_test_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _DelayedDatabase database;
  late AppRepositoryContainer repositories;

  setUpAll(() async {
    if (const String.fromEnvironment('STATUS_SCHEDULE_CAPTURE_DIR').isEmpty) {
      return;
    }
    const fonts = {
      'MPlus1Code': 'assets/fonts/MPLUS1Code-wght.ttf',
      'ShareTechMono': 'assets/fonts/ShareTechMono-Regular.ttf',
      'PressStart2P': 'assets/fonts/PressStart2P-Regular.ttf',
      'DotGothic16': 'assets/fonts/DotGothic16-Regular.ttf',
      'MaterialIcons': 'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
    };
    for (final entry in fonts.entries) {
      final loader = FontLoader(entry.key)
        ..addFont(File(entry.value).readAsBytes().then(ByteData.sublistView));
      await loader.load();
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    database = _DelayedDatabase();
    seedOperationState(database, '2026-08-15');
    repositories = AppRepositoryContainer.indexedDb(database);
    AppRepositoryRegistry.beginStartup(
      controller: AppInitializationController()..markReady(),
    );
    AppRepositoryRegistry.install(repositories);
  });
  tearDown(AppRepositoryRegistry.resetForTesting);

  for (final mode in AppPresentationTheme.values) {
    testWidgets('${mode.name} fills and saves a recurring shift', (
      tester,
    ) async {
      await repositories.schedules.save(
        _shift('series', '2026-08-01', weekly: true),
      );
      expect(
        await repositories.schedules.findWorkForDate('2026-08-15'),
        isNull,
      );
      await _open(tester, mode: mode);
      _expectWork(tester, WorkType.work, '09:15', '17:45', '00:45');
      expect(await repositories.status.findByLocalDate('2026-08-15'), isNull);
      await _revealWork(tester);
      await _capture(tester, '${mode.name}-working');
      final save = find.text('SAVE STATUS');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      final record = await repositories.status.findByLocalDate('2026-08-15');
      expect(record?.workStart, '09:15');
      expect(record?.workEnd, '17:45');
      expect(record?.workBreak, '00:45');
      expect(record?.workHours, 7.75);
      await tester.tap(
        find.text(mode == AppPresentationTheme.baseCamp ? 'CANCEL' : 'NO'),
      );
      await tester.pumpAndSettle();

      await repositories.schedules.save(
        _shift('override', '2026-08-15', holiday: true, seriesId: 'series'),
      );
      await _open(
        tester,
        mode: mode,
        existing: MorningFactPage(data: record),
      );
      _expectWork(tester, WorkType.work, '09:15', '17:45', '00:45');
      expect(
        await repositories.status.findByLocalDate('2026-08-15'),
        isNotNull,
      );
    });

    testWidgets('${mode.name} fills an explicit holiday and saves it', (
      tester,
    ) async {
      await repositories.schedules.save(
        _shift('holiday', '2026-08-15', holiday: true),
      );
      await _open(tester, mode: mode);
      _expectWork(tester, WorkType.holiday, '', '', '');
      await _revealWork(tester);
      expect(
        find.byKey(const ValueKey('work-start-orbital-picker')),
        findsNothing,
      );
      await _capture(tester, '${mode.name}-holiday');
      expect(await repositories.status.findByLocalDate('2026-08-15'), isNull);
      await tester.ensureVisible(find.text('SAVE STATUS'));
      await tester.tap(find.text('SAVE STATUS'));
      await tester.pumpAndSettle();
      final record = await repositories.status.findByLocalDate('2026-08-15');
      expect(record?.workType, WorkType.holiday);
      expect(record?.workStart, '');
      expect(record?.workHours, 0);
      await tester.tap(
        find.text(mode == AppPresentationTheme.baseCamp ? 'CANCEL' : 'NO'),
      );
      await tester.pumpAndSettle();
    });
  }

  testWidgets(
    'date changes replace candidates, retain manual values and reject stale reads',
    (tester) async {
      await repositories.schedules.save(_shift('today', '2026-08-15'));
      await repositories.schedules.save(_shift('other', '2026-08-16'));
      await repositories.schedules.save(
        _shift('other', '2026-08-16', start: '12:05'),
      );
      final lateRead = Completer<void>();
      database.nextScheduleRead = lateRead;
      await _open(tester);
      _expectWork(tester, WorkType.work, '', '', '');
      final plus = find.byKey(const ValueKey('work-break-plus'));
      await tester.ensureVisible(plus);
      await tester.tap(plus);
      await tester.pump();
      await _pickDay(tester, 16);
      _expectWork(tester, WorkType.work, '12:05', '17:45', '0:15');
      lateRead.complete();
      await tester.pumpAndSettle();
      _expectWork(tester, WorkType.work, '12:05', '17:45', '0:15');
      await _pickDay(tester, 17);
      _expectWork(tester, WorkType.work, '', '', '0:15');
      expect(await repositories.status.findByLocalDate('2026-08-16'), isNull);
    },
  );

  testWidgets(
    'an edited or excluded recurrence uses the same result as Calendar',
    (tester) async {
      await repositories.schedules.save(
        _shift('series', '2026-08-01', weekly: true),
      );
      await repositories.schedules.save(
        _shift('exclude', '2026-08-15', seriesId: 'series', excluded: true),
      );
      await repositories.schedules.save(
        _shift('override', '2026-08-22', seriesId: 'series', start: '11:35'),
      );
      await _open(tester);
      _expectWork(tester, WorkType.work, '', '', '');
      await _pickDay(tester, 22);
      _expectWork(tester, WorkType.work, '11:35', '17:45', '00:45');
    },
  );

  testWidgets('a selected non-current date owns the explicit save', (
    tester,
  ) async {
    await repositories.schedules.save(_shift('other', '2026-08-16'));
    await _open(tester);
    _expectWork(tester, WorkType.work, '', '', '');
    await _pickDay(tester, 16);
    _expectWork(tester, WorkType.work, '09:15', '17:45', '00:45');
    expect(await repositories.status.findByLocalDate('2026-08-16'), isNull);
    await tester.ensureVisible(find.text('SAVE STATUS'));
    await tester.tap(find.text('SAVE STATUS'));
    await tester.pumpAndSettle();
    expect(await repositories.status.findByLocalDate('2026-08-15'), isNull);
    final record = await repositories.status.findByLocalDate('2026-08-16');
    expect(record?.workStart, '09:15');
    expect(record?.workBreak, '00:45');
    expect(find.text('DAILY BRIEF'), findsNothing);
    await _open(tester);
    await _pickDay(tester, 16);
    _expectWork(tester, WorkType.work, '', '', '');
    final save = find.ancestor(
      of: find.text('SAVE STATUS'),
      matching: find.byType(OperationButton),
    );
    expect(tester.widget<OperationButton>(save).onPressed, isNull);
    expect(
      (await repositories.status.findByLocalDate('2026-08-16'))?.workStart,
      '09:15',
    );
  });

  testWidgets('a late shift cannot overwrite the manual work type or break', (
    tester,
  ) async {
    await repositories.schedules.save(_shift('today', '2026-08-15'));
    final read = Completer<void>();
    database.nextScheduleRead = read;
    await _open(tester);
    final plus = find.byKey(const ValueKey('work-break-plus'));
    await tester.ensureVisible(plus);
    await tester.tap(plus);
    await tester.pump();
    final holiday = find.text('公休日');
    await tester.ensureVisible(holiday);
    await tester.tap(holiday);
    await tester.pump();
    read.complete();
    await tester.pumpAndSettle();
    _expectWork(tester, WorkType.holiday, '09:15', '17:45', '0:15');
  });
}

Future<void> _open(
  WidgetTester tester, {
  AppPresentationTheme mode = AppPresentationTheme.classic,
  MorningFactPage? existing,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final page = existing ?? const MorningFactPage();
  await tester.pumpWidget(
    MaterialApp(
      key: ValueKey(existing),
      theme: StandardTheme.theme,
      builder: (context, child) => PresentationCapabilities(
        decorativeEffects: mode.decorativeEffects,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
      ),
      home: RepaintBoundary(
        key: const ValueKey('status-schedule-capture'),
        child: mode == AppPresentationTheme.baseCamp
            ? BaseCampScreenEntry(screen: BaseCampScreen.morning, child: page)
            : page,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pickDay(WidgetTester tester, int day) async {
  final date = find.byKey(const ValueKey('status-operation-date'));
  final scroll = find
      .descendant(
        of: find.byType(SingleChildScrollView).first,
        matching: find.byType(Scrollable),
      )
      .first;
  tester.state<ScrollableState>(scroll).position.jumpTo(0);
  await tester.pump();
  await tester.tap(date);
  await tester.pumpAndSettle();
  await tester.tap(find.text('$day'));
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

void _expectWork(
  WidgetTester tester,
  WorkType type,
  String start,
  String end,
  String rest,
) {
  final work = tester.widget<WorkCard>(find.byType(WorkCard));
  expect(work.workType, type);
  expect(work.startController.text, start);
  expect(work.endController.text, end);
  expect(work.breakController.text, rest);
}

Future<void> _revealWork(WidgetTester tester) async {
  await tester.ensureVisible(find.byType(WorkCard));
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String filename) async {
  const output = String.fromEnvironment('STATUS_SCHEDULE_CAPTURE_DIR');
  if (output.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('status-schedule-capture')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    image.dispose();
    await File(
      '$output/$filename.png',
    ).writeAsBytes(bytes.buffer.asUint8List());
  });
}

ScheduleRecord _shift(
  String id,
  String date, {
  String start = '09:15',
  bool weekly = false,
  bool holiday = false,
  bool excluded = false,
  String? seriesId,
}) {
  final now = DateTime.utc(2026, 8, 1);
  return ScheduleRecord(
    id: id,
    localDate: date,
    title: holiday ? '公休日' : 'Work',
    type: ScheduleType.work,
    allDay: holiday,
    startTime: holiday ? null : start,
    endTime: holiday ? null : '17:45',
    breakDuration: holiday ? null : '00:45',
    recurrence: weekly ? ReminderRecurrence.weekly : ReminderRecurrence.none,
    seriesId: seriesId,
    occurrenceDate: seriesId == null ? null : date,
    occurrenceExcluded: excluded,
    createdAt: now,
    updatedAt: now,
  );
}

class _DelayedDatabase extends FakeIndexedDbDatabase {
  Completer<void>? nextScheduleRead;

  @override
  Future<List<Map<String, Object?>>> findAll(String storeName) async {
    if (storeName == IndexedDbStoreNames.scheduleRecords) {
      final pending = nextScheduleRead;
      nextScheduleRead = null;
      await pending?.future;
    }
    return super.findAll(storeName);
  }
}
