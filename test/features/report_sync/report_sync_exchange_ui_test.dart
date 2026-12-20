import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/food_item.dart';
import 'package:or_app/core/models/meal_data.dart';
import 'package:or_app/core/services/daily_log_confirmation_validation.dart';
import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/core/theme/app_colors.dart';
import 'package:or_app/core/theme/app_theme.dart';
import 'package:or_app/core/services/touch_ripple_audio.dart';
import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/core/widgets/operation_button.dart';
import 'package:or_app/core/widgets/presentation_capabilities.dart';
import 'package:or_app/features/import_export/services/backup_file_gateway.dart';
import 'package:or_app/features/operation_sync/models/operation_sync_history.dart';
import 'package:or_app/features/operation_sync/services/historical_training_workflow.dart';
import 'package:or_app/features/report_sync/models/report_sync_envelope.dart';
import 'package:or_app/features/report_sync/models/formal_record_change.dart';
import 'package:or_app/features/report_sync/models/report_sync_history.dart';
import 'package:or_app/features/report_sync/models/report_sync_issue.dart';
import 'package:or_app/features/report_sync/models/status_report_sync_source.dart';
import 'package:or_app/features/report_sync/pages/report_sync_exchange_page.dart';
import 'package:or_app/features/report_sync/services/report_sync_canonical_service.dart';
import 'package:or_app/features/report_sync/services/report_sync_clipboard_gateway.dart';
import 'package:or_app/features/report_sync/services/report_sync_codec.dart';
import 'package:or_app/features/report_sync/services/report_sync_exchange_gateway.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_data_link.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_console.dart';
import 'package:or_app/features/system/widgets/operation_sequence_overlay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (width, height) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('BASE CAMP food field supply sync at $width', (tester) async {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final gateway = _FakeExchangeGateway();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'DotGothic16'),
          builder: (_, child) => RepaintBoundary(
            key: const ValueKey('food-sync-capture'),
            child: child!,
          ),
          home: BaseCampScreenEntry(
            screen: BaseCampScreen.food,
            child: ReportSyncExchangePage(
              exchangeType: ReportSyncExchangeType.food,
              presentation: ReportSyncPresentationVariant.food,
              gateway: gateway,
              fileGateway: _FakeFileGateway(),
              clipboardWriter: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('FOOD REPORT SYNC'), findsOneWidget);
      expect(find.text('① 対象日を確認する'), findsNothing);
      const dir = String.fromEnvironment('FOOD_FIELD_CAPTURE_DIR');
      if (dir.isNotEmpty) {
        await tester.runAsync(() async {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('food-sync-capture')),
          );
          final image = await boundary.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('$dir/sync-${width.toInt()}.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.scrollUntilVisible(
        find.text('使い方'),
        350,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('使い方'), findsOneWidget);
      await tester.tap(find.text('使い方'));
      await tester.pumpAndSettle();
      expect(find.text('① 対象日を確認する'), findsOneWidget);
      await _validateOnly(tester);
      expect(find.text('PREVIEW'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  const output = String.fromEnvironment('CLASSIC_REPORT_CAPTURE_DIR');
  setUpAll(() async {
    if (output.isEmpty) return;
    for (final font in {
      'DotGothic16': 'assets/fonts/DotGothic16-Regular.ttf',
      'Arial': 'assets/fonts/MPLUS1Code-wght.ttf',
      'MPlus1Code': 'assets/fonts/MPLUS1Code-wght.ttf',
      'ShareTechMono': 'assets/fonts/ShareTechMono-Regular.ttf',
      'MaterialIcons': 'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
    }.entries) {
      final loader = FontLoader(font.key)
        ..addFont(File(font.value).readAsBytes().then(ByteData.sublistView));
      await loader.load();
    }
  });

  for (final type in [
    ReportSyncExchangeType.morningBrief,
    ReportSyncExchangeType.dailyDebrief,
  ]) {
    for (final immediate in [true, false]) {
      testWidgets(
        'CLASSIC ${type.name} settles directly, immediate=$immediate',
        (tester) async {
          final write = Completer<void>();
          final gateway = _FakeExchangeGateway(
            responseExchangeType: type,
            responseOverride: type == ReportSyncExchangeType.morningBrief
                ? _morningHolidayResponse()
                : null,
            applyGate: write.future,
          );
          if (immediate) write.complete();
          final clock = tester.binding.clock;
          DateTime? completionTime;
          DateTime? resultTime;
          gateway.onApplyCompleted = () => completionTime = clock.now();
          await tester.pumpWidget(
            MaterialApp(
              theme: StandardTheme.theme,
              builder: (_, child) => PresentationCapabilities(
                decorativeEffects: false,
                child: child!,
              ),
              home: RepaintBoundary(
                key: const ValueKey('classic-report-capture'),
                child: ReportSyncExchangePage(
                  exchangeType: type,
                  gateway: gateway,
                  fileGateway: _FakeFileGateway(),
                  clipboardWriter: (_) async {},
                  onApplied: () => resultTime = clock.now(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await _validateOnly(tester);
          final button = find.text(
            type == ReportSyncExchangeType.morningBrief
                ? 'IMPORT DAILY BRIEF'
                : 'IMPORT DAILY DEBRIEF',
          );
          await tester.scrollUntilVisible(
            button,
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.tap(button);
          await tester.pumpAndSettle();
          await tester.tap(find.text('CANCEL'));
          await tester.pumpAndSettle();
          expect(gateway.applyCalls, 0);
          await tester.scrollUntilVisible(
            button,
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.tap(button);
          await tester.pumpAndSettle();
          await tester.tap(find.text('CONFIRM IMPORT'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.byType(OperationSequenceOverlay), findsNothing);
          if (!immediate) {
            await tester.pump(const Duration(milliseconds: 800));
            await tester.scrollUntilVisible(
              button,
              180,
              scrollable: find.byType(Scrollable).first,
            );
            final applyAction = find.ancestor(
              of: button,
              matching: find.byType(OperationButton),
            );
            expect(
              tester.widget<OperationButton>(applyAction).onPressed,
              isNull,
            );
            expect(resultTime, isNull);
            expect(find.text('COMPLETE · READ-BACK VERIFIED'), findsNothing);
            write.complete();
            await tester.pump();
          }
          expect(gateway.applyCalls, 1);
          expect(completionTime, isNotNull);
          expect(resultTime, completionTime);
          tester
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position
              .jumpTo(0);
          await tester.pump();
          await tester.scrollUntilVisible(
            find.text('COMPLETE · READ-BACK VERIFIED'),
            180,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('COMPLETE · READ-BACK VERIFIED'), findsOneWidget);
          expect(find.byType(OperationSequenceOverlay), findsNothing);
          if (immediate && output.isNotEmpty) {
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('classic-report-capture')),
            );
            await tester.runAsync(() async {
              final image = await boundary.toImage();
              final bytes = (await image.toByteData(
                format: ui.ImageByteFormat.png,
              ))!;
              image.dispose();
              await File(
                '$output/classic-${type.name}-result.png',
              ).writeAsBytes(bytes.buffer.asUint8List());
            });
          }
        },
      );
    }
  }

  test('STATUS SOURCE visual states follow semantic preparation data', () {
    final colorScheme = StandardTheme.theme.colorScheme;
    final ready = ReportSyncRequestPreparation(
      statusSourceExport: _statusSourceExport(),
      statusLabel: 'READY',
    );
    const failure = ReportSyncRequestPreparation(
      statusSourceError: StatusReportSyncSourceException(
        code: 'statusSourceInvalid',
        stage: 'validation',
        message: 'invalid',
        operationDate: '2026-08-02',
      ),
      statusLabel: 'INVALID',
    );
    const missing = ReportSyncRequestPreparation(statusLabel: 'NOT READY');

    expect(statusSourceVisualStateFor(ready), StatusSourceVisualState.success);
    expect(
      statusSourceVisualColor(statusSourceVisualStateFor(ready), colorScheme),
      AppColors.operationProgressCompleteTextColor(colorScheme),
    );
    expect(
      statusSourceVisualStateFor(failure),
      StatusSourceVisualState.failure,
    );
    expect(
      statusSourceVisualColor(statusSourceVisualStateFor(failure), colorScheme),
      AppColors.operationProgressNotRecordedTextColor(colorScheme),
    );
    expect(
      statusSourceVisualStateFor(missing),
      StatusSourceVisualState.failure,
    );
    expect(
      statusSourceVisualColor(statusSourceVisualStateFor(missing), colorScheme),
      AppColors.operationProgressNotRecordedTextColor(colorScheme),
    );
    expect(
      reportSyncReadinessColor(true, colorScheme),
      AppColors.operationProgressCompleteTextColor(colorScheme),
    );
    expect(
      reportSyncReadinessColor(false, colorScheme),
      AppColors.operationProgressNotRecordedTextColor(colorScheme),
    );
  });

  testWidgets('daily debrief eligible date selection reports the new target', (
    tester,
  ) async {
    final selectedDates = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.dailyDebrief,
          gateway: _FakeExchangeGateway(
            eligibleDates: const ['2026-08-02', '2026-08-01'],
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
          onTargetDateChanged: selectedDates.add,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dateField = find.byKey(const ValueKey('report-sync-target-date'));
    await tester.tap(dateField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026-08-01'));
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(dateField).controller?.text, '2026-08-01');
    expect(selectedDates, ['2026-08-01']);
  });

  testWidgets('BASE CAMP CRT date fits, opens the picker and preserves JSON', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final settings = DeviceSettingsController.instance;
    final original = settings.value;
    addTearDown(() => settings.resetForTesting(original));
    for (final (type, width, negative) in [
      (ReportSyncExchangeType.morningBrief, 320.0, false),
      (ReportSyncExchangeType.dailyDebrief, 390.0, true),
    ]) {
      settings.resetForTesting(
        original.copyWith(
          baseCampLcdNegative: negative,
          reducedMotion: ReducedMotionPreference.on,
        ),
      );
      tester.view.physicalSize = Size(width, 844);
      await tester.pumpWidget(
        MaterialApp(
          home: BaseCampScreenEntry(
            key: ValueKey(type),
            screen: BaseCampScreen.operationSync,
            child: ReportSyncExchangePage(
              exchangeType: type,
              gateway: _FakeExchangeGateway(
                eligibleDates: const ['2026-08-02', '2026-08-01'],
              ),
              fileGateway: _FakeFileGateway(),
              clipboardWriter: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final scroll = find.byType(Scrollable).first;
      final key = find.byKey(const ValueKey('report-sync-target-date'));
      final date = find.byKey(const ValueKey('report-sync-crt-date-value'));
      await tester.scrollUntilVisible(key, 100, scrollable: scroll);
      expect(tester.widget<Text>(date).data, '2026-08-02');
      expect(tester.widget<Text>(date).style?.color, consolePeak);
      expect(find.text('YYYY-MM-DD'), findsOneWidget);
      expect(
        tester.getRect(key).left - tester.getRect(date).right,
        greaterThanOrEqualTo(8),
      );
      expect(tester.getSize(key).width, greaterThanOrEqualTo(44));
      expect(tester.getSize(key).height, greaterThanOrEqualTo(44));
      final header = find.text(
        type == ReportSyncExchangeType.morningBrief
            ? 'STATUS SOURCE'
            : 'DEBRIEF SOURCE',
      );
      expect(tester.widget<Text>(header).style?.color, consoleGreen);
      final input = find.byKey(const ValueKey('report-sync-response-input'));
      await tester.scrollUntilVisible(input, 180, scrollable: scroll);
      await tester.enterText(input, '{"draft":true}');
      tester.view.viewInsets = const FakeViewPadding(bottom: 310);
      await tester.pump();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(key, -180, scrollable: scroll);
      await Scrollable.ensureVisible(tester.element(key), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(key);
      await tester.pumpAndSettle();
      if (type == ReportSyncExchangeType.dailyDebrief) {
        expect(
          Theme.of(
            tester.element(find.byType(SimpleDialog)),
          ).colorScheme.surface,
          consolePanel,
        );
        await tester.tap(find.text('2026-08-01'));
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(date).data, '2026-08-01');
      } else {
        final dialog = tester.element(find.byType(DatePickerDialog));
        expect(DatePickerTheme.of(dialog).backgroundColor, consolePanel);
        expect(Theme.of(dialog).colorScheme.onPrimary, consolePanel);
        expect(
          TextButtonTheme.of(dialog).style?.foregroundColor?.resolve({}),
          consolePeak,
        );
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      }
      await tester.scrollUntilVisible(input, 180, scrollable: scroll);
      expect(
        tester.widget<TextField>(input).controller?.text,
        '{"draft":true}',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('daily debrief keeps an unavailable active target visible', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.dailyDebrief,
          gateway: _FakeExchangeGateway(
            preparation: const ReportSyncRequestPreparation(
              operationDate: '2026-09-14',
              eligibleDates: ['2026-09-13'],
              statusLabel: 'SOURCE NOT READY',
              blockingReasons: [
                'STATUS: NO DATA (STATUS)',
                'ACTIVITY: INCOMPLETE (STEPS, DIGESTIVE)',
              ],
            ),
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final targetDate = tester.widget<TextField>(
      find.byKey(const ValueKey('report-sync-target-date')),
    );
    expect(targetDate.controller?.text, '2026-09-14');
    expect(find.text('SOURCE NOT READY'), findsOneWidget);
    expect(find.text('STATUS: NO DATA (STATUS)'), findsOneWidget);
    expect(
      find.text('ACTIVITY: INCOMPLETE (STEPS, DIGESTIVE)'),
      findsOneWidget,
    );
  });

  testWidgets('daily debrief missing-source copy emits one failure feedback', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final audio = _RecordingTouchRippleAudio();
    var copied = 0;
    await tester.pumpWidget(
      _feedbackApp(
        audio: audio,
        child: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.dailyDebrief,
          gateway: _FakeExchangeGateway(
            preparation: const ReportSyncRequestPreparation(
              operationDate: '2026-10-26',
              statusLabel: 'SOURCE NOT READY',
              blockingReasons: [
                'STATUS: NO DATA (STATUS)',
                'ACTIVITY: INCOMPLETE (STEPS, DIGESTIVE)',
              ],
            ),
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async => copied++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('COPY CHATGPT PROMPT'));
    await tester.pumpAndSettle();

    expect(audio.played, <TouchFeedbackSound>[TouchFeedbackSound.failure]);
    expect(copied, 0);
    expect(find.text('SOURCE NOT READY'), findsOneWidget);
  });

  testWidgets('daily brief missing STATUS source emits one failure feedback', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final audio = _RecordingTouchRippleAudio();
    await tester.pumpWidget(
      _feedbackApp(
        audio: audio,
        child: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.morningBrief,
          gateway: _FakeExchangeGateway(
            preparation: const ReportSyncRequestPreparation(
              operationDate: '2026-10-26',
              statusLabel: 'NOT READY',
              blockingReason: 'STATUS: NO DATA',
            ),
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('GENERATE STATUS SOURCE'));
    await tester.pumpAndSettle();

    expect(audio.played, <TouchFeedbackSound>[TouchFeedbackSound.failure]);
    expect(
      find.byKey(const ValueKey('report-sync-export-generate-error')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('status-source-preview-text')),
      findsNothing,
    );
  });

  testWidgets('daily brief valid STATUS source resolves accepted once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final audio = _RecordingTouchRippleAudio();
    final source = _statusSourceExport();
    await tester.pumpWidget(
      _feedbackApp(
        audio: audio,
        child: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.morningBrief,
          gateway: _FakeExchangeGateway(
            preparation: ReportSyncRequestPreparation(
              operationDate: '2026-10-26',
              sourceText: source.plainText,
              statusSourceExport: source,
              statusLabel: 'READY',
            ),
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('GENERATE STATUS SOURCE'));
    await tester.pumpAndSettle();

    expect(audio.played, <TouchFeedbackSound>[TouchFeedbackSound.success]);
    expect(
      find.byKey(const ValueKey('status-source-preview-text')),
      findsOneWidget,
    );
  });

  testWidgets('successful DD import returns to the existing top page', (
    tester,
  ) async {
    final gateway = _FakeExchangeGateway(
      responseExchangeType: ReportSyncExchangeType.dailyDebrief,
    );
    var applied = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => ReportSyncExchangePage(
                    exchangeType: ReportSyncExchangeType.dailyDebrief,
                    gateway: gateway,
                    fileGateway: _FakeFileGateway(),
                    clipboardWriter: (_) async {},
                    onApplied: () => applied++,
                  ),
                ),
              ),
              child: const Text('OPEN IMPORT'),
            ),
          ),
        ),
      ),
    );
    final formalRevision = formalRecordChangeNotifier.value.revision;
    await tester.tap(find.text('OPEN IMPORT'));
    await tester.pumpAndSettle();
    await _validateAndConfirmImport(tester, 'IMPORT DAILY DEBRIEF');

    expect(gateway.applyCalls, 1);
    expect(applied, 1);
    expect(formalRecordChangeNotifier.value, (
      revision: formalRevision + 1,
      operationDate: '2026-08-02',
      kind: FormalRecordKind.dailyDebrief,
    ));
    expect(find.text('OPEN IMPORT'), findsOneWidget);
    expect(find.byType(ReportSyncExchangePage), findsNothing);
  });

  testWidgets('daily debrief preview replaces holiday work prose', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.dailyDebrief,
          gateway: _FakeExchangeGateway(
            responseExchangeType: ReportSyncExchangeType.dailyDebrief,
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _validateOnly(tester);

    expect(find.text('WORK  公休日'), findsOneWidget);
    expect(find.textContaining('実働'), findsNothing);
  });

  testWidgets('successful database import returns to the existing top page', (
    tester,
  ) async {
    final gateway = _FakeExchangeGateway();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => ReportSyncExchangePage(
                    exchangeType: ReportSyncExchangeType.training,
                    gateway: gateway,
                    fileGateway: _FakeFileGateway(),
                    clipboardWriter: (_) async {},
                  ),
                ),
              ),
              child: const Text('OPEN IMPORT'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('OPEN IMPORT'));
    await tester.pumpAndSettle();
    await _validateAndConfirmImport(tester, 'IMPORT TRAINING');

    expect(gateway.applyCalls, 1);
    expect(find.text('OPEN IMPORT'), findsOneWidget);
    expect(find.byType(ReportSyncExchangePage), findsNothing);
  });

  testWidgets('CLASSIC failed import remains on the import page', (
    tester,
  ) async {
    final gateway = _FakeExchangeGateway(
      responseExchangeType: ReportSyncExchangeType.dailyDebrief,
      applyError: StateError('failed'),
    );
    final formalRevision = formalRecordChangeNotifier.value.revision;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) =>
            PresentationCapabilities(decorativeEffects: false, child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => ReportSyncExchangePage(
                    exchangeType: ReportSyncExchangeType.dailyDebrief,
                    gateway: gateway,
                    fileGateway: _FakeFileGateway(),
                    clipboardWriter: (_) async {},
                  ),
                ),
              ),
              child: const Text('OPEN IMPORT'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('OPEN IMPORT'));
    await tester.pumpAndSettle();
    await _validateAndConfirmImport(tester, 'IMPORT DAILY DEBRIEF');

    expect(gateway.applyCalls, 1);
    expect(formalRecordChangeNotifier.value.revision, formalRevision);
    expect(find.byType(ReportSyncExchangePage), findsOneWidget);
    expect(find.byType(OperationSequenceOverlay), findsNothing);
    expect(find.text('COMPLETE · READ-BACK VERIFIED'), findsNothing);
  });

  testWidgets('cancelled formal import emits no Dashboard refresh event', (
    tester,
  ) async {
    final gateway = _FakeExchangeGateway(
      responseExchangeType: ReportSyncExchangeType.dailyDebrief,
    );
    final formalRevision = formalRecordChangeNotifier.value.revision;
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.dailyDebrief,
          gateway: gateway,
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _validateOnly(tester);
    await tester.scrollUntilVisible(
      find.text('IMPORT DAILY DEBRIEF'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('IMPORT DAILY DEBRIEF'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();

    expect(gateway.applyCalls, 0);
    expect(formalRecordChangeNotifier.value.revision, formalRevision);
  });

  testWidgets(
    'BASE CAMP daily debrief import uses the FINALIZE terminal structure',
    (tester) async {
      final gateway = _FakeExchangeGateway(
        responseExchangeType: ReportSyncExchangeType.dailyDebrief,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BaseCampScreenEntry(
            screen: BaseCampScreen.operationSync,
            child: ReportSyncExchangePage(
              exchangeType: ReportSyncExchangeType.dailyDebrief,
              gateway: gateway,
              fileGateway: _FakeFileGateway(),
              clipboardWriter: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _validateOnly(tester);
      await tester.scrollUntilVisible(
        find.text('IMPORT DAILY DEBRIEF'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('IMPORT DAILY DEBRIEF'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('base-camp-operation-panel')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('base-camp-terminal-popup-title')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('base-camp-terminal-lcd-grid')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('base-camp-terminal-popup-title')),
            )
            .data,
        'IMPORT DAILY DEBRIEF',
      );
      expect(find.text('CONFIRM'), findsOneWidget);
      expect(find.text('CONFIRM IMPORT'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(gateway.applyCalls, 0);
      await tester.pump(const Duration(seconds: 31));
    },
  );

  testWidgets(
    'BASE CAMP data-link lamps follow the current response and readback',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final copyGate = Completer<void>();
      final importGate = Completer<void>();
      final source = _statusSourceExport();
      final gateway = _FakeExchangeGateway(
        responseExchangeType: ReportSyncExchangeType.morningBrief,
        responseOverride: _morningHolidayResponse(),
        applyGate: importGate.future,
        preparation: ReportSyncRequestPreparation(
          operationDate: '2026-08-02',
          sourceText: source.plainText,
          statusSourceExport: source,
          statusLabel: 'READY',
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BaseCampScreenEntry(
            screen: BaseCampScreen.operationSync,
            child: ReportSyncExchangePage(
              exchangeType: ReportSyncExchangeType.morningBrief,
              gateway: gateway,
              fileGateway: _FakeFileGateway(),
              clipboardWriter: (_) => copyGate.future,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final unit = find.byType(BaseCampDataLink, skipOffstage: false);
      final scroll = find.byType(Scrollable).first;
      BaseCampDataLink link() => tester.widget<BaseCampDataLink>(unit);
      expect(link().lamps, [
        DataLinkLamp.success,
        ...List.filled(4, DataLinkLamp.off),
      ]);
      Future<void> tap(String label) async {
        final text = find.text(label);
        await tester.scrollUntilVisible(text, 160, scrollable: scroll);
        await tester.tap(text);
        await tester.pump();
      }

      await tap('GENERATE STATUS SOURCE');
      await tester.pumpAndSettle();
      await tap('COPY CHATGPT PROMPT');
      expect(link().lamps[1], DataLinkLamp.working);
      expect(link().direction, 1);
      copyGate.completeError(StateError('clipboard fixture failure'));
      await tester.pumpAndSettle();
      expect(link().lamps[1], DataLinkLamp.error);
      await _validateOnly(tester);
      expect(link().lamps[2], DataLinkLamp.success);
      expect(link().lamps[3], DataLinkLamp.success);
      expect(link().lamps[4], DataLinkLamp.off);
      final input = find.byKey(const ValueKey('report-sync-response-input'));
      await tester.scrollUntilVisible(input, 220, scrollable: scroll);
      await tester.enterText(input, '{"edited":true}');
      await tester.pumpAndSettle();
      expect(link().lamps[3], DataLinkLamp.off);
      expect(find.text('IMPORT DAILY BRIEF'), findsNothing);
      expect(gateway.applyCalls, 0);
      await _validateOnly(tester);
      await tap('IMPORT DAILY BRIEF');
      await tester.pumpAndSettle();
      await tester.tap(find.text('CONFIRM IMPORT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(gateway.applyCalls, 1);
      expect(link().lamps[4], DataLinkLamp.working);
      expect(link().direction, -1);
      importGate.complete();
      for (var i = 0; i < 7; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(link().lamps[4], DataLinkLamp.success);
      expect(link().direction, 0);
      expect(find.text('READ-BACK VERIFIED'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('food exchange UI is import-only and supports meal selection', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final gateway = _FakeExchangeGateway();
    final copied = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.food,
          gateway: gateway,
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (text) async => copied.add(text),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FOOD REPORT SYNC'), findsWidgets);
    expect(find.text('IMPORT READY'), findsOneWidget);
    expect(find.text('使い方'), findsOneWidget);
    for (final step in const [
      '① 対象日を確認する',
      '② ChatGPT用プロンプトをコピーする',
      '③ ChatGPTへ貼り付ける',
      '④ ChatGPTが保持している対象日の記録からJSONを作成させる',
      '⑤ 返されたJSONだけをコピーする',
      '⑥ JSONを貼り付ける、またはJSONファイルを選択する',
      '⑦ 内容を確認してインポートする',
    ]) {
      expect(find.text(step), findsOneWidget);
    }
    expect(find.text('COPY CHATGPT PROMPT'), findsWidgets);
    expect(find.text('COPY REQUEST DATA'), findsNothing);
    expect(find.text('EXPORT REQUEST FILE'), findsNothing);
    expect(find.text('対象データ: Meal Data'), findsNothing);
    expect(find.text('EXPORT TO CHATGPT'), findsNothing);
    expect(find.text('IMPORT FROM CHATGPT'), findsOneWidget);
    expect(find.text('PASTE'), findsOneWidget);
    expect(find.text('COPY MEAL DATA'), findsNothing);
    expect(
      find.byKey(const ValueKey('report-sync-target-date')),
      findsOneWidget,
    );

    await tester.tap(find.text('COPY CHATGPT PROMPT').last);
    await tester.pump();
    expect(copied, ['JSON ONLY']);
    expect(gateway.recordRequestCalls, 0);

    await tester.scrollUntilVisible(
      find.text('PASTE RESPONSE JSON'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('SELECT RESPONSE FILE'), findsNothing);
    expect(find.text('CLEAR'), findsOneWidget);
    expect(find.textContaining('Markdown'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('report-sync-response-input')),
        matching: find.byType(TextField),
      ),
      '{"response":true}',
    );
    await tester.scrollUntilVisible(
      find.text('VALIDATE'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('VALIDATE'));
    await tester.pumpAndSettle();
    expect(find.text('PREVIEW'), findsOneWidget);
    expect(find.text('受信：3件'), findsOneWidget);
    expect(find.text('選択：1件'), findsOneWidget);
    expect(find.text('競合：1件'), findsOneWidget);
    expect(find.text('除外：2件'), findsOneWidget);
    expect(find.text('Rice100g'), findsOneWidget);
    expect(find.text('Donut 1個×4'), findsOneWidget);
    expect(find.text('1点'), findsNothing);
    expect(find.textContaining('×1'), findsNothing);
    expect(find.text('CAL 200'), findsOneWidget);
    expect(find.byIcon(Icons.local_fire_department_outlined), findsWidgets);
    expect(find.byIcon(Icons.fitness_center), findsWidgets);
    expect(find.byIcon(Icons.opacity), findsWidgets);
    expect(find.byIcon(Icons.rice_bowl_outlined), findsWidgets);
    await tester.tap(find.text('すべて解除'));
    await tester.pump();
    expect(find.text('選択：0件'), findsOneWidget);
    expect(find.text('除外：3件'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('food-meal-meal-1')));
    await tester.pump();
    expect(find.text('選択：1件'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('選択したMEALを取り込む'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('選択したMEALを取り込む'), findsOneWidget);

    await tester.tap(find.text('選択したMEALを取り込む'));
    await tester.pumpAndSettle();
    expect(find.text('CONFIRM IMPORT'), findsOneWidget);
    await tester.tap(find.text('CONFIRM IMPORT'));
    await tester.pumpAndSettle();
    expect(gateway.applyCalls, 1);
    expect(gateway.lastPreviewTargetDate, '2026-08-02');
    expect(gateway.lastSelectedMealIds, const {'meal-1'});
    await tester.fling(find.byType(ListView), const Offset(0, -1000), 1000);
    await tester.pumpAndSettle();
    expect(find.text('1件のMEALを取り込みました'), findsOneWidget);
    expect(find.text('{"response":true}'), findsNothing);
    expect(find.text('REPORT SYNC RECORD'), findsOneWidget);
    expect(find.text('FOOD SYNC · SUCCESS'), findsOneWidget);
    expect(find.textContaining('受信Meal：4件'), findsOneWidget);
    expect(find.textContaining('取り込み成功：2件'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('report-sync-record-request-food-0')),
    );
    await tester.pumpAndSettle();
    expect(find.text('EXCHANGE ID'), findsNothing);
    expect(find.text('REQUEST ID'), findsNothing);
    expect(find.text('DIRECTION'), findsNothing);
    expect(find.text('History snack35g×4'), findsWidgets);
    expect(find.text('CAL 57.1'), findsWidgets);
    expect(find.textContaining('57.099999999999994'), findsNothing);
  });

  testWidgets('food preview fits supported widths with compact item labels', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final width in [320.0, 390.0, 900.0]) {
      tester.view.physicalSize = Size(width, 1600);
      await tester.pumpWidget(
        MaterialApp(
          home: ReportSyncExchangePage(
            exchangeType: ReportSyncExchangeType.food,
            gateway: _FakeExchangeGateway(),
            fileGateway: _FakeFileGateway(),
            clipboardWriter: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('report-sync-response-input')),
          matching: find.byType(TextField),
        ),
        '{"response":true}',
      );
      await tester.scrollUntilVisible(
        find.text('VALIDATE'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('VALIDATE'));
      await tester.pumpAndSettle();

      expect(find.text('Rice100g'), findsOneWidget, reason: '${width}px');
      expect(find.text('Donut 1個×4'), findsOneWidget, reason: '${width}px');
      expect(tester.takeException(), isNull, reason: '${width}px');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('food V1 history shows that meal counts were not recorded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.food,
          gateway: _FakeExchangeGateway(legacyHistory: true),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Meal件数の記録はありません'), findsOneWidget);
    expect(find.textContaining('受信Meal：'), findsNothing);
  });

  testWidgets('food sync shows three recent rows and all records', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.food,
          gateway: _FakeExchangeGateway(historyCount: 7),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('REPORT SYNC RECORD'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.byKey(const ValueKey('report-sync-record-request-food-0')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('report-sync-record-request-food-2')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('report-sync-record-request-food-3')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const ValueKey('report-sync-record-request-food-0')),
    );
    await tester.pumpAndSettle();
    expect(find.text('EXCHANGE ID'), findsNothing);
    expect(find.text('REQUEST ID'), findsNothing);
    expect(find.text('request-food-0'), findsNothing);
    Navigator.of(tester.element(find.byType(ListView))).pop();
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('view-all-report-sync-records')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(
      find.byKey(const ValueKey('view-all-report-sync-records')),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('all-report-sync-record-request-food-6')),
      250,
    );
    expect(
      find.byKey(const ValueKey('all-report-sync-record-request-food-6')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final type in const [
    ReportSyncExchangeType.food,
    ReportSyncExchangeType.training,
  ]) {
    testWidgets('${type.name} shows VIEW ALL only from four records', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final count in [0, 1, 3, 4]) {
        await tester.pumpWidget(
          MaterialApp(
            home: ReportSyncExchangePage(
              key: ValueKey('${type.name}-$count'),
              exchangeType: type,
              gateway: _FakeExchangeGateway(
                historyCount: count,
                responseExchangeType: type,
              ),
              fileGateway: _FakeFileGateway(),
              clipboardWriter: (_) async {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (count >= 4) {
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('view-all-report-sync-records')),
            300,
            scrollable: find.byType(Scrollable).first,
          );
        }
        expect(
          find.byKey(const ValueKey('view-all-report-sync-records')),
          count >= 4 ? findsOneWidget : findsNothing,
          reason: '${type.name} history count $count',
        );
        expect(
          find.byKey(const ValueKey('report-sync-record-request-food-3')),
          findsNothing,
        );
      }
    });
  }

  for (final type in const [
    ReportSyncExchangeType.morningBrief,
    ReportSyncExchangeType.dailyDebrief,
  ]) {
    testWidgets('${type.name} hides inline history and uses human labels', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: ReportSyncExchangePage(
            exchangeType: type,
            gateway: _FakeExchangeGateway(
              historyCount: 4,
              responseExchangeType: type,
            ),
            fileGateway: _FakeFileGateway(),
            clipboardWriter: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('REPORT SYNC RECORD'), findsNothing);
      expect(
        find.byKey(const ValueKey('report-sync-record-request-food-0')),
        findsNothing,
      );
      final viewAll = find.byKey(
        const ValueKey('view-all-report-sync-records'),
      );
      await tester.scrollUntilVisible(
        viewAll,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(viewAll, findsOneWidget);
      await tester.tap(viewAll);
      await tester.pumpAndSettle();
      final humanLabel = type == ReportSyncExchangeType.morningBrief
          ? 'DAILY BRIEF · SUCCESS'
          : 'DAILY DEBRIEF · SUCCESS';
      expect(find.text(humanLabel), findsNWidgets(4));
      expect(find.textContaining(type.stableId), findsNothing);
      expect(find.textContaining('response'), findsNothing);
    });
  }

  testWidgets('invalid target date disables import-only actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.food,
          gateway: _FakeExchangeGateway(
            preparation: const ReportSyncRequestPreparation(
              operationDate: '2026-02-30',
            ),
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('YYYY-MM-DD形式'), findsOneWidget);
    final prompt = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'COPY CHATGPT PROMPT'),
    );
    expect(prompt.onPressed, isNull);
    expect(find.text('COPY REQUEST DATA'), findsNothing);
    expect(find.text('EXPORT REQUEST FILE'), findsNothing);
  });

  testWidgets('calendar selection updates prompt and validation target date', (
    tester,
  ) async {
    final gateway = _FakeExchangeGateway();
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.training,
          gateway: gateway,
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dateField = find.byKey(const ValueKey('report-sync-target-date'));
    expect(tester.widget<TextField>(dateField).readOnly, isTrue);
    await tester.tap(dateField);
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('1').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(dateField).controller?.text, '2026-08-01');

    await tester.tap(find.text('COPY CHATGPT PROMPT').last);
    await tester.pump();
    expect(gateway.lastInstructionDate, '2026-08-01');

    await tester.scrollUntilVisible(
      find.text('PASTE RESPONSE JSON'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('report-sync-response-input')),
        matching: find.byType(TextField),
      ),
      '{}',
    );
    await tester.scrollUntilVisible(
      find.text('VALIDATE'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('VALIDATE'));
    await tester.pumpAndSettle();
    expect(gateway.lastPreviewTargetDate, '2026-08-01');
  });

  testWidgets('PASTE replaces the full response and invalidates preview only', (
    tester,
  ) async {
    final gateway = _FakeExchangeGateway();
    final clipboard = _FakeClipboardGateway(text: '{"pasted":true}');
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.food,
          gateway: gateway,
          fileGateway: _FakeFileGateway(),
          clipboardGateway: clipboard,
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('PASTE RESPONSE JSON'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    final responseField = find.descendant(
      of: find.byKey(const ValueKey('report-sync-response-input')),
      matching: find.byType(TextField),
    );
    await tester.enterText(responseField, '{"old":true}');
    await tester.scrollUntilVisible(
      find.text('VALIDATE'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('VALIDATE'));
    await tester.pumpAndSettle();
    expect(find.text('PREVIEW'), findsOneWidget);

    await tester.tap(find.text('PASTE'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(responseField).controller?.text,
      '{"pasted":true}',
    );
    expect(find.text('クリップボードの内容を貼り付けました'), findsOneWidget);
    expect(find.text('PREVIEW'), findsNothing);
    expect(gateway.previewCalls, 1);
    expect(gateway.applyCalls, 0);
  });

  testWidgets('PASTE failure preserves manual input and validation', (
    tester,
  ) async {
    final clipboard = _FakeClipboardGateway();
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.food,
          gateway: _FakeExchangeGateway(),
          fileGateway: _FakeFileGateway(),
          clipboardGateway: clipboard,
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('PASTE RESPONSE JSON'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    final responseField = find.descendant(
      of: find.byKey(const ValueKey('report-sync-response-input')),
      matching: find.byType(TextField),
    );
    await tester.enterText(responseField, 'manual value');
    await tester.scrollUntilVisible(
      find.text('PASTE'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('PASTE'));
    await tester.pumpAndSettle();
    expect(find.text('クリップボードに貼り付け可能なテキストがありません'), findsOneWidget);
    expect(
      tester.widget<TextField>(responseField).controller?.text,
      'manual value',
    );

    clipboard.fails = true;
    await tester.scrollUntilVisible(
      find.text('PASTE'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('PASTE'));
    await tester.pumpAndSettle();
    expect(find.text('クリップボードから貼り付けできませんでした'), findsOneWidget);
    expect(
      tester.widget<TextField>(responseField).controller?.text,
      'manual value',
    );
    expect(find.text('SELECT RESPONSE FILE'), findsNothing);
    expect(find.text('CLEAR'), findsOneWidget);
    expect(find.text('VALIDATE'), findsOneWidget);
  });

  testWidgets('response actions resolve one semantic result after outcome', (
    tester,
  ) async {
    final audio = _RecordingTouchRippleAudio();
    final clipboard = _FakeClipboardGateway();
    await tester.pumpWidget(
      _feedbackApp(
        audio: audio,
        child: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.food,
          gateway: _FakeExchangeGateway(),
          fileGateway: _FakeFileGateway(),
          clipboardGateway: clipboard,
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('report-sync-response-action-paste')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('report-sync-response-action-paste')),
    );
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey('report-sync-response-action-paste')),
    );
    await tester.pumpAndSettle();
    expect(audio.played, <TouchFeedbackSound>[TouchFeedbackSound.failure]);

    clipboard.text = '{"pasted":true}';
    await tester.tap(
      find.byKey(const ValueKey('report-sync-response-action-paste')),
    );
    await tester.pumpAndSettle();
    expect(audio.played, <TouchFeedbackSound>[
      TouchFeedbackSound.failure,
      TouchFeedbackSound.success,
    ]);
  });

  testWidgets('invalid response JSON resolves unavailable once', (
    tester,
  ) async {
    final audio = _RecordingTouchRippleAudio();
    await tester.pumpWidget(
      _feedbackApp(
        audio: audio,
        child: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.food,
          gateway: _FakeExchangeGateway(
            previewError: const FormatException('Invalid response JSON.'),
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('report-sync-response-input')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final responseField = find.descendant(
      of: find.byKey(const ValueKey('report-sync-response-input')),
      matching: find.byType(TextField),
    );
    await tester.enterText(responseField, '{');
    await tester.tap(
      find.byKey(const ValueKey('report-sync-response-action-validate')),
    );
    await tester.pumpAndSettle();

    expect(audio.played, <TouchFeedbackSound>[TouchFeedbackSound.failure]);
    expect(
      find.byKey(const ValueKey('report-sync-import-action-error')),
      findsOneWidget,
    );
  });

  testWidgets('file-selection cancellation remains silent', (tester) async {
    final audio = _RecordingTouchRippleAudio();
    await tester.pumpWidget(
      _feedbackApp(
        audio: audio,
        child: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.trainingAnalysis,
          gateway: _FakeExchangeGateway(),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('SELECT RESPONSE FILE'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('SELECT RESPONSE FILE'));
    await tester.pumpAndSettle();

    expect(audio.played, isEmpty);
    expect(find.text('FILE SELECTION CANCELLED'), findsOneWidget);
  });

  testWidgets('CLEAR resets only response-derived import state', (
    tester,
  ) async {
    final gateway = _FakeExchangeGateway();
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.food,
          gateway: gateway,
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final responseField = find.descendant(
      of: find.byKey(const ValueKey('report-sync-response-input')),
      matching: find.byType(TextField),
    );
    await tester.scrollUntilVisible(
      responseField,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(responseField, '{"response":true}');
    await tester.tap(
      find.byKey(const ValueKey('report-sync-response-action-validate')),
    );
    await tester.pumpAndSettle();
    expect(find.text('PREVIEW'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('report-sync-response-action-clear')),
    );
    await tester.pump();

    expect(tester.widget<TextField>(responseField).controller?.text, isEmpty);
    expect(find.text('PREVIEW'), findsNothing);
    expect(find.text('RESPONSE READY'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('REPORT SYNC RECORD'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('REPORT SYNC RECORD'), findsOneWidget);
    expect(find.text('FOOD SYNC · SUCCESS'), findsOneWidget);
    expect(gateway.applyCalls, 0);

    await tester.scrollUntilVisible(
      responseField,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(responseField, '{"response":true}');
    await tester.tap(
      find.byKey(const ValueKey('report-sync-response-action-validate')),
    );
    await tester.pumpAndSettle();
    expect(find.text('PREVIEW'), findsOneWidget);
    expect(gateway.previewCalls, 2);
    expect(gateway.applyCalls, 0);
  });

  testWidgets('target exchanges share the compact response action row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final type in const [
      ReportSyncExchangeType.food,
      ReportSyncExchangeType.training,
      ReportSyncExchangeType.morningBrief,
      ReportSyncExchangeType.dailyDebrief,
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: ReportSyncExchangePage(
            exchangeType: type,
            gateway: _FakeExchangeGateway(
              responseExchangeType: type,
              eligibleDates: const ['2026-08-02'],
            ),
            fileGateway: _FakeFileGateway(),
            clipboardWriter: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final actionBar = find.byKey(
        const ValueKey('report-sync-response-action-bar'),
      );
      await tester.scrollUntilVisible(
        actionBar,
        300,
        scrollable: find.byType(Scrollable).first,
      );

      final paste = find.byKey(
        const ValueKey('report-sync-response-action-paste'),
      );
      final clear = find.byKey(
        const ValueKey('report-sync-response-action-clear'),
      );
      final validate = find.byKey(
        const ValueKey('report-sync-response-action-validate'),
      );
      expect(actionBar, findsOneWidget, reason: type.stableId);
      expect(find.text('SELECT RESPONSE FILE'), findsNothing);
      expect(find.text('PASTE'), findsOneWidget);
      expect(find.text('CLEAR'), findsOneWidget);
      expect(find.text('VALIDATE'), findsOneWidget);
      expect(find.byIcon(Icons.content_paste_outlined), findsOneWidget);
      expect(find.byIcon(Icons.backspace_outlined), findsOneWidget);
      expect(find.byIcon(Icons.fact_check_outlined), findsOneWidget);
      expect(tester.getTopLeft(paste).dy, tester.getTopLeft(clear).dy);
      expect(tester.getTopLeft(clear).dy, tester.getTopLeft(validate).dy);
      expect(tester.getSize(paste).width, tester.getSize(clear).width);
      expect(tester.getSize(clear).width, tester.getSize(validate).width);
      expect(tester.takeException(), isNull, reason: type.stableId);
    }
  });

  testWidgets('daily debrief omits the redundant source action', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.dailyDebrief,
          gateway: _FakeExchangeGateway(
            responseExchangeType: ReportSyncExchangeType.dailyDebrief,
            eligibleDates: const ['2026-08-02'],
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('COPY CHATGPT PROMPT'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('COPY CHATGPT PROMPT'), findsOneWidget);
    expect(find.text('DAILY DEBRIEF SOURCE'), findsNothing);
  });

  testWidgets('strict parse errors are explained in Japanese', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.food,
          gateway: _FakeExchangeGateway(
            previewError: const ReportSyncException(
              ReportSyncIssueCode.schemaMismatch,
              'invalid JSON',
            ),
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('report-sync-response-input')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('report-sync-response-input')),
        matching: find.byType(TextField),
      ),
      '“invalid”',
    );
    await tester.scrollUntilVisible(
      find.text('VALIDATE'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('VALIDATE'));
    await tester.pumpAndSettle();
    expect(find.textContaining('JSONを読み取れませんでした'), findsOneWidget);
    expect(find.textContaining('スマートクォート'), findsOneWidget);
  });

  for (final module in const [
    (
      type: ReportSyncExchangeType.morningBrief,
      source: 'STATUS Source',
      button: 'COPY CHATGPT PROMPT',
    ),
  ]) {
    testWidgets('${module.type.name} exposes its formal plain-text export', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: ReportSyncExchangePage(
            exchangeType: module.type,
            gateway: _FakeExchangeGateway(
              preparation: ReportSyncRequestPreparation(
                operationDate: '2026-08-02',
                sourceText:
                    'OPERATION REBOOT\nSOURCE: ${module.source}\nOPERATION DATE: 2026-08-02',
              ),
            ),
            fileGateway: _FakeFileGateway(),
            clipboardWriter: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(module.button), findsOneWidget);
      expect(
        find.text('対象データ: ${module.source}'),
        module.type == ReportSyncExchangeType.morningBrief
            ? findsNothing
            : findsOneWidget,
      );
      expect(find.text('COPY REQUEST DATA'), findsNothing);
      expect(find.text('EXPORT REQUEST FILE'), findsNothing);
    });
  }

  testWidgets('morning brief previews and copies the exact STATUS source', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final source = _statusSourceExport();
    final copied = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.morningBrief,
          gateway: _FakeExchangeGateway(
            preparation: ReportSyncRequestPreparation(
              operationDate: '2026-08-02',
              sourceText: source.plainText,
              statusSourceExport: source,
              statusLabel: 'READY',
            ),
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (value) async => copied.add(value),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('DAILY BRIEF REPORT SYNC'), findsWidgets);
    expect(find.textContaining('MORNING BRIEF'), findsNothing);
    expect(find.text('STATUS SOURCE'), findsOneWidget);
    for (final step in const [
      '① 対象日を選択する',
      '② STATUS SOURCEを生成してPreviewを確認する',
      '③ COPY CHATGPT PROMPTを押す',
      '④ コピーした内容をChatGPTへ1回だけ貼り付ける',
      '⑤ ChatGPTの単一textコードブロック内のJSONだけをコピーする',
      '⑥ PASTEでJSONを貼り付ける',
      '⑦ VALIDATEを押す',
      '⑧ PREVIEWでSource Digestと内容を確認する',
      '⑨ IMPORT DAILY BRIEFを押す',
      '⑩ COMPLETE · READ-BACK VERIFIEDを確認する',
    ]) {
      expect(find.text(step), findsOneWidget);
    }
    expect(find.text('③ 指定されたデータを貼り付ける'), findsNothing);
    expect(
      find.text('プロンプトには正式なDAILY BRIEF SchemaとSTATUS SOURCEが1つに統合されています。'),
      findsOneWidget,
    );
    expect(find.text('現在の回答はアプリへインポートしません。'), findsNothing);
    expect(find.text('COPY STATUS SOURCE'), findsNothing);
    expect(find.text('状態  '), findsOneWidget);
    expect(find.text('前日比較  '), findsOneWidget);
    final readyValue = tester.widget<Text>(find.text('READY'));
    final availableValue = tester.widget<Text>(find.text('AVAILABLE'));
    final operationProgressCompleteColor = Theme.of(
      tester.element(find.text('READY')),
    ).colorScheme.primary;
    expect(readyValue.style?.color, operationProgressCompleteColor);
    expect(availableValue.style?.color, operationProgressCompleteColor);
    var prompt = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'COPY CHATGPT PROMPT'),
    );
    expect(prompt.onPressed, isNull);

    await tester.tap(find.text('GENERATE STATUS SOURCE'));
    await tester.pumpAndSettle();
    expect(find.text('STATUS SOURCE PREVIEW'), findsOneWidget);
    final status = find.byKey(const ValueKey('status-source-preview-status'));
    final body = find.byKey(const ValueKey('status-source-preview-body'));
    final recovery = find.byKey(
      const ValueKey('status-source-preview-recovery'),
    );
    final condition = find.byKey(
      const ValueKey('status-source-preview-condition'),
    );
    final work = find.byKey(const ValueKey('status-source-preview-work'));
    final carryover = find.byKey(
      const ValueKey('status-source-preview-carryover'),
    );
    expect(tester.getTopLeft(status).dy, tester.getTopLeft(body).dy);
    expect(tester.getTopLeft(recovery).dy, tester.getTopLeft(condition).dy);
    expect(tester.getTopLeft(work).dy, tester.getTopLeft(carryover).dy);
    expect(tester.getTopLeft(status).dx, lessThan(tester.getTopLeft(body).dx));
    expect(
      tester.getTopLeft(recovery).dy,
      greaterThan(tester.getTopLeft(status).dy),
    );
    expect(
      tester.getTopLeft(work).dy,
      greaterThan(tester.getTopLeft(recovery).dy),
    );
    expect(find.text(source.plainText), findsNothing);
    expect(find.text('OPERATION DATE  2026-08-02'), findsOneWidget);
    expect(find.text('WEIGHT  80.0 kg'), findsOneWidget);
    expect(find.text('SLEEP  7:30'), findsOneWidget);
    expect(find.text('TIME  09:00 - 18:00'), findsOneWidget);
    expect(find.textContaining('SOURCE DIGEST'), findsNothing);
    expect(find.textContaining('SOURCE RECORD ID'), findsNothing);
    expect(
      find.text(
        'コピーした内容には、DAILY BRIEF生成指示と正式なSTATUS SOURCEが含まれています。'
        'そのままChatGPTへ1回貼り付けてください。',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('プロンプトを貼り付けた後'), findsNothing);
    prompt = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'COPY CHATGPT PROMPT'),
    );
    expect(prompt.onPressed, isNotNull);
    await tester.tap(find.text('COPY CHATGPT PROMPT'));
    await tester.pumpAndSettle();
    expect(copied, hasLength(1));
    expect(copied.single, contains('DAILY BRIEF SOURCE PROMPT'));
    expect(copied.single, isNot(contains('MORNING BRIEF')));
    expect(copied.single, contains(source.plainText));
    expect(copied.single.split(source.plainText), hasLength(2));
    expect(find.text('CHATGPT PROMPTをコピーしました'), findsOneWidget);
    expect(find.text('STATUS SOURCEをコピーしました'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('report-sync-target-date')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('STATUS SOURCE PREVIEW'), findsNothing);
    expect(find.text('CHATGPT PROMPTをコピーしました'), findsNothing);
    prompt = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'COPY CHATGPT PROMPT'),
    );
    expect(prompt.onPressed, isNull);
  });

  testWidgets('morning brief import errors stay in the import action area', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final source = _statusSourceExport();
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.morningBrief,
          gateway: _FakeExchangeGateway(
            preparation: ReportSyncRequestPreparation(
              operationDate: '2026-08-02',
              sourceText: source.plainText,
              statusSourceExport: source,
              statusLabel: 'READY',
            ),
            previewError: const ReportSyncException(
              ReportSyncIssueCode.integrityFailure,
              'invalid digest',
            ),
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('GENERATE STATUS SOURCE'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('report-sync-response-input')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('report-sync-response-input')),
        matching: find.byType(TextField),
      ),
      '{}',
    );
    await tester.scrollUntilVisible(
      find.text('VALIDATE'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('VALIDATE'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('report-sync-import-action-error')),
      findsOneWidget,
    );
    expect(find.textContaining('JSONの整合性を確認できません'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('report-sync-export-generate-error')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('report-sync-export-prompt-error')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('report-sync-export-source-error')),
      findsNothing,
    );
  });

  testWidgets('morning brief preview replaces holiday work prose', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final source = _statusSourceExport();
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.morningBrief,
          gateway: _FakeExchangeGateway(
            preparation: ReportSyncRequestPreparation(
              operationDate: '2026-08-02',
              sourceText: source.plainText,
              statusSourceExport: source,
              statusLabel: 'READY',
            ),
            responseOverride: _morningHolidayResponse(),
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('GENERATE STATUS SOURCE'));
    await tester.pumpAndSettle();
    await _validateOnly(tester);

    expect(find.text('WORK  公休日'), findsOneWidget);
    expect(find.textContaining('実働'), findsNothing);
  });

  testWidgets('training preview hides a null session name from visible UI', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.training,
          gateway: _FakeExchangeGateway(
            trainingPreview: _nullNameTrainingPreview(),
          ),
          fileGateway: _FakeFileGateway(),
          clipboardWriter: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('report-sync-response-input')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('report-sync-response-input')),
        matching: find.byType(TextField),
      ),
      '{}',
    );
    await tester.scrollUntilVisible(
      find.text('VALIDATE'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('VALIDATE'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Session  NO DATA'), findsOneWidget);
    expect(find.textContaining('Session  null'), findsNothing);
    expect(find.text('Exercises  1  Cardio  0'), findsOneWidget);
    expect(find.text('IMPORT TRAINING'), findsOneWidget);
  });

  for (final disposition in const [
    ReportSyncDisposition.noChanges,
    ReportSyncDisposition.conflict,
    ReportSyncDisposition.blocked,
  ]) {
    testWidgets('${disposition.name} preview never exposes import', (
      tester,
    ) async {
      final gateway = _FakeExchangeGateway(disposition: disposition);
      await tester.pumpWidget(
        MaterialApp(
          home: ReportSyncExchangePage(
            exchangeType: ReportSyncExchangeType.food,
            gateway: gateway,
            fileGateway: _FakeFileGateway(),
            clipboardWriter: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('PASTE RESPONSE JSON'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('report-sync-response-input')),
          matching: find.byType(TextField),
        ),
        '{}',
      );
      await tester.scrollUntilVisible(
        find.text('VALIDATE'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('VALIDATE'));
      await tester.pumpAndSettle();
      expect(find.text(disposition.name.toUpperCase()), findsOneWidget);
      expect(find.text('IMPORT FOOD'), findsNothing);
    });
  }

  for (final width in [320.0, 390.0, 900.0, 1280.0]) {
    testWidgets('common exchange UI has no overflow at ${width.toInt()}px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final theme in [ThemeData.light(), ThemeData.dark()]) {
        for (final type in ReportSyncExchangeType.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: ReportSyncExchangePage(
                exchangeType: type,
                gateway: _FakeExchangeGateway(),
                fileGateway: _FakeFileGateway(),
                clipboardWriter: (_) async {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: type.stableId);
        }
      }
    });
  }
}

Widget _feedbackApp({required TouchRippleAudio audio, required Widget child}) =>
    MaterialApp(
      home: GlobalTouchRipple(audio: audio, child: child),
    );

Future<void> _validateAndConfirmImport(
  WidgetTester tester,
  String importLabel,
) async {
  final scrollable = find.byType(Scrollable).first;
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('report-sync-response-input')),
    250,
    scrollable: scrollable,
  );
  await tester.enterText(
    find.descendant(
      of: find.byKey(const ValueKey('report-sync-response-input')),
      matching: find.byType(TextField),
    ),
    '{"response":true}',
  );
  await tester.scrollUntilVisible(
    find.text('VALIDATE'),
    250,
    scrollable: scrollable,
  );
  await tester.tap(find.text('VALIDATE'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text(importLabel),
    250,
    scrollable: scrollable,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(importLabel));
  await tester.pumpAndSettle();
  await tester.tap(find.text('CONFIRM IMPORT'));
  await tester.pump();
  final skip = find.widgetWithText(TextButton, 'TAP TO SKIP');
  if (skip.evaluate().isNotEmpty) {
    await tester.tap(skip);
  }
  await tester.pumpAndSettle();
}

Future<void> _validateOnly(WidgetTester tester) async {
  final scrollable = find.byType(Scrollable).first;
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('report-sync-response-input')),
    250,
    scrollable: scrollable,
  );
  final input = find.byKey(const ValueKey('report-sync-response-input'));
  final field = tester.widget(input) is TextField
      ? input
      : find.descendant(of: input, matching: find.byType(TextField));
  await tester.enterText(field, '{"response":true}');
  await tester.scrollUntilVisible(
    find.text('VALIDATE'),
    250,
    scrollable: scrollable,
  );
  await tester.tap(find.text('VALIDATE'));
  await tester.pumpAndSettle();
}

StatusReportSyncSourceExport _statusSourceExport() {
  const digest =
      'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
  const canonicalText =
      'OPERATION REBOOT\nFORMAT: operation-reboot-status-source\n';
  const plainText =
      'OPERATION REBOOT\nFORMAT: operation-reboot-status-source\n'
      'EXPORTED AT: 2026-08-02T01:00:00.000Z\n'
      'SOURCE DIGEST: $digest\n';
  return StatusReportSyncSourceExport(
    source: const StatusReportSyncSource(
      operationDate: '2026-08-02',
      sourceRecordId: 'status:2026-08-02',
      sourceRecordVersion: 1,
      body: StatusReportSyncBodySource(weightKg: 80, bodyFatPercent: 20),
      recovery: StatusReportSyncRecoverySource(
        sleepDurationMinutes: 450,
        sleepScore: 80,
      ),
      condition: StatusReportSyncConditionSource(
        footPainLevel: 3,
        condition: 4,
        notes: null,
      ),
      work: StatusReportSyncWorkSource(
        workType: 'work',
        startTime: '09:00',
        endTime: '18:00',
        breakDurationMinutes: 60,
        workHours: 8,
      ),
      previousCarryoverConfirmed: true,
      previousDayComparison: StatusReportSyncPreviousDayComparison(
        previousOperationDate: '2026-08-01',
        previousStatusAvailable: true,
        weightDifferenceKg: '+0.1',
        bodyFatDifferencePoint: '-0.1',
      ),
    ),
    exportedAt: DateTime.utc(2026, 8, 2, 1),
    sourceDigest: digest,
    canonicalText: canonicalText,
    plainText: plainText,
  );
}

ReportSyncEnvelope _morningHolidayResponse() => const ReportSyncCodec().create(
  direction: ReportSyncDirection.response,
  exchangeType: ReportSyncExchangeType.morningBrief,
  exchangeId: 'morning-holiday-response',
  requestId: 'request-morning',
  operationDate: '2026-08-02',
  createdAt: DateTime.utc(2026, 8, 2),
  requestDigest: _FakeExchangeGateway.digest,
  payload: const {
    'source': {
      'sourceOperationDate': '2026-08-02',
      'sourceRecordId': 'status:2026-08-02',
    },
    'content': {
      'operationStatus': 'green',
      'situationAnalysis': {
        'body': 'BODY',
        'recovery': 'RECOVERY',
        'condition': 'CONDITION',
        'work': '公休日で実働だった。',
        'carryover': 'CARRYOVER',
        'overall': 'OVERALL',
      },
      'operatingPolicy': 'POLICY',
      'strategicResourceDecision': {
        'decision': 'DECISION',
        'targetResource': null,
        'rationale': 'RATIONALE',
        'execution': null,
      },
      'commanderIntent': 'INTENT',
      'actions': [
        {'text': 'ACTION', 'priority': 'high'},
      ],
    },
  },
);

HistoricalTrainingPreview _nullNameTrainingPreview() =>
    HistoricalTrainingPreview(
      exchangeId: 'training-null-name-preview',
      createdAt: DateTime.utc(2026, 8, 3),
      responseDigest: 'a' * 64,
      packageDigest: 'b' * 64,
      requestedStartDate: '2026-08-03',
      requestedEndDate: '2026-08-03',
      envelope: const {
        'payload': {
          'records': [
            {
              'operationDate': '2026-08-03',
              'sourceRecordId': null,
              'session': {
                'session': {'name': null, 'grade': 'sPlus'},
                'exercises': [
                  {'exerciseName': 'Bench Press'},
                ],
                'cardio': <Object?>[],
              },
            },
          ],
        },
      },
      records: const [
        HistoricalTrainingPreviewItem(
          index: 0,
          sourceRecordId: null,
          operationDate: '2026-08-03',
          sourceDigest: null,
          targetRecordId: null,
          domainDigest: null,
          persistedRecord: null,
          disposition: OperationSyncRecordDisposition.newRecord,
          issues: [],
        ),
      ],
    );

class _FakeExchangeGateway implements ReportSyncExchangeGateway {
  _FakeExchangeGateway({
    this.disposition = ReportSyncDisposition.create,
    this.preparation,
    this.previewError,
    this.legacyHistory = false,
    this.historyCount = 1,
    this.trainingPreview,
    this.eligibleDates = const [],
    this.applyError,
    this.applyGate,
    this.responseExchangeType = ReportSyncExchangeType.food,
    this.responseOverride,
  });

  static const digest =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  final ReportSyncDisposition disposition;
  final ReportSyncRequestPreparation? preparation;
  final Object? previewError;
  final bool legacyHistory;
  final int historyCount;
  final HistoricalTrainingPreview? trainingPreview;
  final List<String> eligibleDates;
  final Object? applyError;
  final Future<void>? applyGate;
  VoidCallback? onApplyCompleted;
  final ReportSyncExchangeType responseExchangeType;
  final ReportSyncEnvelope? responseOverride;
  int recordRequestCalls = 0;
  int applyCalls = 0;
  int previewCalls = 0;
  String? lastPreviewTargetDate;
  String? lastInstructionDate;
  Set<String>? lastSelectedMealIds;

  late final request = const ReportSyncCodec().create(
    direction: ReportSyncDirection.request,
    exchangeType: responseExchangeType,
    exchangeId: 'request-food',
    requestId: 'request-food',
    operationDate: '2026-08-02',
    createdAt: DateTime.utc(2026, 8, 2),
    requestDigest: ReportSyncCanonicalService.digest(const {'request': true}),
    payload: const {'request': true},
  );

  late final response = const ReportSyncCodec().create(
    direction: ReportSyncDirection.response,
    exchangeType: ReportSyncExchangeType.food,
    exchangeId: 'response-food',
    requestId: 'request-food',
    operationDate: '2026-08-02',
    createdAt: DateTime.utc(2026, 8, 2),
    requestDigest: digest,
    payload: responseExchangeType == ReportSyncExchangeType.dailyDebrief
        ? const {
            'analysis': {
              'commanderIntentEvaluation': null,
              'domainEvaluations': {
                'body': '体調は安定しました',
                'recovery': null,
                'condition': null,
                'work': '公休日で実働だった。',
                'nutrition': null,
                'hydration': null,
                'activity': null,
                'training': null,
              },
              'crossAnalysis': {
                'keyFactors': <Object?>[],
                'interactions': <Object?>[],
                'constraints': <Object?>[],
                'resources': <Object?>[],
              },
              'executionEvaluation': {
                'successes': <Object?>[],
                'adjustments': <Object?>[],
              },
              'nextDayHandoff': {'watchPoints': <Object?>[]},
            },
          }
        : const {
            'requestId': 'request-food',
            'requestDigest': digest,
            'operationDate': '2026-08-02',
            'meals': <Object?>[],
          },
  );

  @override
  Future<ReportSyncApplyResult> apply(
    ReportSyncResponsePreview preview, {
    Set<String>? selectedMealIds,
  }) async {
    applyCalls++;
    if (applyGate != null) await applyGate;
    if (applyError != null) throw applyError!;
    lastSelectedMealIds = selectedMealIds;
    onApplyCompleted?.call();
    return ReportSyncApplyResult(
      disposition,
      readBackVerified: true,
      mealCounts: selectedMealIds == null
          ? null
          : ReportSyncMealCounts(
              received: preview.foodMeals.length,
              selected: selectedMealIds.length,
              imported: selectedMealIds.length,
              conflict: preview.conflictCount,
            ),
    );
  }

  @override
  String encode(ReportSyncEnvelope envelope) => jsonEncode(envelope.toJson());

  @override
  Future<List<ReportSyncHistory>> history(
    ReportSyncExchangeType type,
  ) async => [
    for (var index = 0; index < historyCount; index++)
      ReportSyncHistory(
        recordVersion: legacyHistory ? 1 : 3,
        exchangeId: 'request-food-$index',
        exchangeType: type,
        direction: ReportSyncDirection.response,
        operationDate: '2026-08-02',
        requestId: 'request-food-$index',
        requestDigest: digest,
        startedAt: DateTime.utc(2026, 8, 2, index),
        completedAt: DateTime.utc(2026, 8, 2, index),
        result: ReportSyncHistoryResult.success,
        packageDigest: digest,
        receivedMealCount: type == ReportSyncExchangeType.food && !legacyHistory
            ? 4
            : null,
        selectedMealCount: type == ReportSyncExchangeType.food && !legacyHistory
            ? 2
            : null,
        importedMealCount: type == ReportSyncExchangeType.food && !legacyHistory
            ? 2
            : null,
        conflictMealCount: type == ReportSyncExchangeType.food && !legacyHistory
            ? 1
            : null,
        excludedMealCount: type == ReportSyncExchangeType.food && !legacyHistory
            ? 2
            : null,
        importedMealSnapshots:
            type == ReportSyncExchangeType.food && !legacyHistory
            ? const [
                MealData(
                  date: '2026-08-02',
                  mealType: 'Snack',
                  items: [
                    FoodItem(
                      name: 'History snack',
                      calories: 57.099999999999994,
                      protein: 1.9,
                      fat: 5.5,
                      carbohydrate: 24.2,
                      quantity: 4,
                      amount: 35,
                      baseAmount: 35,
                      baseUnit: FoodBaseUnit.g,
                      amountMode: FoodAmountMode.physicalAmount,
                    ),
                  ],
                  memo: '',
                  id: 'history-meal-1',
                ),
                MealData(
                  date: '2026-08-02',
                  mealType: 'Water',
                  items: [],
                  memo: '',
                  id: 'history-meal-2',
                  waterMl: 250,
                ),
              ]
            : const [],
      ),
  ];

  @override
  Future<Object?> importedRecord(
    ReportSyncExchangeType type,
    String localDate,
  ) async => null;

  @override
  String instruction(
    ReportSyncExchangeType type,
    ReportSyncRequestPreparation preparation,
  ) {
    lastInstructionDate = preparation.operationDate;
    if (type == ReportSyncExchangeType.morningBrief) {
      final source = preparation.sourceText;
      if (source == null) throw StateError('STATUS SOURCE READYが必要です。');
      return 'DAILY BRIEF SOURCE PROMPT\n'
          'SOURCE DATA START\n'
          '━━━━━━━━━━━━━━━━━━━━\n'
          '$source'
          '━━━━━━━━━━━━━━━━━━━━\n'
          'SOURCE DATA END';
    }
    return 'JSON ONLY';
  }

  @override
  Future<ReportSyncRequestPreparation> prepareRequest(
    ReportSyncExchangeType type, {
    String? targetDate,
    DailyLogValidationResult? currentOperationDateValidation,
  }) async =>
      preparation ??
      ReportSyncRequestPreparation(
        envelope: request,
        operationDate: targetDate ?? request.operationDate,
        sourceText: 'OPERATION REBOOT\nSOURCE: Meal Data',
        eligibleDates: eligibleDates,
      );

  @override
  Future<ReportSyncResponsePreview> previewResponse(
    ReportSyncExchangeType type,
    String rawResponse, {
    String? targetDate,
  }) async {
    if (previewError != null) throw previewError!;
    previewCalls++;
    lastPreviewTargetDate = targetDate;
    final historical = trainingPreview;
    if (historical != null) {
      return ReportSyncResponsePreview(
        envelope: null,
        disposition: ReportSyncDisposition.create,
        createCount: historical.newCount,
        noChangeCount: 0,
        conflictCount: 0,
        trainingPreview: historical,
      );
    }
    return ReportSyncResponsePreview(
      envelope: responseOverride ?? response,
      disposition: disposition,
      createCount: disposition == ReportSyncDisposition.create ? 1 : 0,
      noChangeCount:
          disposition == ReportSyncDisposition.create ||
              disposition == ReportSyncDisposition.noChanges
          ? 1
          : 0,
      conflictCount:
          disposition == ReportSyncDisposition.create ||
              disposition == ReportSyncDisposition.conflict
          ? 1
          : 0,
      foodMeals: disposition == ReportSyncDisposition.create
          ? const [
              FoodReportSyncMealPreview(
                meal: MealData(
                  date: '2026-08-02',
                  mealType: 'Lunch',
                  items: [
                    FoodItem(
                      name: 'Rice',
                      calories: 200,
                      protein: 4,
                      fat: 1,
                      carbohydrate: 44,
                      quantity: 1,
                      amount: 100,
                      baseAmount: 100,
                      baseUnit: FoodBaseUnit.g,
                      amountMode: FoodAmountMode.physicalAmount,
                    ),
                    FoodItem(
                      name: 'Donut 1個',
                      calories: 0,
                      protein: 0,
                      fat: 0,
                      carbohydrate: 0,
                      quantity: 4,
                    ),
                  ],
                  memo: '',
                  id: 'meal-1',
                ),
                disposition: FoodReportSyncMealDisposition.create,
              ),
              FoodReportSyncMealPreview(
                meal: MealData(
                  date: '2026-08-02',
                  mealType: 'Dinner',
                  items: [],
                  memo: '',
                  id: 'meal-conflict',
                  waterMl: 250,
                ),
                disposition: FoodReportSyncMealDisposition.conflict,
              ),
              FoodReportSyncMealPreview(
                meal: MealData(
                  date: '2026-08-02',
                  mealType: 'Snack',
                  items: [],
                  memo: '',
                  id: 'meal-no-change',
                  waterMl: 100,
                ),
                disposition: FoodReportSyncMealDisposition.noChanges,
              ),
            ]
          : const [],
    );
  }

  @override
  Future<void> recordRequest(ReportSyncEnvelope request) async {
    recordRequestCalls++;
  }
}

class _FakeClipboardGateway implements ReportSyncClipboardGateway {
  _FakeClipboardGateway({this.text});

  String? text;
  bool fails = false;
  final writes = <String>[];

  @override
  Future<String?> readText() async {
    if (fails) throw StateError('clipboard unavailable');
    return text;
  }

  @override
  Future<void> writeText(String text) async => writes.add(text);
}

class _FakeFileGateway implements BackupFileGateway {
  String? savedName;

  @override
  String? get origin => 'https://example.test';

  @override
  Future<BackupFileDelivery> shareOrSave({
    required String fileName,
    required String content,
  }) async {
    savedName = fileName;
    return BackupFileDelivery.downloaded;
  }

  @override
  Future<BackupSelectedFile?> selectJson() async => null;
}

class _RecordingTouchRippleAudio implements TouchRippleAudio {
  final played = <TouchFeedbackSound>[];

  @override
  void dispose() {}

  @override
  void playFromUserGesture(TouchFeedbackSound sound) => played.add(sound);

  @override
  void prepare() {}
}
