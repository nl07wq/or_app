import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:or_app/core/widgets/operation_button.dart';
import 'package:or_app/core/services/touch_ripple_audio.dart';
import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';
import 'package:or_app/features/body_history/theme/history_metric_color_registry.dart';
import 'package:or_app/features/command_center/pages/command_center_page.dart';
import 'package:or_app/features/daily_aggregate/models/daily_aggregate_v1.dart';
import 'package:or_app/features/operation_date/models/operation_local_date.dart';
import 'package:or_app/features/periodic_report/models/periodic_report.dart';
import 'package:or_app/features/periodic_report/pages/periodic_report_page.dart';
import 'package:or_app/features/periodic_report/services/periodic_report_presentation_formatter.dart';
import 'package:or_app/features/periodic_report/services/periodic_report_fact_service.dart';
import 'package:or_app/features/periodic_report/widgets/periodic_report_chart.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';
import 'package:or_app/features/themes/base_camp/base_camp_retro_terminal.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_communication_motion.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_access_key.dart';
import 'package:or_app/features/training/services/exercise_name_localization.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';

void main() {
  tearDown(AppRepositoryRegistry.resetForTesting);

  test('FINALIZE candidates retain weekly monthly yearly order', () {
    expect(periodicReportTypesForFinalizedDate(DateTime(2027, 1, 31)), [
      PeriodicReportType.weekly,
      PeriodicReportType.monthly,
    ]);
    expect(periodicReportTypesForFinalizedDate(DateTime(2027, 12, 31)), [
      PeriodicReportType.monthly,
      PeriodicReportType.yearly,
    ]);
  });

  test('FINALIZE candidates skip existing stable report identities', () async {
    final pending = await pendingPeriodicReportTypesForFinalizedDate(
      DateTime(2028, 12, 31),
      (periodId) async => periodId.startsWith('weekly:'),
    );

    expect(pending, [PeriodicReportType.monthly, PeriodicReportType.yearly]);
  });

  test(
    'Sunday FINALIZE opens the completed weekly report even when it exists',
    () async {
      final opened = <PeriodicReportType>[];
      await runPeriodicReportWorkflowForFinalizedDate(
        finalizedDate: DateTime(2026, 8, 30),
        openReport: (type) async {
          opened.add(type);
          return false;
        },
      );

      expect(opened, [PeriodicReportType.weekly]);
    },
  );

  test('non-Sunday FINALIZE does not open a weekly report', () async {
    var opened = false;
    await runPeriodicReportWorkflowForFinalizedDate(
      finalizedDate: DateTime(2026, 8, 25),
      openReport: (_) async {
        opened = true;
        return true;
      },
    );

    expect(opened, isFalse);
  });

  for (final entry in const [
    (
      PeriodicReportType.weekly,
      BaseCampCommunicationKind.weeklyReport,
      'WEEKLY REPORT',
    ),
    (
      PeriodicReportType.monthly,
      BaseCampCommunicationKind.monthlyReport,
      'MONTHLY REPORT',
    ),
    (
      PeriodicReportType.yearly,
      BaseCampCommunicationKind.yearlyReport,
      'YEARLY REPORT',
    ),
  ]) {
    testWidgets('BASE CAMP ${entry.$1.name} apply uses ${entry.$3} motion', (
      tester,
    ) async {
      final task = Completer<String>();
      String? result;
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => BaseCampScreenEntry(
            screen: BaseCampScreen.commandCenter,
            child: child!,
          ),
          home: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                result = await runPeriodicReportApplyPresentation(
                  context,
                  reportType: entry.$1,
                  task: () {
                    calls++;
                    return task.future;
                  },
                );
              },
              child: const Text('APPLY REPORT'),
            ),
          ),
        ),
      );

      expect(baseCampCommunicationKindForPeriodicReport(entry.$1), entry.$2);
      await tester.tap(find.text('APPLY REPORT'));
      await tester.pump();
      expect(find.byType(BaseCampCommunicationMotion), findsNothing);
      expect(calls, 1);
      task.complete('saved');
      await tester.pump();
      await tester.pump();
      expect(find.text(entry.$3), findsOneWidget);
      expect(find.text('CONNECTING...'), findsOneWidget);
      expect(find.text('RECEIVED'), findsNothing);
      await tester.pump(baseCampCommunicationConnectingDuration);
      expect(find.text('RECEIVING...'), findsOneWidget);

      await tester.pump(baseCampCommunicationTransferDuration);
      expect(find.text('RECEIVED'), findsOneWidget);
      expect(result, isNull);
      await tester.pump(
        baseCampCommunicationCompletionHold - const Duration(milliseconds: 1),
      );
      expect(find.text('RECEIVED'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(result, 'saved');
      expect(calls, 1);
    });
  }

  testWidgets('STANDARD periodic apply remains direct and motion-free', (
    tester,
  ) async {
    var calls = 0;
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              result = await runPeriodicReportApplyPresentation(
                context,
                reportType: PeriodicReportType.weekly,
                task: () async {
                  calls++;
                  return 'saved';
                },
              );
            },
            child: const Text('APPLY REPORT'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('APPLY REPORT'));
    await tester.pump();
    expect(result, 'saved');
    expect(calls, 1);
    expect(find.byType(BaseCampCommunicationMotion), findsNothing);
    expect(find.text('RECEIVING...'), findsNothing);
  });

  testWidgets(
    'Sunday report route uses the canonical Periodic Report workspace',
    (tester) async {
      await _install(operationDate: '2026-08-31');
      await _pump(
        tester,
        width: 390,
        child: PeriodicReportPage(
          initialType: PeriodicReportType.weekly,
          initialAnchor: DateTime(2026, 8, 30),
        ),
      );

      expect(find.byType(PeriodicReportWorkspace), findsOneWidget);
      expect(find.text('PERIODIC REPORT'), findsOneWidget);
      final weeklyPanel = tester.widget<PeriodicReportPanel>(
        find.byWidgetPredicate(
          (widget) =>
              widget is PeriodicReportPanel &&
              widget.reportType == PeriodicReportType.weekly,
        ),
      );
      expect(weeklyPanel.initialAnchor, DateTime(2026, 8, 30));
    },
  );

  test('presentation formatter preserves numeric meaning', () {
    expect(periodicReportDecimal(30485.04), '30,485.0');
    expect(periodicReportDecimal(-30485.04), '-30,485.0');
    expect(periodicReportInteger(187358), '187,358');
    expect(periodicReportNumber(1000), '1,000');
    expect(periodicReportDurationMinutes(369.9), '6:10');
  });

  test('timestamp invariant failure maps to a human-facing message', () {
    final error = FormatException('completedAt precedes startedAt.');

    expect(periodicReportErrorMessage(error), 'REPORT TIME INVALID');
    expect(
      periodicReportErrorMessage(const FormatException('other failure')),
      contains('other failure'),
    );
  });

  test('incomplete periods map only the expected domain failure', () {
    final error = IncompletePeriodicReportException(
      reportType: PeriodicReportType.monthly,
      periodEnd: DateTime(2026, 8, 31),
      currentOperationDate: DateTime(2026, 8, 31),
    );
    expect(periodicReportErrorMessage(error), contains('日次FINALIZE'));
    expect(
      periodicReportErrorMessage(StateError('unexpected')),
      contains('unexpected'),
    );
  });

  test(
    'presentation identities map existing period metadata by report type',
    () {
      expect(
        periodicReportPresentationIdentity(
          PeriodicReportType.weekly,
          '2026-08-17',
          1,
        ),
        'WR-2026-08-17',
      );
      expect(
        periodicReportPresentationIdentity(
          PeriodicReportType.monthly,
          '2026-07-01',
          2,
        ),
        'MR-2026-07-Rev2',
      );
      expect(
        periodicReportPresentationIdentity(
          PeriodicReportType.yearly,
          '2025-01-01',
          3,
        ),
        'YR-2025-Rev3',
      );
      expect(
        periodicReportPresentationIdentity(
          PeriodicReportType.monthly,
          '2026-07-01',
          1,
        ),
        'MR-2026-07',
      );
      expect(
        periodicReportPresentationIdentity(
          PeriodicReportType.yearly,
          '2025-01-01',
          1,
        ),
        'YR-2025',
      );
    },
  );

  for (final width in [320.0, 390.0, 900.0, 1280.0]) {
    testWidgets('Periodic Report panel has no overflow at ${width.toInt()}px', (
      tester,
    ) async {
      await _install(operationDate: '2026-08-31');
      await _pump(
        tester,
        width: width,
        child: const PeriodicReportPanel(reportType: PeriodicReportType.weekly),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('WEEKLY REPORT'), findsOneWidget);
      expect(find.text('2026-08-24 — 2026-08-30'), findsOneWidget);
      expect(find.text('CREATE REPORT'), findsOneWidget);
    });
  }

  testWidgets('record identity cards stay responsive for every report type', (
    tester,
  ) async {
    final fixture = await _install(operationDate: '2026-09-01');
    for (final entry in const [
      (
        PeriodicReportType.weekly,
        '2026-08-24',
        'WR-2026-08-24',
        '2026-08-24 — 2026-08-30',
      ),
      (PeriodicReportType.monthly, '2026-07-01', 'MR-2026-07', '2026-07'),
      (PeriodicReportType.yearly, '2025-01-01', 'YR-2025', '2025'),
    ]) {
      _seedReport(fixture.database, _report(entry.$1, entry.$2));
      for (final width in [320.0, 390.0, 900.0, 1280.0]) {
        await _pump(
          tester,
          width: width,
          height: 1600,
          child: PeriodicReportPanel(
            key: ValueKey('${entry.$1.name}-$width'),
            reportType: entry.$1,
            initialAnchor: DateTime.parse(entry.$2),
          ),
        );

        final header = find.byKey(
          const ValueKey('periodic-report-header-card'),
        );
        expect(header, findsOneWidget);
        final headerContainer = tester.widget<Container>(header);
        final headerDecoration = headerContainer.decoration! as BoxDecoration;
        expect(
          headerDecoration.color,
          Theme.of(tester.element(header)).colorScheme.surfaceContainerHighest,
        );
        expect(
          find.descendant(
            of: header,
            matching: find.byKey(
              const ValueKey('periodic-report-identity-icon'),
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: header, matching: find.text(entry.$3)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: header, matching: find.text(entry.$4)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: header, matching: find.text('CREATE REVISION')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('periodic-report-create-revision')),
          findsOneWidget,
        );
        expect(find.textContaining('Rev1'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('period navigator preserves previous and next semantics', (
    tester,
  ) async {
    await _install(operationDate: '2027-02-01');
    for (final entry in [
      (
        PeriodicReportType.weekly,
        DateTime(2026, 8, 24),
        '2026-08-17 — 2026-08-23',
        '2026-08-24 — 2026-08-30',
      ),
      (PeriodicReportType.monthly, DateTime(2026, 7), '2026-06', '2026-07'),
      (PeriodicReportType.yearly, DateTime(2025), '2024', '2025'),
    ]) {
      await _pump(
        tester,
        width: 390,
        child: PeriodicReportPanel(
          key: ValueKey('navigator-${entry.$1.name}'),
          reportType: entry.$1,
          initialAnchor: entry.$2,
        ),
      );

      await tester.tap(find.byTooltip('PREVIOUS PERIOD'));
      await tester.pumpAndSettle();
      expect(find.text(entry.$3), findsOneWidget);
      await tester.tap(find.byTooltip('NEXT PERIOD'));
      await tester.pumpAndSettle();
      expect(find.text(entry.$4), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('period tabs and navigation own one page flip per transition', (
    tester,
  ) async {
    await _install(operationDate: '2027-02-01');
    final audio = _RecordingTouchRippleAudio();
    await _pump(
      tester,
      width: 390,
      child: const PeriodicReportWorkspace(),
      feedbackAudio: audio,
    );

    for (final label in ['MONTHLY', 'YEARLY', 'WEEKLY']) {
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
      expect(
        audio.played,
        List.filled(
          ['MONTHLY', 'YEARLY', 'WEEKLY'].indexOf(label) + 1,
          TouchFeedbackSound.pageFlip,
        ),
        reason: label,
      );
    }

    await tester.tap(find.text('WEEKLY').first);
    await tester.pumpAndSettle();
    expect(audio.played, hasLength(3));

    await tester.tap(find.byTooltip('PREVIOUS PERIOD'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('NEXT PERIOD'));
    await tester.pumpAndSettle();
    expect(audio.played, hasLength(5));
    expect(audio.played, everyElement(TouchFeedbackSound.pageFlip));
  });

  testWidgets('weekly report uses semantic cards and formal daily charts', (
    tester,
  ) async {
    final fixture = await _install(operationDate: '2026-09-01');
    final report = _report(
      PeriodicReportType.weekly,
      '2026-08-24',
      revision: 2,
    );
    _seedReport(fixture.database, report);
    await fixture.container.dailyAggregates.put(
      _daily(
        '2026-08-24',
        weight: 98.33,
        steps: 8000,
        calories: 2208.57,
        conditionLevel: 2,
      ),
    );
    await fixture.container.dailyAggregates.put(
      _daily(
        '2026-08-26',
        weight: 97.91,
        steps: 9200,
        calories: 2100,
        conditionLevel: 4,
      ),
    );

    await _pump(
      tester,
      width: 390,
      height: 9000,
      child: PeriodicReportPanel(
        reportType: PeriodicReportType.weekly,
        initialAnchor: DateTime(2026, 8, 24),
      ),
    );

    expect(find.text('WR-2026-08-24-Rev2'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('periodic-report-header-card')),
      findsOneWidget,
    );
    expect(find.text('REV 2'), findsNothing);
    expect(find.text('LATEST'), findsNothing);
    for (final key in [
      'overall-summary',
      'body',
      'nutrition',
      'calorie-balance',
      'activity',
      'recovery',
      'training',
      'condition',
      'operation',
      'next-period-focus',
    ]) {
      expect(
        find.byKey(ValueKey('periodic-report-section-$key')),
        findsOneWidget,
      );
    }
    final trainingChart = tester.widget<PeriodicReportBarChart>(
      find.byKey(const ValueKey('periodic-report-chart-weekly-training')),
    );
    final conditionChart = tester.widget<PeriodicReportBarChart>(
      find.byKey(const ValueKey('periodic-report-chart-weekly-condition')),
    );
    expect(trainingChart.points, hasLength(7));
    expect(trainingChart.points[0].value, 1);
    expect(trainingChart.points[1].value, isNull);
    expect(trainingChart.points[2].tooltip, '記録あり');
    expect(conditionChart.points[0].value, 2);
    expect(conditionChart.points[1].value, isNull);
    expect(conditionChart.points[2].value, 4);
    expect(conditionChart.points[2].tooltip, 'LV.4');
    expect(find.text('AVAILABLE DAYS'), findsOneWidget);
    expect(find.text('EXPECTED DAYS'), findsOneWidget);
    expect(find.text('ACHIEVEMENT RATE'), findsOneWidget);
    expect(find.text('29%'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('periodic-report-chart-weightKg')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('periodic-report-chart-officialSteps')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('periodic-report-chart-intakeCaloriesKcal')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('periodic-report-chart-calorieBalanceKcal')),
      findsOneWidget,
    );
    expect(find.textContaining('AVERAGE 98.3'), findsOneWidget);
    expect(find.textContaining('TOTAL 17,200'), findsOneWidget);
    expect(find.textContaining('98.33'), findsNothing);
    expect(find.text('AVERAGE 7:00 / MIN 6:00 / MAX 8:00'), findsOneWidget);
    expect(find.textContaining(exerciseDisplayName('Squat')), findsOneWidget);
    expect(find.textContaining('Custom Rope Pull'), findsOneWidget);
    expect(report.facts.metrics['sleepDurationMinutes']!.average, 420);
    expect(report.facts.exercisesPerformed, ['Squat', 'Custom Rope Pull']);
    expect(
      find.byKey(const ValueKey('periodic-report-previous-revisions')),
      findsOneWidget,
    );
    final revisionAction = find.byKey(
      const ValueKey('periodic-report-create-revision'),
    );
    expect(revisionAction, findsOneWidget);
    expect(
      tester.getTopLeft(revisionAction).dy,
      greaterThan(
        tester
            .getTopLeft(
              find.byKey(
                const ValueKey('periodic-report-section-next-period-focus'),
              ),
            )
            .dy,
      ),
    );

    final chart = tester.widget<PeriodicReportChart>(
      find.byKey(const ValueKey('periodic-report-chart-weightKg')),
    );
    final bodyFatChart = tester.widget<PeriodicReportChart>(
      find.byKey(const ValueKey('periodic-report-chart-bodyFatPercent')),
    );
    final caloriesChart = tester.widget<PeriodicReportChart>(
      find.byKey(const ValueKey('periodic-report-chart-intakeCaloriesKcal')),
    );
    final balanceChart = tester.widget<PeriodicReportChart>(
      find.byKey(const ValueKey('periodic-report-chart-calorieBalanceKcal')),
    );
    final stepsChart = tester.widget<PeriodicReportChart>(
      find.byKey(const ValueKey('periodic-report-chart-officialSteps')),
    );
    final sleepDurationChart = tester.widget<PeriodicReportChart>(
      find.byKey(const ValueKey('periodic-report-chart-sleepDurationMinutes')),
    );
    final sleepScoreChart = tester.widget<PeriodicReportChart>(
      find.byKey(const ValueKey('periodic-report-chart-sleepScore')),
    );
    expect(chart.metricColorKey, HistoryMetricColorKey.weight);
    expect(bodyFatChart.metricColorKey, HistoryMetricColorKey.bodyFat);
    expect(caloriesChart.metricColorKey, HistoryMetricColorKey.intakeCalories);
    expect(balanceChart.metricColorKey, HistoryMetricColorKey.calorieBalance);
    expect(stepsChart.metricColorKey, isNull);
    expect(sleepDurationChart.metricColorKey, isNull);
    expect(sleepScoreChart.metricColorKey, isNull);
    expect(chart.points.map((point) => point.x), [0, 2]);
    expect(chart.points.any((point) => point.value == 0), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('monthly report keeps all daily facts in the available width', (
    tester,
  ) async {
    final fixture = await _install(operationDate: '2026-08-01');
    final report = _report(PeriodicReportType.monthly, '2026-07-01');
    _seedReport(fixture.database, report);
    for (var day = 1; day <= 31; day++) {
      await fixture.container.dailyAggregates.put(
        _daily(
          '2026-07-${day.toString().padLeft(2, '0')}',
          weight: 98 - day / 20,
          steps: 7000 + day,
          calories: 2000 + day.toDouble(),
        ),
      );
    }

    for (final width in [320.0, 390.0, 900.0, 1280.0]) {
      await _pump(
        tester,
        width: width,
        height: 5000,
        child: PeriodicReportPanel(
          reportType: PeriodicReportType.monthly,
          initialAnchor: DateTime(2026, 7),
        ),
      );

      expect(find.text('MONTHLY REPORT'), findsOneWidget);
      expect(find.text('2026-07'), findsOneWidget);
      final chart = tester.widget<PeriodicReportChart>(
        find.byKey(const ValueKey('periodic-report-chart-weightKg')),
      );
      expect(chart.maximumIndex, 30);
      expect(chart.points, hasLength(31));
      expect(chart.points.first.label, '1');
      expect(chart.points.last.label, '31');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('periodic-report-chart-weightKg')),
          matching: find.text('30'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('periodic-report-chart-weightKg')),
          matching: find.text('31'),
        ),
        findsNothing,
      );
      final lineChart = tester.widget<LineChart>(
        find.descendant(
          of: find.byKey(const ValueKey('periodic-report-chart-weightKg')),
          matching: find.byType(LineChart),
        ),
      );
      final leftTitles = lineChart.data.titlesData.leftTitles.sideTitles;
      expect(leftTitles.minIncluded, isFalse);
      expect(leftTitles.maxIncluded, isFalse);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('periodic-report-chart-weightKg')),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('yearly charts use generated monthly report facts only', (
    tester,
  ) async {
    final fixture = await _install(operationDate: '2026-01-01');
    final yearly = _report(PeriodicReportType.yearly, '2025-01-01');
    _seedReport(fixture.database, yearly);
    _seedReport(
      fixture.database,
      _report(PeriodicReportType.monthly, '2025-01-01', weightAverage: 99),
    );
    _seedReport(
      fixture.database,
      _report(PeriodicReportType.monthly, '2025-12-01', weightAverage: 94),
    );

    await _pump(
      tester,
      width: 900,
      height: 6000,
      child: PeriodicReportPanel(
        reportType: PeriodicReportType.yearly,
        initialAnchor: DateTime(2025),
      ),
    );

    expect(find.text('YEARLY REPORT'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);
    final weightChart = tester.widget<PeriodicReportChart>(
      find.byKey(const ValueKey('periodic-report-chart-weightKg')),
    );
    expect(weightChart.maximumIndex, 11);
    expect(weightChart.points.map((point) => point.label), ['JAN', 'DEC']);
    expect(
      find.byKey(const ValueKey('periodic-report-chart-trainingSessionCount')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final (type, start) in const [
    (PeriodicReportType.weekly, '2026-08-24'),
    (PeriodicReportType.monthly, '2026-08-01'),
    (PeriodicReportType.yearly, '2025-01-01'),
  ]) {
    testWidgets('BASE CAMP ${type.name} import keeps dark JSON while editing', (
      tester,
    ) async {
      final fixture = await _install(operationDate: '2026-09-08');
      final report = _report(type, start);
      _seedReport(fixture.database, report);
      if (type == PeriodicReportType.yearly) {
        _seedReport(
          fixture.database,
          _report(PeriodicReportType.monthly, start),
        );
      } else {
        await fixture.container.dailyAggregates.put(
          _daily(start, weight: 98, steps: 8000, calories: 2100),
        );
      }
      final original = fixture.database.rawRecord(
        IndexedDbStoreNames.periodicReportRecords,
        report.id,
      );
      await _pump(
        tester,
        width: 320,
        height: 850,
        child: BaseCampScreenEntry(
          screen: BaseCampScreen.commandCenter,
          child: PeriodicReportPage(
            initialType: type,
            initialAnchor: DateTime.parse(start),
          ),
        ),
      );
      final revision = find.byKey(
        const ValueKey('periodic-report-create-revision'),
      );
      final action = find.descendant(
        of: revision,
        matching: find.byType(BaseCampAccessKey),
      );
      tester.widget<BaseCampAccessKey>(action).onPressed!();
      await tester.pumpAndSettle();
      final input = find.byKey(
        const ValueKey('periodic-report-response-input'),
      );
      await tester.ensureVisible(input);
      await tester.pumpAndSettle();
      TextField field() => tester.widget<TextField>(input);
      expect(field().decoration!.labelText, 'PASTE RESPONSE JSON');
      expect(
        field().decoration!.floatingLabelBehavior,
        FloatingLabelBehavior.never,
      );
      expect(field().decoration!.fillColor, const Color(0xff030b05));
      expect(field().controller!.text, isEmpty);

      await tester.tap(input);
      await tester.pump();
      final editable = find.descendant(
        of: input,
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
      const payload = '{"text":"長い日本語の分析と English instructions"}';
      await tester.enterText(input, payload);
      expect(field().controller!.text, payload);
      expect(field().decoration!.fillColor, const Color(0xff030b05));
      await tester.ensureVisible(find.text('VALIDATE'));
      await tester.tap(find.text('VALIDATE'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('CLEAR'));
      await tester.tap(find.text('CLEAR'));
      await tester.pumpAndSettle();
      expect(field().controller!.text, isEmpty);
      expect(
        fixture.database.rawRecord(
          IndexedDbStoreNames.periodicReportRecords,
          report.id,
        ),
        original,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('import action bar clears transient state but keeps report', (
    tester,
  ) async {
    final fixture = await _install(operationDate: '2026-09-01');
    final report = _report(PeriodicReportType.weekly, '2026-08-24');
    _seedReport(fixture.database, report);
    await fixture.container.dailyAggregates.put(
      _daily('2026-08-24', weight: 98, steps: 8000, calories: 2100),
    );
    final original = fixture.database.rawRecord(
      IndexedDbStoreNames.periodicReportRecords,
      report.id,
    );

    await _pump(
      tester,
      width: 320,
      height: 1600,
      child: PeriodicReportPanel(
        reportType: PeriodicReportType.weekly,
        initialAnchor: DateTime(2026, 8, 24),
      ),
    );
    final revisionAction = find.byKey(
      const ValueKey('periodic-report-create-revision'),
    );
    await tester.ensureVisible(revisionAction);
    await tester.pumpAndSettle();
    tester.widget<OperationButton>(revisionAction).onPressed!();
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('periodic-report-response-action-bar')),
      findsOneWidget,
    );
    expect(find.byIcon(Symbols.content_paste), findsOneWidget);
    expect(find.byIcon(Symbols.backspace), findsOneWidget);
    expect(find.byIcon(Symbols.fact_check), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('periodic-report-response-input')),
      'temporary response',
    );
    await tester.tap(find.text('VALIDATE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CLEAR'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('periodic-report-response-input')),
    );
    expect(field.controller!.text, isEmpty);
    expect(find.text('WR-2026-08-24'), findsOneWidget);
    expect(find.textContaining('Rev1'), findsNothing);
    expect(
      fixture.database.rawRecord(
        IndexedDbStoreNames.periodicReportRecords,
        report.id,
      ),
      original,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'BASE CAMP analysis preserves all three formal period identities',
    (tester) async {
      final fixture = await _install(operationDate: '2026-09-08');
      for (final (type, start, id) in [
        (PeriodicReportType.weekly, '2026-08-24', 'WR-2026-08-24'),
        (PeriodicReportType.monthly, '2026-08-01', 'MR-2026-08'),
        (PeriodicReportType.yearly, '2025-01-01', 'YR-2025'),
      ]) {
        _seedReport(fixture.database, _report(type, start));
        await _pump(
          tester,
          width: 320,
          height: 710,
          child: BaseCampScreenEntry(
            key: ValueKey(type),
            screen: BaseCampScreen.commandCenter,
            child: BaseCampRetroTerminalScreen(
              child: PeriodicReportWorkspace(
                initialType: type,
                initialAnchor: DateTime.parse(start),
              ),
            ),
          ),
        );
        expect(find.text('OR-APP // ANALYSIS'), findsOneWidget);
        expect(find.text(id), findsOneWidget);
        expect(find.text('OVERALL SUMMARY'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}

Future<_Fixture> _install({required String operationDate}) async {
  final database = FakeIndexedDbDatabase();
  final container = AppRepositoryContainer.indexedDb(database);
  await container.operationState.createInitial(
    OperationLocalDate.parse(operationDate),
  );
  AppRepositoryRegistry.install(container);
  return _Fixture(database: database, container: container);
}

Future<void> _pump(
  WidgetTester tester, {
  required double width,
  double height = 900,
  required Widget child,
  TouchRippleAudio? feedbackAudio,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      builder: feedbackAudio == null
          ? null
          : (context, routeChild) => GlobalTouchRipple(
              audio: feedbackAudio,
              child: routeChild ?? const SizedBox.shrink(),
            ),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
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

void _seedReport(FakeIndexedDbDatabase database, PeriodicReportRecord report) {
  database.seed(
    IndexedDbStoreNames.periodicReportRecords,
    report.id,
    report.toRecord(),
  );
}

PeriodicReportRecord _report(
  PeriodicReportType type,
  String startDate, {
  int revision = 1,
  double weightAverage = 98.33,
}) {
  final start = DateTime.parse(startDate);
  final end = switch (type) {
    PeriodicReportType.weekly => start.add(const Duration(days: 6)),
    PeriodicReportType.monthly => DateTime(start.year, start.month + 1, 0),
    PeriodicReportType.yearly => DateTime(start.year, 12, 31),
  };
  final expectedDays = end.difference(start).inDays + 1;
  final facts = PeriodicReportFacts(
    reportType: type,
    periodId: switch (type) {
      PeriodicReportType.weekly => 'weekly:$startDate',
      PeriodicReportType.monthly => 'monthly:${startDate.substring(0, 7)}',
      PeriodicReportType.yearly => 'yearly:${startDate.substring(0, 4)}',
    },
    startDate: startDate,
    endDate: end.toIso8601String().substring(0, 10),
    expectedDailyCount: expectedDays,
    availableDailyCount: 2,
    missingDailyDates: const [],
    sourceMonthlyFactIds: const [],
    missingMonthlyFactIds: const [],
    metrics: {
      'weightKg': PeriodicMetricFact(
        sampleCount: 2,
        average: weightAverage,
        start: weightAverage + 0.5,
        end: weightAverage - 0.5,
        change: -1,
      ),
      'bodyFatPercent': const PeriodicMetricFact(
        sampleCount: 2,
        average: 31.98,
      ),
      'intakeCaloriesKcal': const PeriodicMetricFact(
        sampleCount: 2,
        total: 4308.57,
        average: 2154.285,
      ),
      'proteinG': const PeriodicMetricFact(
        sampleCount: 2,
        total: 240,
        average: 120,
      ),
      'fatG': const PeriodicMetricFact(sampleCount: 2, total: 120, average: 60),
      'carbsG': const PeriodicMetricFact(
        sampleCount: 2,
        total: 400,
        average: 200,
      ),
      'calorieBalanceKcal': const PeriodicMetricFact(
        sampleCount: 2,
        total: -983.39,
        average: -491.695,
      ),
      'officialSteps': const PeriodicMetricFact(
        sampleCount: 2,
        total: 17200,
        average: 8600,
      ),
      'sleepDurationMinutes': const PeriodicMetricFact(
        sampleCount: 2,
        average: 420,
        minimum: 360,
        maximum: 480,
      ),
      'sleepScore': const PeriodicMetricFact(sampleCount: 2, average: 82.25),
    },
    previousPeriodComparisons: const {},
    operationStatusCounts: const {'GREEN': 1, 'YELLOW': 1},
    trainingSessionCount: 2,
    trainingDays: 2,
    exercisesPerformed: const ['Squat', 'Custom Rope Pull'],
    theoreticalWeightChangeKg: -0.1277,
    actualWeightChangeKg: -1,
  );
  final initial = PeriodicReportRecord.initial(
    facts: facts,
    analysis: _analysis(),
    sourceDigest: 'a' * 64,
    responseDigest: 'b' * 64,
    exchangeId: 'periodic:$startDate:1',
    timestamp: DateTime.utc(start.year, start.month, start.day),
  );
  if (revision == 1) return initial;
  return initial.revise(
    facts: facts,
    analysis: _analysis(),
    sourceDigest: 'a' * 64,
    responseDigest: 'c' * 64,
    exchangeId: 'periodic:$startDate:2',
    timestamp: DateTime.utc(start.year, start.month, start.day, 1),
  );
}

PeriodicReportAnalysis _analysis() => const PeriodicReportAnalysis(
  body: 'BODY ANALYSIS',
  nutrition: 'NUTRITION ANALYSIS',
  calorieBalance: 'CALORIE BALANCE ANALYSIS',
  activity: 'ACTIVITY ANALYSIS',
  recovery: 'RECOVERY ANALYSIS',
  training: 'TRAINING ANALYSIS',
  condition: 'CONDITION BODY',
  operation: 'OPERATION ANALYSIS',
  overallSummary: 'OVERALL SUMMARY BODY',
  nextPeriodFocus: 'NEXT PERIOD FOCUS BODY',
);

DailyAggregateV1 _daily(
  String date, {
  required double weight,
  required int steps,
  required double calories,
  int? conditionLevel,
}) => DailyAggregateV1(
  operationDate: date,
  weightKg: weight,
  bodyFatPercent: 32,
  sleepDurationMinutes: 420,
  sleepScore: 82,
  sleepType: null,
  plantarFasciitisLevel: conditionLevel,
  workStartTime: null,
  workEndTime: null,
  workBreakMinutes: null,
  actualWorkMinutes: null,
  intakeCaloriesKcal: calories,
  estimatedExpenditureKcal: calories + 400,
  estimatedCalorieBalanceKcal: -400,
  proteinG: 120,
  fatG: 60,
  carbsG: 200,
  hydrationMl: 2000,
  officialSteps: steps,
  measuredSteps: null,
  trainingPerformed: true,
  digestiveCount: null,
  operationStatus: 'GREEN',
  sourceType: DailyAggregateSourceType.records,
);

class _Fixture {
  const _Fixture({required this.database, required this.container});

  final FakeIndexedDbDatabase database;
  final AppRepositoryContainer container;
}
