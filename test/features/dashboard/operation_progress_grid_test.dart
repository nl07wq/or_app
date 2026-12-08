import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/widgets/presentation_capabilities.dart';
import 'package:or_app/features/command_center/widgets/daily_command_item.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:or_app/core/engine/activity_summary.dart';
import 'package:or_app/core/engine/digestive_summary.dart';
import 'package:or_app/core/engine/food_summary.dart';
import 'package:or_app/core/engine/training_summary.dart';
import 'package:or_app/core/models/daily_log_confirmation_status.dart';
import 'package:or_app/core/models/meal_data.dart';
import 'package:or_app/core/models/morning_data.dart';
import 'package:or_app/core/models/work_type.dart';
import 'package:or_app/core/navigation/app_routes.dart';
import 'package:or_app/core/services/app_clock.dart';
import 'package:or_app/core/services/daily_log_confirmation_state.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/core/theme/app_colors.dart';
import 'package:or_app/core/theme/app_spacing.dart';
import 'package:or_app/core/theme/app_text_styles.dart';
import 'package:or_app/core/widgets/operation_button.dart';
import 'package:or_app/core/widgets/operation_card.dart';
import 'package:or_app/core/widgets/operation_flip_tile.dart';
import 'package:or_app/core/widgets/status_lamp.dart';
import 'package:or_app/features/activity/models/activity_summary_state.dart';
import 'package:or_app/features/activity/models/activity_draft.dart';
import 'package:or_app/features/command_center/widgets/semantic_help_popover.dart';
import 'package:or_app/features/command_center/pages/command_center_page.dart';
import 'package:or_app/features/command_center/widgets/brief_debrief_page.dart';
import 'package:or_app/features/command_center/models/daily_command_read_model.dart';
import 'package:or_app/features/dashboard/dashboard_page.dart';
import 'package:or_app/features/dashboard/models/dynamic_daily_target.dart';
import 'package:or_app/features/dashboard/widgets/daily_log_card.dart';
import 'package:or_app/features/dashboard/widgets/operation_ambient_animation.dart';
import 'package:or_app/features/food/data/water_quick_presets.dart';
import 'package:or_app/features/food/models/food_summary_state.dart';
import 'package:or_app/features/morning/models/morning_fact.dart';
import 'package:or_app/features/morning/models/morning_fact_state.dart';
import 'package:or_app/features/operation_date/models/operation_local_date.dart';
import 'package:or_app/features/operation_date/state/finalize_date_transition.dart';
import 'package:or_app/features/operation_date/services/operation_date_display_mode_preference.dart';
import 'package:or_app/features/operation_date/widgets/operation_date_flip_calendar.dart';
import 'package:or_app/features/operation_date/widgets/operation_date_nixie_display.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/report_sync/models/morning_brief_record.dart';
import 'package:or_app/features/report_sync/models/morning_brief_state.dart';
import 'package:or_app/features/training/models/training_summary_state.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';
import '../operation_date/operation_date_test_fixture.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'Progress semantic glass tint follows the authoritative state colour',
    () {
      const recorded = DailyCommandCompletionItem(
        label: 'STATUS',
        state: DailyCommandModuleState.recorded,
        missingRequirements: [],
      );
      const missing = DailyCommandCompletionItem(
        label: 'STATUS',
        state: DailyCommandModuleState.missing,
        missingRequirements: [],
      );

      expect(
        operationProgressSemanticSurfaceTintColor(
          targetState: DynamicTargetState.green,
          completion: null,
          completed: true,
        ),
        AppColors.success,
      );
      expect(
        operationProgressSemanticSurfaceTintColor(
          targetState: DynamicTargetState.yellowHigh,
          completion: null,
          completed: false,
        ),
        AppColors.warning,
      );
      expect(
        operationProgressSemanticSurfaceTintColor(
          targetState: null,
          completion: recorded,
          completed: true,
        ),
        AppColors.success,
      );
      expect(
        operationProgressSemanticSurfaceTintColor(
          targetState: null,
          completion: missing,
          completed: false,
        ),
        AppColors.danger,
      );
      expect(
        operationProgressSemanticSurfaceTintColor(
          targetState: DynamicTargetState.neutral,
          completion: null,
          completed: false,
        ),
        isNull,
      );
      expect(operationProgressSemanticTintOpacity, .10);
    },
  );

  test('NIXIE Operation Date motion has two deliberate blinks', () {
    expect(NixieTransitionMotion.duration, const Duration(milliseconds: 720));
    expect(
      NixieTransitionMotion.foregroundOpacity(progress: .10, ignitionOrder: 0),
      1,
    );
    expect(
      NixieTransitionMotion.foregroundOpacity(progress: .20, ignitionOrder: 0),
      0,
    );
    expect(
      NixieTransitionMotion.foregroundOpacity(progress: .35, ignitionOrder: 0),
      1,
    );
    expect(
      NixieTransitionMotion.foregroundOpacity(progress: .50, ignitionOrder: 0),
      0,
    );
    expect(NixieTransitionMotion.showsNewValue(.55), isFalse);
    expect(NixieTransitionMotion.showsNewValue(.56), isTrue);
  });

  test('Ambient monitor HUD geometry stays compact and symmetric', () {
    expect(DailyCommandAmbientHudGeometry.cornerArmLength, 4);
    expect(DailyCommandAmbientHudGeometry.cornerStrokeWidth, 1);
    expect(DailyCommandAmbientHudGeometry.cornerInset, 3.5);
    expect(DailyCommandAmbientHudGeometry.bracketOpacity, .58);
    expect(DailyCommandAmbientHudGeometry.identifierFontSize, 6);
    expect(DailyCommandAmbientHudGeometry.identifierOpacity, .58);
    expect(DailyCommandAmbientHudGeometry.barWidths, [7, 10, 5]);

    final bounds = DailyCommandAmbientHudGeometry.cornerBoundsFor(
      const Size(
        390,
        OperationAmbientAnimation.height +
            DailyCommandAmbientHudGeometry.verticalPadding * 2,
      ),
    );
    expect(bounds, hasLength(4));
    for (final bound in bounds) {
      expect(bound.width, 5);
      expect(bound.height, 5);
      expect(bound.left, greaterThanOrEqualTo(0));
      expect(bound.top, greaterThanOrEqualTo(0));
      expect(bound.right, lessThanOrEqualTo(390));
      expect(
        bound.bottom,
        lessThanOrEqualTo(
          OperationAmbientAnimation.height +
              DailyCommandAmbientHudGeometry.verticalPadding * 2,
        ),
      );
    }
  });

  test('NIXIE active digits keep a crisp core with stronger layered glow', () {
    expect(NixiePresentationColors.active, const Color(0xFFFFA24A));
    expect(NixiePresentationColors.innerGlow, const Color(0xCCFF6A26));
    expect(NixiePresentationColors.glow, const Color(0xB3F35A24));
    expect(NixiePresentationColors.outerGlow, const Color(0x66D9431F));
    expect(
      NixiePresentationColors.activeShadows.map((shadow) => shadow.blurRadius),
      [3, 7, 11],
    );
    expect(
      NixiePresentationColors.textualShadows.map((shadow) => shadow.blurRadius),
      [3, 7, 11],
    );
    expect(
      NixiePresentationColors.textualShadows.first.color.a,
      lessThan(NixiePresentationColors.activeShadows.first.color.a),
    );
  });

  test('context popover edge selection uses the actual viewport center', () {
    for (final width in [320.0, 390.0, 900.0]) {
      final viewport = Size(width, 844);
      expect(
        contextPopoverEdgeFor(
          triggerRect: Rect.fromCenter(
            center: Offset(width / 2 - .1, 20),
            width: 20,
            height: 20,
          ),
          viewportSize: viewport,
        ),
        ContextPopoverEdge.left,
      );
      expect(
        contextPopoverEdgeFor(
          triggerRect: Rect.fromCenter(
            center: Offset(width / 2, 20),
            width: 20,
            height: 20,
          ),
          viewportSize: viewport,
        ),
        ContextPopoverEdge.right,
      );
    }
  });

  setUp(() {
    FinalizeDateTransitionStore.resetForTesting();
    appInitializationController.markReady();
    dailyLogConfirmationNotifier.value = DailyLogConfirmationStatus.unconfirmed(
      DateTime(2026, 7, 28),
    );
    morningFactNotifier.value = null;
    foodSummaryNotifier.value = null;
    activitySummaryNotifier.value = const ActivitySummary.empty();
    trainingSummaryNotifier.value = null;
    morningBriefRevisionNotifier.value = 0;
  });

  tearDown(AppClock.resetForTesting);

  testWidgets('STANDARD and CLASSIC start 12dp below the same AppBar', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-28');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in const [
      Size(320, 844),
      Size(375, 667),
      Size(390, 844),
      Size(430, 844),
      Size(844, 390),
    ]) {
      await tester.binding.setSurfaceSize(size);
      Rect? standardAppBar;
      for (final decorations in [true, false]) {
        await tester.pumpWidget(
          MaterialApp(
            home: PresentationCapabilities(
              decorativeEffects: decorations,
              staticAppBar: !decorations,
              child: const DashboardPage(),
            ),
          ),
        );
        await _settleDashboard(tester);
        if (!decorations) {
          final title = find.descendant(
            of: find.byType(AppBar),
            matching: find.text('O.R.L.O.'),
          );
          expect(title, findsOneWidget);
          expect(tester.getCenter(title).dx, closeTo(size.width / 2, 0.1));
          expect(tester.widget<Text>(title).style?.fontSize, 20);
        }
        final appBar = tester.getRect(find.byType(AppBar));
        final card = tester.getRect(
          find.byKey(const ValueKey('dashboard-weather-glass-operation-date')),
        );
        expect(card.top - appBar.bottom, 12, reason: '$size / $decorations');
        standardAppBar ??= appBar;
        expect(appBar, standardAppBar);
        final scrollable = find
            .descendant(
              of: find.byKey(const ValueKey('dashboard-scroll-view')),
              matching: find.byType(Scrollable),
            )
            .first;
        expect(tester.state<ScrollableState>(scrollable).position.pixels, 0);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('CLASSIC removes the whole ECG across status and mode changes', (
    tester,
  ) async {
    addTearDown(AppRepositoryRegistry.resetForTesting);
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Widget page(bool decorations) => MaterialApp(
      home: PresentationCapabilities(
        decorativeEffects: decorations,
        child: const DashboardPage(),
      ),
    );
    for (final status in [
      null,
      MorningBriefOperationStatus.green,
      MorningBriefOperationStatus.yellow,
      MorningBriefOperationStatus.red,
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      final database = FakeIndexedDbDatabase();
      seedOperationState(database, '2026-07-28');
      final repositories = AppRepositoryContainer.indexedDb(database);
      AppRepositoryRegistry.install(repositories);
      if (status != null) {
        await repositories.morningBriefs.create(
          _brief(
            '2026-07-28',
            intent: 'Keep the complete intent',
            status: status,
          ),
        );
      }
      await tester.pumpWidget(page(true));
      await _settleDashboard(tester);
      final standardEcg = tester.state(find.byType(OperationAmbientAnimation));
      await tester.pumpWidget(page(false));
      await _settleDashboard(tester);
      expect(standardEcg.mounted, isFalse);
      expect(find.byType(OperationAmbientAnimation), findsNothing);
      for (final part in ['', '-grid', '-identifier']) {
        expect(
          find.byKey(ValueKey('daily-command-ambient-monitor$part')),
          findsNothing,
        );
      }
      final operation = find.byKey(const ValueKey('daily-command-status-row'));
      final intent = find.byWidgetPredicate(
        (widget) =>
            widget is DailyCommandItem && widget.label == 'COMMANDER INTENT',
      );
      expect(
        tester.getTopLeft(intent).dy - tester.getBottomLeft(operation).dy,
        16,
      );
      expect(
        find.text(status?.name.toUpperCase() ?? 'STANDBY'),
        findsOneWidget,
      );
      if (status != null) {
        expect(find.text('Keep the complete intent'), findsOneWidget);
      }
      await tester.pumpWidget(page(true));
      await _settleDashboard(tester);
      expect(find.byType(OperationAmbientAnimation), findsOneWidget);
    }
  });

  test('finalize success is consumed once by its origin owner', () async {
    final date = OperationLocalDate.parse('2026-08-11');
    var finalized = 0;
    var backedUp = 0;
    var consumed = 0;
    final order = <String>[];

    await executeDailyLogFinalize(
      finalize: () async {
        finalized++;
        order.add('finalize');
      },
      previousOperationDate: date,
      afterFinalize: () async {
        backedUp++;
        order.add('backup');
      },
      onReviewCompleted: (received) async {
        expect(received, date);
        consumed++;
        order.add('origin');
      },
    );

    expect(finalized, 1);
    expect(backedUp, 1);
    expect(consumed, 1);
    expect(order, ['finalize', 'backup', 'origin']);
  });

  test('finalize failure is not consumed by an origin owner', () async {
    var backedUp = 0;
    var consumed = 0;

    await expectLater(
      executeDailyLogFinalize(
        finalize: () async => throw StateError('finalize failed'),
        previousOperationDate: OperationLocalDate.parse('2026-08-11'),
        afterFinalize: () async => backedUp++,
        onReviewCompleted: (_) async => consumed++,
      ),
      throwsStateError,
    );

    expect(backedUp, 0);
    expect(consumed, 0);
  });

  test(
    'Finalize date transition intent preserves canonical boundary dates',
    () {
      const transitions = [
        ('2026-09-30', '2026-10-01'),
        ('2026-12-31', '2027-01-01'),
      ];
      for (final dates in transitions) {
        FinalizeDateTransitionStore.publish(
          FinalizeDateTransition(
            fromDate: OperationLocalDate.parse(dates.$1),
            toDate: OperationLocalDate.parse(dates.$2),
          ),
        );
        final transition = FinalizeDateTransitionStore.take();
        expect(transition?.fromDate.value, dates.$1);
        expect(transition?.toDate.value, dates.$2);
        expect(FinalizeDateTransitionStore.take(), isNull);
      }
    },
  );

  testWidgets('Dashboard consumes a FINALIZE transition once', (tester) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-09-15');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    FinalizeDateTransitionStore.publish(
      FinalizeDateTransition(
        fromDate: OperationLocalDate.parse('2026-09-14'),
        toDate: OperationLocalDate.parse('2026-09-15'),
      ),
    );

    await tester.pumpWidget(const MaterialApp(home: DashboardPage()));
    await tester.pump();
    expect(find.text('14'), findsOneWidget);
    await tester.pump();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('mechanical-flip-old-upper')),
      findsWidgets,
    );
    // Keep the second-boundary clock from starting a new flip in the frame
    // that is checking completion of the date transition.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('15'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('operation-date-tile-1')),
        matching: find.byKey(const ValueKey('mechanical-flip-old-upper')),
      ),
      findsNothing,
    );

    await tester.pumpWidget(const MaterialApp(home: DashboardPage()));
    await tester.pump();
    expect(find.text('15'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('operation-date-tile-1')),
        matching: find.byKey(const ValueKey('mechanical-flip-old-upper')),
      ),
      findsNothing,
    );
  });

  testWidgets('Reduced Motion consumes FINALIZE transition without a flip', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-09-15');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);
    FinalizeDateTransitionStore.publish(
      FinalizeDateTransition(
        fromDate: OperationLocalDate.parse('2026-09-14'),
        toDate: OperationLocalDate.parse('2026-09-15'),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const DashboardPage(),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('15'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('mechanical-flip-old-upper')),
      findsNothing,
    );

    await tester.pumpWidget(const MaterialApp(home: DashboardPage()));
    await tester.pump();
    expect(find.text('15'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('mechanical-flip-old-upper')),
      findsNothing,
    );
  });

  test(
    'Sunday weekly invitation eligibility uses the finalized date and key',
    () {
      expect(
        shouldOfferWeeklyReportForFinalizedDate(
          finalizedDate: DateTime(2026, 9, 13),
          reportAlreadyExists: false,
        ),
        isTrue,
      );
      expect(
        shouldOfferWeeklyReportForFinalizedDate(
          finalizedDate: DateTime(2026, 9, 13),
          reportAlreadyExists: true,
        ),
        isFalse,
      );
      expect(
        shouldOfferWeeklyReportForFinalizedDate(
          finalizedDate: DateTime(2026, 9, 14),
          reportAlreadyExists: false,
        ),
        isFalse,
      );
    },
  );

  testWidgets('uses the approved two-column OPERATION PROGRESS grid', (
    tester,
  ) async {
    await _pumpDashboard(tester, width: 800);

    expect(find.text('OPERATION PROGRESS'), findsOneWidget);
    expect(find.text('DAILY LOG'), findsNothing);
    expect(find.byType(DailyLogSection), findsNothing);
    expect(find.byIcon(Icons.timeline_outlined), findsOneWidget);
    expect(find.text('MORNING ROUTINE'), findsNothing);
    expect(find.text('Morning Routine'), findsNothing);
    final header = tester.widget<Text>(find.text('OPERATION PROGRESS'));
    expect(header.style?.fontSize, 18);
    expect(header.style?.fontWeight, FontWeight.bold);

    final progressWrap = find.descendant(
      of: _progressTiles(),
      matching: find.byType(Wrap),
    );
    expect(progressWrap, findsOneWidget);
    expect(
      find.descendant(of: progressWrap, matching: _tile('WATER')),
      findsNothing,
    );
    expect(
      find.descendant(of: progressWrap, matching: _tile('TRAINING')),
      findsNothing,
    );
    expect(
      find.descendant(of: progressWrap, matching: _tile('ACTIVITY')),
      findsNothing,
    );
    expect(
      find.descendant(of: progressWrap, matching: _tile('BRIEF / DEBRIEF')),
      findsNothing,
    );

    final status = _tile('STATUS');
    final food = _tile('FOOD');
    final calories = _tile('CALORIES');
    final protein = _tile('PROTEIN');
    final water = _tile('WATER');
    final training = _tile('TRAINING');
    final activity = _tile('ACTIVITY');
    final briefDebrief = _tile('BRIEF / DEBRIEF');

    expect(tester.getTopLeft(status).dy, tester.getTopLeft(food).dy);
    expect(tester.getTopLeft(calories).dy, tester.getTopLeft(protein).dy);
    expect(tester.getTopLeft(water).dy, tester.getTopLeft(training).dy);
    expect(
      tester.getTopLeft(calories).dy,
      greaterThan(tester.getTopLeft(status).dy),
    );
    expect(
      tester.getTopLeft(water).dy,
      greaterThan(tester.getTopLeft(calories).dy),
    );
    expect(
      tester.getTopLeft(activity).dy,
      greaterThan(tester.getTopLeft(water).dy),
    );
    expect(tester.getTopLeft(activity).dy, tester.getTopLeft(briefDebrief).dy);
    expect(
      tester.getSize(activity).width,
      closeTo(tester.getSize(status).width, 0.1),
    );
    expect(
      tester.getSize(briefDebrief).width,
      closeTo(tester.getSize(status).width, 0.1),
    );

    for (final label in _labels) {
      final progressFinder = find.descendant(
        of: _tile(label),
        matching: find.byType(LinearProgressIndicator),
      );
      expect(progressFinder, findsOneWidget);
      final indicator = tester.widget<LinearProgressIndicator>(progressFinder);
      expect(indicator.color, isNull);
      expect(indicator.backgroundColor, isNull);
    }
  });

  testWidgets('WATER keeps a full-width single-line value geometry', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-28');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);
    for (final width in [320.0, 390.0, 900.0]) {
      await _pumpDashboard(tester, width: width);
      await _settleDashboard(tester);
      final card = tester.getRect(_tile('WATER'));
      final title = _localRect(
        tester,
        find.byKey(const ValueKey('operation-progress-title-WATER')),
        _tile('WATER'),
      );
      final value = _localRect(
        tester,
        find.byKey(const ValueKey('operation-progress-status-WATER')),
        _tile('WATER'),
      );
      final bar = _localRect(
        tester,
        find.descendant(
          of: _tile('WATER'),
          matching: find.byType(LinearProgressIndicator),
        ),
        _tile('WATER'),
      );

      expect(card.height, greaterThanOrEqualTo(76));
      expect(title.left, moreOrLessEquals(12, epsilon: 0.5));
      expect(value.left, moreOrLessEquals(12, epsilon: 0.5));
      expect(value.right, moreOrLessEquals(bar.right, epsilon: 0.5));
      expect(value.top - title.bottom, greaterThanOrEqualTo(4));
      expect(bar.top - value.bottom, greaterThanOrEqualTo(4));
    }
  });

  testWidgets(
    'OPERATION PROGRESS keeps completion navigation and help as separate tap zones',
    (tester) async {
      await _installDdtStatus();
      final openedRoutes = <String?>[];
      await _pumpDashboard(
        tester,
        width: 390,
        onGenerateRoute: (settings) {
          openedRoutes.add(settings.name);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
          );
        },
      );
      await _settleDashboard(tester);

      expect(_tile('STATUS'), findsOneWidget);
      _expectTileText('STATUS', 'NO DATA');
      expect(
        find.byKey(const ValueKey('operation-progress-info-STATUS')),
        findsOneWidget,
      );
      final statusZone = find.byKey(
        const ValueKey('operation-progress-status-zone-STATUS'),
      );
      expect(tester.getSize(statusZone).width, 48);
      expect(
        tester
            .getTopRight(
              find.byKey(
                const ValueKey('operation-progress-completion-STATUS'),
              ),
            )
            .dx,
        lessThan(tester.getTopRight(_tile('STATUS')).dx - 15),
      );

      final statusZoneRect = tester.getRect(statusZone);
      await tester.tapAt(
        Offset(statusZoneRect.right - 2, statusZoneRect.top + 20),
      );
      await _settleDashboard(tester);
      expect(
        find.byKey(const ValueKey('semantic-help-popover-completion-status')),
        findsOneWidget,
      );
      expect(find.text('Missing: STATUS'), findsOneWidget);
      expect(openedRoutes, isEmpty);
      await tester.tapAt(const Offset(4, 4));
      await _settleDashboard(tester);

      await tester.tap(
        find.byKey(const ValueKey('operation-progress-body-STATUS')),
      );
      await _settleDashboard(tester);
      expect(openedRoutes.last, AppRoutes.morning);
    },
  );

  testWidgets('BRIEF / DEBRIEF is an actionable half-width progress module', (
    tester,
  ) async {
    await _pumpDashboard(tester, width: 390);
    await _settleDashboard(tester);
    final activity = _tile('ACTIVITY');
    final briefDebrief = _tile('BRIEF / DEBRIEF');
    expect(tester.getTopLeft(activity).dy, tester.getTopLeft(briefDebrief).dy);
    expect(tester.getSize(activity).width, tester.getSize(briefDebrief).width);
    expect(find.text('STEP'), findsNothing);
    expect(find.textContaining('Digestive'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('operation-progress-body-BRIEF / DEBRIEF')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CommandCenterPage), findsOneWidget);
    expect(find.byType(BriefDebriefPage), findsOneWidget);
  });

  testWidgets('completion cards remove stray quick add controls', (
    tester,
  ) async {
    await _installDdtStatus();
    await _pumpDashboard(tester, width: 390);
    await _settleDashboard(tester);

    expect(
      find.byKey(const ValueKey('dashboard-weather-glass-operation-date')),
      findsOneWidget,
    );
    for (final label in const [
      'STATUS',
      'FOOD',
      'CALORIES',
      'PROTEIN',
      'WATER',
      'TRAINING',
      'ACTIVITY',
      'BRIEF / DEBRIEF',
    ]) {
      expect(
        find.byKey(ValueKey('dashboard-weather-glass-$label')),
        findsOneWidget,
      );
    }

    for (final label in const ['STATUS', 'FOOD', 'ACTIVITY']) {
      expect(
        find.descendant(
          of: _tile(label),
          matching: find.byIcon(Icons.add_circle_outline),
        ),
        findsNothing,
      );
      expect(
        find.byKey(ValueKey('operation-progress-body-$label')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('operation-progress-status-zone-$label')),
        findsOneWidget,
      );
    }
    final waterHeight = tester.getSize(_tile('WATER')).height;
    for (final label in const ['STATUS', 'FOOD', 'ACTIVITY']) {
      expect(
        tester.getSize(_tile(label)).height,
        moreOrLessEquals(waterHeight, epsilon: 0.5),
      );
    }
    expect(
      find.descendant(
        of: _tile('WATER'),
        matching: find.byIcon(Icons.add_circle_outline),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'summary statuses and BRIEF / DEBRIEF title use responsive one-line typography',
    (tester) async {
      for (final width in [320.0, 390.0, 900.0]) {
        await _installDdtStatus();
        await _pumpDashboard(tester, width: width);
        await _settleDashboard(tester);

        TextStyle? sharedStyle;
        for (final label in const [
          'STATUS',
          'FOOD',
          'TRAINING',
          'ACTIVITY',
          'BRIEF / DEBRIEF',
        ]) {
          final status = find.byKey(
            ValueKey('operation-progress-status-$label'),
          );
          final text = tester.widget<Text>(status);
          expect(text.data, 'NO DATA', reason: '$label at $width');
          expect(text.maxLines, 1, reason: '$label at $width');
          expect(text.softWrap, isFalse, reason: '$label at $width');
          expect(text.style, isNotNull, reason: '$label at $width');
          sharedStyle ??= text.style;
          expect(text.style, sharedStyle, reason: '$label at $width');
          expect(
            find.byKey(ValueKey('operation-progress-status-fit-$label')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull, reason: '$label at $width');
        }

        final briefTitle = tester.widget<Text>(
          find.byKey(
            const ValueKey('operation-progress-title-BRIEF / DEBRIEF'),
          ),
        );
        expect(briefTitle.data, 'BRIEF / DEBRIEF');
        expect(briefTitle.maxLines, 1);
        expect(briefTitle.softWrap, isFalse);
        expect(briefTitle.style?.fontSize, 13);
        expect(
          find.byKey(
            const ValueKey('operation-progress-title-fit-BRIEF / DEBRIEF'),
          ),
          width < 390 ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull, reason: 'title at $width');
      }
    },
  );

  testWidgets('all progress cards use the WATER title, value, and bar slots', (
    tester,
  ) async {
    for (final width in [320.0, 390.0, 900.0]) {
      await _installDdtStatus();
      await _pumpDashboard(tester, width: width);
      await _settleDashboard(tester);

      final waterTitle = _localRect(
        tester,
        find.byKey(const ValueKey('operation-progress-title-WATER')),
        _tile('WATER'),
      );
      final waterValue = _localRect(
        tester,
        find.byKey(const ValueKey('operation-progress-status-WATER')),
        _tile('WATER'),
      );
      final waterBar = _localRect(
        tester,
        find.descendant(
          of: _tile('WATER'),
          matching: find.byType(LinearProgressIndicator),
        ),
        _tile('WATER'),
      );

      for (final label in _labels) {
        final title = _localRect(
          tester,
          find.byKey(ValueKey('operation-progress-title-$label')),
          _tile(label),
        );
        final status = _localRect(
          tester,
          find.byKey(ValueKey('operation-progress-status-$label')),
          _tile(label),
        );
        final bar = _localRect(
          tester,
          find.descendant(
            of: _tile(label),
            matching: find.byType(LinearProgressIndicator),
          ),
          _tile(label),
        );
        expect(
          title.top,
          moreOrLessEquals(waterTitle.top, epsilon: 0.5),
          reason: '$label title at $width',
        );
        expect(
          status.top,
          moreOrLessEquals(waterValue.top, epsilon: 0.5),
          reason: '$label status/value at $width',
        );
        expect(
          bar.top,
          moreOrLessEquals(waterBar.top, epsilon: 0.5),
          reason: '$label bar at $width',
        );
        expect(status.top - title.bottom, greaterThanOrEqualTo(4));
        expect(bar.top - status.bottom, greaterThanOrEqualTo(4));
        expect(
          tester.getSize(_tile(label)).height,
          moreOrLessEquals(tester.getSize(_tile('WATER')).height, epsilon: 0.5),
          reason: '$label height at $width',
        );
      }

      final trainingTitle = _localRect(
        tester,
        find.byKey(const ValueKey('operation-progress-title-TRAINING')),
        _tile('TRAINING'),
      );
      final trainingStatus = _localRect(
        tester,
        find.byKey(const ValueKey('operation-progress-status-TRAINING')),
        _tile('TRAINING'),
      );
      expect(
        trainingStatus.top - trainingTitle.bottom,
        greaterThanOrEqualTo(waterValue.top - waterTitle.bottom),
      );

      final activityTitle = tester.widget<Text>(
        find.byKey(const ValueKey('operation-progress-title-ACTIVITY')),
      );
      final briefTitle = tester.widget<Text>(
        find.byKey(const ValueKey('operation-progress-title-BRIEF / DEBRIEF')),
      );
      final activityStatus = tester.widget<Text>(
        find.byKey(const ValueKey('operation-progress-status-ACTIVITY')),
      );
      final briefStatus = tester.widget<Text>(
        find.byKey(const ValueKey('operation-progress-status-BRIEF / DEBRIEF')),
      );
      expect(activityTitle.style?.color, briefTitle.style?.color);
      expect(activityStatus.style?.color, briefStatus.style?.color);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'TRAINING absent has an optional status popover and body navigation',
    (tester) async {
      final openedRoutes = <String?>[];
      await _pumpDashboard(
        tester,
        width: 390,
        onGenerateRoute: (settings) {
          openedRoutes.add(settings.name);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
          );
        },
      );
      await _settleDashboard(tester);

      final training = _tile('TRAINING');
      _expectTileText('TRAINING', 'NO DATA');
      expect(
        find.byKey(const ValueKey('operation-progress-training-optional')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: training,
          matching: find.byIcon(Icons.add_circle_outline),
        ),
        findsNothing,
      );
      final statusZone = find.byKey(
        const ValueKey('operation-progress-status-zone-TRAINING'),
      );
      expect(statusZone, findsOneWidget);
      expect(tester.getSize(statusZone).width, 48);
      expect(
        tester.getSize(statusZone).height,
        tester.getSize(training).height,
      );
      await tester.tapAt(tester.getCenter(statusZone));
      await _settleDashboard(tester);
      final popover = find.byKey(
        const ValueKey('semantic-help-popover-completion-training'),
      );
      expect(popover, findsOneWidget);
      expect(
        _popoverDescriptionColor(tester, popover, 'NO DATA'),
        Theme.of(tester.element(training)).colorScheme.onSurfaceVariant,
      );
      expect(openedRoutes, isEmpty);

      await tester.tapAt(const Offset(4, 4));
      await _settleDashboard(tester);
      await tester.tap(
        find.byKey(const ValueKey('operation-progress-body-TRAINING')),
      );
      await _settleDashboard(tester);
      expect(openedRoutes.last, AppRoutes.training);
    },
  );

  testWidgets('status and target changes do not move progress slots', (
    tester,
  ) async {
    await _installDdtStatus();
    await _pumpDashboard(tester, width: 390);
    await _settleDashboard(tester);

    final before = {
      for (final label in _labels) label: _progressSlotTops(tester, label),
    };

    morningFactNotifier.value = _morning();
    foodSummaryNotifier.value = const FoodSummary(
      calories: 3000,
      protein: 50,
      fat: 30,
      carbohydrates: 120,
      hydrationMl: 2700,
      mealCount: 3,
    );
    trainingSummaryNotifier.value = const TrainingSummary(
      completed: true,
      exerciseCount: 2,
      setCount: 6,
      duration: null,
      sessionName: null,
    );
    activitySummaryNotifier.value = const ActivitySummary(
      steps: 6000,
      measuredSteps: 6000,
      isRecorded: true,
      calculationBasis: ActivityCalculationBasis(
        rawSteps: 6000,
        currentCarryOver: 0,
        previousCarryOverDeduction: 0,
        officialSteps: 6000,
      ),
    );
    await tester.pump();
    await _settleDashboard(tester);

    _expectTileText('STATUS', 'COMPLETE');
    _expectTileText('FOOD', 'COMPLETE');
    _expectTileText('TRAINING', 'COMPLETE');
    for (final label in _labels) {
      expect(
        _progressSlotTops(tester, label),
        before[label],
        reason: '$label moved after its state/value changed',
      );
    }
  });

  testWidgets('TRAINING record uses the optional blue recorded status zone', (
    tester,
  ) async {
    trainingSummaryNotifier.value = const TrainingSummary(
      completed: true,
      exerciseCount: 1,
      setCount: 3,
      duration: Duration(minutes: 30),
      sessionName: 'Strength',
    );
    final openedRoutes = <String?>[];
    await _pumpDashboard(
      tester,
      width: 390,
      onGenerateRoute: (settings) {
        openedRoutes.add(settings.name);
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
        );
      },
    );
    await _settleDashboard(tester);

    _expectTileText('TRAINING', 'COMPLETE');
    final indicator = find.byKey(
      const ValueKey('operation-progress-training-recorded'),
    );
    expect(indicator, findsOneWidget);
    expect(
      tester.widget<Icon>(indicator).color,
      Theme.of(tester.element(_tile('TRAINING'))).colorScheme.primary,
    );
    expect(
      find.descendant(
        of: _tile('TRAINING'),
        matching: find.byIcon(Icons.add_circle_outline),
      ),
      findsNothing,
    );
    await tester.tap(
      find.byKey(const ValueKey('operation-progress-status-zone-TRAINING')),
    );
    await _settleDashboard(tester);
    final popover = find.byKey(
      const ValueKey('semantic-help-popover-completion-training'),
    );
    expect(popover, findsOneWidget);
    expect(
      _popoverDescriptionColor(tester, popover, 'COMPLETE'),
      Theme.of(tester.element(_tile('TRAINING'))).colorScheme.primary,
    );
    expect(openedRoutes, isEmpty);
    await tester.tapAt(const Offset(4, 4));
    await _settleDashboard(tester);
    await tester.tap(
      find.byKey(const ValueKey('operation-progress-body-TRAINING')),
    );
    await _settleDashboard(tester);
    expect(openedRoutes.last, AppRoutes.training);
  });

  testWidgets('TRAINING shares the completion badge anchor at all widths', (
    tester,
  ) async {
    await _installDdtStatus();
    for (final width in [320.0, 390.0, 900.0]) {
      await _pumpDashboard(tester, width: width);
      await _settleDashboard(tester);

      final indicator = find.byKey(
        const ValueKey('operation-progress-training-optional'),
      );
      final status = find.byKey(
        const ValueKey('operation-progress-completion-STATUS'),
      );
      final food = find.byKey(
        const ValueKey('operation-progress-completion-FOOD'),
      );
      final trainingCard = _tile('TRAINING');
      expect(
        _localCenterX(tester, indicator, trainingCard),
        moreOrLessEquals(
          _localCenterX(tester, status, _tile('STATUS')),
          epsilon: 1,
        ),
      );
      expect(
        _localCenterX(tester, indicator, trainingCard),
        moreOrLessEquals(
          _localCenterX(tester, food, _tile('FOOD')),
          epsilon: 1,
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('TRAINING recorded indicator keeps the completion badge anchor', (
    tester,
  ) async {
    await _installDdtStatus();
    trainingSummaryNotifier.value = const TrainingSummary(
      completed: true,
      exerciseCount: 1,
      setCount: 3,
      duration: Duration(minutes: 30),
      sessionName: 'Strength',
    );
    await _pumpDashboard(tester, width: 390);
    await _settleDashboard(tester);

    expect(
      _localCenterX(
        tester,
        find.byKey(const ValueKey('operation-progress-training-recorded')),
        _tile('TRAINING'),
      ),
      moreOrLessEquals(
        _localCenterX(
          tester,
          find.byKey(const ValueKey('operation-progress-completion-STATUS')),
          _tile('STATUS'),
        ),
        epsilon: 1,
      ),
    );
  });

  for (final entry in const [
    ('FOOD', AppRoutes.food),
    ('ACTIVITY', AppRoutes.activity),
  ]) {
    testWidgets('${entry.$1} status zone opens details without navigation', (
      tester,
    ) async {
      await _installDdtStatus();
      final openedRoutes = <String?>[];
      await _pumpDashboard(
        tester,
        width: 390,
        onGenerateRoute: (settings) {
          openedRoutes.add(settings.name);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
          );
        },
      );
      await _settleDashboard(tester);

      final zone = find.byKey(
        ValueKey('operation-progress-status-zone-${entry.$1}'),
      );
      final zoneRect = tester.getRect(zone);
      await tester.tapAt(Offset(zoneRect.right - 2, zoneRect.top + 20));
      await _settleDashboard(tester);
      expect(
        find.byKey(
          ValueKey(
            'semantic-help-popover-completion-${entry.$1.toLowerCase()}',
          ),
        ),
        findsOneWidget,
      );
      expect(openedRoutes, isEmpty);

      await tester.tapAt(const Offset(4, 4));
      await _settleDashboard(tester);
      await tester.tap(
        find.byKey(ValueKey('operation-progress-body-${entry.$1}')),
      );
      await _settleDashboard(tester);
      expect(openedRoutes.last, entry.$2);
    });
  }

  testWidgets('OPERATION DATE and live time use fixed flip tile dimensions', (
    tester,
  ) async {
    AppClock.setSystemNowForTesting(() => DateTime(2026, 8, 11, 1, 36, 29));
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-28');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);

    for (final width in [320.0, 390.0, 900.0]) {
      await _pumpDashboard(tester, width: width);
      await _settleDashboard(tester);

      expect(find.text('JUL'), findsOneWidget);
      expect(find.text('28'), findsOneWidget);
      expect(find.text('TUE'), findsOneWidget);
      expect(find.text('2026-07-28'), findsNothing);
      final row = find.byKey(const ValueKey('operation-date-flip-row'));
      final month = find.byKey(const ValueKey('operation-date-tile-0'));
      final day = find.byKey(const ValueKey('operation-date-tile-1'));
      final weekday = find.byKey(const ValueKey('operation-date-tile-2'));
      final operationDateCard = find.ancestor(
        of: find.text('OPERATION DATE'),
        matching: find.byType(OperationCard),
      );
      final dateTimeRow = find.byKey(const ValueKey('dashboard-date-time-row'));
      final clock = find.byKey(const ValueKey('dashboard-live-flip-clock'));

      expect(find.byType(OperationDateFlipCalendar), findsOneWidget);
      expect(
        find.ancestor(of: month, matching: find.byType(Expanded)),
        findsNothing,
      );
      expect(tester.getSize(month), const Size(42, 36));
      expect(tester.getSize(day), const Size(42, 36));
      expect(tester.getSize(weekday), const Size(42, 36));
      expect(tester.getSize(row).width, 138);
      expect(
        tester.getSize(row).width,
        lessThan(tester.getSize(operationDateCard).width * 0.75),
      );
      expect(tester.getTopLeft(day).dx - tester.getTopRight(month).dx, 6);
      expect(tester.getTopLeft(weekday).dx - tester.getTopRight(day).dx, 6);
      expect(tester.getSize(clock), const Size(165, 36));
      for (var index = 0; index < 6; index++) {
        final tile = find.byKey(ValueKey('dashboard-time-tile-$index'));
        expect(tester.getSize(tile), const Size(24, 36));
        if (index > 0) {
          final previous = find.byKey(
            ValueKey('dashboard-time-tile-${index - 1}'),
          );
          expect(
            tester.getTopLeft(tile).dx - tester.getTopRight(previous).dx,
            index.isOdd ? 3 : 6,
          );
        }
      }
      expect(
        find.byKey(const ValueKey('dashboard-time-colon-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('dashboard-time-colon-2')),
        findsOneWidget,
      );
      final divider = find.byKey(const ValueKey('dashboard-date-time-divider'));
      expect(divider, findsOneWidget);
      expect(
        tester.widget<VerticalDivider>(divider).color,
        Theme.of(tester.element(divider)).colorScheme.outlineVariant,
      );
      expect(tester.getSize(divider), const Size(1, 44));
      expect(
        tester.getTopLeft(row).dx,
        lessThan(tester.getCenter(operationDateCard).dx),
      );
      if (width == 320) {
        expect(
          tester.getTopLeft(clock).dy,
          greaterThan(tester.getTopLeft(row).dy),
        );
      } else {
        expect(tester.getTopLeft(clock).dy, tester.getTopLeft(row).dy);
        expect(tester.getTopLeft(divider).dx - tester.getTopRight(row).dx, 8);
        expect(tester.getTopLeft(clock).dx - tester.getTopRight(divider).dx, 8);
        expect(tester.getTopLeft(clock).dx - tester.getTopRight(row).dx, 17);
        expect(tester.getTopRight(clock).dx - tester.getTopLeft(row).dx, 320);
        expect(tester.getSize(dateTimeRow).height, 44);
        expect(tester.getTopLeft(divider).dy, tester.getTopLeft(row).dy - 4);
        expect(
          tester.getBottomLeft(divider).dy,
          tester.getBottomLeft(row).dy + 4,
        );
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('live time flips only digits changed at a second boundary', (
    tester,
  ) async {
    var now = DateTime(2026, 8, 11, 1, 36, 29);
    AppClock.setSystemNowForTesting(() => now);

    await _pumpDashboard(tester, width: 390);
    expect(_timeTileValues(tester), ['0', '1', '3', '6', '2', '9']);

    now = DateTime(2026, 8, 11, 1, 36, 30);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 1));

    expect(_timeTileValues(tester), ['0', '1', '3', '6', '3', '0']);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('dashboard-time-tile-3')),
        matching: find.byKey(const ValueKey('mechanical-flip-old-upper')),
      ),
      findsNothing,
    );
    for (final index in [4, 5]) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('dashboard-time-tile-$index')),
          matching: find.byKey(const ValueKey('mechanical-flip-old-upper')),
        ),
        findsOneWidget,
      );
    }
  });

  test(
    'Operation Date display preference defaults to FLIP and persists NIXIE',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preference = OperationDateDisplayModePreference();
      expect(await preference.load(), OperationDateDisplayMode.flip);

      await preference.save(OperationDateDisplayMode.nixie);
      expect(
        await OperationDateDisplayModePreference().load(),
        OperationDateDisplayMode.nixie,
      );
    },
  );

  testWidgets(
    'Operation Date reserves tap previews for the current mode and swipes for mode changes',
    (tester) async {
      AppClock.setSystemNowForTesting(() => DateTime(2026, 8, 11, 1, 36, 29));
      SharedPreferences.setMockInitialValues({});
      final database = FakeIndexedDbDatabase();
      seedOperationState(database, '2026-07-28');
      AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
      addTearDown(AppRepositoryRegistry.resetForTesting);

      await _pumpDashboard(tester, width: 390);
      await _settleDashboard(tester);
      final switcher = find.byKey(
        const ValueKey('operation-date-display-switcher'),
      );
      expect(find.byType(OperationDateFlipCalendar), findsOneWidget);
      expect(find.byType(OperationDateNixieDisplay), findsNothing);

      await tester.tap(switcher);
      // A second immediate request is ignored while the first preview owns
      // the renderer; it must not queue a conflicting preview.
      await tester.tap(switcher);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('mechanical-flip-old-upper')),
        findsWidgets,
      );
      expect(find.byType(OperationDateFlipCalendar), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.byType(OperationDateFlipCalendar), findsOneWidget);
      expect(find.byType(OperationDateNixieDisplay), findsNothing);
      expect(find.text('JUL'), findsOneWidget);
      expect(find.text('28'), findsOneWidget);
      expect(find.text('TUE'), findsOneWidget);

      await tester.drag(switcher, const Offset(-72, 0));
      await tester.pump();
      expect(find.byType(OperationDateFlipCalendar), findsNothing);
      expect(find.byType(OperationDateNixieDisplay), findsOneWidget);
      expect(
        find.byKey(const ValueKey('operation-date-nixie-transition-active')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('dashboard-live-nixie-clock')),
        findsOneWidget,
      );

      await tester.tap(switcher);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('operation-date-nixie-transition-active')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey('dashboard-live-nixie-clock-transition-active'),
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();
      expect(find.byType(OperationDateFlipCalendar), findsNothing);
      expect(find.byType(OperationDateNixieDisplay), findsOneWidget);

      await tester.drag(switcher, const Offset(72, 0));
      await tester.pump();
      expect(find.byType(OperationDateFlipCalendar), findsOneWidget);
      expect(
        find.byKey(const ValueKey('mechanical-flip-old-upper')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'NIXIE consumes FINALIZE date transition without a mechanical flip',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        OperationDateDisplayModePreference.storageKey: 'nixie',
      });
      final database = FakeIndexedDbDatabase();
      seedOperationState(database, '2026-09-15');
      AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
      addTearDown(AppRepositoryRegistry.resetForTesting);
      FinalizeDateTransitionStore.publish(
        FinalizeDateTransition(
          fromDate: OperationLocalDate.parse('2026-09-14'),
          toDate: OperationLocalDate.parse('2026-09-15'),
        ),
      );

      await _pumpDashboard(tester, width: 390);
      await tester.pump();
      await tester.pump();
      expect(find.byType(OperationDateNixieDisplay), findsOneWidget);
      expect(find.byType(OperationDateFlipCalendar), findsNothing);
      expect(find.text('15'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('mechanical-flip-old-upper')),
        findsNothing,
      );
      expect(FinalizeDateTransitionStore.take(), isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('live time resyncs after Dashboard route becomes visible', (
    tester,
  ) async {
    var now = DateTime(2026, 8, 11, 1, 36, 29);
    AppClock.setSystemNowForTesting(() => now);
    final navigatorKey = GlobalKey<NavigatorState>();
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigatorKey, home: const DashboardPage()),
    );
    await tester.pump();
    expect(_timeTileValues(tester, skipOffstage: false), [
      '0',
      '1',
      '3',
      '6',
      '2',
      '9',
    ]);

    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Scaffold()),
    );
    await _settleDashboard(tester);
    now = DateTime(2026, 8, 11, 1, 40, 5);
    await tester.pump(const Duration(seconds: 2));
    expect(_timeTileValues(tester, skipOffstage: false), [
      '0',
      '1',
      '3',
      '6',
      '2',
      '9',
    ]);

    navigatorKey.currentState!.pop();
    await _settleDashboard(tester);
    expect(_timeTileValues(tester), ['0', '1', '4', '0', '0', '5']);
  });

  testWidgets('Dashboard finalize owner returns top and flips changed tiles', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-08-11');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: const DashboardPage(),
        onGenerateRoute: (settings) => PageRouteBuilder<Object?>(
          settings: settings,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (context, _, _) => Scaffold(
            body: TextButton(
              onPressed: () {
                seedOperationState(database, '2026-08-12');
                Navigator.pop(context, true);
              },
              child: const Text('COMPLETE FINALIZE'),
            ),
          ),
        ),
      ),
    );
    await _settleDashboard(tester);
    expect(find.text('AUG'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);
    expect(find.text('TUE'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byType(DailyLogSection),
      300,
      scrollable: _dashboardScrollable(),
    );
    await tester.pump();
    expect(_dashboardScrollPosition(tester).pixels, greaterThan(0));
    final owner = tester.widget<DailyLogSection>(find.byType(DailyLogSection));
    seedOperationState(database, '2026-08-12');
    final transition = owner.onReviewCompleted!(
      OperationLocalDate.parse('2026-08-11'),
    );
    await tester.pump();
    await tester.pump();
    await transition;

    expect(_dashboardScrollPosition(tester).pixels, 0);
    expect(find.widgetWithText(AppBar, 'O.R.L.O.'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'COMMAND CENTER'), findsNothing);
    expect(find.text('AUG'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);
    expect(find.text('12'), findsNothing);
    expect(find.text('TUE'), findsOneWidget);
    expect(find.text('WED'), findsNothing);

    await tester.pump();
    await tester.pump();
    final monthTile = find.byKey(const ValueKey('operation-date-tile-0'));
    final dayTile = find.byKey(const ValueKey('operation-date-tile-1'));
    final weekdayTile = find.byKey(const ValueKey('operation-date-tile-2'));
    expect(
      find.descendant(
        of: monthTile,
        matching: find.byKey(const ValueKey('mechanical-flip-static')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: dayTile,
        matching: find.byKey(const ValueKey('mechanical-flip-old-upper')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: weekdayTile,
        matching: find.byKey(const ValueKey('mechanical-flip-old-upper')),
      ),
      findsNothing,
    );
    expect(find.text('AUG'), findsOneWidget);
    expect(find.text('11'), findsWidgets);
    expect(find.text('12'), findsWidgets);
    expect(find.text('TUE'), findsOneWidget);
    expect(find.text('WED'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 59));
    expect(
      find.descendant(
        of: weekdayTile,
        matching: find.byKey(const ValueKey('mechanical-flip-old-upper')),
      ),
      findsNothing,
    );
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(
      find.descendant(
        of: weekdayTile,
        matching: find.byKey(const ValueKey('mechanical-flip-old-upper')),
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.descendant(
        of: dayTile,
        matching: find.byKey(const ValueKey('mechanical-flip-old-upper')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: weekdayTile,
        matching: find.byKey(const ValueKey('mechanical-flip-old-upper')),
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 40));
    expect(
      find.descendant(
        of: dayTile,
        matching: find.byKey(const ValueKey('mechanical-flip-new-lower')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: weekdayTile,
        matching: find.byKey(const ValueKey('mechanical-flip-old-upper')),
      ),
      findsOneWidget,
    );
    await _settleDashboard(tester);
    expect(find.text('11'), findsNothing);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('TUE'), findsNothing);
    expect(find.text('WED'), findsOneWidget);
    expect(
      find.descendant(
        of: dayTile,
        matching: find.byKey(const ValueKey('mechanical-flip-static')),
      ),
      findsOneWidget,
    );

    morningFactNotifier.value = _morning();
    await tester.pump();
    expect(find.text('AUG'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('WED'), findsOneWidget);
  }, skip: true);

  testWidgets('failed DAILY REVIEW return does not refresh or flip date', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-08-11');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);
    tester.view.physicalSize = const Size(800, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: const DashboardPage(),
        routes: {
          AppRoutes.logConfirmationReview: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                seedOperationState(database, '2026-08-12');
                Navigator.pop(context, false);
              },
              child: const Text('FAIL FINALIZE'),
            ),
          ),
        },
      ),
    );
    await _settleDashboard(tester);
    await Scrollable.ensureVisible(
      tester.element(find.text('DAILY REVIEW')),
      alignment: 0.5,
    );
    await tester.pump();
    final scrollOffset = _dashboardScrollPosition(tester).pixels;
    expect(scrollOffset, greaterThan(0));
    await tester.tap(find.text('DAILY REVIEW'));
    await _settleDashboard(tester);
    await tester.tap(find.text('FAIL FINALIZE'));
    await _settleDashboard(tester);

    expect(find.text('AUG'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);
    expect(find.text('TUE'), findsOneWidget);
    expect(find.text('12'), findsNothing);
    expect(find.text('WED'), findsNothing);
    expect(_dashboardScrollPosition(tester).pixels, scrollOffset);
  }, skip: true);

  testWidgets('normal module navigation preserves Dashboard scroll position', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-08-11');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);
    tester.view.physicalSize = const Size(800, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: const DashboardPage(),
        routes: {
          AppRoutes.morning: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('RETURN TO DASHBOARD'),
            ),
          ),
        },
      ),
    );
    await _settleDashboard(tester);
    await Scrollable.ensureVisible(
      tester.element(find.bySemanticsLabel('STATUS incomplete')),
      alignment: 0.5,
    );
    await tester.pump();
    final scrollOffset = _dashboardScrollPosition(tester).pixels;
    expect(scrollOffset, greaterThan(0));

    await tester.tap(find.bySemanticsLabel('STATUS incomplete'));
    await _settleDashboard(tester);
    await tester.tap(find.text('RETURN TO DASHBOARD'));
    await _settleDashboard(tester);

    expect(_dashboardScrollPosition(tester).pixels, scrollOffset);
  }, skip: true);

  testWidgets('month crossing flips month day and weekday tiles', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-08-31');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: const DashboardPage(),
        onGenerateRoute: (settings) => PageRouteBuilder<Object?>(
          settings: settings,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (context, _, _) => Scaffold(
            body: TextButton(
              onPressed: () {
                seedOperationState(database, '2026-09-01');
                Navigator.pop(context, true);
              },
              child: const Text('COMPLETE MONTH FINALIZE'),
            ),
          ),
        ),
      ),
    );
    await _settleDashboard(tester);
    await tester.ensureVisible(find.text('DAILY REVIEW'));
    await tester.tap(find.text('DAILY REVIEW'));
    await _settleDashboard(tester);
    await tester.tap(find.text('COMPLETE MONTH FINALIZE'));
    await tester.pump();

    expect(find.text('AUG'), findsOneWidget);
    expect(find.text('SEP'), findsNothing);
    expect(find.text('31'), findsOneWidget);
    expect(find.text('01'), findsNothing);
    expect(find.text('MON'), findsOneWidget);
    expect(find.text('TUE'), findsNothing);

    await tester.pump();
    await tester.pump();

    final tiles = [
      for (var index = 0; index < 3; index++)
        tester.widget<OperationMechanicalFlipTile>(
          find.byKey(ValueKey('operation-date-tile-$index')),
        ),
    ];
    expect(
      OperationMechanicalFlipTile.duration,
      const Duration(milliseconds: 320),
    );
    expect(
      OperationMechanicalFlipTile.dayDuration,
      const Duration(milliseconds: 360),
    );
    expect(tiles[0].animationDuration, const Duration(milliseconds: 320));
    expect(tiles[1].animationDuration, const Duration(milliseconds: 360));
    expect(tiles[2].animationDuration, const Duration(milliseconds: 320));
    expect(tiles[0].firstPhaseRatio, 0.5);
    expect(tiles[1].firstPhaseRatio, closeTo(200 / 360, 0.0001));
    expect(tiles[2].firstPhaseRatio, 0.5);
    expect(tiles[0].startDelay, Duration.zero);
    expect(tiles[1].startDelay, const Duration(milliseconds: 60));
    expect(tiles[2].startDelay, const Duration(milliseconds: 120));
    expect(find.text('AUG'), findsWidgets);
    expect(find.text('SEP'), findsWidgets);
    expect(find.text('31'), findsOneWidget);
    expect(find.text('01'), findsNothing);
    expect(find.text('MON'), findsOneWidget);
    expect(find.text('TUE'), findsNothing);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    await _settleDashboard(tester);
    expect(find.text('AUG'), findsNothing);
    expect(find.text('SEP'), findsOneWidget);
    expect(find.text('31'), findsNothing);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('MON'), findsNothing);
    expect(find.text('TUE'), findsOneWidget);
  }, skip: true);

  testWidgets('shows dynamic targets, progress, and module states', (
    tester,
  ) async {
    await _installDdtStatus();
    morningFactNotifier.value = _morning();
    foodSummaryNotifier.value = const FoodSummary(
      calories: 1100,
      protein: 50,
      fat: 30,
      carbohydrates: 120,
      hydrationMl: 1750,
      mealCount: 2,
    );
    trainingSummaryNotifier.value = const TrainingSummary(
      completed: true,
      exerciseCount: 2,
      setCount: 6,
      duration: null,
      sessionName: null,
    );
    activitySummaryNotifier.value = const ActivitySummary(
      steps: 12345,
      measuredSteps: 12345,
      isRecorded: true,
      calculationBasis: ActivityCalculationBasis(
        rawSteps: 12345,
        currentCarryOver: 0,
        previousCarryOverDeduction: 0,
        officialSteps: 12345,
      ),
    );

    await _pumpDashboard(tester, width: 800);
    await _settleDashboard(tester);

    _expectTileText('STATUS', 'COMPLETE');
    _expectTileText('FOOD', '2 / 3');
    _expectTileText('CALORIES', '1,100 / 2,200 kcal');
    _expectTileText('PROTEIN', '50 / 135 g');
    expect(
      find.descendant(
        of: _tile('WATER'),
        matching: find.textContaining('1,750 /'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('2085–2363'), findsNothing);
    expect(find.textContaining('121.5–148.5'), findsNothing);
    for (final label in ['CALORIES', 'PROTEIN', 'WATER']) {
      expect(
        find.descendant(of: _tile(label), matching: find.text('NO DATA')),
        findsNothing,
      );
    }
    expect(find.text('ACTIVITY PENDING'), findsNothing);
    _expectTileText('TRAINING', 'COMPLETE');
    _expectTileText('ACTIVITY', 'INCOMPLETE');
    expect(
      find.descendant(
        of: _tile('ACTIVITY'),
        matching: find.textContaining('Digestive'),
      ),
      findsNothing,
    );

    expect(_progress(tester, 'STATUS'), 1);
    expect(_progress(tester, 'FOOD'), closeTo(2 / 3, 1e-12));
    expect(_progress(tester, 'CALORIES'), closeTo(1100 / 2085, 1e-12));
    expect(_progress(tester, 'PROTEIN'), closeTo(50 / 121.5, 1e-12));
    expect(_progress(tester, 'TRAINING'), 1);
    expect(_progress(tester, 'ACTIVITY'), 0);
  });

  testWidgets(
    'FOOD and WATER use independent record-registration completion rules',
    (tester) async {
      await _installDdtStatus();
      morningFactNotifier.value = _morning();
      await _pumpDashboard(tester, width: 390);

      Future<void> applySummary({
        required int foodRecords,
        required bool waterRecorded,
        required double hydrationMl,
      }) async {
        foodSummaryNotifier.value = FoodSummary(
          calories: 0,
          protein: 0,
          fat: 0,
          carbohydrates: 0,
          hydrationMl: hydrationMl,
          mealCount: foodRecords,
          waterRecorded: waterRecorded,
        );
        await tester.pump();
        await _settleDashboard(tester);
      }

      await applySummary(foodRecords: 0, waterRecorded: false, hydrationMl: 0);
      _expectTileText('FOOD', 'NO DATA');
      expect(_progress(tester, 'FOOD'), 0);
      expect(
        tester
            .widget<Icon>(
              find.byKey(const ValueKey('operation-progress-completion-FOOD')),
            )
            .icon,
        Icons.error_outline,
      );
      expect(
        find.byKey(const ValueKey('operation-progress-completion-WATER')),
        findsNothing,
      );

      // A WATER record fulfills WATER without creating a FOOD record.
      await applySummary(foodRecords: 0, waterRecorded: true, hydrationMl: 0);
      _expectTileText('FOOD', 'NO DATA');
      expect(_progress(tester, 'FOOD'), 0);
      expect(
        find.byKey(const ValueKey('operation-progress-completion-WATER')),
        findsNothing,
      );

      await applySummary(foodRecords: 1, waterRecorded: true, hydrationMl: 0);
      _expectTileText('FOOD', '1 / 3');
      expect(_progress(tester, 'FOOD'), closeTo(1 / 3, 1e-12));
      expect(_progress(tester, 'WATER'), 0);
      expect(
        find.byKey(const ValueKey('operation-progress-completion-WATER')),
        findsNothing,
      );

      await applySummary(foodRecords: 2, waterRecorded: true, hydrationMl: 900);
      _expectTileText('FOOD', '2 / 3');
      expect(_progress(tester, 'FOOD'), closeTo(2 / 3, 1e-12));
      _expectTileText('WATER', '900 / 2,700 ml');
      expect(_progress(tester, 'WATER'), closeTo(1 / 3, 1e-12));

      await applySummary(
        foodRecords: 3,
        waterRecorded: false,
        hydrationMl: 900,
      );
      _expectTileText('FOOD', 'COMPLETE');
      expect(_progress(tester, 'FOOD'), 1);
      expect(
        tester
            .widget<Icon>(
              find.byKey(const ValueKey('operation-progress-completion-FOOD')),
            )
            .icon,
        Icons.check_circle_outline,
      );
      expect(
        find.byKey(const ValueKey('operation-progress-completion-WATER')),
        findsNothing,
      );

      // The ratio remains capped while a later edit/delete immediately
      // re-evaluates the current operation-day summary.
      await applySummary(
        foodRecords: 4,
        waterRecorded: false,
        hydrationMl: 900,
      );
      _expectTileText('FOOD', 'COMPLETE');
      expect(_progress(tester, 'FOOD'), 1);
      await applySummary(
        foodRecords: 2,
        waterRecorded: false,
        hydrationMl: 900,
      );
      _expectTileText('FOOD', '2 / 3');
      expect(_progress(tester, 'FOOD'), closeTo(2 / 3, 1e-12));

      // WATER keeps its hydration amount/goal metric; registration alone
      // does not present the hydration goal as achieved.
    },
  );

  testWidgets(
    'WATER keeps its value on one line with only the original quick add',
    (tester) async {
      for (final width in [320.0, 375.0, 390.0, 430.0]) {
        await _installDdtStatus();
        morningFactNotifier.value = _morning();
        foodSummaryNotifier.value = const FoodSummary(
          calories: 0,
          protein: 0,
          fat: 0,
          carbohydrates: 0,
          hydrationMl: 10000,
          mealCount: 0,
          waterRecorded: true,
        );

        await _pumpDashboard(tester, width: width);
        await _settleDashboard(tester);

        final value = tester.getRect(
          find.byKey(const ValueKey('operation-progress-status-WATER')),
        );
        final tile = tester.getRect(_tile('WATER'));
        final quickAdd = tester.getRect(
          find.byKey(const ValueKey('operation-progress-water-quick-add')),
        );
        expect(value.left, greaterThanOrEqualTo(tile.left));
        expect(value.right, lessThanOrEqualTo(tile.right));
        expect(quickAdd.center.dx, inInclusiveRange(tile.left, tile.right));
        expect(
          find.byKey(const ValueKey('operation-progress-info-WATER')),
          findsNothing,
        );
        expect(tester.takeException(), isNull, reason: 'WATER at $width');
      }

      await tester.tap(
        find.byKey(const ValueKey('operation-progress-water-quick-add')),
      );
      await tester.pump();
      expect(find.text('QUICK WATER LOG'), findsOneWidget);
      await tester.tapAt(const Offset(1, 1));
      await tester.pump();
    },
  );

  testWidgets('shows zero current with available representative targets', (
    tester,
  ) async {
    await _installDdtStatus();
    morningFactNotifier.value = _morning();

    await _pumpDashboard(tester, width: 800);
    await _settleDashboard(tester);

    _expectTileText('CALORIES', '0 / 2,200 kcal');
    _expectTileText('PROTEIN', '0 / 135 g');
    _expectTileText('WATER', '0 / 2,700 ml');
    expect(foodSummaryNotifier.value, isNull);
    for (final label in ['CALORIES', 'PROTEIN', 'WATER']) {
      expect(
        find.descendant(of: _tile(label), matching: find.text('NO DATA')),
        findsNothing,
      );
    }
  });

  testWidgets('uses the shared neutral border before nutrition is evaluated', (
    tester,
  ) async {
    await _installDdtStatus();
    morningFactNotifier.value = _morning();

    await _pumpDashboard(tester, width: 800);
    await _settleDashboard(tester);

    final neutralBorder = Theme.of(
      tester.element(_tile('STATUS')),
    ).colorScheme.outlineVariant.withValues(alpha: 0.6);
    for (final label in ['CALORIES', 'PROTEIN', 'WATER']) {
      expect(_progressBorderColor(tester, label), neutralBorder);
    }
  });

  testWidgets('keeps evaluated nutrition borders semantic', (tester) async {
    await _installDdtStatus();
    morningFactNotifier.value = _morning();
    foodSummaryNotifier.value = const FoodSummary(
      calories: 2200,
      protein: 135,
      fat: 60,
      carbohydrates: 250,
      hydrationMl: 3000,
      mealCount: 3,
    );

    await _pumpDashboard(tester, width: 800);
    await _settleDashboard(tester);

    for (final label in ['CALORIES', 'PROTEIN', 'WATER']) {
      expect(_progressBorderColor(tester, label), AppColors.success);
    }
  });

  testWidgets('uses prior formal STATUS targets before today is entered', (
    tester,
  ) async {
    for (final width in [320.0, 390.0, 900.0]) {
      await _installDdtStatus(includeToday: false);
      foodSummaryNotifier.value = const FoodSummary(
        calories: 1100,
        protein: 50,
        fat: 30,
        carbohydrates: 120,
        hydrationMl: 0,
        mealCount: 2,
      );

      await _pumpDashboard(tester, width: width);
      await _settleDashboard(tester);

      _expectTileText('STATUS', 'NO DATA');
      _expectTileText('CALORIES', '1,100 / 2,200 kcal');
      _expectTileText('PROTEIN', '50 / 135 g');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'summary uses label-first accent values and goal cards use green',
    (tester) async {
      await _installDdtStatus();
      morningFactNotifier.value = _morning();
      foodSummaryNotifier.value = const FoodSummary(
        calories: 2200,
        protein: 100,
        fat: 60,
        carbohydrates: 250,
        hydrationMl: 3000,
        mealCount: 3,
      );
      activitySummaryNotifier.value = const ActivitySummary(
        steps: 0,
        measuredSteps: 0,
        isRecorded: true,
        calculationBasis: ActivityCalculationBasis(
          rawSteps: 0,
          currentCarryOver: 0,
          previousCarryOverDeduction: 0,
          officialSteps: 0,
        ),
      );

      await _pumpDashboard(tester, width: 800);
      await _settleDashboard(tester);

      final label = find.text('WEIGHT');
      final value = find.text('90.0 kg');
      expect(
        tester.getTopLeft(label).dy,
        lessThan(tester.getTopLeft(value).dy),
      );
      final valueWidget = tester.widget<Text>(value);
      expect(valueWidget.style?.fontWeight, FontWeight.bold);
      expect(
        valueWidget.style?.color,
        Theme.of(tester.element(value)).colorScheme.primary,
      );

      final waterTile = _tile('WATER');
      expect(
        tester
            .widgetList<Material>(
              find.descendant(of: waterTile, matching: find.byType(Material)),
            )
            .any(
              (material) =>
                  material.color == AppColors.success.withValues(alpha: 0.12),
            ),
        isTrue,
      );
      expect(_progress(tester, 'WATER'), 1);

      foodSummaryNotifier.value = const FoodSummary(
        calories: 2200,
        protein: 100,
        fat: 60,
        carbohydrates: 250,
        hydrationMl: 2699,
        mealCount: 3,
      );
      await tester.pump();
      await _settleDashboard(tester);
      expect(_progress(tester, 'WATER'), closeTo(2699 / 2700, 1e-12));
      final neutralWaterProgress = tester.widget<LinearProgressIndicator>(
        find.descendant(
          of: _tile('WATER'),
          matching: find.byType(LinearProgressIndicator),
        ),
      );
      expect(
        neutralWaterProgress.color,
        Theme.of(tester.element(_tile('WATER'))).colorScheme.outline,
      );
      expect(
        tester
            .widgetList<Material>(
              find.descendant(
                of: _tile('WATER'),
                matching: find.byType(Material),
              ),
            )
            .any(
              (material) =>
                  material.color == AppColors.success.withValues(alpha: 0.12),
            ),
        isFalse,
      );

      foodSummaryNotifier.value = const FoodSummary(
        calories: 2200,
        protein: 100,
        fat: 60,
        carbohydrates: 250,
        hydrationMl: 3500,
        mealCount: 3,
      );
      await tester.pump();
      await _settleDashboard(tester);
      expect(_progress(tester, 'WATER'), 1);
    },
  );

  testWidgets(
    'DAILY COMMAND has no COMMAND CENTER navigation but quick access remains',
    (tester) async {
      final database = FakeIndexedDbDatabase();
      seedOperationState(database, '2026-07-28');
      AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
      addTearDown(AppRepositoryRegistry.resetForTesting);

      await _pumpDashboard(tester, width: 390);
      await _settleDashboard(tester);

      final dailyCommandCard = find.ancestor(
        of: find.text('OPERATION STATUS'),
        matching: find.byType(OperationCard),
      );
      expect(dailyCommandCard, findsOneWidget);
      expect(
        find.descendant(
          of: dailyCommandCard,
          matching: find.widgetWithText(TextButton, 'COMMAND CENTER'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: dailyCommandCard,
          matching: find.byIcon(Icons.chevron_right),
        ),
        findsNothing,
      );
      expect(
        find.widgetWithText(OperationButton, 'COMMAND CENTER'),
        findsOneWidget,
      );
      for (final label in const [
        'STATUS',
        'FOOD',
        'ACTIVITY',
        'TRAINING',
        'COMMAND CENTER',
      ]) {
        expect(
          tester
              .widget<OperationButton>(
                find.widgetWithText(OperationButton, label),
              )
              .role,
          OperationActionRole.primary,
        );
      }
    },
  );

  testWidgets('brand lockup and Daily Command headings fit at 390px', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-28');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);

    await _precacheDashboardEmblem(tester);
    await _pumpDashboard(tester, width: 390);
    await _settleDashboard(tester);

    final logoFinder = find.byKey(const ValueKey('dashboard-brand-logo'));
    expect(
      tester.getSize(logoFinder).height,
      DashboardNeonTubeGeometry.logoSize,
    );
    final logoImage = tester.widget<Image>(logoFinder);
    expect(logoImage.fit, BoxFit.contain);
    expect(logoImage.colorBlendMode, isNull);
    expect(
      (logoImage.image as AssetImage).assetName,
      'assets/icons/dashboard_orlo_emblem_128_transparent.png',
    );
    final logoSlot = find.byKey(const ValueKey('dashboard-brand-logo-slot'));
    expect(
      find.descendant(of: logoSlot, matching: find.byType(ImageFiltered)),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: logoSlot, matching: find.byType(ColorFiltered)),
      findsOneWidget,
    );
    final logoLayers = tester
        .widgetList<Image>(
          find.descendant(of: logoSlot, matching: find.byType(Image)),
        )
        .toList();
    expect(logoLayers, hasLength(3));
    expect(
      logoLayers.map((image) => image.colorBlendMode),
      containsAll([BlendMode.srcIn, BlendMode.srcIn, null]),
    );
    expect(
      logoLayers.where((image) => image.colorBlendMode == BlendMode.srcIn),
      hasLength(2),
    );
    expect(
      logoLayers.where((image) => image.colorBlendMode == BlendMode.plus),
      isEmpty,
    );
    final neonWordmark = find.byKey(const ValueKey('dashboard-brand-wordmark'));
    expect(
      tester.getSize(neonWordmark),
      const Size(
        DashboardNeonTubeGeometry.wordmarkWidth,
        DashboardNeonTubeGeometry.wordmarkHeight,
      ),
    );
    expect(
      find.descendant(of: neonWordmark, matching: find.byType(CustomPaint)),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('dashboard-neon-brand-mark')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('dashboard-neon-physical-sign')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('dashboard-neon-perimeter-tube')),
      findsOneWidget,
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('dashboard-neon-physical-sign')))
          .height,
      DashboardNeonTubeGeometry.signHeight,
    );
    final signRect = tester.getRect(
      find.byKey(const ValueKey('dashboard-neon-physical-sign')),
    );
    final logoSlotRect = tester.getRect(
      find.byKey(const ValueKey('dashboard-brand-logo-slot')),
    );
    final wordmarkRect = tester.getRect(neonWordmark);
    final perimeterLeft =
        signRect.left +
        DashboardNeonTubeGeometry.physicalFrameStrokeWidth +
        DashboardNeonTubeGeometry.signHorizontalPadding +
        DashboardNeonTubeGeometry.perimeterHorizontalInset;
    final perimeterRight =
        signRect.right -
        DashboardNeonTubeGeometry.physicalFrameStrokeWidth -
        DashboardNeonTubeGeometry.signHorizontalPadding -
        DashboardNeonTubeGeometry.perimeterHorizontalInset;
    final wordmarkCoreLeft =
        wordmarkRect.left + DashboardNeonTubeGeometry.wordmarkPaintLeft;
    final wordmarkCoreRight =
        wordmarkRect.left + DashboardNeonTubeGeometry.wordmarkPaintRight;
    expect(logoSlotRect.left - perimeterLeft, inInclusiveRange(5, 6));
    expect(wordmarkCoreLeft - logoSlotRect.right, inInclusiveRange(3, 5));
    expect(perimeterRight - wordmarkCoreRight, inInclusiveRange(5, 7));
    expect(
      wordmarkRect.left,
      closeTo(signRect.left + DashboardNeonTubeGeometry.wordmarkOriginX, .01),
    );
    final dailyCommandCard = find.ancestor(
      of: find.text('OPERATION STATUS'),
      matching: find.byType(OperationCard),
    );
    expect(dailyCommandCard, findsOneWidget);
    for (final label in ['OPERATION STATUS', 'CYCLE STATE']) {
      final heading = find.descendant(
        of: dailyCommandCard,
        matching: find.text(label),
      );
      expect(heading, findsOneWidget);
      expect(tester.getSize(heading).height, lessThan(24));
    }
    expect(
      find.descendant(
        of: dailyCommandCard,
        matching: find.byIcon(Symbols.page_info),
      ),
      findsOneWidget,
    );
    for (final icon in [
      find.descendant(
        of: dailyCommandCard,
        matching: find.byIcon(Icons.cancel_outlined),
      ),
      find.descendant(
        of: dailyCommandCard,
        matching: find.byIcon(Symbols.page_info),
      ),
      find.byKey(const ValueKey('dashboard-cycle-state-visible-icon')),
      find.descendant(
        of: dailyCommandCard,
        matching: find.byIcon(Icons.flag_outlined),
      ),
    ]) {
      expect(tester.widget<Icon>(icon).size, 18);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'neon physical sign retains its compact geometry at supported widths',
    (tester) async {
      for (final width in [320.0, 390.0, 900.0]) {
        final database = FakeIndexedDbDatabase();
        seedOperationState(database, '2026-07-28');
        AppRepositoryRegistry.install(
          AppRepositoryContainer.indexedDb(database),
        );
        await _pumpDashboard(tester, width: width);
        await _settleDashboard(tester);

        final sign = find.byKey(const ValueKey('dashboard-neon-physical-sign'));
        final perimeter = find.byKey(
          const ValueKey('dashboard-neon-perimeter-tube'),
        );
        final mark = find.byKey(const ValueKey('dashboard-neon-brand-mark'));
        expect(sign, findsOneWidget);
        expect(perimeter, findsOneWidget);
        expect(
          tester.getSize(sign),
          const Size(
            DashboardNeonTubeGeometry.signWidth,
            DashboardNeonTubeGeometry.signHeight,
          ),
        );
        expect(
          tester.getRect(sign).left,
          greaterThanOrEqualTo(tester.getRect(mark).left),
        );
        expect(
          tester.getRect(sign).right,
          lessThanOrEqualTo(tester.getRect(mark).right),
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('Dashboard neon logo V2.5 matches the stable visual reference', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-28');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);

    await _precacheDashboardEmblem(tester);
    await _pumpDashboard(tester, width: 390);
    await _settleDashboard(tester);

    await expectLater(
      find.byKey(const ValueKey('dashboard-neon-physical-sign')),
      matchesGoldenFile('goldens/dashboard_neon_logo_v2_4.png'),
    );
  });

  testWidgets('DAILY COMMAND standby lamp fits supported widths', (
    tester,
  ) async {
    for (final width in [320.0, 390.0, 900.0]) {
      final database = FakeIndexedDbDatabase();
      seedOperationState(database, '2026-07-28');
      AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
      await _pumpDashboard(tester, width: width);
      await _settleDashboard(tester);

      expect(
        find.byKey(const ValueKey('daily-command-status-lamp-standby')),
        findsOneWidget,
      );
      expect(find.byType(OperationAmbientAnimation), findsOneWidget);
      final dailyCommandCard = find.ancestor(
        of: find.text('OPERATION STATUS'),
        matching: find.byType(OperationCard),
      );
      final ambient = find.byKey(
        const ValueKey('operation-ambient-animation-slot'),
      );
      final monitor = find.byKey(
        const ValueKey('daily-command-ambient-monitor'),
      );
      expect(
        find.descendant(of: dailyCommandCard, matching: ambient),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('daily-command-ambient-monitor-grid')),
        findsOneWidget,
      );
      final identifier = find.descendant(
        of: monitor,
        matching: find.byKey(
          const ValueKey('daily-command-ambient-monitor-identifier'),
        ),
      );
      expect(identifier, findsOneWidget);
      final identifierText = tester.widget<Text>(
        find.descendant(of: identifier, matching: find.text('O.R.L.O.')),
      );
      expect(
        identifierText.style!.fontFamily,
        AppTextStyles.bootTechnicalFontFamily,
      );
      expect(identifierText.style!.fontSize, 6);
      for (final prohibitedLabel in ['HR', 'SYS', 'DIA', 'BPM', 'SpO2']) {
        expect(
          find.descendant(of: monitor, matching: find.text(prohibitedLabel)),
          findsNothing,
        );
      }
      final commanderIntent = find.text('COMMANDER INTENT');
      final cardBounds = tester.getRect(dailyCommandCard);
      final monitorBounds = tester.getRect(monitor);
      final ambientBounds = tester.getRect(ambient);
      final hudBounds = tester.getRect(
        find.byKey(const ValueKey('daily-command-ambient-monitor-grid')),
      );
      final monitorDecoration =
          tester.widget<Container>(monitor).decoration! as BoxDecoration;
      expect(
        monitorDecoration.border!.top.color,
        AppColors.information.withValues(alpha: .56),
      );
      expect(monitorDecoration.border!.top.width, 1);
      expect(ambientBounds.left, greaterThanOrEqualTo(cardBounds.left));
      expect(ambientBounds.right, lessThanOrEqualTo(cardBounds.right));
      expect(monitorBounds.left, greaterThanOrEqualTo(cardBounds.left));
      expect(monitorBounds.right, lessThanOrEqualTo(cardBounds.right));
      expect(monitorBounds.height, OperationAmbientAnimation.height + 8);
      expect(ambientBounds.left, greaterThan(monitorBounds.left));
      expect(ambientBounds.right, lessThan(monitorBounds.right));
      expect(hudBounds.left, lessThan(ambientBounds.left));
      expect(hudBounds.right, greaterThan(ambientBounds.right));
      expect(hudBounds.top, lessThan(ambientBounds.top));
      expect(hudBounds.bottom, greaterThan(ambientBounds.bottom));
      _expectRightHudClearance(tester, hudBounds);
      expect(
        ambientBounds.top,
        greaterThan(tester.getBottomLeft(find.text('STANDBY')).dy),
      );
      expect(
        ambientBounds.bottom,
        lessThan(tester.getTopLeft(commanderIntent).dy),
      );
      expect(tester.takeException(), isNull);
      AppRepositoryRegistry.resetForTesting();
    }
  });

  testWidgets(
    'compact HUD clears every recorded status label at target widths',
    (tester) async {
      for (final statusCase in [
        (status: MorningBriefOperationStatus.green, label: 'FINE'),
        (status: MorningBriefOperationStatus.yellow, label: 'CAUTION'),
        (status: MorningBriefOperationStatus.red, label: 'DANGER'),
      ]) {
        for (final width in [320.0, 390.0, 900.0]) {
          final database = FakeIndexedDbDatabase();
          seedOperationState(database, '2026-07-28');
          AppRepositoryRegistry.install(
            AppRepositoryContainer.indexedDb(database),
          );
          await AppRepositoryRegistry.container.morningBriefs.create(
            _brief(
              '2026-07-28',
              intent: 'LIVE COMMANDER INTENT',
              status: statusCase.status,
            ),
          );
          await _pumpDashboard(
            tester,
            width: width,
            dashboardKey: ValueKey('${statusCase.status.name}-$width'),
          );
          await _settleDashboard(tester);

          _expectStatusLabelClearance(tester, statusCase.label);
          _expectRightHudClearance(
            tester,
            tester.getRect(
              find.byKey(const ValueKey('daily-command-ambient-monitor-grid')),
            ),
          );
          expect(tester.takeException(), isNull);
          AppRepositoryRegistry.resetForTesting();
        }
      }
    },
  );

  testWidgets('Cycle State help popover uses its binary edge mode', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-28');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);

    await _pumpDashboard(tester, width: 390);
    await _settleDashboard(tester);
    final card = find.ancestor(
      of: find.text('CYCLE STATE'),
      matching: find.byType(OperationCard),
    );
    final cycleValue = find.byKey(
      const ValueKey('semantic-help-anchor-cycle-standby'),
    );
    final cardRight = tester.getTopRight(card).dx;
    final valueRight = tester.getTopRight(cycleValue).dx;
    expect(cardRight - valueRight, greaterThan(40));

    await tester.tap(cycleValue);
    await _settleDashboard(tester);
    final popover = find.byKey(
      const ValueKey('semantic-help-popover-cycle-standby'),
    );
    expect(popover, findsOneWidget);
    final popoverSize = tester.getSize(popover);
    final icon = find.byKey(
      const ValueKey('dashboard-cycle-state-visible-icon'),
    );
    final edge = contextPopoverEdgeFor(
      triggerRect: tester.getRect(icon),
      viewportSize: const Size(390, 844),
    );
    expect(edge, ContextPopoverEdge.right);
    expect(tester.getRect(popover).right, moreOrLessEquals(390 - 8));
    expect(
      tester.getRect(popover).top,
      moreOrLessEquals(tester.getRect(icon).bottom),
    );
    expect(popoverSize.width, greaterThan(popoverSize.height));
    expect(popoverSize.width, greaterThanOrEqualTo(240));
    expect(
      find.text('有効なSTATUSがまだありません。STATUSが確定すると当日の運用を開始します。'),
      findsOneWidget,
    );
  });

  testWidgets(
    'completion popovers follow their visible badge anchors independently',
    (tester) async {
      await _installDdtStatus();
      await _pumpDashboard(tester, width: 390);
      await _settleDashboard(tester);

      final results = <String, ContextPopoverEdge>{};
      for (final label in const ['STATUS', 'FOOD', 'ACTIVITY']) {
        final icon = find.byKey(
          ValueKey('operation-progress-completion-$label'),
        );
        await tester.tap(
          find.byKey(ValueKey('operation-progress-status-zone-$label')),
        );
        await _settleDashboard(tester);
        final popover = find.byKey(
          ValueKey('semantic-help-popover-completion-${label.toLowerCase()}'),
        );
        expect(
          _popoverDescriptionColor(tester, popover, 'NO DATA'),
          Theme.of(tester.element(_tile(label))).colorScheme.error,
        );
        final edge = contextPopoverEdgeFor(
          triggerRect: tester.getRect(icon),
          viewportSize: const Size(390, 844),
        );
        results[label] = edge;
        if (edge == ContextPopoverEdge.left) {
          expect(tester.getRect(popover).left, moreOrLessEquals(8));
        } else {
          expect(tester.getRect(popover).right, moreOrLessEquals(390 - 8));
        }

        await tester.tapAt(const Offset(1, 1));
        await _settleDashboard(tester);
      }

      expect(results['STATUS'], ContextPopoverEdge.left);
      expect(results['FOOD'], ContextPopoverEdge.right);
      expect(results['ACTIVITY'], ContextPopoverEdge.right);
    },
  );

  testWidgets('complete required-module popovers use the shared blue accent', (
    tester,
  ) async {
    await _installDdtStatus();
    morningFactNotifier.value = _morning();
    foodSummaryNotifier.value = const FoodSummary(
      calories: 1100,
      protein: 50,
      fat: 30,
      carbohydrates: 120,
      hydrationMl: 1750,
      mealCount: 3,
    );
    activitySummaryNotifier.value = ActivitySummary(
      steps: 6000,
      measuredSteps: 6000,
      isRecorded: true,
      digestiveSummary: _digestiveSummary(amounts: const [2]),
      calculationBasis: const ActivityCalculationBasis(
        rawSteps: 6000,
        currentCarryOver: 0,
        previousCarryOverDeduction: 0,
        officialSteps: 6000,
      ),
    );
    await _pumpDashboard(tester, width: 390);
    await _settleDashboard(tester);

    for (final label in const ['STATUS', 'FOOD', 'ACTIVITY']) {
      await tester.tap(
        find.byKey(ValueKey('operation-progress-status-zone-$label')),
      );
      await _settleDashboard(tester);
      final popover = find.byKey(
        ValueKey('semantic-help-popover-completion-${label.toLowerCase()}'),
      );
      expect(popover, findsOneWidget);
      expect(
        _popoverDescriptionColor(tester, popover, 'COMPLETE'),
        Theme.of(tester.element(_tile(label))).colorScheme.primary,
      );
      await tester.tapAt(const Offset(1, 1));
      await _settleDashboard(tester);
    }
  });

  testWidgets('Cycle State help popover stays rectangular at target widths', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-28');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);

    for (final width in [320.0, 390.0, 900.0]) {
      await _pumpDashboard(tester, width: width);
      await _settleDashboard(tester);
      await tester.tap(
        find.byKey(const ValueKey('semantic-help-anchor-cycle-standby')),
      );
      await _settleDashboard(tester);

      final popover = find.byKey(
        const ValueKey('semantic-help-popover-cycle-standby'),
      );
      final size = tester.getSize(popover);
      final topLeft = tester.getTopLeft(popover);
      final icon = find.byKey(
        const ValueKey('dashboard-cycle-state-visible-icon'),
      );
      final edge = contextPopoverEdgeFor(
        triggerRect: tester.getRect(icon),
        viewportSize: Size(width, 844),
      );
      expect(size.width, greaterThan(size.height));
      if (edge == ContextPopoverEdge.left) {
        expect(topLeft.dx, moreOrLessEquals(8));
      } else {
        expect(topLeft.dx + size.width, moreOrLessEquals(width - 8));
      }
      expect(tester.takeException(), isNull);

      await tester.tapAt(const Offset(1, 1));
      await _settleDashboard(tester);
    }
  });

  testWidgets('DAILY COMMAND uses same-date MB and refreshes without restart', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-28');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);
    await AppRepositoryRegistry.container.morningBriefs.create(
      _brief('2026-07-27', intent: 'OTHER DATE INTENT'),
    );

    await _pumpDashboard(tester, width: 390);
    await _settleDashboard(tester);
    expect(find.text('STANDBY'), findsOneWidget);
    final standbyLamp = tester.widget<StatusLamp>(
      find.byKey(const ValueKey('daily-command-status-lamp-standby')),
    );
    expect(standbyLamp.size, 14);
    expect(standbyLamp.color, AppColors.secondary);
    expect(standbyLamp.illuminated, isFalse);
    expect(find.text('OTHER DATE INTENT'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('daily-command-status-value')));
    await _settleDashboard(tester);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.textContaining('DAILY BRIEF未作成'), findsOneWidget);
    expect(find.textContaining('判定理由はまだありません'), findsOneWidget);
    await tester.tapAt(const Offset(2, 2));
    await _settleDashboard(tester);

    await AppRepositoryRegistry.container.morningBriefs.create(
      _brief('2026-07-28', intent: 'LIVE COMMANDER INTENT'),
    );
    notifyMorningBriefChanged();
    await _settleDashboard(tester);

    expect(find.text('GREEN'), findsOneWidget);
    final greenLamp = tester.widget<StatusLamp>(
      find.byKey(const ValueKey('daily-command-status-lamp-green')),
    );
    expect(greenLamp.size, 14);
    expect(greenLamp.color, AppColors.success);
    expect(greenLamp.illuminated, isTrue);
    final monitor = tester.widget<Container>(
      find.byKey(const ValueKey('daily-command-ambient-monitor')),
    );
    expect(
      (monitor.decoration! as BoxDecoration).border!.top.color,
      AppColors.success.withValues(alpha: .56),
    );
    final identifier = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('daily-command-ambient-monitor')),
        matching: find.text('O.R.L.O.'),
      ),
    );
    expect(identifier.style!.color, AppColors.success.withValues(alpha: .58));
    _expectStatusLabelClearance(tester, 'FINE');
    expect(find.text('LIVE COMMANDER INTENT'), findsOneWidget);
    expect(find.text('COMMANDER INTENT'), findsOneWidget);
    expect(find.text('ARGO COMMENT'), findsNothing);
    expect(find.text('BODY'), findsNothing);
    expect(find.text('RECOVERY'), findsNothing);
    expect(find.text('CARRYOVER'), findsNothing);
    expect(find.text('OVERALL'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('daily-command-status-value')));
    await _settleDashboard(tester);
    expect(
      find.byKey(const ValueKey('daily-command-status-reason-preview')),
      findsOneWidget,
    );
    expect(find.text('FORMAL SITUATION'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final statusCase in [
    (
      status: MorningBriefOperationStatus.yellow,
      color: AppColors.operationStatusYellow,
    ),
    (status: MorningBriefOperationStatus.red, color: AppColors.danger),
  ]) {
    testWidgets(
      'DAILY COMMAND uses a canonical ${statusCase.status.name} lamp',
      (tester) async {
        final database = FakeIndexedDbDatabase();
        seedOperationState(database, '2026-07-28');
        AppRepositoryRegistry.install(
          AppRepositoryContainer.indexedDb(database),
        );
        addTearDown(AppRepositoryRegistry.resetForTesting);
        await AppRepositoryRegistry.container.morningBriefs.create(
          _brief(
            '2026-07-28',
            intent: 'LIVE COMMANDER INTENT',
            status: statusCase.status,
          ),
        );

        await _pumpDashboard(tester, width: 390);
        await _settleDashboard(tester);

        final lamp = tester.widget<StatusLamp>(
          find.byKey(
            ValueKey('daily-command-status-lamp-${statusCase.status.name}'),
          ),
        );
        expect(lamp.size, 14);
        expect(lamp.color, statusCase.color);
        expect(lamp.illuminated, isTrue);
        final monitor = tester.widget<Container>(
          find.byKey(const ValueKey('daily-command-ambient-monitor')),
        );
        expect(
          (monitor.decoration! as BoxDecoration).border!.top.color,
          statusCase.color.withValues(alpha: .56),
        );
        final identifier = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('daily-command-ambient-monitor')),
            matching: find.text('O.R.L.O.'),
          ),
        );
        expect(
          identifier.style!.color,
          statusCase.color.withValues(alpha: .58),
        );
        _expectStatusLabelClearance(
          tester,
          statusCase.status == MorningBriefOperationStatus.yellow
              ? 'CAUTION'
              : 'DANGER',
        );
      },
    );
  }

  testWidgets('keeps missing STATUS, FOOD, TRAINING, and ACTIVITY contracts', (
    tester,
  ) async {
    await _pumpDashboard(tester, width: 800);
    await _settleDashboard(tester);

    _expectTileText('STATUS', '未完了');
    _expectTileText('FOOD', 'NO DATA');
    _expectTileText('TRAINING', 'NO DATA');
    _expectTileText('ACTIVITY', 'NO DATA');
    expect(
      find.descendant(
        of: _tile('ACTIVITY'),
        matching: find.textContaining('Digestive'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(of: _tile('ACTIVITY'), matching: find.text('0 steps')),
      findsNothing,
    );
    expect(find.text('実施'), findsNothing);
    expect(find.text('未実施'), findsNothing);
    expect(_progress(tester, 'TRAINING'), 0);
    expect(_progress(tester, 'ACTIVITY'), 0);
    _expectTileText('CALORIES', '0 / -- kcal');
    _expectTileText('PROTEIN', '0 / -- g');
    _expectTileText('WATER', '0 / -- ml');
    for (final label in ['CALORIES', 'PROTEIN', 'WATER']) {
      expect(
        find.descendant(of: _tile(label), matching: find.text('NO DATA')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: _tile(label),
          matching: find.textContaining('TARGET NOT AVAILABLE'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: _tile(label),
          matching: find.text('ACTIVITY PENDING'),
        ),
        findsNothing,
      );
    }
  });

  testWidgets('shows one formal Digestive Event in ACTIVITY', (tester) async {
    activitySummaryNotifier.value = ActivitySummary(
      steps: 6000,
      isRecorded: true,
      digestiveSummary: _digestiveSummary(amounts: const [2]),
    );

    await _pumpDashboard(tester, width: 800);

    _expectTileText('ACTIVITY', '6,000 steps');
    _expectTileText('ACTIVITY', 'Digestive Count 1');
    _expectTileText('ACTIVITY', 'Total Amount 2');
    expect(_progress(tester, 'ACTIVITY'), 1);
  });

  testWidgets('totals multiple formal Digestive Events in ACTIVITY', (
    tester,
  ) async {
    activitySummaryNotifier.value = ActivitySummary(
      steps: 0,
      isRecorded: true,
      digestiveSummary: _digestiveSummary(amounts: const [2, 3]),
    );

    await _pumpDashboard(tester, width: 800);

    _expectTileText('ACTIVITY', '0 steps');
    _expectTileText('ACTIVITY', 'Digestive Count 2');
    _expectTileText('ACTIVITY', 'Total Amount 5');
    expect(_progress(tester, 'ACTIVITY'), 1);
  });

  testWidgets('does not complete ACTIVITY from a Draft alone', (tester) async {
    final database = FakeIndexedDbDatabase();
    final controller = AppInitializationController()..markReady();
    AppRepositoryRegistry.beginStartup(controller: controller);
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);
    final now = DateTime.utc(2020);
    await AppRepositoryRegistry.container.activityDrafts.save(
      ActivityDraft(
        localDate: '2026-07-28',
        measuredStepsInput: '4321',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await _pumpDashboard(tester, width: 800);

    _expectTileText('ACTIVITY', 'NO DATA');
    expect(
      find.descendant(
        of: _tile('ACTIVITY'),
        matching: find.textContaining('Digestive'),
      ),
      findsNothing,
    );
    expect(_progress(tester, 'ACTIVITY'), 0);
  });

  testWidgets('shows explicit no movement only for a formal Record', (
    tester,
  ) async {
    activitySummaryNotifier.value = ActivitySummary(
      steps: 4000,
      isRecorded: true,
      digestiveSummary: _digestiveSummary(
        amounts: const [],
        hasExplicitNoMovement: true,
      ),
    );

    await _pumpDashboard(tester, width: 800);

    _expectTileText('ACTIVITY', '4,000 steps');
    _expectTileText('ACTIVITY', 'Digestive None');
    expect(find.textContaining('Count 0'), findsNothing);
    expect(find.textContaining('Total Amount 0'), findsNothing);
    expect(_progress(tester, 'ACTIVITY'), 1);
  });

  testWidgets('omits Digestive details when a formal Record has no input', (
    tester,
  ) async {
    activitySummaryNotifier.value = ActivitySummary(
      steps: 0,
      isRecorded: true,
      digestiveSummary: _digestiveSummary(amounts: const []),
    );

    await _pumpDashboard(tester, width: 800);

    _expectTileText('ACTIVITY', '0 steps');
    expect(
      find.descendant(
        of: _tile('ACTIVITY'),
        matching: find.textContaining('Digestive'),
      ),
      findsNothing,
    );
    expect(_progress(tester, 'ACTIVITY'), 1);
  });

  testWidgets('uses two columns at a normal smartphone width', (tester) async {
    await _pumpDashboard(tester, width: 390);

    expect(
      tester.getTopLeft(_tile('STATUS')).dy,
      tester.getTopLeft(_tile('FOOD')).dy,
    );
    expect(
      tester.getTopLeft(_tile('WATER')).dy,
      tester.getTopLeft(_tile('TRAINING')).dy,
    );
    _expectProgressTilesFit(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('falls back to one column without overflow at 320 pixels', (
    tester,
  ) async {
    await _pumpDashboard(tester, width: 320);

    final positions = [
      for (final label in _labels) tester.getTopLeft(_tile(label)),
    ];
    for (var index = 1; index < positions.length; index++) {
      expect(positions[index].dx, positions.first.dx);
      expect(positions[index].dy, greaterThan(positions[index - 1].dy));
    }
    _expectProgressTilesFit(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switches tile columns at 280 pixels of available tile width', (
    tester,
  ) async {
    await _pumpDashboard(tester, width: 343);
    expect(tester.getSize(_progressTiles()).width, 279);
    expect(
      tester.getTopLeft(_tile('STATUS')).dx,
      tester.getTopLeft(_tile('FOOD')).dx,
    );

    await _pumpDashboard(tester, width: 344);
    expect(tester.getSize(_progressTiles()).width, 280);
    expect(
      tester.getTopLeft(_tile('STATUS')).dy,
      tester.getTopLeft(_tile('FOOD')).dy,
    );
    _expectProgressTilesFit(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps Medium layout through 899 pixels and centers content', (
    tester,
  ) async {
    await _pumpDashboard(tester, width: 899);

    expect(
      find.byKey(const ValueKey('operation-progress-compact-layout')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('operation-progress-large-layout')),
      findsNothing,
    );
    expect(find.text('OPERATION SUMMARY'), findsNothing);
    expect(tester.getCenter(_mainContent()).dx, closeTo(899 / 2, 0.1));
    expect(
      tester.getTopLeft(_tile('STATUS')).dy,
      tester.getTopLeft(_tile('FOOD')).dy,
    );
    _expectProgressTilesFit(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uses Large summary and two-column Progress at 900 pixels', (
    tester,
  ) async {
    await _pumpDashboard(tester, width: 900);

    expect(
      find.byKey(const ValueKey('operation-progress-large-layout')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('operation-progress-compact-layout')),
      findsNothing,
    );
    expect(find.text('OPERATION SUMMARY'), findsOneWidget);
    expect(
      tester.getTopLeft(_operationSummary()).dx,
      lessThan(tester.getTopLeft(_progressTiles()).dx),
    );
    expect(
      tester.getSize(_operationSummary()).width,
      lessThan(tester.getSize(_progressTiles()).width),
    );
    expect(
      tester.getTopLeft(_tile('STATUS')).dy,
      tester.getTopLeft(_tile('FOOD')).dy,
    );
    final expectedPairCellWidth =
        (tester.getSize(_progressTiles()).width - AppSpacing.md) / 2;
    expect(
      tester.getSize(_tile('ACTIVITY')).width,
      closeTo(expectedPairCellWidth, 0.1),
    );
    expect(
      tester.getTopLeft(_tile('ACTIVITY')).dy,
      tester.getTopLeft(_tile('BRIEF / DEBRIEF')).dy,
    );
    _expectProgressTilesFit(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps Large layout stable at 1024 and 1280 pixels', (
    tester,
  ) async {
    for (final width in [1024.0, 1280.0]) {
      await _pumpDashboard(tester, width: width);

      expect(tester.getCenter(_mainContent()).dx, closeTo(width / 2, 0.1));
      expect(
        tester.getTopLeft(_operationSummary()).dx,
        lessThan(tester.getTopLeft(_progressTiles()).dx),
      );
      expect(
        tester.getTopLeft(_tile('STATUS')).dy,
        tester.getTopLeft(_tile('FOOD')).dy,
      );
      expect(
        tester.getSize(_tile('ACTIVITY')).width,
        closeTo(tester.getSize(_progressTiles()).width, 0.1),
      );
      _expectProgressTilesFit(tester);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('caps and centers Main Content on 1440 and 1920 displays', (
    tester,
  ) async {
    await _pumpDashboard(tester, width: 1440);

    expect(tester.getSize(_mainContent()).width, 1280);
    expect(tester.getCenter(_mainContent()).dx, 720);
    expect(tester.getSize(_tile('ACTIVITY')).width, closeTo(734.4, 0.1));
    expect(tester.takeException(), isNull);

    await _pumpDashboard(tester, width: 1920);

    expect(tester.getSize(_mainContent()).width, 1280);
    expect(tester.getCenter(_mainContent()).dx, 960);
    expect(tester.getTopLeft(_mainContent()).dx, 320);
    _expectProgressTilesFit(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dashboard keeps DAILY LOG out of wide compositions', (
    tester,
  ) async {
    for (final width in [900.0, 1280.0, 1920.0]) {
      await _pumpDashboard(tester, width: width);

      expect(find.text('DAILY LOG'), findsNothing);
      expect(find.byType(DailyLogSection), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('keeps WATER tile tap behavior', (tester) async {
    await _pumpDashboard(tester, width: 800);

    await tester.tap(_tile('WATER'));
    await _settleDashboard(tester);
    expect(find.text('QUICK WATER LOG'), findsOneWidget);
    expect(find.text('+250 ml'), findsOneWidget);
    expect(find.text('Save Water'), findsOneWidget);
  });

  testWidgets('Quick Water presets update one draft and save one record', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-31');
    final controller = AppInitializationController()..markReady();
    AppRepositoryRegistry.beginStartup(controller: controller);
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);
    await AppRepositoryRegistry.container.food.save(
      const MealData(
        id: 'water-existing',
        date: '2026-07-31',
        mealType: 'Water',
        items: [],
        memo: '',
        waterMl: 500,
      ),
    );
    await refreshFoodSummary(localDate: '2026-07-31');

    await _pumpDashboard(tester, width: 800);
    await tester.tap(_tile('WATER'));
    await _settleDashboard(tester);
    expect(find.text('CURRENT WATER  500 ml'), findsOneWidget);
    final add250 = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, '+250 ml'),
    );
    final add500 = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, '+500 ml'),
    );
    add250.onPressed!();
    expect(find.text('250'), findsOneWidget);
    add250.onPressed!();
    expect(find.text('500'), findsOneWidget);
    add500.onPressed!();
    await tester.pump();

    expect(find.widgetWithText(TextField, 'Amount (ml)'), findsOneWidget);
    expect(find.text('1000'), findsOneWidget);
    var records = await AppRepositoryRegistry.container.food.findAll();
    expect(records.map((record) => record.waterMl).toList(), [500]);
    expect(foodSummaryNotifier.value?.hydrationMl, 500);
    expect(find.text('CURRENT WATER  500 ml'), findsOneWidget);

    await tester.tap(find.text('Save Water'));
    await _settleDashboard(tester);

    records = await AppRepositoryRegistry.container.food.findAll();
    expect(records.map((record) => record.waterMl).toList(), [500, 1000]);
    expect(records, hasLength(2));
    expect(records.every((record) => record.date == '2026-07-31'), isTrue);
    expect(
      records.fold<double>(0, (sum, record) => sum + (record.waterMl ?? 0)),
      1500,
    );
    expect(foodSummaryNotifier.value?.hydrationMl, 1500);
    expect(find.text('QUICK WATER LOG'), findsNothing);
  });

  for (final amount in WaterQuickPresets.valuesMl) {
    testWidgets('Quick Water +$amount saves incrementally and closes', (
      tester,
    ) async {
      final database = FakeIndexedDbDatabase();
      seedOperationState(database, '2026-07-31');
      final controller = AppInitializationController()..markReady();
      AppRepositoryRegistry.beginStartup(controller: controller);
      AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
      addTearDown(AppRepositoryRegistry.resetForTesting);
      await AppRepositoryRegistry.container.food.save(
        const MealData(
          id: 'water-existing',
          date: '2026-07-31',
          mealType: 'Water',
          items: [],
          memo: '',
          waterMl: 950,
        ),
      );
      await refreshFoodSummary(localDate: '2026-07-31');

      await _pumpDashboard(tester, width: 390);
      await tester.tap(_tile('WATER'));
      await _settleDashboard(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, '+$amount ml'));
      await tester.tap(find.text('Save Water'));
      await _settleDashboard(tester);

      expect(find.text('QUICK WATER LOG'), findsNothing);
      expect(foodSummaryNotifier.value?.hydrationMl, 950 + amount);
      final records = await AppRepositoryRegistry.container.food.findAll();
      expect(records, hasLength(2));
      expect(records.last.waterMl, amount);
    });
  }

  testWidgets('Quick Water manual save closes after the incremental update', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-31');
    final controller = AppInitializationController()..markReady();
    AppRepositoryRegistry.beginStartup(controller: controller);
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);
    await AppRepositoryRegistry.container.food.save(
      const MealData(
        id: 'water-existing',
        date: '2026-07-31',
        mealType: 'Water',
        items: [],
        memo: '',
        waterMl: 950,
      ),
    );
    await refreshFoodSummary(localDate: '2026-07-31');

    await _pumpDashboard(tester, width: 390);
    await tester.tap(_tile('WATER'));
    await _settleDashboard(tester);
    await tester.enterText(find.byType(TextField), '325');
    await tester.tap(find.text('Save Water'));
    await _settleDashboard(tester);

    expect(find.text('QUICK WATER LOG'), findsNothing);
    expect(foodSummaryNotifier.value?.hydrationMl, 1275);
  });

  testWidgets('Quick Water ignores a repeated submit while save is active', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-31');
    final controller = AppInitializationController()..markReady();
    AppRepositoryRegistry.beginStartup(controller: controller);
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);

    await _pumpDashboard(tester, width: 390);
    await tester.tap(_tile('WATER'));
    await _settleDashboard(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, '+500 ml'));
    await tester.tap(find.text('Save Water'));
    await tester.tap(find.text('Save Water'));
    await _settleDashboard(tester);

    expect(await AppRepositoryRegistry.container.food.findAll(), hasLength(1));
    expect(foodSummaryNotifier.value?.hydrationMl, 500);
    expect(find.text('QUICK WATER LOG'), findsNothing);
  });

  testWidgets('Quick Water manual input and preset share the same draft', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-31');
    final controller = AppInitializationController()..markReady();
    AppRepositoryRegistry.beginStartup(controller: controller);
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);

    await _pumpDashboard(tester, width: 390);
    await tester.tap(_tile('WATER'));
    await _settleDashboard(tester);
    await tester.enterText(find.byType(TextField), '600');
    await tester.tap(find.widgetWithText(OutlinedButton, '+250 ml'));
    await tester.pump();

    expect(find.text('850'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1000');
    await tester.tap(find.widgetWithText(OutlinedButton, '+750 ml'));
    await tester.pump();
    expect(find.text('1750'), findsOneWidget);
    expect(await AppRepositoryRegistry.container.food.findAll(), isEmpty);
  });

  testWidgets('Quick Water cancel discards the unsaved draft', (tester) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-31');
    final controller = AppInitializationController()..markReady();
    AppRepositoryRegistry.beginStartup(controller: controller);
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);

    await _pumpDashboard(tester, width: 390);
    await tester.tap(_tile('WATER'));
    await _settleDashboard(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, '+500 ml'));
    await tester.tap(find.text('Cancel'));
    await _settleDashboard(tester);

    expect(find.text('QUICK WATER LOG'), findsNothing);
    expect(await AppRepositoryRegistry.container.food.findAll(), isEmpty);
  });

  testWidgets('Quick Water sheet dismissal discards the unsaved draft', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-31');
    final controller = AppInitializationController()..markReady();
    AppRepositoryRegistry.beginStartup(controller: controller);
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);

    await _pumpDashboard(tester, width: 390);
    await tester.tap(_tile('WATER'));
    await _settleDashboard(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, '+750 ml'));
    await tester.tapAt(const Offset(8, 8));
    await _settleDashboard(tester);

    expect(find.text('QUICK WATER LOG'), findsNothing);
    expect(await AppRepositoryRegistry.container.food.findAll(), isEmpty);
  });

  testWidgets('Quick Water save failure preserves the draft', (tester) async {
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-07-31');
    final controller = AppInitializationController()..markReady();
    AppRepositoryRegistry.beginStartup(controller: controller);
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    addTearDown(AppRepositoryRegistry.resetForTesting);

    await _pumpDashboard(tester, width: 390);
    await tester.tap(_tile('WATER'));
    await _settleDashboard(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, '+500 ml'));
    database.failNextTransactionWith = StateError('save failed');
    await tester.tap(find.text('Save Water'));
    await _settleDashboard(tester);

    expect(find.text('QUICK WATER LOG'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    expect(await AppRepositoryRegistry.container.food.findAll(), isEmpty);
  });

  testWidgets('renders the grid without overflow in light and dark themes', (
    tester,
  ) async {
    await _pumpDashboard(tester, width: 390, theme: ThemeData.light());
    _expectProgressTilesFit(tester);

    await _pumpDashboard(tester, width: 390, theme: ThemeData.dark());
    _expectProgressTilesFit(tester);
  });

  testWidgets('shows total Training energy without CARDIO ONLY', (
    tester,
  ) async {
    morningFactNotifier.value = _morning();
    trainingSummaryNotifier.value = const TrainingSummary(
      completed: true,
      exerciseCount: 0,
      setCount: 0,
      duration: null,
      sessionName: null,
      trainingCardioCaloriesKcal: 32,
      trainingStrengthCaloriesKcal: 68,
      trainingEstimatedCaloriesKcal: 100,
      computedCardioCount: 1,
      uncomputedCardioCount: 0,
      energyCalculationStatus: TrainingEnergyCalculationStatus.complete,
      totalEnergyCalculationStatus: TrainingEnergyCalculationStatus.complete,
      energyCalculationVersion: 1,
    );
    await _pumpDashboard(tester, width: 800);
    expect(find.text('100 kcal'), findsOneWidget);
    expect(find.text('2880 kcal'), findsOneWidget);
    expect(find.textContaining('CARDIO ONLY'), findsNothing);

    trainingSummaryNotifier.value = const TrainingSummary(
      completed: true,
      exerciseCount: 0,
      setCount: 0,
      duration: null,
      sessionName: null,
      trainingCardioCaloriesKcal: 32,
      trainingStrengthCaloriesKcal: 68,
      trainingEstimatedCaloriesKcal: 100,
      computedCardioCount: 1,
      uncomputedCardioCount: 1,
      energyCalculationStatus: TrainingEnergyCalculationStatus.partial,
      totalEnergyCalculationStatus: TrainingEnergyCalculationStatus.partial,
      energyCalculationVersion: 1,
    );
    await tester.pump();
    expect(find.text('100 kcal\nPartial'), findsOneWidget);
    expect(find.text('2880 kcal\nPartial'), findsOneWidget);

    trainingSummaryNotifier.value = const TrainingSummary(
      completed: true,
      exerciseCount: 0,
      setCount: 0,
      duration: null,
      sessionName: null,
      computedCardioCount: 0,
      uncomputedCardioCount: 1,
      energyCalculationStatus: TrainingEnergyCalculationStatus.notCalculated,
      totalEnergyCalculationStatus:
          TrainingEnergyCalculationStatus.notCalculated,
      energyCalculationVersion: 1,
    );
    await tester.pump();
    expect(find.text('Not calculated'), findsNWidgets(2));
    expect(find.text('0 kcal'), findsNothing);
  });
}

const _labels = [
  'STATUS',
  'FOOD',
  'CALORIES',
  'PROTEIN',
  'WATER',
  'TRAINING',
  'ACTIVITY',
  'BRIEF / DEBRIEF',
];

Finder _tile(String label) => find.byKey(ValueKey('operation-progress-$label'));

double _localCenterX(WidgetTester tester, Finder child, Finder card) =>
    tester.getRect(child).center.dx - tester.getRect(card).left;

Rect _localRect(WidgetTester tester, Finder child, Finder card) =>
    tester.getRect(child).shift(-tester.getRect(card).topLeft);

(double, double, double) _progressSlotTops(WidgetTester tester, String label) =>
    (
      _localRect(
        tester,
        find.byKey(ValueKey('operation-progress-title-$label')),
        _tile(label),
      ).top,
      _localRect(
        tester,
        find.byKey(ValueKey('operation-progress-status-$label')),
        _tile(label),
      ).top,
      _localRect(
        tester,
        find.descendant(
          of: _tile(label),
          matching: find.byType(LinearProgressIndicator),
        ),
        _tile(label),
      ).top,
    );

Finder _mainContent() => find.byKey(const ValueKey('dashboard-main-content'));

Finder _operationSummary() => find.byKey(const ValueKey('operation-summary'));

Finder _progressTiles() =>
    find.byKey(const ValueKey('operation-progress-tiles'));

Finder _dashboardScrollable() => find.descendant(
  of: find.byKey(const ValueKey('dashboard-scroll-view')),
  matching: find.byType(Scrollable),
);

ScrollPosition _dashboardScrollPosition(WidgetTester tester) =>
    tester.state<ScrollableState>(_dashboardScrollable()).position;

Color? _popoverDescriptionColor(
  WidgetTester tester,
  Finder popover,
  String description,
) => tester
    .widget<Text>(
      find.descendant(of: popover, matching: find.text(description)),
    )
    .style
    ?.color;

void _expectTileText(String label, String text) {
  expect(
    find.descendant(of: _tile(label), matching: find.text(text)),
    findsOneWidget,
  );
}

List<String> _timeTileValues(
  WidgetTester tester, {
  bool skipOffstage = true,
}) => [
  for (var index = 0; index < 6; index++)
    tester
        .widget<OperationMechanicalFlipTile>(
          find.byKey(
            ValueKey('dashboard-time-tile-$index'),
            skipOffstage: skipOffstage,
          ),
        )
        .value,
];

double? _progress(WidgetTester tester, String label) {
  return tester
      .widget<LinearProgressIndicator>(
        find.descendant(
          of: _tile(label),
          matching: find.byType(LinearProgressIndicator),
        ),
      )
      .value;
}

Color _progressBorderColor(WidgetTester tester, String label) {
  final material = tester.widget<Material>(
    find.descendant(of: _tile(label), matching: find.byType(Material)).first,
  );
  return (material.shape! as RoundedRectangleBorder).side.color;
}

void _expectStatusLabelClearance(WidgetTester tester, String label) {
  final hudBounds = tester.getRect(
    find.byKey(const ValueKey('daily-command-ambient-monitor-grid')),
  );
  final bottomLeftBracket = DailyCommandAmbientHudGeometry.cornerBoundsFor(
    hudBounds.size,
  )[2].shift(hudBounds.topLeft);
  final labelBounds = tester.getRect(find.text(label));
  expect(
    labelBounds.overlaps(bottomLeftBracket),
    isFalse,
    reason: '$label label=$labelBounds bracket=$bottomLeftBracket',
  );
  expect(
    labelBounds.left - bottomLeftBracket.right,
    greaterThan(0),
    reason: '$label label=$labelBounds bracket=$bottomLeftBracket',
  );
}

void _expectRightHudClearance(WidgetTester tester, Rect hudBounds) {
  final topRightBracket = DailyCommandAmbientHudGeometry.cornerBoundsFor(
    hudBounds.size,
  )[1].shift(hudBounds.topLeft);
  final barsBounds = DailyCommandAmbientHudGeometry.barsBoundsFor(
    hudBounds.size,
  ).shift(hudBounds.topLeft);
  final identifierBounds = tester.getRect(
    find.byKey(const ValueKey('daily-command-ambient-monitor-identifier')),
  );
  expect(identifierBounds.overlaps(topRightBracket), isFalse);
  expect(identifierBounds.overlaps(barsBounds), isFalse);
  expect(identifierBounds.right, lessThan(topRightBracket.left));
  expect(identifierBounds.bottom, lessThan(barsBounds.top));
}

void _expectProgressTilesFit(WidgetTester tester) {
  for (final label in _labels) {
    final tileRect = tester.getRect(_tile(label));
    final descendants = find.descendant(
      of: _tile(label),
      matching: find.byWidgetPredicate(
        (widget) => widget is Text || widget is LinearProgressIndicator,
      ),
    );

    for (final element in descendants.evaluate()) {
      final renderObject = element.renderObject;
      if (renderObject is! RenderBox || !renderObject.hasSize) continue;
      final rect = MatrixUtils.transformRect(
        renderObject.getTransformTo(null),
        Offset.zero & renderObject.size,
      );
      expect(rect.left, greaterThanOrEqualTo(tileRect.left));
      expect(rect.right, lessThanOrEqualTo(tileRect.right));
    }
  }
}

Future<void> _settleDashboard(WidgetTester tester) async {
  // The Dashboard now contains a deliberately perpetual ambient animation.
  // Advance the finite UI work without waiting for that status pulse to stop.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _pumpDashboard(
  WidgetTester tester, {
  required double width,
  ThemeData? theme,
  RouteFactory? onGenerateRoute,
  Key? dashboardKey,
}) async {
  tester.view.physicalSize = Size(width, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: DashboardPage(key: dashboardKey),
      onGenerateRoute: onGenerateRoute,
    ),
  );
  await tester.pump();
}

Future<void> _installDdtStatus({bool includeToday = true}) async {
  final database = FakeIndexedDbDatabase();
  seedOperationState(database, '2026-07-28');
  final container = AppRepositoryContainer.indexedDb(database);
  AppRepositoryRegistry.install(container);
  addTearDown(AppRepositoryRegistry.resetForTesting);
  for (final day in includeToday ? [26, 27, 28] : [26, 27]) {
    await container.status.save(
      MorningData(
        date: '2026-07-${day.toString().padLeft(2, '0')}T00:00:00.000',
        weight: 90,
        bodyFat: 25,
        sleepHours: null,
        sleepScore: null,
        footPain: 1,
        workType: WorkType.work,
        workStart: '09:00',
        workEnd: '17:00',
        workBreak: '00:00',
        workHours: 8,
        memo: '',
      ),
    );
  }
}

DigestiveSummary _digestiveSummary({
  required List<int> amounts,
  bool hasExplicitNoMovement = false,
}) {
  return DigestiveSummary(
    eventCount: amounts.length,
    totalAmount: amounts.fold(0, (total, amount) => total + amount),
    latestShape: amounts.isEmpty ? null : 2,
    latestRelief: amounts.isEmpty ? null : 1,
    shapeTrend: [for (final _ in amounts) 2],
    reliefTrend: [for (final _ in amounts) 1],
    hasExplicitNoMovement: hasExplicitNoMovement,
  );
}

MorningFact _morning() {
  return MorningFact(
    date: DateTime(2026, 7, 28),
    weight: 90,
    bodyFat: 25,
    sleepDuration: const Duration(hours: 7),
    sleepScore: 80,
    workHours: 8,
    footPain: 1,
    medications: const [],
    freeNotes: null,
  );
}

MorningBriefRecord _brief(
  String date, {
  required String intent,
  MorningBriefOperationStatus status = MorningBriefOperationStatus.green,
}) {
  final timestamp = DateTime.utc(2026, 7, 28);
  return MorningBriefRecord(
    localDate: date,
    requestId: 'request-$date',
    requestDigest:
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    responseDigest:
        'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
    generatedAt: timestamp,
    importedAt: timestamp,
    situationAnalysis: 'FORMAL SITUATION',
    operationStatus: status,
    commanderIntent: intent,
    argoComment: 'MUST NOT DISPLAY',
    strategicResourceDecision: 'FORMAL RESOURCE',
    actions: const [],
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}

Future<void> _precacheDashboardEmblem(WidgetTester tester) async {
  late BuildContext context;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (value) {
          context = value;
          return const SizedBox.expand();
        },
      ),
    ),
  );
  await tester.runAsync(
    () => precacheImage(
      const AssetImage(
        'assets/icons/dashboard_orlo_emblem_128_transparent.png',
      ),
      context,
    ),
  );
}
