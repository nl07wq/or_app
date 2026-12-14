import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/operation_date/services/japanese_holiday_reference_service.dart';
import 'package:or_app/features/reminders/models/reminder_definition.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/schedule/models/schedule_record.dart';
import 'package:or_app/features/themes/base_camp/base_camp_retro_theme.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_command_events.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_expanded_command.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_expanded_terminal.dart';

import '../../../repositories/indexed_db/fake_indexed_db_database.dart';

const intent =
    '作戦開始。安全を確保し、予定を確認してから作業する。👨‍👩‍👧‍👦\n'
    '現場の状況を優先する。変更がある場合は記録し、終了後に確認する。';
const events = [
  CommandEvent(
    id: 'work',
    title: '勤務',
    kind: CommandEventKind.work,
    start: 660,
    end: 1080,
  ),
  CommandEvent(
    id: 'night',
    title: '夜間勤務・日付をまたぐ予定',
    kind: CommandEventKind.work,
    start: 1320,
    end: 1560,
  ),
  CommandEvent(
    id: 'overlap',
    title: '重複する稼働枠',
    kind: CommandEventKind.work,
    start: 900,
    end: 1020,
  ),
  CommandEvent(
    id: 'point',
    title: '可燃ごみ収集日',
    kind: CommandEventKind.schedule,
    start: 480,
  ),
  CommandEvent(
    id: 'reminder',
    title: 'コピー機売上入金',
    kind: CommandEventKind.reminder,
    start: 1200,
  ),
  CommandEvent(
    id: 'untimed',
    title: '時刻未指定の予定',
    kind: CommandEventKind.schedule,
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final (name, file) in [
      (baseCampPixelFontFamily, 'PressStart2P-Regular.ttf'),
      (baseCampJapaneseFontFallback, 'DotGothic16-Regular.ttf'),
      ('MPlus1Code', 'MPLUS1Code-wght.ttf'),
    ]) {
      final data = File('assets/fonts/$file').readAsBytesSync();
      await (FontLoader(
        name,
      )..addFont(Future.value(ByteData.sublistView(data)))).load();
    }
  });

  test('JST hours, exact gauge counts and midnight/date rollover', () {
    for (final (utc, hour, minute, second, day) in [
      ('2026-12-14T15:00:00Z', 0, 0, 0, 15),
      ('2026-12-15T02:59:59Z', 11, 59, 59, 15),
      ('2026-12-15T03:00:00Z', 12, 0, 0, 15),
      ('2026-12-15T05:38:55Z', 14, 38, 55, 15),
      ('2026-12-15T05:39:00Z', 14, 39, 0, 15),
      ('2026-12-15T14:59:59Z', 23, 59, 59, 15),
      ('2026-12-15T15:00:00Z', 0, 0, 0, 16),
    ]) {
      final civil = commandTokyoNow(DateTime.parse(utc));
      expect(
        (civil.hour, civil.minute, civil.second, civil.day),
        (hour, minute, second, day),
      );
      expect(commandLitSeconds(second, 1), second);
      expect(commandLitSeconds(second, .5), second ~/ 2);
    }
  });

  test('official holidays take precedence over weekend colors', () async {
    final service = JapaneseHolidayReferenceService.instance;
    final snapshot = (await service.load()).snapshot!;
    for (final (date, color) in [
      ('2026-12-15', 'normal'),
      ('2026-12-19', 'blue'),
      ('2026-12-20', 'red'),
      ('2026-12-14', 'normal'),
      ('2026-11-23', 'red'),
      ('2027-03-22', 'red'),
      ('2026-09-22', 'red'),
      ('2027-01-01', 'red'),
      ('2030-01-01', 'normal'),
    ]) {
      for (final palette in [
        BaseCampInstrumentPalette.light,
        BaseCampInstrumentPalette.dark,
      ]) {
        final dark = palette == BaseCampInstrumentPalette.dark;
        final expected = switch (color) {
          'red' => dark ? const Color(0xfff07878) : const Color(0xffa52d32),
          'blue' => dark ? const Color(0xff78acf0) : const Color(0xff315d9c),
          _ => palette.ink,
        };
        expect(
          commandWeekdayColor(
            DateTime.parse(date),
            snapshot.classify(date),
            palette,
          ),
          expected,
        );
      }
    }
    expect(
      commandWeekdayColor(
        DateTime(2000, 1, 1),
        JapaneseHolidayMatch.holiday,
        BaseCampInstrumentPalette.light,
      ),
      const Color(0xffa52d32),
    );
    expect(snapshot.classify('2030-01-01'), JapaneseHolidayMatch.unavailable);
  });

  test('interval clipping, markers, packing, and union work coverage', () {
    expect(commandTimeX(0), 43);
    expect(commandTimeX(360), 111.5);
    expect(commandTimeX(720), 180);
    expect(commandTimeX(1080), 248.5);
    expect(commandTimeX(1440), 317);
    final next = CommandEvent.fromSchedule(
      record('night', '2026-12-15', '22:00', '02:00', endDate: '2026-12-16'),
      DateTime(2026, 12, 16),
    )!;
    expect((next.start, next.end), (-120, 120));
    expect(next.fullInterval, '22:00 −1d–02:00');
    final first = CommandEvent.fromSchedule(
      record('night', '2026-12-15', '22:00', '02:00', endDate: '2026-12-16'),
      DateTime(2026, 12, 15),
    )!;
    expect(first.fullInterval, '22:00–26:00');
    final legacy = CommandEvent.fromSchedule(
      record('extended', '2026-12-15', '15:00', '24:00'),
      DateTime(2026, 12, 15),
    )!;
    expect((legacy.start, legacy.end), (900, 1440));
    final grid = CommandGrid([
      ...events,
      const CommandEvent(
        id: 'point2',
        title: '同時',
        kind: CommandEventKind.schedule,
        start: 480,
      ),
    ]);
    expect(grid.workMinutes, 540);
    expect(grid.laneCount, 5);
    expect(
      grid.placements
          .where((p) => p.event.start == 480)
          .map((p) => p.lane)
          .toSet(),
      hasLength(2),
    );
  });

  test(
    'repository projection uses originals, recurrence exceptions, and overnight carry-in',
    () async {
      final repo = AppRepositoryContainer.indexedDb(FakeIndexedDbDatabase());
      await repo.schedules.save(
        record('night', '2026-12-14', '22:00', '02:00', endDate: '2026-12-15'),
      );
      await repo.schedules.save(
        record('point', '2026-12-15', '08:00', null, offsets: [10, 30]),
      );
      await repo.schedules.save(
        record(
          'series',
          '2026-12-13',
          '12:00',
          null,
          repeat: ReminderRecurrence.daily,
        ),
      );
      await repo.schedules.save(
        record(
          'series@2026-12-15',
          '2026-12-15',
          '13:00',
          null,
          series: 'series',
          occurrence: '2026-12-15',
        ),
      );
      await repo.schedules.save(
        record(
          'series@2026-12-16',
          '2026-12-16',
          '12:00',
          null,
          series: 'series',
          occurrence: '2026-12-16',
          excluded: true,
        ),
      );
      for (final active in [true, false]) {
        await repo.reminders.saveDefinition(
          ReminderDefinition(
            id: active ? 'reminder-test' : 'disabled-reminder',
            title: active ? 'Original reminder' : 'Disabled',
            startDate: '2026-12-15',
            allDay: false,
            time: '20:00',
            recurrence: ReminderRecurrence.none,
            active: active,
            notificationOffsetsMinutes: [5, 10],
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        );
      }
      final result = await loadCommandEvents(
        '2026-12-15',
        repo.schedules,
        repo.reminders,
      );
      expect(result.map((e) => (e.id, e.start, e.end)), [
        ('night', -120, 120),
        ('point', 480, null),
        ('series@2026-12-15', 780, null),
        ('reminder:reminder-test@2026-12-15', 1200, null),
      ]);
      expect(
        await loadCommandEvents('2026-12-16', repo.schedules, repo.reminders),
        isEmpty,
      );
      expect((await repo.schedules.findAll()).length, 5);
    },
  );

  testWidgets(
    'clock and animation sample actual seconds and survive INV without restarting',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final f = Fixture();
      await tester.pumpWidget(f.show());
      await tester.pump();
      final clock = find.byKey(const ValueKey('base-camp-command-clock'));
      CommandClockPainter read() =>
          tester.widget<CustomPaint>(clock).painter! as CommandClockPainter;
      expect(read().date, DateTime(2026, 12, 15));
      expect(read().time.value.hour, 14);
      expect(read().lit, 0);
      await tester.pump(const Duration(milliseconds: 200));
      expect(read().lit, 27);
      await tester.pumpWidget(f.show(negative: true));
      expect(read().lit, 27);
      await tester.pump(const Duration(milliseconds: 200));
      expect(read().lit, 55);
      f.now = DateTime.parse('2026-12-15T05:39:00Z');
      await tester.pump(const Duration(milliseconds: 600));
      expect((read().time.value.minute, read().lit), (39, 0));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      f.now = DateTime.parse('2026-12-15T14:59:59Z');
      await tester.pump(const Duration(seconds: 2));
      expect(read().time.value.minute, 39);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect((read().time.value.hour, read().lit), (23, 59));
      expect(find.bySemanticsLabel(intent), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'short screen scrolls and renders every event and all of the commander intent',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 420));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final f = Fixture();
      await tester.pumpWidget(
        f.show(
          reduced: true,
          items: [
            ...events,
            const CommandEvent(
              id: 'day',
              title: '終日の予定',
              kind: CommandEventKind.schedule,
              allDay: true,
            ),
            for (var i = 0; i < 12; i++)
              CommandEvent(
                id: '$i',
                title: '予定 $i',
                kind: CommandEventKind.reminder,
                start: 420,
              ),
          ],
        ),
      );
      expect(
        tester.getSize(find.byTooltip('Shrink command schedule')),
        const Size(44, 44),
      );
      expect(find.text('終日の予定'), findsOneWidget);
      expect(find.text('予定 11'), findsOneWidget);
      final nav = find.text('COMMAND CENTER');
      await tester.ensureVisible(nav);
      await tester.tap(nav);
      expect(f.opened, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('bold Japanese intent fits in both palettes at 390px', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const content = '$intent\nOPS 2026：チェックリストを確認する。最終行。';
    final fixture = Fixture();
    for (final inverted in [false, true]) {
      await tester.pumpWidget(
        fixture.show(negative: inverted, commanderIntent: content),
      );
      final finder = find.byKey(
        const ValueKey('base-camp-commander-intent-body'),
      );
      final paragraph = tester.widget<RichText>(finder);
      final body = paragraph.text as TextSpan;
      expect(body.toPlainText(), content);
      expect(body.style!.fontFamily, baseCampPixelFontFamily);
      final runs = body.children!.cast<TextSpan>();
      expect(
        runs.singleWhere((run) => run.text!.contains('OPS 2026')).style,
        isNull,
      );
      for (final value in ['作戦', 'から', 'チェックリスト']) {
        final style = runs
            .firstWhere((run) => run.text!.contains(value))
            .style!;
        expect(style.fontFamily, 'MPlus1Code');
        expect(style.fontWeight, FontWeight.w700);
        expect(style.fontVariations, [const ui.FontVariation('wght', 700)]);
      }
      final size = tester.getSize(finder);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getSize(finder), size);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.ensureVisible(finder);
      final rendered = tester.renderObject<RenderParagraph>(finder);
      final boxes = rendered.getBoxesForSelection(
        const TextSelection(
          baseOffset: content.length - 4,
          extentOffset: content.length,
        ),
      );
      expect(boxes, isNotEmpty);
      for (final box in boxes) {
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(size.width));
        expect(box.bottom, lessThanOrEqualTo(size.height));
      }
      final folder = Platform.environment['OR_APP_COMMAND_INTENT_FRAMES'];
      if (folder != null) {
        await capture(
          tester,
          fixture.key,
          '$folder/intent-${inverted ? 'inv' : 'normal'}.png',
        );
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('capture both palettes, 400ms and real timer at 55 through 00', (
    tester,
  ) async {
    final directory = Platform.environment['OR_APP_COMMAND_FRAMES'];
    if (directory == null) return;
    await tester.binding.setSurfaceSize(const Size(390, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final f = Fixture();
    for (final dark in [false, true]) {
      final name = dark ? 'dark' : 'light';
      f.now = DateTime.parse('2026-12-15T05:38:55Z');
      await tester.pumpWidget(f.show(negative: dark));
      await tester.pump();
      for (var i = 0; i <= 4; i++) {
        if (i > 0) await tester.pump(const Duration(milliseconds: 100));
        await capture(tester, f.key, '$directory/$name-${i * 100}.png');
      }
      for (var i = 55; i <= 60; i++) {
        f.now = DateTime.utc(2026, 12, 15, 5, 38, i);
        await tester.pump(const Duration(seconds: 1));
        await capture(tester, f.key, '$directory/$name-seconds-${i % 60}.png');
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}

ScheduleRecord record(
  String id,
  String date,
  String start,
  String? end, {
  String? endDate,
  List<int> offsets = const [],
  ReminderRecurrence repeat = ReminderRecurrence.none,
  String? series,
  String? occurrence,
  bool excluded = false,
}) => ScheduleRecord(
  id: id,
  localDate: date,
  type: id == 'night' ? ScheduleType.work : ScheduleType.other,
  title: id,
  startTime: start,
  endTime: end,
  endDate: endDate,
  notificationOffsetsMinutes: offsets,
  recurrence: repeat,
  seriesId: series,
  occurrenceDate: occurrence,
  occurrenceExcluded: excluded,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

class Fixture {
  final key = GlobalKey();
  int opened = 0;
  DateTime now = DateTime.parse('2026-12-15T05:38:55Z');
  Widget show({
    bool negative = false,
    bool reduced = false,
    List<CommandEvent> items = events,
    String commanderIntent = intent,
  }) => MaterialApp(
    theme: BaseCampRetroTheme.apply(ThemeData.dark()),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: RepaintBoundary(
        key: key,
        child: Scaffold(
          backgroundColor: const Color(0xff11150f),
          appBar: AppBar(
            title: const Text('COMMAND TERMINAL'),
            toolbarHeight: 47,
          ),
          body: BaseCampExpandedCommand(
            date: '2026-12-15',
            events: items,
            intent: commanderIntent,
            holiday: JapaneseHolidayMatch.notHoliday,
            negative: negative,
            clock: () => now,
            onShrink: () {},
            onCalendar: () {},
            onCommand: () => opened++,
          ),
        ),
      ),
    ),
  );
}

Future<void> capture(WidgetTester tester, GlobalKey key, String path) async {
  final render =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await render.toImage();
    try {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      final file = File(path)..parent.createSync(recursive: true);
      file.writeAsBytesSync(bytes.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}
