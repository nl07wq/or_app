import 'package:flutter/material.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/core/services/touch_ripple_audio.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/widgets/presentation_capabilities.dart';

import '../../../core/widgets/operation_app_bar.dart';

import '../../../core/navigation/app_routes.dart';
import '../../../core/services/device_settings_controller.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/engine/activity_summary.dart';
import '../../../core/engine/food_summary.dart';
import '../../../core/engine/training_summary.dart';
import '../../../core/models/operation_calendar_period.dart';
import '../../../core/widgets/operation_button.dart';
import '../../../core/widgets/dashboard_glass_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../activity/models/activity_summary_state.dart';
import '../../dashboard/widgets/daily_log_card.dart';
import '../../food/models/food_summary_state.dart';
import '../../morning/models/morning_fact_state.dart';
import '../../morning/models/morning_fact.dart';
import '../../operation_date/models/operation_local_date.dart';
import '../../operation_date/models/operation_state.dart';
import '../../operation_date/services/daily_finalize_coordinator_factory.dart';
import '../../operation_date/services/operation_date_service.dart';
import '../../operation_date/state/finalize_date_transition.dart';
import '../../operation_date/widgets/operation_date_nixie_display.dart';
import '../../operation_date/widgets/operation_date_presentation_switcher.dart';
import '../../repositories/app_repository_container.dart';
import '../../training/models/training_summary_state.dart';
import '../services/daily_estimated_total_burn_service.dart';
import '../models/daily_command_read_model.dart';
import '../core/daily_assessment_rule_engine.dart';
import '../models/daily_assessment.dart';
import '../services/daily_assessment_fact_loader.dart';
import '../services/daily_command_read_model_builder.dart';
import '../widgets/daily_assessment_card.dart';
import '../widgets/data_center_page.dart';
import '../widgets/brief_debrief_page.dart';
import '../widgets/command_center_hud_sign.dart';
import '../widgets/command_center_ambient_processing.dart';
import '../widgets/semantic_help_popover.dart';
import '../../report_sync/models/morning_brief_state.dart';
import '../../report_sync/models/daily_debrief_record.dart';
import '../../report_sync/models/daily_debrief_state.dart';
import '../../periodic_report/models/periodic_report.dart';
import '../../periodic_report/pages/periodic_report_page.dart';
import '../../themes/base_camp/base_camp_facility_entry_page.dart';
import '../../themes/base_camp/base_camp_presentation.dart';
import '../../themes/base_camp/base_camp_retro_terminal.dart';

@visibleForTesting
List<PeriodicReportType> periodicReportTypesForFinalizedDate(DateTime date) => [
  if (date.weekday == DateTime.sunday) PeriodicReportType.weekly,
  if (date.day == DateTime(date.year, date.month + 1, 0).day)
    PeriodicReportType.monthly,
  if (date.month == DateTime.december && date.day == 31)
    PeriodicReportType.yearly,
];

@visibleForTesting
Future<List<PeriodicReportType>> pendingPeriodicReportTypesForFinalizedDate(
  DateTime date,
  Future<bool> Function(String periodId) reportExists,
) async {
  final pending = <PeriodicReportType>[];
  for (final type in periodicReportTypesForFinalizedDate(date)) {
    final period = switch (type) {
      PeriodicReportType.weekly => OperationCalendarPeriod.week(date),
      PeriodicReportType.monthly => OperationCalendarPeriod.month(date),
      PeriodicReportType.yearly => OperationCalendarPeriod.year(date),
    };
    if (!await reportExists(period.id)) pending.add(type);
  }
  return pending;
}

@visibleForTesting
Future<void> runPeriodicReportWorkflowForFinalizedDate({
  required DateTime finalizedDate,
  required Future<bool> Function(PeriodicReportType type) openReport,
}) async {
  // The report workspace resolves both states: it displays an existing record
  // directly or opens the formal creation/import flow when it is missing.
  // Skipping an existing period here used to suppress the required Sunday
  // navigation entirely.
  for (final type in periodicReportTypesForFinalizedDate(finalizedDate)) {
    if (!await openReport(type)) return;
  }
}

String cycleStateHelp(DailyCommandCycleState state) => switch (state) {
  DailyCommandCycleState.standby =>
    '有効なSTATUSがまだありません。STATUSが確定すると当日の運用を開始します。',
  DailyCommandCycleState.active => '当日の記録を進めています。必要な日次項目が揃うと日次確定準備へ進みます。',
  DailyCommandCycleState.reviewReady =>
    '必要な日次項目が揃いました。DAILY DEBRIEFを作成して日次確定へ進めます。',
  DailyCommandCycleState.awaitingDebrief =>
    'DAILY DEBRIEFの作成または更新が必要です。内容が最新になるとFINALIZEできます。',
  DailyCommandCycleState.finalizeReady =>
    'DAILY DEBRIEFは最新です。FINALIZE DAYで当日の記録を確定できます。',
  DailyCommandCycleState.finalizing =>
    '日次確認とDAILY AGGREGATEを作成・保存しています。完了するとDAILY DEBRIEF待ちへ進みます。',
  DailyCommandCycleState.recoveryRequired =>
    '日次確定のバックアップまたは日付更新の復旧が必要です。復旧完了後に通常運用へ戻ります。',
};

enum CommandCenterSection {
  periodicReport,
  briefDebrief,
  dailyCommand,
  dataCenter,
}

class CommandCenterPage extends StatefulWidget {
  const CommandCenterPage({
    super.key,
    this.initialSection = CommandCenterSection.dailyCommand,
    this.initialBriefDebriefTab,
    this.showBaseCampEntry = true,
  });

  final CommandCenterSection initialSection;
  final BriefDebriefTab? initialBriefDebriefTab;
  final bool showBaseCampEntry;

  @override
  State<CommandCenterPage> createState() => _CommandCenterPageState();
}

class _CommandCenterPageState extends State<CommandCenterPage> {
  late final PageController _pageController;
  late final ScrollController _tabScrollController;
  late int _currentPage;
  var _refreshToken = 0;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialSection.index;
    _pageController = PageController(initialPage: _currentPage);
    _tabScrollController = ScrollController(
      initialScrollOffset: _WorkspaceHeader.initialPriorityOffset,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    _tabScrollController.dispose();
    super.dispose();
  }

  void _selectPage(int page) {
    if (_currentPage == page) return;
    if (page == CommandCenterSection.dailyCommand.index ||
        page == CommandCenterSection.dataCenter.index) {
      GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
    }
    setState(() => _currentPage = page);
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  void _refresh() => setState(() => _refreshToken++);

  @override
  Widget build(BuildContext context) {
    if (widget.showBaseCampEntry &&
        BaseCampPresentation.maybeOf(context)?.screen ==
            BaseCampScreen.commandCenter) {
      return _buildBaseCampEntry(context);
    }
    final route = ModalRoute.of(context);
    final canPop = route?.canPop ?? Navigator.of(context).canPop();
    final isBaseCamp = BaseCampPresentation.isActive(context);
    final classic = PresentationCapabilities.staticAppBarOf(context);
    return BaseCampRetroTerminalScreen(
      screenKey: 'command-center',
      child: Scaffold(
        appBar: operationAppBar(
          context,
          automaticallyImplyLeading: false,
          toolbarHeight: CommandCenterHudSign.height + 4,
          titleSpacing: 8,
          leading: classic && canPop
              ? const ClassicBackButton()
              : isBaseCamp && canPop
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.of(context).maybePop(),
                )
              : null,
          title: isBaseCamp || classic
              ? const Text('COMMAND CENTER')
              : CommandCenterHudSign(
                  canPop: canPop,
                  onBack: canPop
                      ? () => Navigator.of(context).maybePop()
                      : null,
                ),
        ),
        body: Stack(
          key: const ValueKey('command-center-presentation-stack'),
          children: [
            if (!isBaseCamp && PresentationCapabilities.decorationsOf(context))
              ValueListenableBuilder<DeviceSettings>(
                valueListenable: DeviceSettingsController.instance,
                builder: (context, settings, _) => Positioned.fill(
                  child: CommandCenterAmbientProcessing(
                    enabled: settings.ambientProcessingEnabled,
                    midRearDensity: settings.commandCenterMidRearDensity,
                  ),
                ),
              ),
            Column(
              children: [
                _WorkspaceHeader(
                  currentPage: _currentPage,
                  onSelectPage: _selectPage,
                  scrollController: _tabScrollController,
                ),
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: (page) =>
                        setState(() => _currentPage = page),
                    children: [
                      const PeriodicReportWorkspace(),
                      BriefDebriefPage(
                        initialTab: widget.initialBriefDebriefTab,
                      ),
                      _DailyCommandPage(
                        refreshToken: _refreshToken,
                        onRefresh: _refresh,
                      ),
                      const DataCenterPage(),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBaseCampEntry(BuildContext context) => BaseCampFacilityEntryPage(
    title: 'COMMAND CENTER',
    imageAsset: baseCampCommandCenterEntryAsset,
    actions: [
      BaseCampFacilityEntryAction(
        description: '当日の作戦状況を確認し、日次運用を進めます。',
        child: OperationButton(
          icon: Icons.radar_outlined,
          text: 'DAILY COMMAND',
          frostedGradient: true,
          onPressed: () =>
              _openBaseCampSection(context, CommandCenterSection.dailyCommand),
        ),
      ),
      BaseCampFacilityEntryAction(
        description: 'DAILY BRIEFとDEBRIEFを作成・確認します。',
        child: OperationButton(
          icon: Icons.fact_check_outlined,
          text: 'BRIEF / DEBRIEF',
          frostedGradient: true,
          onPressed: () =>
              _openBaseCampSection(context, CommandCenterSection.briefDebrief),
        ),
      ),
      BaseCampFacilityEntryAction(
        description: '週次・月次・年次の作戦レポートを作成・確認します。',
        child: OperationButton(
          icon: Icons.assessment_outlined,
          text: 'PERIODIC REPORT',
          frostedGradient: true,
          onPressed: () => _openBaseCampSection(
            context,
            CommandCenterSection.periodicReport,
          ),
        ),
      ),
      BaseCampFacilityEntryAction(
        description: '保存済みの各種履歴と集約データを参照します。',
        child: OperationButton(
          icon: Icons.storage_outlined,
          text: 'DATA CENTER',
          frostedGradient: true,
          onPressed: () =>
              _openBaseCampSection(context, CommandCenterSection.dataCenter),
        ),
      ),
    ],
  );

  void _openBaseCampSection(
    BuildContext context,
    CommandCenterSection section,
  ) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => BaseCampScreenEntry(
          screen: BaseCampScreen.commandCenter,
          child: CommandCenterPage(
            initialSection: section,
            initialBriefDebriefTab: widget.initialBriefDebriefTab,
            showBaseCampEntry: false,
          ),
        ),
      ),
    );
  }
}

class _DailyCommandPage extends StatefulWidget {
  const _DailyCommandPage({
    required this.refreshToken,
    required this.onRefresh,
  });

  final int refreshToken;
  final VoidCallback onRefresh;

  @override
  State<_DailyCommandPage> createState() => _DailyCommandPageState();
}

class _DailyCommandPresentation {
  const _DailyCommandPresentation({
    required this.result,
    required this.morningFact,
    required this.foodSummary,
    required this.activitySummary,
    required this.trainingSummary,
  });

  final ({DailyCommandReadModel model, DailyAssessment assessment}) result;
  final MorningFact? morningFact;
  final FoodSummary? foodSummary;
  final ActivitySummary activitySummary;
  final TrainingSummary? trainingSummary;
}

class _DailyCommandPageState extends State<_DailyCommandPage> {
  late final Future<OperationLocalDate> _operationDateFuture =
      const OperationDateService().current();
  late Future<({DailyCommandReadModel model, DailyAssessment assessment})>
  _modelFuture = _loadModel();
  _DailyCommandPresentation? _visiblePresentation;
  var _freezeFinalizeViewport = false;
  late final List<Listenable> _modelSources = [
    morningFactNotifier,
    foodSummaryNotifier,
    trainingSummaryNotifier,
    activitySummaryNotifier,
    morningBriefRevisionNotifier,
  ];
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    for (final source in _modelSources) {
      source.addListener(_reloadModel);
    }
    dailyDebriefRevisionNotifier.addListener(_reloadForDailyDebriefChange);
  }

  @override
  void didUpdateWidget(covariant _DailyCommandPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _modelFuture = _loadModel();
    }
  }

  @override
  void dispose() {
    for (final source in _modelSources) {
      source.removeListener(_reloadModel);
    }
    dailyDebriefRevisionNotifier.removeListener(_reloadForDailyDebriefChange);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<
        ({DailyCommandReadModel model, DailyAssessment assessment})
      >(
        future: _modelFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done &&
              (snapshot.hasError || !snapshot.hasData)) {
            return _ErrorContent(onRetry: widget.onRefresh);
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          // DailyStateRestore refreshes these facts after FINALIZE. Keep the
          // existing ListView mounted while that replacement future resolves:
          // the Backup modal can then close over the same operating viewport
          // instead of exposing a loading frame followed by PageStorage's
          // scroll restoration.
          final loadedPresentation = _DailyCommandPresentation(
            result: snapshot.requireData,
            morningFact: morningFactNotifier.value,
            foodSummary: foodSummaryNotifier.value,
            activitySummary: activitySummaryNotifier.value,
            trainingSummary: trainingSummaryNotifier.value,
          );
          if (!_freezeFinalizeViewport) {
            _visiblePresentation = loadedPresentation;
          }
          final presentation = _freezeFinalizeViewport
              ? _visiblePresentation ?? loadedPresentation
              : loadedPresentation;
          return _DailyCommandContent(
            model: presentation.result.model,
            assessment: presentation.result.assessment,
            operationDateFuture: _operationDateFuture,
            scrollController: _scrollController,
            morningFact: presentation.morningFact,
            foodSummary: presentation.foodSummary,
            activitySummary: presentation.activitySummary,
            trainingSummary: presentation.trainingSummary,
            onFinalizeStarted: _freezeViewportForFinalize,
            onFinalizePresentationReleased: _releaseFinalizeViewport,
            onReviewCompleted: _handoffFinalizeDateTransition,
          );
        },
      );

  void _reloadModel() {
    if (!mounted || !AppRepositoryRegistry.hasContainer) return;
    setState(() {
      _modelFuture = _loadModel();
    });
  }

  void _reloadForDailyDebriefChange() {
    final currentOperationDate =
        _visiblePresentation?.result.model.operationDate;
    if (currentOperationDate != null &&
        currentOperationDate !=
            dailyDebriefRevisionNotifier.value.operationDate) {
      return;
    }
    _reloadModel();
  }

  void _freezeViewportForFinalize() {
    if (!mounted || _freezeFinalizeViewport) return;
    setState(() => _freezeFinalizeViewport = true);
  }

  void _releaseFinalizeViewport() {
    if (!mounted || !_freezeFinalizeViewport) return;
    setState(() => _freezeFinalizeViewport = false);
  }

  Future<({DailyCommandReadModel model, DailyAssessment assessment})>
  _loadModel() async {
    final state = await AppRepositoryRegistry.container.operationState
        .requireCurrent();
    final morningBrief = await AppRepositoryRegistry.container.morningBriefs
        .readByLocalDate(state.operationDate.value);
    final status = morningFactNotifier.value;
    final repositories = AppRepositoryRegistry.container;
    final expenditure = await DailyEstimatedTotalBurnService(
      statusRepository: repositories.status,
      trainingRepository: repositories.training,
    ).calculate(state.operationDate.value);
    final dailyDebriefFinalizeReady = await _dailyDebriefFinalizeReady(state);
    final model = DailyCommandReadModelBuilder.build(
      operationState: state,
      status: status,
      food: foodSummaryNotifier.value,
      training: trainingSummaryNotifier.value,
      activity: activitySummaryNotifier.value,
      morningBrief: morningBrief,
      estimatedTotalBurnKcal: expenditure,
      dailyDebriefFinalizeReady: dailyDebriefFinalizeReady,
    );
    final facts = await DailyAssessmentFactLoader(
      AppRepositoryRegistry.container,
    ).load(state, expenditure: (value: expenditure));
    return (
      model: model,
      assessment: const DailyAssessmentRuleEngine().evaluate(facts),
    );
  }

  Future<bool> _dailyDebriefFinalizeReady(OperationState state) async {
    if (state.phase != OperationPhase.awaitingDebrief) return false;
    final container = AppRepositoryRegistry.container;
    final debrief = await container.dailyDebriefs.readByLocalDate(
      state.operationDate.value,
    );
    if (debrief == null ||
        await container.dailyDebriefSources.projectLifecycle(debrief) !=
            DailyDebriefLifecycleStatus.active) {
      return false;
    }
    try {
      await DailyFinalizeCoordinatorFactory.production()
          .validateCurrentSourceSnapshot(state);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _handoffFinalizeDateTransition(
    OperationLocalDate previousOperationDate,
  ) async {
    final nextOperationDate = await const OperationDateService().current();
    if (!mounted) return;
    FinalizeDateTransitionStore.publish(
      FinalizeDateTransition(
        fromDate: previousOperationDate,
        toDate: nextOperationDate,
      ),
    );
    Navigator.of(
      context,
    ).pushNamedAndRemoveUntil(AppRoutes.finalizedDashboard, (_) => false);
  }
}

class _DailyCommandContent extends StatelessWidget {
  const _DailyCommandContent({
    required this.model,
    required this.assessment,
    required this.operationDateFuture,
    required this.scrollController,
    required this.morningFact,
    required this.foodSummary,
    required this.activitySummary,
    required this.trainingSummary,
    required this.onFinalizeStarted,
    required this.onFinalizePresentationReleased,
    required this.onReviewCompleted,
  });

  final DailyCommandReadModel model;
  final DailyAssessment assessment;
  final Future<OperationLocalDate> operationDateFuture;
  final ScrollController scrollController;
  final MorningFact? morningFact;
  final FoodSummary? foodSummary;
  final ActivitySummary activitySummary;
  final TrainingSummary? trainingSummary;
  final VoidCallback onFinalizeStarted;
  final VoidCallback onFinalizePresentationReleased;
  final DailyLogReviewCompleted onReviewCompleted;

  @override
  Widget build(BuildContext context) {
    return ListView(
      // FINALIZE refreshes daily summaries while the Backup dialog is open.
      // Keep the operator's current Daily Log viewport when that refresh
      // temporarily replaces this ListView, until Dashboard takes over.
      key: const PageStorageKey('daily-command-list'),
      controller: scrollController,
      padding: AppSpacing.cardPadding,
      children: [
        const SectionHeader(
          icon: Icons.radar_outlined,
          title: 'CURRENT OPERATION',
        ),
        AppSpacing.gapSM,
        _CurrentOperationCard(
          operationDateFuture: operationDateFuture,
          cycleState: model.cycleState,
        ),
        AppSpacing.gapXL,
        DailyLogSection(
          morningFact: morningFact,
          foodSummary: foodSummary,
          activitySummary: activitySummary,
          trainingSummary: trainingSummary,
          estimatedTotalBurn: model.estimatedTotalBurnKcal,
          onFinalizeStarted: onFinalizeStarted,
          onFinalizePresentationReleased: onFinalizePresentationReleased,
          onReviewCompleted: onReviewCompleted,
        ),
        AppSpacing.gapXL,
        const SectionHeader(
          icon: Icons.assessment_outlined,
          title: 'DAILY ASSESSMENT',
        ),
        AppSpacing.gapSM,
        DailyAssessmentView(assessment: assessment),
        AppSpacing.gapLG,
      ],
    );
  }
}

class _CurrentOperationCard extends StatelessWidget {
  _CurrentOperationCard({
    required this.operationDateFuture,
    required this.cycleState,
  }) : _visibleAnchorKey = GlobalKey();

  final Future<OperationLocalDate> operationDateFuture;
  final DailyCommandCycleState cycleState;
  final GlobalKey _visibleAnchorKey;

  static const _datePresentationNaturalWidth =
      OperationDateNixieDisplay.dateTileWidth * 3 +
      OperationDateNixieDisplay.tileGap * 2;
  static const _datePresentationWidth = _datePresentationNaturalWidth * 1.2;
  static const _dateTileWidth = OperationDateNixieDisplay.dateTileWidth * 1.2;
  static const _dateTileGap = OperationDateNixieDisplay.tileGap * 1.2;
  static const _datePresentationHeight = 36.0;

  @override
  Widget build(BuildContext context) => DashboardGlassCard(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 280;
        // Keep the narrow fit while balancing the wider date presentation
        // against CYCLE STATE at standard and wide widths.
        final groupGap = narrow ? AppSpacing.sm : 16.32;
        final dateGroupWidth = narrow
            ? 168.0
            : constraints.maxWidth < 600
            ? 180.0
            : 220.0;
        final cycleGroupWidth = narrow ? 104.0 : 120.0;
        final dateGroup = Column(
          key: const ValueKey('current-operation-card-content'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              key: const ValueKey('current-operation-date-group'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Symbols.calendar_today,
                        key: const ValueKey(
                          'current-operation-date-heading-icon',
                        ),
                        size: 18,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        'OPERATION DATE',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapSM,
                SizedBox(
                  key: const ValueKey('current-operation-date-bounds'),
                  width: _datePresentationWidth,
                  height: _datePresentationHeight,
                  child: _BaseCampInstrumentFrame(
                    child: OperationDatePresentationSwitcher(
                      operationDateFuture: operationDateFuture,
                      transitionToken: 0,
                      finalizeTransition: null,
                      contentMode:
                          OperationDatePresentationContentMode.dateOnly,
                      dateTileWidth: _dateTileWidth,
                      dateTileGap: _dateTileGap,
                      dateVerticalPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
        final cycleGroup = Column(
          key: const ValueKey('current-operation-cycle-group'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Symbols.page_info,
                    key: const ValueKey('current-operation-cycle-heading-icon'),
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'CYCLE STATE',
                    maxLines: 1,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ],
              ),
            ),
            AppSpacing.gapXS,
            _BaseCampCycleLcd(
              child: SemanticHelpPopover(
                id: 'cycle-${cycleState.name}',
                title: cycleStateShortLabelFor(cycleState),
                description: cycleStateHelp(cycleState),
                visibleAnchorKey: _visibleAnchorKey,
                child: Semantics(
                  button: true,
                  label: 'CYCLE STATE ${cycleStateShortLabelFor(cycleState)}',
                  child: FittedBox(
                    key: const ValueKey('current-operation-cycle-value'),
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        KeyedSubtree(
                          key: _visibleAnchorKey,
                          child: Icon(
                            cycleStateIconFor(cycleState),
                            key: const ValueKey('current-operation-cycle-icon'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          cycleStateShortLabelFor(cycleState),
                          key: const ValueKey('current-operation-cycle-label'),
                          maxLines: 1,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            key: const ValueKey('current-operation-date-cycle-row'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Keep the date's three 42px tiles as the stable left column in
              // both FLIP and date-only NIXIE modes. The cycle group owns the
              // remaining width and can compact its internal labels if needed.
              SizedBox(width: dateGroupWidth, child: dateGroup),
              SizedBox(width: groupGap),
              SizedBox(width: cycleGroupWidth, child: cycleGroup),
            ],
          ),
        );
      },
    ),
  );
}

class _ErrorContent extends StatelessWidget {
  const _ErrorContent({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: DashboardGlassCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Current Operationを読み込めませんでした。'),
          AppSpacing.gapMD,
          OperationButton(
            icon: Icons.refresh,
            text: 'RETRY',
            onPressed: onRetry,
          ),
        ],
      ),
    ),
  );
}

class _WorkspaceHeader extends StatefulWidget {
  const _WorkspaceHeader({
    required this.currentPage,
    required this.onSelectPage,
    required this.scrollController,
  });

  static const initialPriorityOffset = 132.0;
  static const _periodicTabWidth = 150.0;
  static const _priorityTabWidth = 110.0;
  static const _dataCenterTabWidth = 100.0;

  final int currentPage;
  final ValueChanged<int> onSelectPage;

  final ScrollController scrollController;

  @override
  State<_WorkspaceHeader> createState() => _WorkspaceHeaderState();
}

class _WorkspaceHeaderState extends State<_WorkspaceHeader> {
  @override
  void initState() {
    super.initState();
    if (widget.currentPage != CommandCenterSection.dailyCommand.index) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _ensureCurrentTabVisible(),
      );
    }
  }

  @override
  void didUpdateWidget(covariant _WorkspaceHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentPage != widget.currentPage) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _ensureCurrentTabVisible(),
      );
    }
  }

  void _ensureCurrentTabVisible() {
    if (!mounted || !widget.scrollController.hasClients) return;
    final position = widget.scrollController.position;
    final section = CommandCenterSection.values[widget.currentPage];
    final target = switch (section) {
      CommandCenterSection.periodicReport ||
      CommandCenterSection.briefDebrief => position.minScrollExtent,
      CommandCenterSection.dailyCommand ||
      CommandCenterSection.dataCenter => position.maxScrollExtent,
    };
    if ((position.pixels - target).abs() < 0.5) return;
    widget.scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    const labels = [
      'PERIODIC REPORT',
      'BRIEF / DEBRIEF',
      'DAILY COMMAND',
      'DATA CENTER',
    ];
    return SingleChildScrollView(
      key: const ValueKey('command-center-tab-scroll'),
      controller: widget.scrollController,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: List.generate(
          labels.length,
          (index) => SizedBox(
            width: index == CommandCenterSection.periodicReport.index
                ? _WorkspaceHeader._periodicTabWidth
                : index == CommandCenterSection.dataCenter.index
                ? _WorkspaceHeader._dataCenterTabWidth
                : _WorkspaceHeader._priorityTabWidth,
            height: 48,
            child: AnimatedContainer(
              key: ValueKey('command-center-tab-$index'),
              duration: const Duration(milliseconds: 160),
              decoration: BoxDecoration(
                color: BaseCampTerminalPaletteScope.maybeOf(context) == null
                    ? null
                    : index == widget.currentPage
                    ? BaseCampTerminalPaletteScope.of(context).background
                    : BaseCampTerminalPalette.housing,
                border: Border(
                  top: BorderSide(
                    color: BaseCampTerminalPaletteScope.maybeOf(context) == null
                        ? Colors.transparent
                        : BaseCampTerminalPalette.housingEdge,
                  ),
                  left: BorderSide(
                    color: BaseCampTerminalPaletteScope.maybeOf(context) == null
                        ? Colors.transparent
                        : BaseCampTerminalPalette.housingEdge,
                  ),
                  right: BorderSide(
                    color: BaseCampTerminalPaletteScope.maybeOf(context) == null
                        ? Colors.transparent
                        : BaseCampTerminalPalette.housingEdge,
                  ),
                  bottom: BorderSide(
                    color: index == widget.currentPage
                        ? Theme.of(context).colorScheme.primary
                        : BaseCampTerminalPaletteScope.maybeOf(context) == null
                        ? Colors.transparent
                        : BaseCampTerminalPalette.housingEdge,
                    width: 3,
                  ),
                ),
              ),
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  foregroundColor:
                      BaseCampTerminalPaletteScope.maybeOf(context) == null
                      ? null
                      : index == widget.currentPage
                      ? BaseCampTerminalPaletteScope.of(context).primaryText
                      : BaseCampTerminalPalette.housingForeground,
                ),
                onPressed: () {
                  if ((index == CommandCenterSection.periodicReport.index ||
                          index == CommandCenterSection.briefDebrief.index) &&
                      widget.currentPage != index) {
                    GlobalTouchRipple.previewFeedback(
                      TouchFeedbackSound.pageFlip,
                    );
                  }
                  widget.onSelectPage(index);
                },
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    labels[index],
                    maxLines: 1,
                    style: TextStyle(
                      fontWeight: index == widget.currentPage
                          ? FontWeight.bold
                          : null,
                    ),
                  ),
                ),
              ).actionableFeedback(role: ActionableFeedbackRole.silent),
            ),
          ),
        ),
      ),
    );
  }
}

class _BaseCampInstrumentFrame extends StatelessWidget {
  const _BaseCampInstrumentFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (BaseCampTerminalPaletteScope.maybeOf(context) == null) return child;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border.all(color: BaseCampTerminalPalette.housingEdge),
        borderRadius: BorderRadius.circular(5),
      ),
      child: child,
    );
  }
}

class _BaseCampCycleLcd extends StatelessWidget {
  const _BaseCampCycleLcd({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = BaseCampTerminalPaletteScope.maybeOf(context);
    if (palette == null) return child;
    final surface = palette.negative
        ? palette.background
        : BaseCampInstrumentLcd.lightSurface;
    final grid = BaseCampInstrumentLcd.secondaryFor(context);
    return SizedBox(
      key: const ValueKey('current-operation-cycle-lcd'),
      width: double.infinity,
      height: 36,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: surface,
          border: Border.all(
            color: palette.negative
                ? palette.primaryText
                : BaseCampInstrumentLcd.lightOuterBorder,
          ),
          borderRadius: BorderRadius.circular(3),
        ),
        child: CustomPaint(
          foregroundPainter: BaseCampInstrumentGridPainter(color: grid),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            child: Align(alignment: Alignment.centerLeft, child: child),
          ),
        ),
      ),
    );
  }
}

String cycleStateShortLabelFor(DailyCommandCycleState state) => switch (state) {
  DailyCommandCycleState.standby => 'IDLE',
  DailyCommandCycleState.active => 'RUN',
  DailyCommandCycleState.reviewReady => 'PASS',
  DailyCommandCycleState.awaitingDebrief => 'WAIT',
  DailyCommandCycleState.finalizeReady => 'READY',
  DailyCommandCycleState.finalizing => 'LOAD',
  DailyCommandCycleState.recoveryRequired => 'ERROR',
};

IconData cycleStateIconFor(DailyCommandCycleState state) => switch (state) {
  DailyCommandCycleState.standby => Icons.radio_button_unchecked,
  DailyCommandCycleState.active => Icons.change_circle,
  DailyCommandCycleState.reviewReady => Icons.task_alt,
  DailyCommandCycleState.awaitingDebrief => Icons.pending_actions,
  DailyCommandCycleState.finalizeReady => Icons.task_alt,
  DailyCommandCycleState.finalizing => Icons.autorenew,
  DailyCommandCycleState.recoveryRequired => Icons.build_circle,
};
