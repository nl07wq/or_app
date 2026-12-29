import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/services/daily_log_confirmation_validation.dart';
import 'package:or_app/features/command_center/models/daily_assessment.dart';
import 'package:or_app/features/command_center/models/daily_command_read_model.dart';
import 'package:or_app/features/command_center/widgets/daily_command_console.dart';
import 'package:or_app/features/operation_date/models/operation_state.dart';

void main() {
  testWidgets('ready finalize border and indicator follow their own cycles', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    var finalizeTaps = 0;
    final evidenceKey = GlobalKey();
    await tester.pumpWidget(
      _harness(
        controller,
        onFinalize: () => finalizeTaps++,
        captureKey: evidenceKey,
      ),
    );
    final button = find.byKey(const ValueKey('daily-command-finalize-button'));
    await tester.ensureVisible(button);
    await tester.pump();
    if (Platform.environment['FINALIZE_EVIDENCE'] == '1') {
      await _capture(tester, evidenceKey, 'finalize-ready-0000.png');
    }
    expect(tester.widget<TextButton>(button).onPressed, isNotNull);
    expect(
      tester
          .widget<CustomPaint>(
            find.byKey(const ValueKey('daily-command-finalize-frame')),
          )
          .foregroundPainter,
      isNotNull,
    );

    final indicator = find.byKey(
      const ValueKey('daily-command-finalize-indicator'),
    );
    final track = tester
        .getSize(
          find.byKey(const ValueKey('daily-command-finalize-indicator-track')),
        )
        .width;
    expect(track, greaterThan(0));
    final buttonRect = tester.getRect(button);
    final trackRect = tester.getRect(
      find.byKey(const ValueKey('daily-command-finalize-indicator-track')),
    );
    final titleRect = tester.getRect(find.text('FINALIZE DAY'));
    expect(buttonRect.height, greaterThanOrEqualTo(52));
    expect(trackRect.height, closeTo(1.25, .01));
    expect(titleRect.center.dy, lessThan(buttonRect.center.dy));
    expect(trackRect.top - titleRect.bottom, greaterThan(8));
    expect(trackRect.top, greaterThan(buttonRect.center.dy));
    expect(trackRect.right, closeTo(buttonRect.right - 8, 2));
    await tester.pump(const Duration(milliseconds: 750));
    expect(tester.getSize(indicator).width, closeTo(track * .5, 2));
    if (Platform.environment['FINALIZE_EVIDENCE'] == '1') {
      await _capture(tester, evidenceKey, 'finalize-indicator-0750.png');
    }
    await tester.pump(const Duration(milliseconds: 750));
    if (Platform.environment['FINALIZE_EVIDENCE'] == '1') {
      await _capture(tester, evidenceKey, 'finalize-indicator-1500.png');
    }
    final full = tester.getSize(indicator).width;
    expect(full, closeTo(track, 1));
    await tester.pump(const Duration(milliseconds: 2400));
    expect(tester.getSize(indicator).width, closeTo(full, 1));
    if (Platform.environment['FINALIZE_EVIDENCE'] == '1') {
      await _capture(tester, evidenceKey, 'finalize-indicator-3900.png');
    }
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getSize(indicator).width, lessThan(track * .06));

    await tester.tap(button);
    await tester.pump();
    expect(finalizeTaps, 1);
    await tester.tap(button);
    await tester.pump();
    expect(finalizeTaps, 1);
    expect(find.text('DAILY CLOSE IN PROGRESS'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 900));
    expect(indicator, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blocked, processing, and finalized states do not animate', (
    tester,
  ) async {
    for (final state in [
      (ready: false, busy: false, finalized: false, text: 'FINALIZE BLOCKED'),
      (
        ready: false,
        busy: true,
        finalized: false,
        text: 'DAILY CLOSE IN PROGRESS',
      ),
      (ready: false, busy: false, finalized: true, text: 'DAY FINALIZED'),
    ]) {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _harness(
          controller,
          ready: state.ready,
          busy: state.busy,
          finalized: state.finalized,
        ),
      );
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const ValueKey('daily-command-finalize-button')),
      );
      expect(find.text(state.text), findsWidgets);
      expect(
        find.byKey(const ValueKey('daily-command-finalize-indicator')),
        findsNothing,
      );
      await tester.pump(const Duration(seconds: 4));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('reduced motion keeps a static partial indicator', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _harness(controller, disableAnimations: true, onFinalize: () {}),
    );
    final button = find.byKey(const ValueKey('daily-command-finalize-button'));
    await tester.ensureVisible(button);
    await tester.pump();
    final indicator = find.byKey(
      const ValueKey('daily-command-finalize-indicator'),
    );
    final initial = tester.getSize(indicator).width;
    expect(initial, greaterThan(0));
    await tester.pump(const Duration(seconds: 5));
    expect(tester.getSize(indicator).width, closeTo(initial, 1));
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('finalize control fits ${width}dp at text scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(_harness(controller, textScale: scale));
        await tester.ensureVisible(
          find.byKey(const ValueKey('daily-command-finalize-button')),
        );
        expect(
          tester
              .getSize(
                find.byKey(const ValueKey('daily-command-finalize-button')),
              )
              .width,
          greaterThan(width * .6),
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}

Widget _harness(
  ScrollController controller, {
  bool ready = true,
  bool busy = false,
  bool finalized = false,
  bool disableAnimations = false,
  double textScale = 1,
  VoidCallback? onFinalize,
  GlobalKey? captureKey,
}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: disableAnimations,
    ),
    child: captureKey == null
        ? child!
        : RepaintBoundary(key: captureKey, child: child!),
  ),
  home: Scaffold(
    body: SizedBox(
      width: double.infinity,
      height: 760,
      child: DailyCommandConsole(
        model: _model(),
        assessment: DailyAssessment(
          operationDate: '2026-12-25',
          assessments: const [],
          primaryConstraints: const [],
          availableResources: const [],
        ),
        targets: null,
        debriefRecorded: true,
        savedFinalization: finalized,
        selected: true,
        scrollController: controller,
        cycleLabel: 'FINALIZE READY',
        cycleHelp: '',
        onOpenReport: (_) {},
        buildLog: (builder) => Builder(
          builder: (context) => builder(
            context,
            finalized
                ? OperationPhase.finalizedPendingBackup
                : busy
                ? OperationPhase.finalizing
                : OperationPhase.awaitingDebrief,
            ready,
            busy,
            false,
            onFinalize,
          ),
        ),
      ),
    ),
  ),
);

Future<void> _capture(
  WidgetTester tester,
  GlobalKey key,
  String fileName,
) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory('build/finalize-day-evidence');
    await directory.create(recursive: true);
    await File(
      '${directory.path}/$fileName',
    ).writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

DailyCommandReadModel _model() {
  const complete = DailyLogModuleCompleteness(
    state: DailyLogCompletenessState.complete,
  );
  const validation = DailyLogValidationResult(
    statusValid: true,
    foodValid: true,
    activityValid: true,
    trainingValid: true,
    trainingRecorded: false,
    statusCompleteness: complete,
    foodCompleteness: complete,
    activityCompleteness: complete,
  );
  return DailyCommandReadModel(
    operationDate: '2026-12-25',
    persistentPhase: OperationPhase.awaitingDebrief,
    cycleState: DailyCommandCycleState.finalizeReady,
    operationStatus: null,
    statusReason: '',
    statusReasonSummary: '',
    commanderIntent: null,
    morningBriefSummary: null,
    statusModuleState: DailyCommandModuleState.recorded,
    foodModuleState: DailyCommandModuleState.recorded,
    trainingModuleState: DailyCommandModuleState.optionalMissing,
    activityModuleState: DailyCommandModuleState.recorded,
    validation: validation,
    finalizeBlockingReasons: const [],
    backupState: DailyCommandBackupState.notRequired,
    lastUpdatedAt: DateTime(2026, 12, 25),
    isHistoricalView: false,
    estimatedTotalBurnKcal: null,
  );
}
