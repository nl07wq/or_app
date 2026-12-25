import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FramePhase;

import 'package:or_app/features/coffee/coffee_lab.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'package:or_app/core/engine/activity_summary.dart';
import 'package:or_app/core/engine/food_summary.dart';
import 'package:or_app/core/engine/operation_status.dart';
import 'package:or_app/core/engine/training_summary.dart';
import 'package:or_app/core/navigation/app_routes.dart';
import 'package:or_app/core/widgets/startup_gate.dart';
import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/core/services/daily_log_confirmation_state.dart';
import 'package:or_app/core/services/system_diagnostics.dart';
import 'package:or_app/features/activity/models/activity_summary_state.dart';
import 'package:or_app/features/command_center/models/daily_command_read_model.dart';
import 'package:or_app/features/command_center/pages/command_center_page.dart';
import 'package:or_app/features/command_center/widgets/brief_debrief_page.dart';
import 'package:or_app/features/command_center/services/daily_command_read_model_builder.dart';
import 'package:or_app/features/dashboard/dashboard_page.dart'
    show showDashboardQuickWaterInput;
import 'package:or_app/features/dashboard/models/dynamic_daily_target.dart';
import 'package:or_app/features/dashboard/dashboard_startup_trace.dart';
import 'package:or_app/features/dashboard/services/dashboard_plan_information_service.dart';
import 'package:or_app/features/dashboard/services/dynamic_daily_target_service.dart';
import 'package:or_app/features/dashboard/widgets/operation_ambient_animation.dart';
import 'package:or_app/features/food/models/food_summary_state.dart';
import 'package:or_app/features/morning/models/morning_fact.dart';
import 'package:or_app/features/morning/models/morning_fact_state.dart';
import 'package:or_app/features/operation_date/services/operation_date_service.dart';
import 'package:or_app/features/report_sync/models/formal_record_change.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/schedule/pages/calendar_page.dart';
import 'package:or_app/features/system/widgets/system_menu_button.dart';
import 'package:or_app/features/themes/base_camp/base_camp_soldier_motion.dart';
import 'package:or_app/features/themes/base_camp/base_camp_retro_theme.dart';
import 'package:or_app/features/themes/base_camp/base_camp_soldier_pixelation.dart';
import 'package:or_app/features/themes/base_camp/base_camp_asset_metrics.dart';
import 'package:or_app/features/themes/base_camp/base_camp_facility_assets.dart';
import 'package:or_app/features/themes/base_camp/soldier_live_motion_preview_page.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_map.dart';
import 'widgets/base_camp_expanded_progress.dart';
import 'widgets/base_camp_expanded_terminal.dart';
import 'widgets/base_camp_expanded_status.dart';
import 'widgets/base_camp_expanded_command.dart';
import 'widgets/base_camp_expanded_sustainment.dart';
import 'package:or_app/features/training/models/training_summary_state.dart';

export 'base_camp_soldier_motion.dart';

const _soldierViewportPadding = 4.0;

/// BASE CAMP owns its compact command-terminal presentation. It only reads
/// the shared formal Dashboard projections; STANDARD keeps its own layout.
class BaseCampDashboardPage extends StatefulWidget {
  const BaseCampDashboardPage({super.key, this.onInteractive});

  final VoidCallback? onInteractive;

  @override
  State<BaseCampDashboardPage> createState() => _BaseCampDashboardPageState();
}

class _BaseCampDashboardPageState extends State<BaseCampDashboardPage> {
  late final _startupTrace = DashboardStartupTrace(
    renderer: 'baseCampTerminal',
    dataSources: const {'terminalSnapshot'},
    onInteractive: widget.onInteractive,
    isVisibleRoute: () =>
        !_startupInteractionBlocked &&
        (ModalRoute.of(context)?.isCurrent ?? true),
  );
  bool _startupInteractionBlocked = false;
  final _pages = PageController();
  final _soldierCompartmentKey = GlobalKey<_BreathingSoldierCompartmentState>();
  Future<_TerminalSnapshot>? _snapshot;
  int? _sourceSignature;
  int _page = 0;
  LocalHistoryEntry? _expandedHistory;
  _TerminalPage? _expandedPage;
  DateTime? _lastSlowFrameRecord;
  bool _initialSnapshotTraced = false;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_recordFrameTimings);
    formalRecordChangeNotifier.addListener(_handleFormalRecordChange);
    dailyLogConfirmationNotifier.addListener(_refreshOperationDate);
  }

  void _recordFrameTimings(List<FrameTiming> timings) {
    final delayed = timings.where((timing) {
      final total = timing.buildDuration + timing.rasterDuration;
      return total > const Duration(milliseconds: 32);
    }).toList();
    if (delayed.isEmpty) return;
    final now = DateTime.now();
    if (_lastSlowFrameRecord case final previous?
        when now.difference(previous) < const Duration(seconds: 5)) {
      return;
    }
    _lastSlowFrameRecord = now;
    final worst = delayed.reduce(
      (a, b) =>
          a.buildDuration + a.rasterDuration >
              b.buildDuration + b.rasterDuration
          ? a
          : b,
    );
    final worstBuild = delayed
        .map((timing) => timing.buildDuration)
        .reduce((a, b) => a > b ? a : b);
    final worstRaster = delayed
        .map((timing) => timing.rasterDuration)
        .reduce((a, b) => a > b ? a : b);
    SystemDiagnostics.instance.record(
      'PERFORMANCE',
      'SLOW_FRAME_BATCH',
      fields: <String, Object?>{
        'count': delayed.length,
        'worstFrameMs':
            (worst.buildDuration + worst.rasterDuration).inMicroseconds / 1000,
        'worstBuildMs': worstBuild.inMicroseconds / 1000,
        'worstRasterMs': worstRaster.inMicroseconds / 1000,
        'worstFrameNumber': worst.frameNumber,
        'vsyncMicros': worst.timestampInMicroseconds(FramePhase.vsyncStart),
        'buildStartMicros': worst.timestampInMicroseconds(
          FramePhase.buildStart,
        ),
        'buildFinishMicros': worst.timestampInMicroseconds(
          FramePhase.buildFinish,
        ),
        'rasterFinishMicros': worst.timestampInMicroseconds(
          FramePhase.rasterFinish,
        ),
        'callbackReceivedAt': now.toUtc().toIso8601String(),
        'bootCoveredAtCallback': _startupInteractionBlocked,
        'lifecycle': SystemDiagnostics.instance.lifecycleState,
        'measurement': 'flutter_frame_timing_build_plus_raster',
      },
    );
  }

  @override
  void dispose() {
    final history = _expandedHistory;
    _expandedHistory = null;
    history?.remove();
    _startupTrace.dispose();
    formalRecordChangeNotifier.removeListener(_handleFormalRecordChange);
    dailyLogConfirmationNotifier.removeListener(_refreshOperationDate);
    SchedulerBinding.instance.removeTimingsCallback(_recordFrameTimings);
    SystemDiagnostics.instance.record('BASE_CAMP', 'DASHBOARD_DISPOSE');
    _pages.dispose();
    super.dispose();
  }

  void _refreshExpanded() {
    if (_expandedHistory != null) setState(() => _snapshot = null);
  }

  void _refreshOperationDate() => setState(() => _snapshot = null);

  void _handleFormalRecordChange() {
    final change = formalRecordChangeNotifier.value;
    if (change.revision == 0) return;
    unawaited(_refreshFormalSnapshot(change));
  }

  Future<void> _refreshFormalSnapshot(FormalRecordChange change) async {
    final state = await AppRepositoryRegistry.container.operationState
        .requireCurrent();
    if (!mounted ||
        (change.kind != FormalRecordKind.dailyFinalized &&
            state.operationDate.value != change.operationDate)) {
      return;
    }
    setState(() => _snapshot = null);
  }

  Future<_TerminalSnapshot> _snapshotFor(
    MorningFact? morning,
    FoodSummary? food,
    TrainingSummary? training,
    ActivitySummary activity,
  ) {
    final signature = Object.hash(morning, food, training, activity);
    if (_snapshot == null || _sourceSignature != signature) {
      _sourceSignature = signature;
      final stage = _initialSnapshotTraced
          ? 'dashboard_data_refresh'
          : 'initial_dashboard_data_loading';
      _initialSnapshotTraced = true;
      _snapshot = SystemDiagnostics.instance.traceStage(
        stage,
        () => _loadSnapshot(morning, food, training, activity),
        fields: const <String, Object?>{'presentation': 'baseCamp'},
      );
    }
    return _snapshot!;
  }

  Future<_TerminalSnapshot> _loadSnapshot(
    MorningFact? morning,
    FoodSummary? food,
    TrainingSummary? training,
    ActivitySummary activity,
  ) async {
    final watch = Stopwatch()..start();
    SystemDiagnostics.instance.record('BASE_CAMP', 'DASHBOARD_DATA_LOAD_START');
    try {
      final repositories = AppRepositoryRegistry.container;
      final state = await repositories.operationState.requireCurrent();
      final date = state.operationDate.value;
      final brief = await repositories.morningBriefs.readByLocalDate(date);
      final debrief = await repositories.dailyDebriefs.readByLocalDate(date);
      final command = DailyCommandReadModelBuilder.build(
        operationState: state,
        status: morning,
        food: food,
        training: training,
        activity: activity,
        morningBrief: brief,
      );
      final values = await Future.wait<Object?>([
        DashboardPlanInformationService(
          repositories.schedules,
          reminders: repositories.reminders,
        ).loadFor(date),
        DynamicDailyTargetService(
          statusRepository: repositories.status,
          trainingRepository: repositories.training,
        ).loadForOperationDate(
          operationDate: date,
          food: food,
          activity: activity,
          training: training,
          trigger: 'base_camp_dashboard',
        ),
      ]);
      final snapshot = _TerminalSnapshot(
        date: date,
        command: command,
        plan: values[0] as DashboardPlanInformation,
        targets: values[1] as DynamicDailyTargetResult,
        briefRecorded: command.operationStatus != null,
        debriefRecorded: debrief != null,
      );
      SystemDiagnostics.instance.record(
        'BASE_CAMP',
        'DASHBOARD_DATA_LOAD_COMPLETE',
        fields: <String, Object?>{'durationMs': watch.elapsedMilliseconds},
      );
      return snapshot;
    } catch (_) {
      // A presentation read must never create, infer, or alter formal data.
      SystemDiagnostics.instance.record(
        'BASE_CAMP',
        'DASHBOARD_DATA_LOAD_FAILED',
        fields: <String, Object?>{'durationMs': watch.elapsedMilliseconds},
      );
      return const _TerminalSnapshot.unavailable();
    }
  }

  void _openFacility(BaseCampFacility facility) {
    final route = switch (facility.id) {
      'status' => AppRoutes.morning,
      'food' => AppRoutes.food,
      'training' => AppRoutes.training,
      'activity' => AppRoutes.activity,
      'command-center' => AppRoutes.commandCenter,
      _ => null,
    };
    if (route != null) Navigator.of(context).pushNamed(route);
  }

  Future<void> _openCalendar(String date) async {
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CalendarPage(initialDate: parsed),
      ),
    );
    if (mounted) setState(() => _snapshot = null);
  }

  void _openExpanded(_TerminalPage page) {
    if (_expandedHistory != null) return;
    final route = ModalRoute.of(context);
    if (route == null) return;
    final entry = LocalHistoryEntry(
      impliesAppBarDismissal: false,
      onRemove: () {
        if (!mounted || _expandedHistory == null) return;
        setState(() {
          _expandedHistory = null;
          _expandedPage = null;
        });
      },
    );
    route.addLocalHistoryEntry(entry);
    setState(() {
      _expandedHistory = entry;
      _expandedPage = page;
    });
  }

  Future<void> _openProgressRecord(int index) async {
    if (index == 3 || index == 4) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => CommandCenterPage(
            showBaseCampEntry: false,
            initialSection: CommandCenterSection.briefDebrief,
            initialBriefDebriefTab: index == 3
                ? BriefDebriefTab.dailyBrief
                : BriefDebriefTab.dailyDebrief,
          ),
        ),
      );
    } else {
      final route = switch (index) {
        0 => AppRoutes.morning,
        1 => AppRoutes.food,
        2 => AppRoutes.activity,
        5 => AppRoutes.training,
        _ => AppRoutes.commandCenter,
      };
      await Navigator.of(context).pushNamed(route);
    }
    if (mounted) _refreshExpanded();
  }

  Widget _expandedProgress(
    _TerminalSnapshot snapshot,
    FoodSummary? food,
    TrainingSummary? training,
  ) {
    final command = snapshot.command;
    const missing = DailyCommandModuleState.missing;
    DailyCommandModuleState recorded(bool value) =>
        value ? DailyCommandModuleState.recorded : missing;
    return ValueListenableBuilder<DeviceSettings>(
      valueListenable: DeviceSettingsController.instance,
      builder: (context, settings, _) => BaseCampExpandedProgress(
        key: const ValueKey('base-camp-expanded-progress'),
        negative: settings.baseCampLcdNegative,
        requiredStates: [
          command?.statusCompletion.state ?? missing,
          command?.foodCompletion.state ?? missing,
          command?.activityCompletion.state ?? missing,
          recorded(snapshot.briefRecorded),
          recorded(snapshot.debriefRecorded),
        ],
        trainingState: command?.trainingCompletion.state ?? missing,
        lamps: [
          for (final value in _progressLampValues(snapshot, food, training))
            (active: value >= 1, partial: value > 0 && value < 1),
        ],
        onShrink: () => _expandedHistory?.remove(),
        onRecord: _openProgressRecord,
        onCommand: () => _openProgressRecord(-1),
      ),
    );
  }

  Widget _expandedStatus(_TerminalSnapshot snapshot) =>
      ValueListenableBuilder<DeviceSettings>(
        valueListenable: DeviceSettingsController.instance,
        builder: (context, settings, _) => BaseCampExpandedStatus(
          key: const ValueKey('base-camp-expanded-status'),
          targets: snapshot.targets,
          negative: settings.baseCampLcdNegative,
          onShrink: () => _expandedHistory?.remove(),
          onOpenStatus: () => _openProgressRecord(0),
        ),
      );

  Widget _expandedSustainment(_TerminalSnapshot snapshot) =>
      BaseCampSustainmentSource(
        key: const ValueKey('base-camp-expanded-sustainment'),
        date: snapshot.date,
        revision: snapshot,
        targets: snapshot.targets,
        loadFood: (date) => AppRepositoryRegistry.container.foodMixedRead
            .readForLocalDate(date),
        loadTraining: (date) => loadTrainingSummary(localDate: date),
        loadActivity: (date) => loadActivitySummary(localDate: date),
        onShrink: () => _expandedHistory?.remove(),
        onQuickWater: () async {
          final date = snapshot.date.isEmpty
              ? (await const OperationDateService().current()).value
              : snapshot.date;
          if (!mounted) return;
          showDashboardQuickWaterInput(
            context,
            baseCampDate: date,
            waterTarget: snapshot.targets?.water.finalTargetMl,
          );
        },
        onModule: (index) => _openProgressRecord(const [1, 5, 2][index]),
      );

  Widget _expandedCommand(_TerminalSnapshot snapshot) => BaseCampCommandSource(
    key: const ValueKey('base-camp-expanded-command'),
    operationDate: snapshot.date,
    intent: snapshot.command?.commanderIntent,
    schedules: AppRepositoryRegistry.container.schedules,
    reminders: AppRepositoryRegistry.container.reminders,
    onShrink: () => _expandedHistory?.remove(),
    onCalendar: () => _openCalendar(snapshot.date),
    onCommand: () => _openProgressRecord(-1),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ModalRoute.isCurrentOf(context);
    _startupInteractionBlocked = StartupGate.blocksDashboard(context);
    _startupTrace.rendered(AppPresentationTheme.baseCamp);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<MorningFact?>(
    valueListenable: morningFactNotifier,
    builder: (context, morning, _) => ValueListenableBuilder<FoodSummary?>(
      valueListenable: foodSummaryNotifier,
      builder: (context, food, _) => ValueListenableBuilder<TrainingSummary?>(
        valueListenable: trainingSummaryNotifier,
        builder: (context, training, _) =>
            ValueListenableBuilder<ActivitySummary>(
              valueListenable: activitySummaryNotifier,
              builder: (context, activity, _) => Scaffold(
                backgroundColor: const Color(0xff11150f),
                appBar: AppBar(
                  key: const ValueKey('base-camp-dashboard-app-bar'),
                  backgroundColor: const Color(0xff1a2016),
                  foregroundColor: const Color(0xffe8e2c9),
                  surfaceTintColor: Colors.transparent,
                  titleSpacing: 16,
                  title: coffeeToolbarTitle(
                    context,
                    const Text('COMMAND TERMINAL'),
                  ),
                  actions: const [SystemMenuButton()],
                ),
                body: SafeArea(
                  top: false,
                  child: FutureBuilder<_TerminalSnapshot>(
                    future: _snapshotFor(morning, food, training, activity),
                    builder: (context, async) {
                      final snapshot =
                          async.data ?? const _TerminalSnapshot.unavailable();
                      if (snapshot.date.isNotEmpty) {
                        _startupTrace.dataReady('terminalSnapshot');
                      }
                      final expanded = _expandedHistory != null;
                      final compact = LayoutBuilder(
                        builder: (context, viewport) {
                          final width = (viewport.maxWidth - 24).clamp(
                            0.0,
                            940.0,
                          );
                          const terminalMapGap = 6.0;
                          // Dashboard approval is width-led: the square map
                          // uses every available horizontal pixel. A short
                          // Safari viewport scrolls the complete composition
                          // instead of silently shrinking the map.
                          return SingleChildScrollView(
                            key: const ValueKey('base-camp-dashboard-scroll'),
                            physics: const NeverScrollableScrollPhysics(),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 940,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      ValueListenableBuilder<DeviceSettings>(
                                        valueListenable:
                                            DeviceSettingsController.instance,
                                        builder: (context, settings, _) =>
                                            _BaseCampLcdMode(
                                              negative:
                                                  settings.baseCampLcdNegative,
                                              child: _TacticalTerminal(
                                                soldierCompartmentKey:
                                                    _soldierCompartmentKey,
                                                snapshot: snapshot,
                                                morning: morning,
                                                food: food,
                                                training: training,
                                                activity: activity,
                                                pages: _pages,
                                                page: _page,
                                                onPageChanged: (value) =>
                                                    setState(
                                                      () => _page = value,
                                                    ),
                                                onOpenDetail: (page) =>
                                                    _openExpanded(page),
                                                onOpenProgressRecord:
                                                    _openProgressRecord,
                                              ),
                                            ),
                                      ),
                                      const SizedBox(height: terminalMapGap),
                                      SizedBox.square(
                                        dimension: width,
                                        child: _MapChassis(
                                          child: BaseCampMap(
                                            onFacilityPressed: _openFacility,
                                            onNavigationReady:
                                                _startupTrace.navigationReady,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      );
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Offstage(
                            offstage: expanded,
                            child: TickerMode(
                              enabled: !expanded && !_startupInteractionBlocked,
                              child: compact,
                            ),
                          ),
                          if (_expandedPage != null)
                            _ExpandedTacticalConsole(
                              initialPage: _expandedPage!.index,
                              onPageChanged: (index) {
                                setState(() {
                                  _expandedPage = _TerminalPage.values[index];
                                  _page = index;
                                });
                                if (_pages.hasClients) _pages.jumpToPage(index);
                              },
                              pages: [
                                _expandedProgress(snapshot, food, training),
                                _expandedStatus(snapshot),
                                _expandedSustainment(snapshot),
                                _expandedCommand(snapshot),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
      ),
    ),
  );
}

class _MapChassis extends StatelessWidget {
  const _MapChassis({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('base-camp-home-map-region'),
    padding: const EdgeInsets.all(7),
    decoration: BoxDecoration(
      color: const Color(0xff293022),
      border: Border.all(color: const Color(0xff888363), width: 1.4),
      borderRadius: BorderRadius.circular(12),
      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
    ),
    child: Center(
      // The map remains one proportional square scene with no surplus frame
      // that could create a false scroll region.
      child: AspectRatio(
        key: const ValueKey('base-camp-home-map-viewport'),
        aspectRatio:
            baseCampMapArtworkSize.width / baseCampMapArtworkSize.height,
        child: child,
      ),
    ),
  );
}

class _TacticalTerminal extends StatelessWidget {
  const _TacticalTerminal({
    required this.soldierCompartmentKey,
    required this.snapshot,
    required this.morning,
    required this.food,
    required this.training,
    required this.activity,
    required this.pages,
    required this.page,
    required this.onPageChanged,
    required this.onOpenDetail,
    required this.onOpenProgressRecord,
  });
  final GlobalKey<_BreathingSoldierCompartmentState> soldierCompartmentKey;
  final _TerminalSnapshot snapshot;
  final MorningFact? morning;
  final FoodSummary? food;
  final TrainingSummary? training;
  final ActivitySummary activity;
  final PageController pages;
  final int page;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<_TerminalPage> onOpenDetail;
  final ValueChanged<int> onOpenProgressRecord;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('base-camp-tactical-terminal'),
    decoration: BoxDecoration(
      color: const Color(0xff2a3020),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xff8d8968), width: 1.4),
      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10)],
    ),
    child: CustomPaint(
      painter: const _TerminalChassisPainter(),
      child: MediaQuery.withNoTextScaling(
        child: Padding(
          key: const ValueKey('base-camp-terminal-safe-content'),
          // Top and bottom clearances are independent: the heading moves
          // below the fixed fasteners while surplus space below the page
          // indicator is removed.
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _TerminalHeading(),
              const SizedBox(height: 2),
              SizedBox(
                height: 98,
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: GestureDetector(
                        key: const ValueKey('base-camp-soldier-panel'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => soldierCompartmentKey.currentState
                            ?.triggerManualRegrip(),
                        onLongPress: () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => SoldierLiveMotionPreviewPage(
                              dashboardViewport: soldierCompartmentKey
                                  .currentState
                                  ?.pixelViewport,
                            ),
                          ),
                        ),
                        child: _BreathingSoldierCompartment(
                          key: soldierCompartmentKey,
                          status: snapshot.command?.operationStatus,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 6,
                      child: _StatusCompartment(snapshot: snapshot),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              SizedBox(
                height: 160,
                child: BaseCampConsolePixelScope(
                  child: PageView(
                    key: const ValueKey('base-camp-terminal-pages'),
                    controller: pages,
                    onPageChanged: onPageChanged,
                    children: [
                      _TerminalInformationPage(
                        page: _TerminalPage.progress,
                        title: 'OPERATION PROGRESS',
                        subtitle: 'FORMAL RECORD STATE',
                        onTap: () => onOpenDetail(_TerminalPage.progress),
                        child: _ProgressPreview(
                          snapshot: snapshot,
                          food: food,
                          training: training,
                          onOpenProgressRecord: onOpenProgressRecord,
                        ),
                      ),
                      _TerminalInformationPage(
                        page: _TerminalPage.morning,
                        title: 'STATUS DATA',
                        subtitle: 'CURRENT OPERATION INPUT',
                        onTap: () => onOpenDetail(_TerminalPage.morning),
                        child: _MorningPreview(
                          morning: morning,
                          targets: snapshot.targets,
                          training: training,
                        ),
                      ),
                      _TerminalInformationPage(
                        page: _TerminalPage.sustainment,
                        title: 'SUSTAINMENT',
                        subtitle: 'NUTRITION · WATER · TRAINING · ACTIVITY',
                        onTap: () => onOpenDetail(_TerminalPage.sustainment),
                        child: _SustainmentPreview(
                          food: food,
                          training: training,
                          activity: activity,
                          targets: snapshot.targets,
                        ),
                      ),
                      _TerminalInformationPage(
                        page: _TerminalPage.command,
                        title: 'COMMAND / SCHEDULE',
                        subtitle: 'INTENT AND TODAY\'S PLAN',
                        onTap: () => onOpenDetail(_TerminalPage.command),
                        child: _CommandPreview(snapshot: snapshot),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 2),
              _PageIndicator(
                index: page,
                count: 4,
                onSelected: (index) => pages.animateToPage(
                  index,
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ExpandedTacticalConsole extends StatefulWidget {
  const _ExpandedTacticalConsole({
    required this.initialPage,
    required this.onPageChanged,
    required this.pages,
  });

  final int initialPage;
  final ValueChanged<int> onPageChanged;
  final List<Widget> pages;

  @override
  State<_ExpandedTacticalConsole> createState() =>
      _ExpandedTacticalConsoleState();
}

class _ExpandedTacticalConsoleState extends State<_ExpandedTacticalConsole> {
  late final _controller = PageController(
    initialPage: widget.initialPage,
    keepPage: false,
  );
  late int _index = widget.initialPage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    if (index == _index || !_controller.hasClients) return;
    _controller.animateToPage(
      index,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) => BaseCampExpandedConsoleTypographyScope(
    child: Column(
      children: [
        Expanded(
          child: PageView.builder(
            key: const ValueKey('base-camp-expanded-pages'),
            controller: _controller,
            onPageChanged: (index) {
              setState(() => _index = index);
              widget.onPageChanged(index);
            },
            itemCount: widget.pages.length,
            itemBuilder: (context, index) => _KeptConsolePage(
              key: ValueKey('expanded-console-$index'),
              active: index == _index,
              child: widget.pages[index],
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var index = 0; index < widget.pages.length; index++)
              Semantics(
                button: true,
                selected: index == _index,
                label: const [
                  'OPERATION PROGRESS',
                  'STATUS DATA',
                  'SUSTAINMENT',
                  'COMMAND / SCHEDULE',
                ][index],
                child: InkWell(
                  key: ValueKey('base-camp-expanded-indicator-$index'),
                  onTap: () => _goTo(index),
                  child: SizedBox(
                    width: 40,
                    height: 32,
                    child: Center(
                      child: _PageIndicatorMark(active: index == _index),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class _KeptConsolePage extends StatefulWidget {
  const _KeptConsolePage({
    super.key,
    required this.active,
    required this.child,
  });
  final bool active;
  final Widget child;
  @override
  State<_KeptConsolePage> createState() => _KeptConsolePageState();
}

class _KeptConsolePageState extends State<_KeptConsolePage>
    with AutomaticKeepAliveClientMixin<_KeptConsolePage> {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TickerMode(enabled: widget.active, child: widget.child);
  }
}

class _PageIndicatorMark extends StatelessWidget {
  const _PageIndicatorMark({required this.active});
  final bool active;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 180),
    height: 5,
    width: active ? 20 : 8,
    decoration: BoxDecoration(
      color: active
          ? const Color(0xffc7d6a0)
          : const Color(0xff65705a).withValues(alpha: .65),
      borderRadius: BorderRadius.circular(2.5),
    ),
  );
}

class _TerminalHeading extends StatelessWidget {
  const _TerminalHeading();
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Row(
      key: const ValueKey('base-camp-terminal-heading'),
      children: [
        const Icon(
          Icons.settings_input_component_outlined,
          color: Color(0xffd8d0b2),
          size: 18,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'TACTICAL COMMAND TERMINAL',
              maxLines: 1,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: const Color(0xfff0ead2),
                fontSize: constraints.maxWidth < 350 ? 8 : 10,
                fontWeight: FontWeight.w800,
                letterSpacing: .45,
              ),
            ),
          ),
        ),
        const _CornerStatus(),
        const SizedBox(width: 5),
        _LcdPolaritySwitch(negative: _BaseCampLcdMode.of(context)),
      ],
    ),
  );
}

class _CornerStatus extends StatelessWidget {
  const _CornerStatus();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: const Color(0xff171b12),
      border: Border.all(color: const Color(0xff8d8968)),
    ),
    child: const Text(
      'LINK',
      style: TextStyle(
        color: Color(0xffa7d84c),
        fontSize: 10,
        letterSpacing: .8,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}

class _LcdPolaritySwitch extends StatelessWidget {
  const _LcdPolaritySwitch({required this.negative});
  final bool negative;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: negative
        ? 'LCD negative mode. Switch to positive.'
        : 'LCD positive mode. Switch to negative.',
    child: InkWell(
      key: const ValueKey('base-camp-lcd-polarity-switch'),
      onTap: () {
        final settings = DeviceSettingsController.instance.value;
        DeviceSettingsController.instance.update(
          settings.copyWith(baseCampLcdNegative: !settings.baseCampLcdNegative),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        decoration: BoxDecoration(
          color: negative ? _LcdPalette.darkest : _LcdPalette.light,
          border: Border.all(color: _LcdPalette.mid),
        ),
        child: Text(
          'INV',
          style: TextStyle(
            color: negative ? _LcdPalette.light : _LcdPalette.darkest,
            fontSize: 8,
            fontWeight: FontWeight.w900,
            letterSpacing: .5,
          ),
        ),
      ),
    ),
  );
}

class _BreathingSoldierCompartment extends StatefulWidget {
  const _BreathingSoldierCompartment({super.key, required this.status});

  final OperationStatus? status;

  @override
  State<_BreathingSoldierCompartment> createState() =>
      _BreathingSoldierCompartmentState();
}

class _BreathingSoldierCompartmentState
    extends State<_BreathingSoldierCompartment>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _breathingTicker;
  final _breathingPhase = ValueNotifier(0.0);
  Duration _lastBreathingTick = Duration.zero;
  late final AnimationController _specialController;
  final math.Random _random = math.Random();
  Timer? _specialTimer;
  bool _active = true;
  bool _breathingVisible = true;
  bool _reducedMotion = false;
  bool _rifleFramesReady = false;
  bool _riflePrecacheInFlight = false;
  bool _rifleManualPriorityRequested = false;
  bool _pendingManualRegrip = false;
  final Set<String> _readyRifleFrames = <String>{};
  final Set<String> _failedRifleFrames = <String>{};
  bool _manualEvent = false;
  bool _automaticEventPending = false;
  BaseCampRifleGlobalAlignment _eventAlignment =
      const BaseCampRifleGlobalAlignment();
  late int _deferredWarmupEpoch;
  Size? _soldierViewportSize;
  Size? _pixelProfileViewport;
  double? _pixelProfileDevicePixelRatio;
  BaseCampRifleGlobalAlignment? _pixelProfileAlignment;
  BaseCampSoldierPixelProfile? _pixelProfile;

  Size? get pixelViewport => _soldierViewportSize;

  BaseCampSoldierPixelProfile _profileFor(
    Size viewport,
    BaseCampRifleGlobalAlignment alignment,
  ) {
    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    if (_pixelProfile != null &&
        _pixelProfileViewport == viewport &&
        _pixelProfileDevicePixelRatio == devicePixelRatio &&
        identical(_pixelProfileAlignment, alignment)) {
      return _pixelProfile!;
    }
    _pixelProfileViewport = viewport;
    _pixelProfileDevicePixelRatio = devicePixelRatio;
    _pixelProfileAlignment = alignment;
    return _pixelProfile = baseCampSoldierPixelProfile(
      viewport: viewport,
      devicePixelRatio: devicePixelRatio,
      density: BaseCampSoldierPixelDensity.dashboardCorrected,
      globalX: alignment.x,
      globalY: alignment.y,
      globalScale: alignment.scale,
      frameOffsets: alignment.frameOffsets,
      frameScales: alignment.frameScales,
      verticalScaleX: alignment.verticalScaleX,
      horizontalScaleY: alignment.horizontalScaleY,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _breathingTicker = createTicker(_advanceBreathing);
    _specialController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: baseCampRifleRegripEventMs),
    )..addStatusListener(_onSpecialStatus);
    unawaited(baseCampRifleGlobalAlignment.load());
    _deferredWarmupEpoch = baseCampDeferredAssetWarmupEpoch.value;
    baseCampDeferredAssetWarmupEpoch.addListener(_onDeferredAssetsReady);
    _scheduleSpecialEvent();
  }

  void _advanceBreathing(Duration elapsed) {
    final delta = elapsed - _lastBreathingTick;
    _lastBreathingTick = elapsed;
    final multiplier = switch (widget.status) {
      OperationStatus.yellow => 1.25,
      OperationStatus.red => 1.60,
      _ => 1.0,
    };
    _breathingPhase.value =
        (_breathingPhase.value +
            delta.inMicroseconds *
                multiplier /
                Duration.microsecondsPerMillisecond) %
        baseCampBreathingCycleMs;
  }

  void _syncBreathing() {
    final shouldRun =
        _active &&
        _breathingVisible &&
        !_reducedMotion &&
        !_specialController.isAnimating;
    if (shouldRun && !_breathingTicker.isActive) {
      // Ticker elapsed time starts at zero again. Keep the last visible phase.
      _lastBreathingTick = Duration.zero;
      _breathingTicker.start();
    } else if (!shouldRun && _breathingTicker.isActive) {
      _breathingTicker.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _breathingVisible = TickerMode.valuesOf(context).enabled;
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    _syncBreathing();
  }

  void _onDeferredAssetsReady() {
    if (_rifleFramesReady ||
        _riflePrecacheInFlight ||
        baseCampDeferredAssetWarmupEpoch.value == _deferredWarmupEpoch) {
      return;
    }
    _deferredWarmupEpoch = baseCampDeferredAssetWarmupEpoch.value;
    unawaited(_precacheRifleFrames());
  }

  Future<void> _precacheRifleFrames({bool manualPriority = false}) async {
    if (_rifleFramesReady || _riflePrecacheInFlight || !mounted) return;
    _riflePrecacheInFlight = true;
    final diagnostics = SystemDiagnostics.instance;
    final watch = Stopwatch()..start();
    final pendingAssets = baseCampRifleRegripAssets
        .where((asset) => !_readyRifleFrames.contains(asset))
        .toList(growable: false);
    diagnostics.record(
      'SOLDIER',
      'RIFLE_REGRIP_PRECACHE_START',
      fields: <String, Object?>{
        'frameCount': pendingAssets.length,
        'manualPriority': manualPriority,
        'retry': _failedRifleFrames.isNotEmpty,
      },
    );
    var cacheReuseCount = 0;
    var eventLoopYieldMs = 0;
    final frameTimings = <Map<String, Object?>>[];
    for (final asset in pendingAssets) {
      if (!manualPriority && !_rifleManualPriorityRequested) {
        final yieldWatch = Stopwatch()..start();
        await Future<void>.value();
        eventLoopYieldMs += yieldWatch.elapsedMilliseconds;
      }
      if (!mounted || !_active) {
        _riflePrecacheInFlight = false;
        return;
      }
      try {
        final frameWatch = Stopwatch()..start();
        final provider = AssetImage(asset);
        final cache = await baseCampImageCacheFields(provider, context);
        if (!mounted || !_active) {
          _riflePrecacheInFlight = false;
          return;
        }
        if (cache['cacheReused'] == true) cacheReuseCount++;
        await baseCampPrecacheImage(provider, context);
        _readyRifleFrames.add(asset);
        _failedRifleFrames.remove(asset);
        recordBaseCampAssetReady(asset);
        frameTimings.add(<String, Object?>{
          'asset': asset,
          'durationMs': frameWatch.elapsedMilliseconds,
          ...cache,
        });
      } catch (error, stackTrace) {
        _failedRifleFrames.add(asset);
        diagnostics.record(
          'ASSET',
          'ASSET_LOAD_FAILED',
          fields: <String, Object?>{
            'asset': asset,
            'errorType': error.runtimeType.toString(),
          },
        );
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'base_camp',
            context: ErrorDescription('while preloading rifle regrip frame'),
            informationCollector: () => [
              DiagnosticsProperty<String>('asset', asset),
            ],
          ),
        );
      }
    }
    _riflePrecacheInFlight = false;
    _rifleManualPriorityRequested = false;
    final allFramesLoaded =
        _readyRifleFrames.length == baseCampRifleRegripAssets.length;
    diagnostics.record(
      'SOLDIER',
      allFramesLoaded
          ? 'RIFLE_REGRIP_PRECACHE_COMPLETE'
          : 'RIFLE_REGRIP_PRECACHE_INCOMPLETE',
      fields: <String, Object?>{
        'readyFrames': _readyRifleFrames.length,
        'frameCount': baseCampRifleRegripAssets.length,
        'failedAssets': _failedRifleFrames.toList(growable: false),
        'cacheReuseCount': cacheReuseCount,
        'eventLoopYieldMs': eventLoopYieldMs,
        'schedulingStrategy': manualPriority
            ? 'manual_priority_sequential_decode'
            : 'sequential_decode_event_loop_yield',
        'frameTimings': frameTimings,
        'durationMs': watch.elapsedMilliseconds,
      },
    );
    if (!mounted || !_active) return;
    setState(() => _rifleFramesReady = allFramesLoaded);
    if (!allFramesLoaded) return;
    diagnostics.record(
      'SOLDIER',
      'RIFLE_REGRIP_FRAMES_READY',
      fields: <String, Object?>{'frameCount': baseCampRifleRegripAssets.length},
    );
    final pixelProfileReady = await _prepareSoldierPixelation();
    if (!pixelProfileReady) {
      _pendingManualRegrip = false;
      _automaticEventPending = false;
      return;
    }
    if (_pendingManualRegrip) {
      _pendingManualRegrip = false;
      _automaticEventPending = false;
      _startSpecialEvent(manual: true);
    } else if (_automaticEventPending) {
      _automaticEventPending = false;
      _startSpecialEvent(manual: false);
    }
  }

  Future<bool> _prepareSoldierPixelation({
    Set<BaseCampSoldierMotion> motions = const {
      BaseCampSoldierMotion.breathing,
      BaseCampSoldierMotion.regrip,
    },
  }) async {
    final settings = DeviceSettingsController.instance.value;
    await baseCampRifleGlobalAlignment.load();
    if (!mounted || !_active) return false;
    final viewport = _soldierViewportSize;
    if (viewport == null || viewport.isEmpty) return false;
    final alignment = baseCampRifleGlobalAlignment.value;
    final profile = _profileFor(viewport, alignment);
    for (final motion in motions) {
      final level = switch (motion) {
        BaseCampSoldierMotion.breathing => settings.breathingPixelLevel,
        BaseCampSoldierMotion.regrip => settings.regripPixelLevel,
      };
      final requests = switch (motion) {
        BaseCampSoldierMotion.breathing => profile.breathingRequests,
        BaseCampSoldierMotion.regrip => profile.regripRequests,
      };
      final prepared = await BaseCampSoldierPixelCache.instance
          .prepareMotionRequests(requests, motion, level);
      if (!prepared && mounted) {
        SystemDiagnostics.instance.record(
          'SOLDIER',
          'PIXEL_PROFILE_PREPARATION_FAILED',
          fields: <String, Object?>{
            'motion': motion.name,
            'level': level.controlLabel,
            'errorType':
                BaseCampSoldierPixelCache.instance
                    .failureFor(motion)
                    ?.runtimeType
                    .toString() ??
                'cancelled',
          },
        );
        return false;
      }
    }
    return true;
  }

  void _onSpecialStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    _specialController.value = 0;
    _breathingPhase.value = 0;
    _syncBreathing();
    if (_manualEvent) {
      _manualEvent = false;
      if (_automaticEventPending) {
        _automaticEventPending = false;
        _startSpecialEvent(manual: false);
      }
      return;
    }
    _scheduleSpecialEvent(preservePreviousCadence: true);
  }

  void _scheduleSpecialEvent({bool preservePreviousCadence = false}) {
    _specialTimer?.cancel();
    if (!_active || !mounted) return;
    _specialTimer = Timer(
      Duration(
        milliseconds: preservePreviousCadence
            ? baseCampRifleRegripIntervalAfterEventMs(_random.nextInt)
            : baseCampRifleRegripIntervalMs(_random.nextInt),
      ),
      _onAutomaticTimer,
    );
  }

  void _onAutomaticTimer() {
    _specialTimer = null;
    if (_specialController.isAnimating) {
      _automaticEventPending = true;
      return;
    }
    if (!_rifleFramesReady) {
      _automaticEventPending = true;
      SystemDiagnostics.instance.record(
        'SOLDIER',
        'RIFLE_REGRIP_AUTOMATIC_DEFERRED',
        fields: <String, Object?>{
          'readyFrames': _readyRifleFrames.length,
          'frameCount': baseCampRifleRegripAssets.length,
        },
      );
      unawaited(_precacheRifleFrames());
      return;
    }
    unawaited(_startAutomaticRegrip());
  }

  Future<void> _startAutomaticRegrip() async {
    if (!await _prepareSoldierPixelation(
          motions: const {BaseCampSoldierMotion.regrip},
        ) ||
        !mounted ||
        !_active) {
      return;
    }
    _startSpecialEvent(manual: false);
  }

  void triggerManualRegrip() => unawaited(_triggerManualRegrip());

  Future<void> _triggerManualRegrip() async {
    final diagnostics = SystemDiagnostics.instance;
    diagnostics.record('SOLDIER', 'RIFLE_REGRIP_MANUAL_REQUEST');
    await baseCampRifleGlobalAlignment.load();
    if (!mounted || !_active) return;
    if (_specialController.isAnimating) {
      diagnostics.record('SOLDIER', 'RIFLE_REGRIP_MANUAL_IGNORED_ACTIVE');
      return;
    }
    if (!_rifleFramesReady) {
      _pendingManualRegrip = true;
      _rifleManualPriorityRequested = true;
      diagnostics.record(
        'SOLDIER',
        'RIFLE_REGRIP_MANUAL_DEFERRED',
        fields: <String, Object?>{
          'readyFrames': _readyRifleFrames.length,
          'frameCount': baseCampRifleRegripAssets.length,
        },
      );
      unawaited(_precacheRifleFrames(manualPriority: true));
      return;
    }
    if (!await _prepareSoldierPixelation(
          motions: const {BaseCampSoldierMotion.regrip},
        ) ||
        !mounted ||
        !_active) {
      return;
    }
    _startSpecialEvent(manual: true);
  }

  void _startSpecialEvent({required bool manual}) {
    if (!mounted || !_active || _specialController.isAnimating) return;
    if (!_rifleFramesReady) {
      if (manual) {
        _pendingManualRegrip = true;
      } else {
        _automaticEventPending = true;
      }
      return;
    }
    _manualEvent = manual;
    _eventAlignment = baseCampRifleGlobalAlignment.value;
    _specialController.duration = Duration(
      milliseconds: _eventAlignment.eventDurationMs,
    );
    _breathingTicker.stop();
    _breathingPhase.value = 0;
    SystemDiagnostics.instance.record(
      'SOLDIER',
      'RIFLE_REGRIP_PLAYBACK_START',
      fields: <String, Object?>{'manual': manual, 'firstFrame': 0},
    );
    _specialController.forward(from: 0);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active) {
      _syncBreathing();
      _scheduleSpecialEvent();
    } else {
      _specialTimer?.cancel();
      _specialTimer = null;
      _automaticEventPending = false;
      _pendingManualRegrip = false;
      _rifleManualPriorityRequested = false;
      _manualEvent = false;
      _syncBreathing();
      _specialController
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    baseCampDeferredAssetWarmupEpoch.removeListener(_onDeferredAssetsReady);
    _specialTimer?.cancel();
    _breathingTicker.dispose();
    _breathingPhase.dispose();
    _specialController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _TerminalPanel(
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, constraints) => Center(
            child: SizedBox(
              key: const ValueKey('base-camp-soldier-display-window'),
              width: constraints.maxWidth - 8,
              height: constraints.maxHeight - 8,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.hardEdge,
                children: [
                  const Positioned.fill(
                    child: Padding(
                      padding: EdgeInsets.all(_soldierViewportPadding),
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: BaseCampSoldierGridPainter(),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(_soldierViewportPadding),
                      child: LayoutBuilder(
                        builder: (context, soldierConstraints) {
                          _soldierViewportSize = soldierConstraints.biggest;
                          return AnimatedBuilder(
                            animation: Listenable.merge([
                              _breathingPhase,
                              _specialController,
                            ]),
                            builder: (context, _) {
                              final pixelAlignment =
                                  _specialController.isAnimating
                                  ? _eventAlignment
                                  : baseCampRifleGlobalAlignment.value;
                              final pixelProfile = _profileFor(
                                soldierConstraints.biggest,
                                pixelAlignment,
                              );
                              final elapsed =
                                  (_specialController.value *
                                          _eventAlignment.eventDurationMs)
                                      .floor();
                              final phase = _specialController.isAnimating
                                  ? baseCampRifleRegripPhase(
                                      elapsed,
                                      frameDurations:
                                          _eventAlignment.frameDurationsMs,
                                    )
                                  : BaseCampRifleRegripPhase.breathing;
                              final showRifleFrame =
                                  _rifleFramesReady &&
                                  phase == BaseCampRifleRegripPhase.rifleRegrip;
                              if (showRifleFrame) {
                                final frame = baseCampRifleRegripFrameIndex(
                                  elapsed,
                                  frameDurations:
                                      _eventAlignment.frameDurationsMs,
                                );
                                return BaseCampRifleRegripFrame(
                                  frame: frame,
                                  globalX: _eventAlignment.x,
                                  globalY: _eventAlignment.y,
                                  globalScale: _eventAlignment.scale,
                                  verticalScaleX:
                                      _eventAlignment.verticalScaleX,
                                  horizontalScaleY:
                                      _eventAlignment.horizontalScaleY,
                                  frameOffsets: _eventAlignment.frameOffsets,
                                  frameScales: _eventAlignment.frameScales,
                                  pixelProfile: pixelProfile,
                                  brightness: _eventAlignment.brightness,
                                  contrast: _eventAlignment.contrast,
                                  saturation: _eventAlignment.saturation,
                                  warmth: _eventAlignment.warmth,
                                  key: ValueKey(
                                    'base-camp-rifle-regrip-frame-$frame',
                                  ),
                                );
                              }
                              final dy = _reducedMotion
                                  ? 0.0
                                  : baseCampBreathingOffset(
                                      _breathingPhase.value,
                                    );
                              return BaseCampBreathingSoldier(
                                dy: dy,
                                pixelProfile: pixelProfile,
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        key: ValueKey('base-camp-soldier-lcd-grain'),
                        painter: BaseCampLcdGrainPainter(
                          negative: true,
                          alpha: .05,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Static two-plane tactical grid for the soldier compartment.  It has no
/// animation/listenable, so it remains completely stable while the normal or
/// special soldier animation changes above it.
@immutable
class BaseCampSoldierGridGeometry {
  const BaseCampSoldierGridGeometry({
    required this.logicalSize,
    required this.scale,
    required this.offset,
  });

  final Size logicalSize;
  final double scale;
  final Offset offset;
}

/// A single square logical plane is used in the Dashboard and in the
/// alignment sandbox.  Each viewport applies one uniform scale then clips;
/// grid squares can never receive separate horizontal/vertical stretching.
BaseCampSoldierGridGeometry baseCampSoldierGridGeometryForViewport(Size size) {
  // Keep 32dp cells square, but extend the shared logical plane horizontally
  // before clipping.  `contain` on a fixed square left empty side columns in
  // the Dashboard's wide soldier compartment.
  const referenceHeight = 360.0;
  final scale = size.height / referenceHeight;
  final logicalSize = Size(size.width / scale, referenceHeight);
  return BaseCampSoldierGridGeometry(
    logicalSize: logicalSize,
    scale: scale,
    offset: Offset.zero,
  );
}

class BaseCampSoldierGridPainter extends CustomPainter {
  const BaseCampSoldierGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final geometry = baseCampSoldierGridGeometryForViewport(size);
    final logical = geometry.logicalSize;
    final groundY = baseCampSoldierGroundY(logical);
    final wallLine = Paint()
      ..color = const Color(0xff718268).withValues(alpha: .20)
      ..strokeWidth = .7 / geometry.scale;
    final boundary = Paint()
      ..color = const Color(0xff93a77d).withValues(alpha: .40)
      ..strokeWidth = 1 / geometry.scale;
    final floorLine = Paint()
      ..color = const Color(0xff718268).withValues(alpha: .25)
      ..strokeWidth = .7 / geometry.scale;
    final ray = Paint()
      ..color = const Color(0xff718268).withValues(alpha: .30)
      ..strokeWidth = .8 / geometry.scale;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(geometry.offset.dx, geometry.offset.dy);
    canvas.scale(geometry.scale);
    // Background wall: one shared origin and each line exactly once.
    for (final x in baseCampSoldierWallLinePositions(logical.width)) {
      canvas.drawLine(Offset(x, 0), Offset(x, groundY), wallLine);
    }
    for (final y in baseCampSoldierWallLinePositions(groundY)) {
      canvas.drawLine(Offset(0, y), Offset(logical.width, y), wallLine);
    }
    // The boundary is deliberately not a second wall-grid horizontal line.
    canvas.drawLine(
      Offset(0, groundY),
      Offset(logical.width, groundY),
      boundary,
    );

    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(0, groundY, logical.width, logical.height - groundY),
    );
    for (final y in baseCampSoldierFloorLinePositions(logical)) {
      canvas.drawLine(Offset(0, y), Offset(logical.width, y), floorLine);
    }
    // Each floor ray begins at the corresponding wall-grid vertical.  This
    // keeps one shared coordinate origin and avoids a false fan converging at
    // the horizon centre.
    for (final x in baseCampSoldierWallLinePositions(logical.width)) {
      canvas.drawLine(
        Offset(x, groundY),
        baseCampSoldierPerspectiveEndpoint(logical, x),
        ray,
      );
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant BaseCampSoldierGridPainter oldDelegate) => false;
}

const baseCampSoldierWallGridSpacing = 32.0;
const baseCampSoldierGroundLineRatios = <double>[.25, .55, .85];

/// The perspective floor starts below the standing soldier.  It intentionally
/// uses a ratio of the drawable panel, not a screenshot-specific pixel value.
double baseCampSoldierGroundY(Size size) => size.height * .78;

List<double> baseCampSoldierWallLinePositions(double extent) {
  final result = <double>[];
  for (
    var value = 0.0;
    value < extent;
    value += baseCampSoldierWallGridSpacing
  ) {
    result.add(value);
  }
  return result;
}

List<double> baseCampSoldierFloorLinePositions(Size size) {
  final groundY = baseCampSoldierGroundY(size);
  final floorDepth = size.height - groundY;
  return baseCampSoldierGroundLineRatios
      .map((ratio) => groundY + floorDepth * ratio)
      .where((y) => y < size.height)
      .toList(growable: false);
}

Offset baseCampSoldierPerspectiveEndpoint(Size size, double wallX) {
  final centerX = size.width * .5;
  return Offset(centerX + (wallX - centerX) * 1.8, size.height);
}

class _StatusCompartment extends StatelessWidget {
  const _StatusCompartment({required this.snapshot});
  final _TerminalSnapshot snapshot;
  @override
  Widget build(BuildContext context) {
    final status = snapshot.command?.operationStatus;
    final color = _statusColor(status);
    return _TerminalPanel(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _DotMatrixClock(),
            const SizedBox(height: 2),
            Row(
              children: [
                const Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'OPERATION STATUS',
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: Color(0xffa9a083),
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .35,
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      status?.name.toUpperCase() ?? 'STANDBY',
                      style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            SizedBox(
              key: const ValueKey('base-camp-ecg-display-window'),
              height: 27,
              width: double.infinity,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: color.withValues(alpha: .68)),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(painter: _SignalMonitorGridPainter(color)),
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: RepaintBoundary(
                          child: OperationAmbientAnimation(
                            status: status,
                            showStatusLabel: false,
                          ),
                        ),
                      ),
                    ),
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          key: ValueKey('base-camp-ecg-lcd-grain'),
                          painter: BaseCampLcdGrainPainter(negative: true),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: 10,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: _StatusLamps(status: status),
              ),
            ),
            const Text(
              'TACTICAL SIGNAL // DECORATIVE',
              style: TextStyle(color: Color(0xffa9a083), fontSize: 6),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusLamps extends StatelessWidget {
  const _StatusLamps({required this.status});

  final OperationStatus? status;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _StatusLamp(
        'FINE',
        active: status == OperationStatus.green,
        color: const Color(0xffa7d84c),
      ),
      const SizedBox(width: 8),
      _StatusLamp(
        'CAUTION',
        active: status == OperationStatus.yellow,
        color: const Color(0xffffc857),
      ),
      const SizedBox(width: 8),
      _StatusLamp(
        'DANGER',
        active: status == OperationStatus.red,
        color: const Color(0xffff6b6b),
      ),
    ],
  );
}

class _StatusLamp extends StatelessWidget {
  const _StatusLamp(this.label, {required this.active, required this.color});
  final String label;
  final bool active;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: const Color(0xff485c3f),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xffaeb894), width: .7),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 1)],
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: active ? color : const Color(0xff273326),
            shape: BoxShape.circle,
            boxShadow: active
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: .65),
                      blurRadius: 3,
                    ),
                  ]
                : null,
          ),
        ),
      ),
      const SizedBox(width: 3),
      Text(
        label,
        style: const TextStyle(
          color: _LcdPalette.mid,
          fontSize: 7,
          letterSpacing: .4,
        ),
      ),
    ],
  );
}

class _SignalMonitorGridPainter extends CustomPainter {
  const _SignalMonitorGridPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = color.withValues(alpha: .16)
      ..strokeWidth = .5;
    for (var x = 0.0; x <= size.width; x += 12) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 0.0; y <= size.height; y += 9) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final axis = Paint()
      ..color = color.withValues(alpha: .30)
      ..strokeWidth = .8;
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      axis,
    );
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      axis,
    );
  }

  @override
  bool shouldRepaint(covariant _SignalMonitorGridPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _DotMatrixClock extends StatefulWidget {
  const _DotMatrixClock();

  @override
  State<_DotMatrixClock> createState() => _DotMatrixClockState();
}

class _DotMatrixClockState extends State<_DotMatrixClock>
    with WidgetsBindingObserver {
  Timer? _timer;
  DateTime _now = DateTime.now();
  Set<int> _changedDigits = const <int>{};
  Timer? _dimResetTimer;
  bool _active = true;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (_visible == visible && _timer != null) return;
    _visible = visible;
    _dimResetTimer?.cancel();
    _changedDigits = const <int>{};
    if (visible) _now = DateTime.now();
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active) {
      _start();
    } else {
      _timer?.cancel();
      _dimResetTimer?.cancel();
      if (mounted) setState(() => _changedDigits = const <int>{});
    }
  }

  void _start() {
    _timer?.cancel();
    _timer = null;
    if (!_active || !_visible) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final next = DateTime.now();
      final previous = baseCampClockText(_now);
      final current = baseCampClockText(next);
      if (!mounted) return;
      final changed = dotMatrixClockChangedIndexes(previous, current);
      _dimResetTimer?.cancel();
      setState(() {
        _changedDigits = changed;
        _now = next;
      });
      if (changed.isNotEmpty) {
        _dimResetTimer = Timer(const Duration(milliseconds: 100), () {
          if (mounted) setState(() => _changedDigits = const <int>{});
        });
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _dimResetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const ValueKey('base-camp-dot-matrix-clock'),
    height: 14,
    width: double.infinity,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(
          painter: _DotMatrixClockPainter(
            text: baseCampClockText(_now),
            changedDigits: _changedDigits,
          ),
        ),
        const IgnorePointer(
          child: CustomPaint(
            key: ValueKey('base-camp-clock-lcd-grain'),
            painter: BaseCampLcdGrainPainter(negative: true),
          ),
        ),
      ],
    ),
  );
}

String baseCampClockText(DateTime value) {
  const weekday = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
  String pair(int number) => number.toString().padLeft(2, '0');
  return '${pair(value.month)}/${pair(value.day)} (${weekday[value.weekday - 1]}) ${pair(value.hour)}:${pair(value.minute)}:${pair(value.second)}';
}

/// The transition set is deliberately derived from every character, rather
/// than only the seconds digit, so minute/day rollovers cannot leave a dim
/// character behind.
Set<int> dotMatrixClockChangedIndexes(String previous, String current) => {
  for (var index = 0; index < current.length; index++)
    if (index >= previous.length || current[index] != previous[index]) index,
};

class _DotMatrixClockPainter extends CustomPainter {
  const _DotMatrixClockPainter({
    required this.text,
    required this.changedDigits,
  });
  final String text;
  final Set<int> changedDigits;

  static const _glyphs = <String, List<String>>{
    '0': ['111', '101', '101', '101', '111'],
    '1': ['010', '110', '010', '010', '111'],
    '2': ['111', '001', '111', '100', '111'],
    '3': ['111', '001', '111', '001', '111'],
    '4': ['101', '101', '111', '001', '001'],
    '5': ['111', '100', '111', '001', '111'],
    '6': ['111', '100', '111', '101', '111'],
    '7': ['111', '001', '010', '010', '010'],
    '8': ['111', '101', '111', '101', '111'],
    '9': ['111', '101', '111', '001', '111'],
    ':': ['0', '1', '0', '1', '0'],
    '/': ['001', '001', '010', '100', '100'],
    '(': ['01', '10', '10', '10', '01'],
    ')': ['10', '01', '01', '01', '10'],
    'M': ['101', '111', '111', '101', '101'],
    'O': ['111', '101', '101', '101', '111'],
    'A': ['010', '101', '111', '101', '101'],
    'N': ['101', '111', '111', '111', '101'],
    'R': ['110', '101', '110', '101', '101'],
    'I': ['111', '010', '010', '010', '111'],
    'T': ['111', '010', '010', '010', '010'],
    'W': ['101', '101', '111', '111', '101'],
    'H': ['101', '101', '111', '101', '101'],
    'F': ['111', '100', '110', '100', '100'],
    'S': ['111', '100', '111', '001', '111'],
    'U': ['101', '101', '101', '101', '111'],
    'E': ['111', '100', '110', '100', '111'],
    'D': ['110', '101', '101', '101', '110'],
    ' ': ['0', '0', '0', '0', '0'],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final widths = text
        .split('')
        .map((character) => (_glyphs[character] ?? _glyphs[' ']!).first.length)
        .toList();
    final columns =
        widths.fold<int>(0, (sum, width) => sum + width) + text.length - 1;
    final dot = (size.width / (columns * 1.45)).clamp(1.15, 2.35);
    final totalWidth = columns * dot * 1.45;
    var x = ((size.width - totalWidth) / 2).clamp(0.0, double.infinity);
    for (var index = 0; index < text.length; index++) {
      final rows = _glyphs[text[index]] ?? _glyphs[' ']!;
      final paint = Paint()
        ..color = const Color(
          0xffc7d6a0,
        ).withValues(alpha: changedDigits.contains(index) ? .58 : 1);
      final dim = Paint()
        ..color = const Color(0xff485c3f).withValues(alpha: .25);
      for (var row = 0; row < rows.length; row++) {
        for (var column = 0; column < rows[row].length; column++) {
          canvas.drawCircle(
            Offset(x + column * dot * 1.45, 3 + row * dot * 1.45),
            dot / 2,
            rows[row][column] == '1' ? paint : dim,
          );
        }
      }
      x += (rows.first.length + 1) * dot * 1.45;
    }
  }

  @override
  bool shouldRepaint(covariant _DotMatrixClockPainter oldDelegate) =>
      oldDelegate.text != text || oldDelegate.changedDigits != changedDigits;
}

class BaseCampLcdGrainPainter extends CustomPainter {
  const BaseCampLcdGrainPainter({
    required this.negative,
    this.alpha = opacity,
    this.lineColor,
    this.strokeWidth = .7,
  });

  static const double pitch = 4;
  static const double opacity = .08;

  final bool negative;
  final double alpha;
  final Color? lineColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color =
          (lineColor ?? (negative ? _LcdPalette.light : _LcdPalette.darkest))
              .withValues(alpha: alpha)
      ..strokeWidth = strokeWidth;
    for (double x = pitch; x < size.width; x += pitch) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = pitch; y < size.height; y += pitch) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant BaseCampLcdGrainPainter oldDelegate) =>
      oldDelegate.negative != negative ||
      oldDelegate.alpha != alpha ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _CompactLcdCard extends StatelessWidget {
  const _CompactLcdCard({
    super.key,
    required this.padding,
    required this.child,
  });

  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: _CompactHousing.bezel,
      borderRadius: BorderRadius.circular(3),
    ),
    child: Stack(
      children: [
        Positioned.fill(
          left: 1,
          top: 1,
          right: 1,
          bottom: 1,
          child: RepaintBoundary(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: DecoratedBox(
                key: const ValueKey('base-camp-compact-lcd-face'),
                decoration: BoxDecoration(
                  color: _LcdColors.panel(context),
                  border: Border.all(color: _LcdColors.border(context)),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(1),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(1),
                    child: CustomPaint(
                      key: const ValueKey('base-camp-lcd-grain'),
                      painter: BaseCampLcdGrainPainter(
                        negative: _BaseCampLcdMode.of(context),
                        lineColor: _LcdColors.grid(context),
                        strokeWidth: .4,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(padding: padding, child: child),
      ],
    ),
  );
}

abstract final class _CompactHousing {
  static const face = Color(0xff515a45);
  static const border = Color(0xff929c7f);
  static const bezel = Color(0xff333e2c);
  static const title = Color(0xffe0e2cb);
  static const subtitle = Color(0xffb4bda1);
  static const expand = Color(0xffd0d7bd);
}

class _TerminalInformationPage extends StatelessWidget {
  const _TerminalInformationPage({
    required this.page,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.child,
  });
  final _TerminalPage page;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final content = Semantics(
      button: true,
      label: '$title. Tap for expanded detail.',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('base-camp-terminal-page-${page.name}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(7),
          child: DecoratedBox(
            key: const ValueKey('base-camp-compact-housing'),
            decoration: BoxDecoration(
              color: _CompactHousing.face,
              border: Border.all(color: _CompactHousing.border),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: _CompactHousing.title,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: .9,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.open_in_full,
                        size: 12,
                        color: _CompactHousing.expand,
                      ),
                    ],
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _CompactHousing.subtitle,
                      fontSize: 7,
                      letterSpacing: .65,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Expanded(child: child),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return content;
  }
}

class _ProgressPreview extends StatelessWidget {
  const _ProgressPreview({
    required this.snapshot,
    required this.food,
    required this.training,
    required this.onOpenProgressRecord,
  });
  final _TerminalSnapshot snapshot;
  final FoodSummary? food;
  final TrainingSummary? training;
  final ValueChanged<int> onOpenProgressRecord;

  @override
  Widget build(BuildContext context) {
    final model = snapshot.command;
    final mealCount = food?.mealCount ?? 0;
    final foodCount = mealCount.clamp(0, 3).toInt();
    final lamps = _progressLampValues(snapshot, food, training);
    return _LcdGrid(
      key: const ValueKey('base-camp-progress-grid'),
      columns: 3,
      aspectRatio: 1.85,
      children: [
        _LcdProgressCard(
          'STATUS',
          model?.statusCompletion.displayState ?? 'NO DATA',
          progress: lamps[0],
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.morning),
        ),
        _LcdProgressCard(
          'FOOD',
          switch (model?.foodCompletion.state) {
            DailyCommandModuleState.invalid
                when foodCount == 0 || foodCount == 3 =>
              'INCOMPLETE',
            _ => baseCampFoodProgressText(foodCount),
          },
          progress: lamps[1],
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.food),
        ),
        _LcdProgressCard(
          'TRAINING',
          training?.completed == true ? 'COMPLETE' : 'NO DATA',
          progress: lamps[5],
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.training),
        ),
        _LcdProgressCard(
          'ACTIVITY',
          model?.activityCompletion.displayState ?? 'NO DATA',
          progress: lamps[2],
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.activity),
        ),
        _LcdProgressCard(
          'BRIEF',
          snapshot.briefRecorded ? 'COMPLETE' : 'NO DATA',
          progress: lamps[3],
          compact: true,
          onTap: () => onOpenProgressRecord(3),
        ),
        _LcdProgressCard(
          'DEBRIEF',
          snapshot.debriefRecorded ? 'COMPLETE' : 'NO DATA',
          progress: lamps[4],
          compact: true,
          onTap: () => onOpenProgressRecord(4),
        ),
      ],
    );
  }
}

class _MorningPreview extends StatelessWidget {
  const _MorningPreview({
    required this.morning,
    required this.targets,
    required this.training,
  });
  final MorningFact? morning;
  final DynamicDailyTargetResult? targets;
  final TrainingSummary? training;
  @override
  Widget build(BuildContext context) => _LcdGrid(
    children: [
      _Metric('WEIGHT', _weightText(morning)),
      _Metric('SLEEP', _sleepText(morning)),
      _Metric('BASE BURN', _kcalText(targets?.estimatedBaseBurnKcal)),
      _Metric('EXERCISE', baseCampExerciseDisplayText(targets?.exerciseKcal)),
      _Metric('TOTAL BURN', _kcalText(targets?.estimatedTotalBurnKcal)),
    ],
  );
}

/// The terminal preserves the formal FOOD completion semantics while keeping
/// the display contract in one place for the compact instrument readout.
String baseCampFoodProgressText(int mealCount) {
  final count = mealCount.clamp(0, 3).toInt();
  if (count == 0) return 'NO DATA';
  if (count == 3) return 'COMPLETE';
  return '$count / 3';
}

class _SustainmentPreview extends StatelessWidget {
  const _SustainmentPreview({
    required this.food,
    required this.training,
    required this.activity,
    required this.targets,
  });
  final FoodSummary? food;
  final TrainingSummary? training;
  final ActivitySummary activity;
  final DynamicDailyTargetResult? targets;
  @override
  Widget build(BuildContext context) => _SustainmentGrid(
    calories: _rangeText(food?.calories, targets?.calories),
    protein: _rangeText(food?.protein, targets?.protein, suffix: ' g'),
    water: _waterText(food, targets),
    training: training?.completed == true ? 'COMPLETE' : 'NO DATA',
    activity: activity.isRecorded ? '${activity.steps} steps' : 'NO DATA',
  );
}

class _SustainmentGrid extends StatelessWidget {
  const _SustainmentGrid({
    required this.calories,
    required this.protein,
    required this.water,
    required this.training,
    required this.activity,
  });
  final String calories;
  final String protein;
  final String water;
  final String training;
  final String activity;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: SizedBox(
      height: _InstrumentGeometry.gridHeight,
      child: Column(
        children: [
          SizedBox(
            height: _InstrumentGeometry.panelHeight,
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: _Metric(
                    'CALORIES',
                    calories,
                    singleLine: true,
                    profile: BaseCampReadoutProfile.sustainment,
                  ),
                ),
                const SizedBox(width: _InstrumentGeometry.gap),
                Expanded(
                  child: _Metric(
                    'PROTEIN',
                    protein,
                    profile: BaseCampReadoutProfile.sustainment,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: _InstrumentGeometry.gap),
          SizedBox(
            height: _InstrumentGeometry.panelHeight,
            child: Row(
              children: [
                Expanded(
                  child: _Metric(
                    'WATER',
                    water,
                    profile: water == 'NO DATA'
                        ? BaseCampReadoutProfile.sustainment
                        : BaseCampReadoutProfile.water,
                  ),
                ),
                const SizedBox(width: _InstrumentGeometry.gap),
                Expanded(
                  child: _Metric(
                    'TRAINING',
                    training,
                    profile: BaseCampReadoutProfile.sustainment,
                  ),
                ),
                const SizedBox(width: _InstrumentGeometry.gap),
                Expanded(
                  child: _Metric(
                    'ACTIVITY',
                    activity,
                    profile: BaseCampReadoutProfile.sustainment,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _CommandPreview extends StatefulWidget {
  const _CommandPreview({required this.snapshot});
  final _TerminalSnapshot snapshot;

  @override
  State<_CommandPreview> createState() => _CommandPreviewState();
}

class _CommandPreviewState extends State<_CommandPreview> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final entries =
        widget.snapshot.plan?.entries ??
        const <DashboardPlanInformationEntry>[];
    final ordered = [...entries]
      ..sort(
        (left, right) =>
            _scheduleTimeLabel(left).compareTo(_scheduleTimeLabel(right)),
      );
    final now = TimeOfDay.now();
    final nowMinutes = now.hour * 60 + now.minute;
    final nextTimedIndex = ordered.indexWhere((entry) {
      final minutes = _scheduleMinutes(entry);
      return minutes != null && minutes >= nowMinutes;
    });
    final intent =
        widget.snapshot.command?.commanderIntent ??
        'COMMANDER INTENT UNAVAILABLE';
    final visible = _expanded ? ordered : ordered.take(3).toList();
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CompactLcdCard(
                key: const ValueKey('base-camp-compact-command-lcd'),
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('COMMAND', style: _commandLcdLabelStyle(context)),
                    const SizedBox(height: 3),
                    Text(
                      intent,
                      key: const ValueKey('base-camp-command-intent'),
                      maxLines: null,
                      overflow: TextOverflow.visible,
                      // COMMAND content participates in LCD polarity exactly like
                      // the other readouts.  No inherited alpha or fixed light
                      // colour is allowed to wash out Japanese or English text.
                      style: TextStyle(
                        color: _LcdColors.ink(context),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 11),
              _CompactLcdCard(
                key: const ValueKey('base-camp-compact-schedule-lcd'),
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('SCHEDULE', style: _commandLcdLabelStyle(context)),
                    const SizedBox(height: 3),
                    if (ordered.isEmpty)
                      Text(
                        'NO SCHEDULED ITEMS',
                        style: TextStyle(
                          color: _LcdColors.ink(context),
                          fontSize: 10,
                        ),
                      )
                    else
                      for (final entry in visible)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: BaseCampTacticalScheduleRow(
                            number: ordered.indexOf(entry) + 1,
                            time: _scheduleTimeLabel(entry),
                            title: entry.record.title,
                            active: ordered.indexOf(entry) == nextTimedIndex,
                          ),
                        ),
                    if (ordered.length > visible.length) _expandButton(),
                    if (_expanded && ordered.length > 3)
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: _LcdColors.ink(context),
                        ),
                        onPressed: () => setState(() => _expanded = false),
                        child: const Text('COLLAPSE'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _expandButton() => Align(
    alignment: Alignment.centerRight,
    child: TextButton(
      style: TextButton.styleFrom(foregroundColor: _LcdColors.ink(context)),
      onPressed: () => setState(() => _expanded = true),
      child: const Text('+ MORE'),
    ),
  );
}

@visibleForTesting
class BaseCampTacticalScheduleRow extends StatelessWidget {
  const BaseCampTacticalScheduleRow({
    super.key,
    required this.number,
    required this.time,
    required this.title,
    required this.active,
  });
  final int number;
  final String time;
  final String title;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final ink = _LcdColors.ink(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: _LcdColors.field(context),
        border: Border.all(color: _LcdColors.border(context)),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              // These schedule lamps are LCD navigation indicators rather
              // than an Operation Status semantic colour.  Their full-opacity
              // treatment must switch with INV.
              color: active
                  ? _LcdColors.ink(context)
                  : _LcdColors.auxiliary(context),
              shape: BoxShape.circle,
              border: Border.all(color: _LcdColors.border(context)),
              boxShadow: active
                  ? [BoxShadow(color: _LcdColors.ink(context), blurRadius: 2)]
                  : null,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            number.toString().padLeft(2, '0'),
            style: _commandLcdLabelStyle(context).copyWith(fontSize: 10),
          ),
          const SizedBox(width: 4),
          Container(
            key: const ValueKey('base-camp-schedule-time-display'),
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
            color: baseCampScheduleTimeBackground(_BaseCampLcdMode.of(context)),
            child: Text(
              time,
              style: TextStyle(
                color: baseCampScheduleTimeTextColor(
                  _BaseCampLcdMode.of(context),
                ),
                fontSize: 9,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.visible,
              style: TextStyle(
                color: ink,
                fontFamily: BaseCampConsolePixelScope.active(context)
                    ? baseCampPixelFontFamily
                    : 'IBMPlexMono',
                fontFamilyFallback: BaseCampConsolePixelScope.active(context)
                    ? const [baseCampJapaneseFontFallback]
                    : const ['MPlus1Code'],
                fontSize: 11,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

@visibleForTesting
Color baseCampScheduleTimeBackground(bool negative) =>
    negative ? _LcdColors.inverseField : _LcdColors.normalField;

@visibleForTesting
Color baseCampScheduleTimeTextColor(bool negative) =>
    negative ? _LcdColors.inverseInk : _LcdColors.normalInk;

String _scheduleTimeLabel(DashboardPlanInformationEntry entry) {
  if (!entry.isTimed || entry.record.startTime == null) return 'ALL';
  final raw = entry.record.startTime!;
  final parsed = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(raw);
  if (parsed == null) return raw;
  return '${parsed.group(1)!.padLeft(2, '0')}:${parsed.group(2)!}';
}

int? _scheduleMinutes(DashboardPlanInformationEntry entry) {
  final match = RegExp(
    r'^(\d{1,2}):(\d{2})',
  ).firstMatch(_scheduleTimeLabel(entry));
  if (match == null) return null;
  return int.parse(match.group(1)!) * 60 + int.parse(match.group(2)!);
}

class _LcdGrid extends StatelessWidget {
  const _LcdGrid({
    super.key,
    required this.children,
    this.columns = 3,
    this.aspectRatio = 1.62,
  });

  final List<Widget> children;
  final int columns;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: SizedBox(
      height: _InstrumentGeometry.gridHeight,
      child: GridView.count(
        crossAxisCount: columns,
        mainAxisSpacing: _InstrumentGeometry.gap,
        crossAxisSpacing: _InstrumentGeometry.gap,
        childAspectRatio: aspectRatio,
        mainAxisExtent: _InstrumentGeometry.panelHeight,
        physics: const NeverScrollableScrollPhysics(),
        children: children,
      ),
    ),
  );
}

class _LcdProgressCard extends StatelessWidget {
  const _LcdProgressCard(
    this.label,
    this.value, {
    required this.progress,
    this.onTap,
    this.compact = false,
  });

  final String label;
  final String value;
  final double progress;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      child: _CompactLcdCard(
        key: const ValueKey('base-camp-instrument-panel'),
        padding: const EdgeInsets.symmetric(
          horizontal: _InstrumentGeometry.outerHorizontalPadding + 1,
          vertical: _InstrumentGeometry.outerVerticalPadding + 1,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: _InstrumentGeometry.labelHeight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: _lcdLabelStyle.copyWith(
                    color: _LcdColors.auxiliary(context),
                    fontSize: compact ? 8 : _InstrumentGeometry.labelFontSize,
                    height: 1.2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: _InstrumentGeometry.labelGap),
            BaseCampProgressStatusLine(
              formalValue: value,
              active: progress >= 1,
              partial: progress > 0 && progress < 1,
            ),
          ],
        ),
      ),
    ),
  );
}

@visibleForTesting
String baseCampProgressDisplayValue(String formalValue) =>
    formalValue == 'NOT RECORDED' ? 'NO DATA' : formalValue;

@visibleForTesting
class BaseCampProgressStatusLine extends StatelessWidget {
  const BaseCampProgressStatusLine({
    super.key,
    required this.formalValue,
    required this.active,
    required this.partial,
  });

  static const maximumFontSize = 10.0;
  static const minimumFontSize = 5.0;
  static const fontSizeStep = .25;
  static const letterSpacing = -1.0;

  final String formalValue;
  final bool active;
  final bool partial;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _InstrumentGeometry.lcdHeight,
    child: Row(
      children: [
        BaseCampInstrumentPilotLamp(
          key: const ValueKey('base-camp-progress-status-lamp'),
          active: active,
          partial: partial,
        ),
        const SizedBox(width: _InstrumentGeometry.lampGap),
        Expanded(
          child: Container(
            key: const ValueKey('base-camp-progress-status-readout'),
            height: _InstrumentGeometry.lcdHeight,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(
              horizontal: _InstrumentGeometry.lcdHorizontalPadding,
              vertical: _InstrumentGeometry.lcdVerticalPadding,
            ),
            decoration: BoxDecoration(
              color: _LcdColors.field(context),
              border: Border.all(color: _LcdColors.border(context)),
              borderRadius: BorderRadius.circular(3),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final value = baseCampProgressDisplayValue(formalValue);
                final base = DefaultTextStyle.of(context).style.merge(
                  const TextStyle(
                    fontFamily: baseCampPixelFontFamily,
                    fontFamilyFallback: [baseCampJapaneseFontFallback],
                    fontSize: maximumFontSize,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    letterSpacing: letterSpacing,
                  ),
                );
                final candidates = value == 'INCOMPLETE'
                    ? const ['INCOMPLETE']
                    : const ['COMPLETE', 'NO DATA'];
                final fontSize = _largestFittingFontSize(
                  candidates,
                  base,
                  constraints,
                );
                assert(
                  _fitsStatusValue(value, base, fontSize, constraints),
                  'Progress status does not fit the fixed card: $value '
                  'at $fontSize in ${constraints.maxWidth}px',
                );
                assert(
                  value != 'INCOMPLETE' || fontSize >= minimumFontSize,
                  'INCOMPLETE requires an unreadable font size: $fontSize',
                );
                return Text(
                  value,
                  key: const ValueKey('base-camp-progress-status-text'),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  textScaler: TextScaler.noScaling,
                  style: base.copyWith(
                    color: _LcdColors.ink(context),
                    fontSize: fontSize,
                  ),
                );
              },
            ),
          ),
        ),
      ],
    ),
  );

  static bool _fitsStatusValue(
    String value,
    TextStyle style,
    double fontSize,
    BoxConstraints constraints,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: style.copyWith(fontSize: fontSize),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
    )..layout();
    return painter.width <= constraints.maxWidth &&
        painter.height <= constraints.maxHeight;
  }

  static double _largestFittingFontSize(
    Iterable<String> values,
    TextStyle style,
    BoxConstraints constraints,
  ) {
    var fontSize = maximumFontSize;
    while (fontSize > minimumFontSize &&
        values.any(
          (value) => !_fitsStatusValue(value, style, fontSize, constraints),
        )) {
      fontSize -= fontSizeStep;
    }
    return fontSize;
  }
}

class _Metric extends StatelessWidget {
  const _Metric(
    this.label,
    this.value, {
    this.singleLine = true,
    this.profile = BaseCampReadoutProfile.statusData,
  });
  final String label;
  final String value;
  final bool singleLine;
  final BaseCampReadoutProfile profile;
  @override
  Widget build(BuildContext context) => _CompactLcdCard(
    key: const ValueKey('base-camp-instrument-panel'),
    padding: const EdgeInsets.symmetric(
      horizontal: _InstrumentGeometry.outerHorizontalPadding + 1,
      vertical: _InstrumentGeometry.outerVerticalPadding + 1,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: _InstrumentGeometry.labelHeight,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: _lcdLabelStyle.copyWith(
                color: _LcdColors.auxiliary(context),
                fontSize: _InstrumentGeometry.labelFontSize,
                height: 1.2,
              ),
            ),
          ),
        ),
        const SizedBox(height: _InstrumentGeometry.labelGap),
        BaseCampResponsiveReadout(
          value: value,
          singleLine: singleLine,
          profile: profile,
        ),
      ],
    ),
  );
}

@visibleForTesting
enum BaseCampReadoutProfile { statusData, sustainment, water }

@visibleForTesting
class BaseCampResponsiveReadout extends StatelessWidget {
  const BaseCampResponsiveReadout({
    super.key,
    required this.value,
    this.singleLine = false,
    this.profile = BaseCampReadoutProfile.statusData,
  });

  static const double statusDataFontSize = 10;
  static const double sustainmentFontSize = 10;
  static const double waterStateFontSize = 7;
  static const double waterNumericFontSize = 10;
  static const double waterUnitFontSize = 7;
  static const double waterSeparatorSpaceFontSize = 3;
  static const double minimumFontSize = 5;
  static const double fontSizeStep = .25;
  static const double letterSpacing = -1;
  static final RegExp _unitPattern = RegExp(r'(kcal|steps|kg|ml|g|h|m)');
  static final RegExp _waterReadoutPattern = RegExp(r'^(.+?)\s+(ml)$');
  static final RegExp _waterRangePattern = RegExp(r'^(\S+)\s+/\s+(\S+)$');

  final String value;
  final bool singleLine;
  final BaseCampReadoutProfile profile;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('base-camp-lcd-readout'),
    height: _InstrumentGeometry.lcdHeight,
    alignment: Alignment.centerLeft,
    padding: const EdgeInsets.symmetric(
      horizontal: _InstrumentGeometry.lcdHorizontalPadding,
      vertical: _InstrumentGeometry.lcdVerticalPadding,
    ),
    decoration: BoxDecoration(
      color: _LcdColors.field(context),
      border: Border.all(color: _LcdColors.border(context)),
      borderRadius: BorderRadius.circular(3),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final pixel = BaseCampConsolePixelScope.active(context);
        final base = DefaultTextStyle.of(context).style.merge(
          TextStyle(
            fontFamily: pixel ? baseCampPixelFontFamily : 'IBMPlexMono',
            fontFamilyFallback: pixel
                ? const [baseCampJapaneseFontFallback]
                : const ['MPlus1Code'],
            fontSize: statusDataFontSize,
            height: 1.25,
            fontWeight: FontWeight.w700,
            letterSpacing: letterSpacing,
          ),
        );
        final scaler = MediaQuery.textScalerOf(context);
        final maximumFontSize = switch (profile) {
          BaseCampReadoutProfile.statusData => statusDataFontSize,
          BaseCampReadoutProfile.sustainment => sustainmentFontSize,
          BaseCampReadoutProfile.water => waterStateFontSize,
        };
        final water = profile == BaseCampReadoutProfile.water
            ? _waterReadoutPattern.firstMatch(value)
            : null;
        if (water != null) {
          return _buildWaterReadout(
            context,
            numericValue: water.group(1)!,
            unit: water.group(2)!,
            base: base,
            constraints: constraints,
          );
        }
        var fontSize = maximumFontSize;
        var wraps = false;
        while (fontSize > minimumFontSize &&
            !_fitsSingleLine(
              value,
              base,
              fontSize,
              constraints,
              scaler,
              profile,
            )) {
          fontSize -= fontSizeStep;
        }
        final fitsSingleLine = _fitsSingleLine(
          value,
          base,
          fontSize,
          constraints,
          scaler,
          profile,
        );
        if (!fitsSingleLine && !singleLine) {
          wraps = true;
          final wrapped = TextPainter(
            text: TextSpan(
              text: value,
              style: base.copyWith(fontSize: minimumFontSize, height: 1.05),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 2,
            textScaler: scaler,
          )..layout(maxWidth: constraints.maxWidth);
          assert(
            !wrapped.didExceedMaxLines,
            'Required LCD value does not fit the fixed terminal card: $value '
            '(${constraints.maxWidth}x${constraints.maxHeight})',
          );
          fontSize = minimumFontSize;
        }
        assert(
          !singleLine || fitsSingleLine,
          'Required single-line LCD value does not fit: $value '
          '(${constraints.maxWidth}x${constraints.maxHeight})',
        );
        final span = _buildReadoutSpan(
          value,
          base.copyWith(
            color: _LcdColors.ink(context),
            fontSize: fontSize,
            height: wraps ? 1.05 : 1.25,
          ),
          fontSize,
          profile,
        );
        return Text.rich(
          span,
          key: const ValueKey('base-camp-lcd-readout-text'),
          maxLines: wraps ? 2 : 1,
          softWrap: wraps,
          overflow: TextOverflow.visible,
          style: span.style,
        );
      },
    ),
  );

  static bool _fitsSingleLine(
    String value,
    TextStyle style,
    double fontSize,
    BoxConstraints constraints,
    TextScaler scaler,
    BaseCampReadoutProfile profile,
  ) {
    final span = _buildReadoutSpan(value, style, fontSize, profile);
    final painter = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      textScaler: scaler,
    )..layout();
    return painter.width <= constraints.maxWidth &&
        painter.height <= constraints.maxHeight;
  }

  static Widget _buildWaterReadout(
    BuildContext context, {
    required String numericValue,
    required String unit,
    required TextStyle base,
    required BoxConstraints constraints,
  }) {
    var fontSize = waterNumericFontSize;
    var span = _buildWaterNumericSpan(numericValue, base, fontSize);
    while (fontSize > minimumFontSize &&
        !_fitsWaterNumericLine(span, constraints.maxWidth)) {
      fontSize -= fontSizeStep;
      span = _buildWaterNumericSpan(numericValue, base, fontSize);
    }
    assert(
      _fitsWaterNumericLine(span, constraints.maxWidth),
      'WATER numeric line does not fit: $numericValue at $fontSize '
      'in ${constraints.maxWidth}px',
    );
    final ink = _LcdColors.ink(context);
    span = _buildWaterNumericSpan(
      numericValue,
      base.copyWith(color: ink),
      fontSize,
    );
    final upperHeight = constraints.maxHeight * 3 / 5;
    final lowerHeight = constraints.maxHeight - upperHeight;
    return Stack(
      key: const ValueKey('base-camp-water-two-line-readout'),
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: upperHeight,
          child: Align(
            key: const ValueKey('base-camp-water-upper-region'),
            alignment: Alignment.topLeft,
            child: Transform.translate(
              offset: const Offset(0, 1),
              child: Text.rich(
                span,
                key: const ValueKey('base-camp-water-numeric-line'),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.visible,
                textScaler: TextScaler.noScaling,
                style: span.style,
              ),
            ),
          ),
        ),
        Positioned(
          top: upperHeight,
          left: 0,
          right: 0,
          height: lowerHeight,
          child: Align(
            key: const ValueKey('base-camp-water-lower-region'),
            alignment: Alignment.centerRight,
            child: Text(
              unit,
              key: const ValueKey('base-camp-water-unit-line'),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              textScaler: TextScaler.noScaling,
              style: base.copyWith(
                color: ink,
                fontSize: waterUnitFontSize,
                height: 1,
              ),
            ),
          ),
        ),
      ],
    );
  }

  static bool _fitsWaterNumericLine(TextSpan span, double availableWidth) {
    final painter = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
    )..layout();
    return painter.width <= availableWidth;
  }

  static TextSpan _buildWaterNumericSpan(
    String value,
    TextStyle style,
    double fontSize,
  ) {
    final numericStyle = style.copyWith(fontSize: fontSize, height: 1);
    final range = _waterRangePattern.firstMatch(value);
    if (range == null) {
      return TextSpan(text: value, style: numericStyle);
    }
    final separatorSpaceStyle = numericStyle.copyWith(
      fontSize: waterSeparatorSpaceFontSize,
    );
    return TextSpan(
      style: numericStyle,
      children: [
        TextSpan(text: range.group(1)),
        TextSpan(text: ' ', style: separatorSpaceStyle),
        const TextSpan(text: '/'),
        TextSpan(text: ' ', style: separatorSpaceStyle),
        TextSpan(text: range.group(2)),
      ],
    );
  }

  static TextSpan _buildReadoutSpan(
    String value,
    TextStyle style,
    double fontSize,
    BaseCampReadoutProfile profile,
  ) {
    final unitFontSize = profile == BaseCampReadoutProfile.water
        ? waterUnitFontSize
        : fontSize - 2;
    final children = <InlineSpan>[];
    var start = 0;
    for (final match in _unitPattern.allMatches(value)) {
      if (match.start > start) {
        children.add(TextSpan(text: value.substring(start, match.start)));
      }
      children.add(
        TextSpan(
          text: match.group(0),
          style: style.copyWith(fontSize: unitFontSize),
        ),
      );
      start = match.end;
    }
    if (start < value.length) {
      children.add(TextSpan(text: value.substring(start)));
    }
    return TextSpan(
      style: style.copyWith(fontSize: fontSize),
      children: children,
    );
  }
}

abstract final class _InstrumentGeometry {
  static const panelHeight = 53.0;
  static const lcdHeight = 25.0;
  static const gap = 6.0;
  static const gridHeight = panelHeight * 2 + gap;
  static const outerHorizontalPadding = 4.0;
  static const outerVerticalPadding = 4.0;
  static const labelHeight = 14.0;
  static const labelFontSize = 9.0;
  static const labelGap = 3.0;
  static const lcdHorizontalPadding = 1.0;
  static const lcdVerticalPadding = 2.0;
  static const lampGap = 5.0;
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({
    required this.index,
    required this.count,
    required this.onSelected,
  });
  final int index;
  final int count;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var item = 0; item < count; item++) ...[
        if (item > 0) const SizedBox(width: 8),
        Semantics(
          button: true,
          selected: index == item,
          label: const [
            'OPERATION PROGRESS',
            'STATUS DATA',
            'SUSTAINMENT',
            'COMMAND / SCHEDULE',
          ][item],
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelected(item),
            child: AnimatedContainer(
              key: ValueKey('base-camp-page-indicator-$item'),
              duration: const Duration(milliseconds: 180),
              height: 5,
              width: index == item ? 20 : 8,
              decoration: BoxDecoration(
                color: index == item
                    ? const Color(0xffc7d6a0)
                    : const Color(0xff65705a).withValues(alpha: .65),
                borderRadius: BorderRadius.circular(2.5),
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

class _TerminalPanel extends StatelessWidget {
  const _TerminalPanel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xff161b12),
      border: Border.all(color: const Color(0xff62644d)),
      borderRadius: BorderRadius.circular(7),
      boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 3)],
    ),
    child: child,
  );
}

class _TerminalChassisPainter extends CustomPainter {
  const _TerminalChassisPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final seam = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xff5f624a);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(4, 4) & Size(size.width - 8, size.height - 8),
        const Radius.circular(10),
      ),
      seam,
    );
    final fastener = Paint()..color = const Color(0xffa9a083);
    for (final point in [
      const Offset(10, 10),
      Offset(size.width - 10, 10),
      Offset(10, size.height - 10),
      Offset(size.width - 10, size.height - 10),
    ]) {
      canvas.drawCircle(point, 1.5, fastener);
    }
  }

  @override
  bool shouldRepaint(covariant _TerminalChassisPainter oldDelegate) => false;
}

class _TerminalSnapshot {
  const _TerminalSnapshot({
    required this.date,
    required this.command,
    required this.plan,
    required this.targets,
    required this.briefRecorded,
    required this.debriefRecorded,
  });
  const _TerminalSnapshot.unavailable()
    : date = '',
      command = null,
      plan = null,
      targets = null,
      briefRecorded = false,
      debriefRecorded = false;
  final String date;
  final DailyCommandReadModel? command;
  final DashboardPlanInformation? plan;
  final DynamicDailyTargetResult? targets;
  final bool briefRecorded;
  final bool debriefRecorded;
}

List<double> _progressLampValues(
  _TerminalSnapshot snapshot,
  FoodSummary? food,
  TrainingSummary? training,
) => [
  _completionLamp(snapshot.command?.statusCompletion),
  _completionLamp(
    snapshot.command?.foodCompletion,
    partial: ((food?.mealCount ?? 0).clamp(1, 2)) / 3,
  ),
  _completionLamp(snapshot.command?.activityCompletion),
  snapshot.briefRecorded ? 1 : 0,
  snapshot.debriefRecorded ? 1 : 0,
  training?.completed == true ? 1 : 0,
];

double _completionLamp(
  DailyCommandCompletionItem? item, {
  double partial = .5,
}) => switch (item?.state) {
  DailyCommandModuleState.recorded => 1,
  DailyCommandModuleState.invalid => partial,
  _ => 0,
};

enum _TerminalPage { progress, morning, sustainment, command }

const _lcdLabelStyle = TextStyle(
  color: _LcdPalette.mid,
  fontSize: 9,
  fontWeight: FontWeight.w700,
  letterSpacing: .7,
);

TextStyle _commandLcdLabelStyle(BuildContext context) =>
    _lcdLabelStyle.copyWith(color: _LcdColors.auxiliary(context));

class _BaseCampLcdMode extends InheritedWidget {
  const _BaseCampLcdMode({required this.negative, required super.child});
  final bool negative;

  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_BaseCampLcdMode>()
          ?.negative ??
      false;

  @override
  bool updateShouldNotify(_BaseCampLcdMode oldWidget) =>
      oldWidget.negative != negative;
}

abstract final class _LcdColors {
  static const normalField = Color(0xff93a485);
  static const inverseField = Color(0xff142317);
  static const normalInk = Color(0xff273a23);
  static const inverseInk = Color(0xffc0dba9);

  static bool _negative(BuildContext context) => _BaseCampLcdMode.of(context);
  static Color panel(BuildContext context) =>
      _negative(context) ? const Color(0xff243324) : const Color(0xffb0bc9e);
  static Color border(BuildContext context) =>
      _negative(context) ? const Color(0xff35442d) : const Color(0xff78896c);
  static Color field(BuildContext context) =>
      _negative(context) ? inverseField : normalField;
  static Color ink(BuildContext context) =>
      _negative(context) ? inverseInk : normalInk;
  static Color auxiliary(BuildContext context) =>
      _negative(context) ? const Color(0xff94ac82) : const Color(0xff46583c);
  static Color grid(BuildContext context) =>
      _negative(context) ? const Color(0xffa9c78e) : const Color(0xff37492d);
}

abstract final class _LcdPalette {
  static const darkest = Color(0xff273326);
  static const mid = Color(0xff8d9d79);
  static const light = Color(0xffaeb894);
}

Color _statusColor(OperationStatus? status) => switch (status) {
  OperationStatus.green => const Color(0xffa7d84c),
  OperationStatus.yellow => const Color(0xffffc857),
  OperationStatus.red => const Color(0xffff6b6b),
  OperationStatus.black => const Color(0xff8d9091),
  null => const Color(0xffa9a083),
};
String _weightText(MorningFact? fact) =>
    fact?.weight == null ? 'NO DATA' : '${fact!.weight!.toStringAsFixed(1)} kg';
String _sleepText(MorningFact? fact) {
  final value = fact?.sleepDuration;
  return value == null
      ? 'NO DATA'
      : '${value.inHours}h ${(value.inMinutes % 60).toString().padLeft(2, '0')}m';
}

String _kcalText(double? value) =>
    value == null ? 'NOT CALCULATED' : '${value.toStringAsFixed(0)} kcal';

@visibleForTesting
String baseCampExerciseDisplayText(double? value) =>
    value == null ? 'NO DATA' : _kcalText(value);

String _rangeText(
  double? current,
  DynamicRangeTarget? target, {
  String suffix = ' kcal',
}) {
  if (current == null) return 'NO DATA';
  final targetValue = DynamicDailyTargetPresentation.caloriesTargetKcal(target);
  final shown = current.toStringAsFixed(
    current == current.roundToDouble() ? 0 : 1,
  );
  return targetValue == null ? '$shown$suffix' : '$shown / $targetValue$suffix';
}

String _waterText(FoodSummary? food, DynamicDailyTargetResult? targets) {
  if (food?.waterRecorded != true) return 'NO DATA';
  final target = DynamicDailyTargetPresentation.waterTargetMl(targets?.water);
  return target == null
      ? '${food!.hydrationMl.toStringAsFixed(0)} ml'
      : '${food!.hydrationMl.toStringAsFixed(0)} / $target ml';
}
