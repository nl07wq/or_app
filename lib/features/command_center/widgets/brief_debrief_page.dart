import 'command_console_screen.dart';
import '../../../core/theme/command_console_typography.dart';
import '../../themes/base_camp/widgets/base_camp_access_key.dart';
import '../../themes/base_camp/widgets/base_camp_console.dart';

import 'package:flutter/material.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/core/services/touch_ripple_audio.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/widgets/operation_app_bar.dart';

import '../../../core/state/app_initialization_state.dart';
import '../../../core/services/daily_log_confirmation_service.dart';
import '../../../core/services/daily_log_confirmation_validation.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/operation_button.dart';
import '../../../core/widgets/mixed_script_text.dart';
import '../../../core/widgets/dashboard_glass_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/status_lamp.dart';
import '../../report_sync/models/morning_brief_record.dart';
import '../../report_sync/models/daily_debrief_record.dart';
import '../../report_sync/models/report_sync_envelope.dart';
import '../../report_sync/pages/report_sync_exchange_page.dart';
import '../../report_sync/services/report_human_presentation.dart';
import '../../repositories/app_repository_container.dart';
import '../../operation_date/models/operation_state.dart';
import '../../operation_date/models/daily_finalize_result.dart';
import '../../operation_date/models/operation_local_date.dart';
import '../../operation_date/services/daily_finalize_coordinator_factory.dart';
import '../../themes/base_camp/base_camp_presentation.dart';
import '../../themes/base_camp/base_camp_retro_terminal.dart';
import '../../themes/base_camp/widgets/base_camp_operation_panel.dart';
import '../services/daily_estimated_total_burn_service.dart';

typedef PrepareDailyDebrief =
    Future<void> Function(String localDate, double? estimatedTotalBurnKcal);

const _backNumberPreviewLimit = 3;

@visibleForTesting
String dailyDebriefPresentationIdentity(String localDate, int revision) =>
    ReportHumanPresentation.recordIdentity('DD-$localDate', revision);

@visibleForTesting
String dailyBriefPresentationIdentity(String localDate, int revision) =>
    ReportHumanPresentation.recordIdentity('DB-$localDate', revision);

typedef _CommanderIntentOutcomePresentation = ({Color color, String label});

enum BriefDebriefTab { dailyBrief, dailyDebrief }

@immutable
class BriefDebriefFormalState {
  const BriefDebriefFormalState({
    required this.operationDate,
    required this.briefExists,
    required this.debriefExists,
  });

  final String operationDate;
  final bool briefExists;
  final bool debriefExists;
}

typedef BriefDebriefFormalStateLoader =
    Future<BriefDebriefFormalState> Function();

@visibleForTesting
BriefDebriefTab briefDebriefInitialTabForState(BriefDebriefFormalState state) =>
    state.briefExists
    ? BriefDebriefTab.dailyDebrief
    : BriefDebriefTab.dailyBrief;

Future<BriefDebriefFormalState> loadBriefDebriefFormalState() async {
  final container = AppRepositoryRegistry.container;
  final operationState = await container.operationState.requireCurrent();
  final operationDate = operationState.operationDate.value;
  final records = await Future.wait<Object?>([
    container.morningBriefs.readByLocalDate(operationDate),
    container.dailyDebriefs.readByLocalDate(operationDate),
  ]);
  return BriefDebriefFormalState(
    operationDate: operationDate,
    briefExists: records[0] != null,
    debriefExists: records[1] != null,
  );
}

_CommanderIntentOutcomePresentation _commanderIntentOutcomePresentation(
  BuildContext context,
  DailyDebriefCommanderIntentOutcome outcome,
) => switch (outcome) {
  DailyDebriefCommanderIntentOutcome.achieved => (
    color: Colors.green,
    label: 'GREEN',
  ),
  DailyDebriefCommanderIntentOutcome.partiallyAchieved => (
    color: Colors.amber,
    label: 'YELLOW',
  ),
  DailyDebriefCommanderIntentOutcome.notAchieved => (
    color: Theme.of(context).colorScheme.error,
    label: 'RED',
  ),
  DailyDebriefCommanderIntentOutcome.notAssessable => (
    color: Theme.of(context).colorScheme.outline,
    label: 'GRAY',
  ),
};

Color _morningBriefBackNumberColor(MorningBriefOperationStatus status) =>
    switch (status) {
      MorningBriefOperationStatus.green => AppColors.success,
      MorningBriefOperationStatus.yellow => AppColors.operationStatusYellow,
      MorningBriefOperationStatus.red => AppColors.danger,
    };

class BriefDebriefPage extends StatefulWidget {
  const BriefDebriefPage({
    super.key,
    this.initialTab,
    this.formalStateLoader = loadBriefDebriefFormalState,
    this.dailyLogSourceLoader = DailyLogConfirmationService.loadSourceSnapshot,
    this.prepareDailyDebrief,
  });

  final BriefDebriefTab? initialTab;
  final BriefDebriefFormalStateLoader formalStateLoader;
  final Future<DailyLogSourceSnapshot> Function(String localDate)
  dailyLogSourceLoader;
  final PrepareDailyDebrief? prepareDailyDebrief;

  @override
  State<BriefDebriefPage> createState() => _BriefDebriefPageState();
}

class _BriefDebriefPageState extends State<BriefDebriefPage> {
  late final Future<BriefDebriefTab> _initialTab;

  @override
  void initState() {
    super.initState();
    _initialTab = widget.initialTab == null
        ? _resolveFormalInitialTab()
        : Future.value(widget.initialTab!);
  }

  Future<BriefDebriefTab> _resolveFormalInitialTab() async {
    try {
      return briefDebriefInitialTabForState(await widget.formalStateLoader());
    } catch (_) {
      return BriefDebriefTab.dailyBrief;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<BriefDebriefTab>(
    future: _initialTab,
    builder: (context, snapshot) {
      if (!snapshot.hasData) {
        return const Center(
          key: ValueKey('brief-debrief-initial-tab-loading'),
          child: CircularProgressIndicator(),
        );
      }
      final baseCamp = BaseCampTerminalPaletteScope.maybeOf(context) != null;
      final pages = TabBarView(
        children: [
          const _MorningBriefView(),
          _DailyDebriefView(
            sourceLoader: widget.dailyLogSourceLoader,
            prepareDailyDebrief: widget.prepareDailyDebrief,
          ),
        ],
      );
      return DefaultTabController(
        length: 2,
        initialIndex: snapshot.requireData.index,
        child: baseCamp
            ? BaseCampConsole(
                title: 'COMMUNICATION',
                instrument: const _ReceiverModeKeys(),
                child: pages,
              )
            : Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: SectionHeader(
                      icon: Icons.article_outlined,
                      title: 'BRIEF / DEBRIEF',
                    ),
                  ),
                  const _BriefDebriefPageFlipTabBar(),
                  Expanded(child: pages),
                ],
              ),
      );
    },
  );
}

class _MorningBriefView extends StatefulWidget {
  const _MorningBriefView();

  @override
  State<_MorningBriefView> createState() => _MorningBriefViewState();
}

class _MorningBriefViewState extends State<_MorningBriefView> {
  late Future<_MorningBriefData> _data;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<_MorningBriefData> _load() async {
    final records = (await AppRepositoryRegistry.container.morningBriefs.list())
        .toList();
    records.sort((a, b) => b.localDate.compareTo(a.localDate));
    final operationState = await AppRepositoryRegistry.container.operationState
        .requireCurrent();
    return _MorningBriefData(
      operationDate: operationState.operationDate.value,
      records: records,
    );
  }

  Future<void> _openSync() async {
    var imported = false;
    // Opening the exchange is this control's completed action. Import has its
    // own pointer owner inside ReportSyncExchangePage, so this parent action
    // must not remain deferred while the child route is open.
    ActionableFeedbackRegion.resolveDeferred(ActionableFeedbackResult.accepted);
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.morningBrief,
          onApplied: () => imported = true,
        ),
      ),
    );
    if (!mounted || !imported) return;
    _reload();
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_MorningBriefData>(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        if (BaseCampTerminalPaletteScope.maybeOf(context) != null) {
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              const _MessageReceiver(
                mode: BriefDebriefTab.dailyBrief,
                failed: true,
              ),
              _LoadError(onRetry: _reload),
            ],
          );
        }
        return _LoadError(onRetry: _reload);
      }
      final data = snapshot.data!;
      final current = data.current;
      final backNumbers = data.backNumbers;
      return ListView(
        key: const ValueKey('morning-brief-content'),
        controller: _scrollController,
        padding: AppSpacing.cardPadding,
        children: [
          if (BaseCampTerminalPaletteScope.maybeOf(context) != null) ...[
            _MessageReceiver(
              mode: BriefDebriefTab.dailyBrief,
              recorded: current != null,
            ),
            AppSpacing.gapMD,
          ],
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader(
                    icon: Icons.light_mode_outlined,
                    title: 'DAILY BRIEF',
                  ),
                  AppSpacing.gapSM,
                  if (current == null)
                    const _ReportStateSurface(
                      child: Text('DAILY BRIEFはまだありません。'),
                    )
                  else
                    _MorningBriefCard(record: current),
                  AppSpacing.gapMD,
                  _BriefOperationKey(
                    key: const ValueKey('open-morning-brief-report-sync'),
                    text: 'CREATE DAILY BRIEF',
                    icon: Icons.sync,
                    onPressed: appInitializationController.value.isReadOnly
                        ? null
                        : _openSync,
                    deferFeedback:
                        !appInitializationController.value.isReadOnly,
                    reportUnavailableTap:
                        appInitializationController.value.isReadOnly,
                  ),
                  AppSpacing.gapXL,
                  const SectionHeader(
                    icon: Icons.auto_stories_outlined,
                    title: 'DAILY BRIEF BACK NUMBER',
                  ),
                  AppSpacing.gapSM,
                  _MorningBriefHistory(records: backNumbers),
                  if (backNumbers.length > _backNumberPreviewLimit) ...[
                    AppSpacing.gapSM,
                    _ArchiveButton(
                      key: const ValueKey(
                        'view-all-morning-brief-back-numbers',
                      ),
                      text: 'VIEW ALL BACK NUMBERS',
                      icon: Icons.list_alt,
                      onPressed: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              _MorningBriefArchivePage(records: backNumbers),
                        ),
                      ),
                    ),
                  ],
                  AppSpacing.gapLG,
                ],
              ),
            ),
          ),
        ],
      );
    },
  );

  void _reload() {
    final data = _load();
    setState(() {
      _data = data;
    });
  }
}

class _MorningBriefData {
  const _MorningBriefData({required this.operationDate, required this.records});

  final String operationDate;
  final List<MorningBriefRecord> records;

  MorningBriefRecord? get current {
    for (final record in records) {
      if (record.localDate == operationDate) return record;
    }
    return null;
  }

  List<MorningBriefRecord> get backNumbers => records
      .where((record) => record.localDate != operationDate)
      .toList(growable: false);
}

class _ArchiveButton extends StatelessWidget {
  const _ArchiveButton({
    super.key,
    required this.text,
    required this.icon,
    required this.onPressed,
  });

  final String text;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) =>
      _BriefOperationKey(text: text, icon: icon, onPressed: onPressed);
}

class _DailyDebriefView extends StatefulWidget {
  const _DailyDebriefView({
    required this.sourceLoader,
    required this.prepareDailyDebrief,
  });

  final Future<DailyLogSourceSnapshot> Function(String localDate) sourceLoader;
  final PrepareDailyDebrief? prepareDailyDebrief;

  @override
  State<_DailyDebriefView> createState() => _DailyDebriefViewState();
}

class _DailyDebriefViewState extends State<_DailyDebriefView> {
  late Future<_DailyDebriefViewData> _records = _load();
  _DailyDebriefViewData? _loadedData;
  String? _selectedTargetDate;
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<_DailyDebriefViewData> _load() async {
    final container = AppRepositoryRegistry.container;
    final records = await container.dailyDebriefs.list();
    final projected = await Future.wait([
      for (final record in records)
        (() async => (
          record: record,
          status: await container.dailyDebriefSources.projectLifecycle(record),
        ))(),
    ]);
    final operationState = await container.operationState.requireCurrent();
    final currentSnapshot = operationState.phase == OperationPhase.open
        ? await widget.sourceLoader(operationState.operationDate.value)
        : null;
    final eligibleDates = await container.dailyDebriefSources.eligibleDates(
      currentOperationDateValidation: currentSnapshot?.validation,
    );
    final defaultTargetDate = await container.dailyDebriefSources
        .defaultEligibleDate(
          currentOperationDateValidation: currentSnapshot?.validation,
        );
    final data = _DailyDebriefViewData(
      records: projected,
      operationState: operationState,
      eligibleDates: eligibleDates,
      defaultTargetDate: defaultTargetDate,
    );
    _loadedData = data;
    _selectedTargetDate ??= defaultTargetDate;
    return data;
  }

  void _refresh() {
    final records = _load();
    if (mounted) {
      setState(() {
        _records = records;
      });
    }
  }

  Future<void> _openCreateFlow() async {
    final data = _loadedData;
    if (data == null) return;
    final selected = _selectedTargetDate;
    if (selected == null) return;
    DailyLogValidationResult? currentOperationDateValidation;
    final isCurrentTarget = selected == data.operationState.operationDate.value;
    var rejected = false;
    if (data.operationState.phase == OperationPhase.open) {
      final sourceSnapshot = await widget.sourceLoader(
        data.operationState.operationDate.value,
      );
      currentOperationDateValidation = sourceSnapshot.validation;
      if (isCurrentTarget) {
        try {
          if (!sourceSnapshot.validation.canFinalize) {
            throw DailyLogValidationException(
              sourceSnapshot.validation.blockingModules,
            );
          }
          final container = AppRepositoryRegistry.container;
          final estimatedTotalBurn = await DailyEstimatedTotalBurnService(
            statusRepository: container.status,
            trainingRepository: container.training,
          ).calculate(selected);
          final prepare = widget.prepareDailyDebrief;
          if (prepare == null) {
            await DailyFinalizeCoordinatorFactory.production()
                .prepareDailyDebrief(
                  targetLocalDate: OperationLocalDate.parse(selected),
                  estimatedTotalBurnKcal: estimatedTotalBurn,
                );
          } else {
            await prepare(selected, estimatedTotalBurn);
          }
        } on DailyLogValidationException {
          rejected = true;
          ActionableFeedbackRegion.resolveDeferred(
            ActionableFeedbackResult.unavailable,
          );
          // Keep the exact current target and open its readiness view. The
          // same validation object is supplied to that view, so the blocker
          // remains visible instead of existing only as transient feedback.
        } on DailyFinalizeException catch (error) {
          if (!mounted) return;
          ActionableFeedbackRegion.resolveDeferred(
            ActionableFeedbackResult.unavailable,
          );
          showBaseCampOperationNotice(
            context,
            title: 'CREATE DAILY DEBRIEF',
            message: 'CREATE DAILY DEBRIEF failed: ${error.code.name}',
            result: BaseCampOperationNoticeResult.failure,
          );
          return;
        }
      }
    } else if (data.operationState.phase == OperationPhase.awaitingDebrief &&
        isCurrentTarget) {
      try {
        final sourceSnapshot = await widget.sourceLoader(selected);
        currentOperationDateValidation = sourceSnapshot.validation;
        if (!sourceSnapshot.validation.canFinalize) {
          throw DailyLogValidationException(
            sourceSnapshot.validation.blockingModules,
          );
        }
        final container = AppRepositoryRegistry.container;
        final estimatedTotalBurn = await DailyEstimatedTotalBurnService(
          statusRepository: container.status,
          trainingRepository: container.training,
        ).calculate(selected);
        final prepare = widget.prepareDailyDebrief;
        if (prepare == null) {
          await DailyFinalizeCoordinatorFactory.production()
              .prepareDailyDebrief(
                targetLocalDate: OperationLocalDate.parse(selected),
                estimatedTotalBurnKcal: estimatedTotalBurn,
              );
        } else {
          await prepare(selected, estimatedTotalBurn);
        }
      } on DailyLogValidationException catch (error) {
        if (!mounted) return;
        ActionableFeedbackRegion.resolveDeferred(
          ActionableFeedbackResult.unavailable,
        );
        showBaseCampOperationNotice(
          context,
          title: 'CREATE DAILY DEBRIEF',
          message: error.toString(),
          result: BaseCampOperationNoticeResult.failure,
        );
        return;
      } on DailyFinalizeException catch (error) {
        if (!mounted) return;
        ActionableFeedbackRegion.resolveDeferred(
          ActionableFeedbackResult.unavailable,
        );
        showBaseCampOperationNotice(
          context,
          title: 'CREATE DAILY DEBRIEF',
          message: 'CREATE DAILY DEBRIEF failed: ${error.code.name}',
          result: BaseCampOperationNoticeResult.failure,
        );
        return;
      }
      if (!mounted) return;
    }
    var imported = false;
    if (!mounted) return;
    if (!rejected) {
      // The child Report Sync page owns validation/import feedback after this
      // navigation. Resolve this create action before crossing the route.
      ActionableFeedbackRegion.resolveDeferred(
        ActionableFeedbackResult.accepted,
      );
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ReportSyncExchangePage(
          exchangeType: ReportSyncExchangeType.dailyDebrief,
          initialTargetDate: selected,
          currentOperationDateValidation: currentOperationDateValidation,
          onApplied: () {
            imported = true;
          },
          onTargetDateChanged: (value) {
            if (mounted) setState(() => _selectedTargetDate = value);
          },
        ),
      ),
    );
    if (!mounted) return;
    _refresh();
    if (imported && _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_DailyDebriefViewData>(
    future: _records,
    builder: (context, snapshot) => ListView(
      key: const ValueKey('daily-debrief-content'),
      controller: _scrollController,
      padding: AppSpacing.cardPadding,
      children: [
        if (BaseCampTerminalPaletteScope.maybeOf(context) != null) ...[
          _MessageReceiver(
            mode: BriefDebriefTab.dailyDebrief,
            recorded: snapshot.hasData ? snapshot.data!.current != null : null,
            failed: snapshot.hasError,
          ),
          AppSpacing.gapMD,
        ],
        const SectionHeader(
          icon: Icons.nightlight_outlined,
          title: 'DAILY DEBRIEF',
        ),
        AppSpacing.gapSM,
        if (snapshot.hasError)
          _ReportStateSurface(child: Text('LOAD FAILED: ${snapshot.error}'))
        else if (!snapshot.hasData)
          const Center(child: CircularProgressIndicator())
        else if (snapshot.data!.current == null)
          const _ReportStateSurface(child: Text('DAILY DEBRIEFはまだありません。'))
        else
          _DailyDebriefDetail(
            key: const ValueKey('current-daily-debrief'),
            record: snapshot.data!.current!.record,
            includeAuditSections: false,
          ),
        AppSpacing.gapMD,
        _DailyDebriefCreateButton(
          key: const ValueKey('open-daily-debrief-report-sync'),
          onPressed:
              appInitializationController.value.isReadOnly ||
                  snapshot.data?.defaultTargetDate == null
              ? null
              : _openCreateFlow,
        ),
        AppSpacing.gapXL,
        const SectionHeader(
          icon: Icons.auto_stories_outlined,
          title: 'DAILY DEBRIEF BACK NUMBER',
        ),
        AppSpacing.gapSM,
        if (snapshot.hasError)
          _ReportStateSurface(child: Text('LOAD FAILED: ${snapshot.error}'))
        else if (!snapshot.hasData)
          const Center(child: CircularProgressIndicator())
        else if (snapshot.data!.backNumbers.isEmpty)
          const _ReportStateSurface(child: Text('NO DAILY DEBRIEF BACK NUMBER'))
        else ...[
          _DailyDebriefHistory(
            records: snapshot.data!.backNumbers
                .take(_backNumberPreviewLimit)
                .toList(growable: false),
          ),
          if (snapshot.data!.backNumbers.length > _backNumberPreviewLimit) ...[
            AppSpacing.gapSM,
            _ArchiveButton(
              key: const ValueKey('view-all-daily-debrief-back-numbers'),
              text: 'VIEW ALL BACK NUMBERS',
              icon: Icons.list_alt,
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => _DailyDebriefArchivePage(
                    records: snapshot.data!.backNumbers,
                  ),
                ),
              ),
            ),
          ],
        ],
        AppSpacing.gapLG,
      ],
    ),
  );
}

class _DailyDebriefViewData {
  const _DailyDebriefViewData({
    required this.records,
    required this.operationState,
    required this.eligibleDates,
    required this.defaultTargetDate,
  });

  final List<({DailyDebriefRecord record, DailyDebriefLifecycleStatus status})>
  records;
  final OperationState operationState;
  final List<String> eligibleDates;
  final String? defaultTargetDate;

  ({DailyDebriefRecord record, DailyDebriefLifecycleStatus status})?
  get current {
    for (final value in records) {
      if (value.record.localDate == operationState.operationDate.value) {
        return value;
      }
    }
    return null;
  }

  List<({DailyDebriefRecord record, DailyDebriefLifecycleStatus status})>
  get backNumbers => records
      .where(
        (value) => value.record.localDate != operationState.operationDate.value,
      )
      .toList(growable: false);
}

class _DailyDebriefDetailPage extends StatelessWidget {
  const _DailyDebriefDetailPage({required this.record});

  final DailyDebriefRecord record;

  @override
  Widget build(BuildContext context) => CommandConsoleScreen(
    screenKey: 'daily-debrief-detail',
    child: Scaffold(
      appBar: operationAppBar(
        context,
        leading: const ActionableBackButton(),
        title: const Text('DAILY DEBRIEF'),
      ),
      body: ListView(
        padding: BaseCampPresentation.isActive(context)
            ? const EdgeInsets.all(12)
            : AppSpacing.cardPadding,
        children: [_DailyDebriefDetail(record: record)],
      ),
    ),
  );
}

class _DailyDebriefDetail extends StatelessWidget {
  const _DailyDebriefDetail({
    super.key,
    required this.record,
    this.includeAuditSections = true,
  });

  final DailyDebriefRecord record;
  final bool includeAuditSections;

  @override
  Widget build(BuildContext context) {
    final analysis = record.analysis;
    final sections = <Widget>[
      if (_hasDomainEvaluations(analysis.domainEvaluations))
        _DomainEvaluationsSection(evaluations: analysis.domainEvaluations),
      if (analysis.commanderIntentEvaluation != null)
        _CommanderIntentEvaluationSection(
          evaluation: analysis.commanderIntentEvaluation!,
        ),
      if (analysis.executionEvaluation.successes.isNotEmpty ||
          analysis.executionEvaluation.adjustments.isNotEmpty)
        _DebriefGroupedSection(
          key: const ValueKey('daily-debrief-panel-execution-evaluation'),
          icon: Icons.checklist_outlined,
          title: 'EXECUTION EVALUATION',
          tone: _DebriefPanelTone.secondary,
          groups: [
            ('SUCCESSES', analysis.executionEvaluation.successes),
            ('ADJUSTMENTS', analysis.executionEvaluation.adjustments),
          ],
        ),
      if (analysis.crossAnalysis.keyFactors.isNotEmpty ||
          analysis.crossAnalysis.interactions.isNotEmpty ||
          analysis.crossAnalysis.constraints.isNotEmpty ||
          analysis.crossAnalysis.resources.isNotEmpty)
        _DebriefGroupedSection(
          key: const ValueKey('daily-debrief-panel-cross-analysis'),
          icon: Icons.hub_outlined,
          title: 'CROSS ANALYSIS',
          tone: _DebriefPanelTone.neutral,
          groups: [
            ('KEY FACTORS', analysis.crossAnalysis.keyFactors),
            ('INTERACTIONS', analysis.crossAnalysis.interactions),
            ('CONSTRAINTS', analysis.crossAnalysis.constraints),
            ('RESOURCES', analysis.crossAnalysis.resources),
          ],
        ),
      if (analysis.nextDayHandoff.watchPoints.isNotEmpty)
        _DebriefGroupedSection(
          key: const ValueKey('daily-debrief-panel-next-day-handoff'),
          icon: Icons.visibility_outlined,
          title: 'NEXT-DAY HANDOFF',
          tone: _DebriefPanelTone.subtle,
          groups: [('WATCH POINTS', analysis.nextDayHandoff.watchPoints)],
        ),
      if (includeAuditSections)
        _PreviousRevisionsSection(
          values: record.previousRevisions.isEmpty
              ? const ['NONE']
              : [
                  for (final revision in record.previousRevisions)
                    '${ReportHumanPresentation.revisionLabel(revision.revision)}  ${revision.createdAt.toLocal()}',
                  if (record.archivedRevisions.isNotEmpty)
                    '${record.archivedRevisions.length} OLDER REVISION(S): DETAIL ARCHIVED / NOT AVAILABLE',
                ],
        ),
    ];
    return _BriefReportSurface(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DailyDebriefHeader(record: record),
              for (var index = 0; index < sections.length; index++) ...[
                SizedBox(height: _reportCrt(context) ? 10 : 24),
                sections[index],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

bool _hasDomainEvaluations(DailyDebriefDomainEvaluations evaluations) =>
    evaluations.body != null ||
    evaluations.recovery != null ||
    evaluations.condition != null ||
    evaluations.work != null ||
    evaluations.nutrition != null ||
    evaluations.hydration != null ||
    evaluations.activity != null ||
    evaluations.training != null;

class _DailyDebriefHeader extends StatelessWidget {
  const _DailyDebriefHeader({required this.record});

  final DailyDebriefRecord record;

  @override
  Widget build(BuildContext context) {
    final outcome = record.analysis.commanderIntentEvaluation?.outcome;
    if (_reportCrt(context)) {
      return _ReportInstrument(
        title: 'DAILY DEBRIEF',
        identity: dailyDebriefPresentationIdentity(
          record.localDate,
          record.revision,
        ),
        status: outcome == null
            ? null
            : _CommanderIntentOutcomeIndicator(
                outcome: outcome,
                keyPrefix: 'daily-debrief-header-outcome',
              ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            Icons.nightlight_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          AppSpacing.gapSM,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DAILY DEBRIEF',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                Text(
                  dailyDebriefPresentationIdentity(
                    record.localDate,
                    record.revision,
                  ),
                ),
                if (outcome != null) ...[
                  const SizedBox(height: 8),
                  _CommanderIntentOutcomeIndicator(
                    outcome: outcome,
                    keyPrefix: 'daily-debrief-header-outcome',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CommanderIntentEvaluationSection extends StatelessWidget {
  const _CommanderIntentEvaluationSection({required this.evaluation});

  final DailyDebriefCommanderIntentEvaluation evaluation;

  @override
  Widget build(BuildContext context) => _DebriefPanel(
    key: const ValueKey('daily-debrief-panel-commander-intent'),
    tone: _DebriefPanelTone.primary,
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BriefSectionTitle(
          icon: Icons.flag_outlined,
          title: 'COMMANDER INTENT EVALUATION',
          color: Theme.of(context).colorScheme.onPrimaryContainer,
        ),
        const SizedBox(height: 16),
        _CommanderIntentOutcomeIndicator(outcome: evaluation.outcome),
        const SizedBox(height: 18),
        _DebriefSubsectionLabel(
          '評価理由',
          color: Theme.of(context).colorScheme.onPrimaryContainer,
        ),
        const SizedBox(height: 8),
        _ReadableText(
          evaluation.rationale,
          color: Theme.of(context).colorScheme.onPrimaryContainer,
        ),
        if (evaluation.evidence.isNotEmpty) ...[
          const SizedBox(height: 18),
          _DebriefSubsectionLabel(
            '判定根拠',
            color: Theme.of(context).colorScheme.onPrimaryContainer,
          ),
          const SizedBox(height: 8),
          _DebriefBulletList(
            values: evaluation.evidence,
            color: Theme.of(context).colorScheme.onPrimaryContainer,
          ),
        ],
      ],
    ),
  );
}

class _CommanderIntentOutcomeIndicator extends StatelessWidget {
  const _CommanderIntentOutcomeIndicator({
    required this.outcome,
    this.keyPrefix = 'daily-debrief-outcome',
  });

  final DailyDebriefCommanderIntentOutcome outcome;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final presentation = _commanderIntentOutcomePresentation(context, outcome);
    return Align(
      alignment: Alignment.centerLeft,
      child: _ColoredStatusLamp(
        key: ValueKey('$keyPrefix-${outcome.name}'),
        color: presentation.color,
        label: presentation.label,
        prominent: true,
      ),
    );
  }
}

class _DebriefGroupedSection extends StatelessWidget {
  const _DebriefGroupedSection({
    super.key,
    required this.icon,
    required this.title,
    required this.tone,
    required this.groups,
  });

  final IconData icon;
  final String title;
  final _DebriefPanelTone tone;
  final List<(String, List<String>)> groups;

  @override
  Widget build(BuildContext context) {
    final visibleGroups = groups
        .where((group) => group.$2.isNotEmpty)
        .toList(growable: false);
    if (visibleGroups.isEmpty) return const SizedBox.shrink();
    return _DebriefPanel(
      tone: tone,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _BriefSectionTitle(icon: icon, title: title),
          const SizedBox(height: 16),
          for (var index = 0; index < visibleGroups.length; index++) ...[
            _DebriefListGroup(
              label: visibleGroups[index].$1,
              values: visibleGroups[index].$2,
            ),
            if (index != visibleGroups.length - 1) const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}

class _DebriefListGroup extends StatelessWidget {
  const _DebriefListGroup({required this.label, required this.values});

  final String label;
  final List<String> values;

  @override
  Widget build(BuildContext context) => values.isEmpty
      ? const SizedBox.shrink()
      : Column(
          key: ValueKey(
            'daily-debrief-group-${label.toLowerCase().replaceAll(' ', '-')}',
          ),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DebriefSubsectionLabel(label),
            const SizedBox(height: 8),
            _DebriefBulletList(values: values),
          ],
        );
}

class _DebriefBulletList extends StatelessWidget {
  const _DebriefBulletList({required this.values, this.color});

  final List<String> values;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var index = 0; index < values.length; index++)
        Padding(
          padding: EdgeInsets.only(bottom: index == values.length - 1 ? 0 : 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '•',
                style: _reportCrt(context)
                    ? _reportBody
                    : Theme.of(
                        context,
                      ).textTheme.bodyLarge?.copyWith(color: color),
              ),
              const SizedBox(width: 10),
              Expanded(child: _ReadableText(values[index], color: color)),
            ],
          ),
        ),
    ],
  );
}

class _DomainEvaluationsSection extends StatelessWidget {
  const _DomainEvaluationsSection({required this.evaluations});

  final DailyDebriefDomainEvaluations evaluations;

  @override
  Widget build(BuildContext context) {
    final domains = <(String, IconData, String?)>[
      ('BODY', Icons.monitor_weight_outlined, evaluations.body),
      ('RECOVERY', Icons.bedtime_outlined, evaluations.recovery),
      ('CONDITION', Symbols.barefoot, evaluations.condition),
      (
        'WORK',
        Icons.work_outline,
        evaluations.work == null
            ? null
            : ReportHumanPresentation.workText(evaluations.work!),
      ),
      ('NUTRITION', Icons.restaurant_outlined, evaluations.nutrition),
      ('HYDRATION', Icons.water_drop_outlined, evaluations.hydration),
      ('ACTIVITY', Icons.directions_walk_outlined, evaluations.activity),
      ('TRAINING', Icons.fitness_center_outlined, evaluations.training),
    ].where((domain) => domain.$3 != null).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _BriefSectionTitle(
          icon: Icons.analytics_outlined,
          title: 'DOMAIN EVALUATIONS',
        ),
        const SizedBox(height: 12),
        for (var index = 0; index < domains.length; index++) ...[
          _AnalysisBlock(
            key: ValueKey(
              'daily-debrief-domain-${domains[index].$1.toLowerCase()}',
            ),
            icon: domains[index].$2,
            title: domains[index].$1,
            body: domains[index].$3!,
            display: null,
            showDivider: index != domains.length - 1,
          ),
        ],
      ],
    );
  }
}

enum _DebriefPanelTone { primary, secondary, neutral, subtle }

class _DebriefPanel extends StatelessWidget {
  const _DebriefPanel({
    super.key,
    required this.child,
    required this.tone,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final _DebriefPanelTone tone;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final baseCamp = BaseCampTerminalPaletteScope.maybeOf(context) != null;
    final panel = Container(
      padding: baseCamp ? const EdgeInsets.all(8) : padding,
      decoration: BoxDecoration(
        color: baseCamp
            ? (tone == _DebriefPanelTone.primary
                  ? const Color(0xff102218)
                  : const Color(0xff06140a))
            : switch (tone) {
                _DebriefPanelTone.primary => colors.primaryContainer,
                _DebriefPanelTone.secondary =>
                  colors.secondaryContainer.withValues(alpha: 0.55),
                _DebriefPanelTone.neutral => colors.surfaceContainerLow,
                _DebriefPanelTone.subtle => colors.surfaceContainerHighest,
              },
        border: baseCamp ? Border.all(color: _reportDivider) : null,
        borderRadius: BorderRadius.circular(baseCamp ? 3 : 14),
      ),
      child: child,
    );
    if (!baseCamp) return panel;
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: colors.copyWith(
          primaryContainer: colors.surface,
          onPrimaryContainer: consolePeak,
          secondaryContainer: colors.surface,
          onSecondaryContainer: consolePeak,
        ),
      ),
      child: panel,
    );
  }
}

class _DebriefSubsectionLabel extends StatelessWidget {
  const _DebriefSubsectionLabel(this.text, {this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: _reportCrt(context)
        ? _reportMeta
        : Theme.of(context).textTheme.labelLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
  );
}

class _PreviousRevisionsSection extends StatelessWidget {
  const _PreviousRevisionsSection({required this.values});

  final List<String> values;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('daily-debrief-previous-revisions'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _BriefSectionTitle(
        icon: Icons.history_outlined,
        title: 'PREVIOUS REVISIONS',
      ),
      const SizedBox(height: 12),
      for (var index = 0; index < values.length; index++)
        Padding(
          padding: EdgeInsets.only(bottom: index == values.length - 1 ? 0 : 8),
          child: SelectableText(values[index]),
        ),
    ],
  );
}

class _MorningBriefCard extends StatelessWidget {
  const _MorningBriefCard({
    required this.record,
    this.revisionOverride,
    this.showRevisionHistory = true,
  });
  final MorningBriefRecord record;
  final int? revisionOverride;
  final bool showRevisionHistory;

  @override
  Widget build(BuildContext context) {
    final analysis = record.situationAnalysisV2;
    final decision = record.strategicResourceDecisionV2;
    return _BriefReportSurface(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BriefHeader(
                record: record,
                revision: revisionOverride ?? record.revision,
              ),
              if (_reportCrt(context)) ...[
                const SizedBox(height: 8),
                _CommanderIntentBlock(text: record.commanderIntent),
              ],
              SizedBox(height: _reportCrt(context) ? 10 : 28),
              if (analysis == null)
                _BriefSection(
                  icon: Icons.analytics_outlined,
                  title: 'SITUATION ANALYSIS',
                  body: record.situationAnalysis,
                )
              else
                _SituationAnalysisSection(analysis: analysis),
              const SizedBox(height: 8),
              _OperationStatusSection(
                status: record.operationStatus,
                reason: analysis?.overall,
              ),
              SizedBox(height: _reportCrt(context) ? 10 : 24),
              if (record.operatingPolicy != null)
                _BriefSection(
                  icon: Icons.route_outlined,
                  title: 'OPERATING POLICY',
                  body: record.operatingPolicy!,
                  emphasized: true,
                )
              else if (record.argoComment != null)
                _BriefSection(
                  icon: Icons.psychology_outlined,
                  title: 'ARGO COMMENT',
                  body: record.argoComment!,
                  emphasized: true,
                ),
              const SizedBox(height: 8),
              if (decision == null)
                _BriefSection(
                  icon: Icons.track_changes_outlined,
                  title: 'STRATEGIC RESOURCE DECISION',
                  body: record.strategicResourceDecision,
                )
              else
                _StrategicResourceSection(decision: decision),
              const SizedBox(height: 8),
              if (!_reportCrt(context))
                _CommanderIntentBlock(text: record.commanderIntent),
              SizedBox(height: _reportCrt(context) ? 10 : 24),
              _TodayActions(actions: record.actions),
              if (showRevisionHistory &&
                  record.previousRevisions.isNotEmpty) ...[
                const SizedBox(height: 24),
                _MorningBriefRevisionHistory(
                  revisions: record.previousRevisions,
                ),
              ],
              if (showRevisionHistory &&
                  record.archivedRevisions.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text('OLDER REVISION DETAIL ARCHIVED / NOT AVAILABLE'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

bool _reportCrt(BuildContext context) =>
    BaseCampTerminalPaletteScope.maybeOf(context) != null;

final _reportBody = CommandConsoleTypography.body.copyWith(
  color: const Color(0xffb6e6aa),
  fontSize: 14,
  height: 1.6,
);
const _reportHeading = TextStyle(
  color: Color(0xffa9d78d),
  fontFamily: CommandConsoleTypography.family,
  fontWeight: FontWeight.w600,
  fontSize: 11,
  height: 1.55,
  fontFamilyFallback: ['MPlus1Code'],
);
final _reportMeta = _reportBody.copyWith(
  color: const Color(0xff92b184),
  fontSize: 11,
  height: 1.35,
);
const _reportPeak = Color(0xffb6ffa1);
const _reportDivider = Color(0xff2e5033);

BoxDecoration _reportBox(Color face, Color border, {double radius = 3}) =>
    BoxDecoration(
      color: face,
      border: Border.all(color: border),
      borderRadius: BorderRadius.circular(radius),
    );

BoxDecoration get _reportHousing =>
    _reportBox(const Color(0xff515a45), const Color(0xff929c7f), radius: 4);
BoxDecoration get _reportScreen =>
    _reportBox(const Color(0xff06140a), const Color(0xff6b8056));
BoxDecoration get _reportLcd =>
    _reportBox(const Color(0xff263e28), const Color(0xff4f7448));

class _ReportInstrument extends StatelessWidget {
  const _ReportInstrument({
    required this.title,
    required this.identity,
    this.status,
  });

  final String title;
  final String identity;
  final Widget? status;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('report-date-status-instrument'),
    constraints: const BoxConstraints(minHeight: 75),
    padding: const EdgeInsets.all(8),
    decoration: _reportHousing,
    child: Row(
      children: [
        Expanded(
          flex: 61,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: _reportLcd,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: _reportHeading.copyWith(
                    color: const Color(0xffd0dcbd),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  identity,
                  style: _reportMeta.copyWith(color: const Color(0xffc5efa8)),
                ),
              ],
            ),
          ),
        ),
        if (status != null) ...[
          const SizedBox(width: 6),
          Expanded(
            flex: 39,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: _reportLcd,
              child: status,
            ),
          ),
        ],
      ],
    ),
  );
}

class _BriefReportSurface extends StatelessWidget {
  const _BriefReportSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (BaseCampTerminalPaletteScope.maybeOf(context) != null) {
      return Container(
        key: const ValueKey('command-center-brief-instrument-chassis'),
        padding: const EdgeInsets.all(10),
        decoration: _reportScreen,
        child: DefaultTextStyle.merge(style: _reportBody, child: child),
      );
    }
    return DashboardGlassCard(child: child);
  }
}

class _BriefHeader extends StatelessWidget {
  const _BriefHeader({required this.record, required this.revision});

  final MorningBriefRecord record;
  final int revision;

  @override
  Widget build(BuildContext context) => _reportCrt(context)
      ? _ReportInstrument(
          title: 'DAILY BRIEF',
          identity: dailyBriefPresentationIdentity(record.localDate, revision),
          status: _OperationStatusLamp(status: record.operationStatus),
        )
      : Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final title = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.light_mode_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DAILY BRIEF',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          dailyBriefPresentationIdentity(
                            record.localDate,
                            revision,
                          ),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              );
              if (constraints.maxWidth < 430) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title,
                    const SizedBox(height: 16),
                    _OperationStatusLamp(status: record.operationStatus),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 16),
                  _OperationStatusLamp(status: record.operationStatus),
                ],
              );
            },
          ),
        );
}

class _MorningBriefRevisionHistory extends StatelessWidget {
  const _MorningBriefRevisionHistory({required this.revisions});

  final List<MorningBriefRevision> revisions;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('morning-brief-previous-revisions'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _BriefSectionTitle(
        icon: Icons.history_outlined,
        title: 'PREVIOUS REVISIONS',
      ),
      const SizedBox(height: 12),
      for (final revision in revisions)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(ReportHumanPresentation.revisionLabel(revision.revision)),
          subtitle: Text(
            revision.record.commanderIntent,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (context) => CommandConsoleScreen(
                screenKey: 'daily-brief-revision',
                child: Scaffold(
                  appBar: operationAppBar(
                    context,
                    leading: const ActionableBackButton(),
                    title: Text(
                      'DAILY BRIEF ${ReportHumanPresentation.revisionLabel(revision.revision)}',
                    ),
                  ),
                  body: ListView(
                    padding: BaseCampPresentation.isActive(context)
                        ? const EdgeInsets.all(12)
                        : AppSpacing.cardPadding,
                    children: [
                      _MorningBriefCard(
                        record: revision.record,
                        revisionOverride: revision.revision,
                        showRevisionHistory: false,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ).actionableFeedback(enabled: true),
    ],
  );
}

class _SituationAnalysisSection extends StatelessWidget {
  const _SituationAnalysisSection({required this.analysis});

  final MorningBriefSituationAnalysis analysis;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _BriefSectionTitle(
        icon: Icons.analytics_outlined,
        title: 'SITUATION ANALYSIS',
      ),
      const SizedBox(height: 12),
      _AnalysisBlock(
        icon: Icons.monitor_weight_outlined,
        title: 'BODY',
        body: analysis.body,
        display: analysis.bodyDisplay,
        bodyMeasurementDisplay: true,
      ),
      _AnalysisBlock(
        icon: Icons.bedtime_outlined,
        title: 'RECOVERY',
        body: analysis.recovery,
        display: analysis.recoveryDisplay,
      ),
      _AnalysisBlock(
        icon: Symbols.barefoot,
        title: 'CONDITION',
        body: analysis.condition,
        display: analysis.conditionDisplay,
      ),
      _AnalysisBlock(
        icon: Icons.work_outline,
        title: 'WORK',
        body: ReportHumanPresentation.workText(analysis.work),
        display: ReportHumanPresentation.workDisplay(
          analysis.workDisplay,
          analysis.work,
        ),
        showDivider: _reportCrt(context),
      ),
      if (_reportCrt(context))
        _AnalysisBlock(
          icon: Icons.history,
          title: 'CARRYOVER',
          body: analysis.carryover,
          display: null,
          showDivider: false,
        ),
    ],
  );
}

class _AnalysisBlock extends StatelessWidget {
  const _AnalysisBlock({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.display,
    this.bodyMeasurementDisplay = false,
    this.showDivider = true,
  });

  final IconData icon;
  final String title;
  final String body;
  final MorningBriefSectionDisplay? display;
  final bool bodyMeasurementDisplay;
  final bool showDivider;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: EdgeInsets.symmetric(vertical: _reportCrt(context) ? 8 : 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              size: 22,
              color: _reportCrt(context)
                  ? const Color(0xffa9d78d)
                  : Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: _reportCrt(context)
                        ? _reportHeading
                        : Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                  ),
                  const SizedBox(height: 8),
                  if (display == null)
                    _ReadableText(body)
                  else
                    _StructuredAnalysisText(
                      display: display!,
                      bodyMeasurementDisplay: bodyMeasurementDisplay,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      if (showDivider)
        Divider(height: 1, color: _reportCrt(context) ? _reportDivider : null),
    ],
  );
}

class _StructuredAnalysisText extends StatelessWidget {
  const _StructuredAnalysisText({
    required this.display,
    this.bodyMeasurementDisplay = false,
  });

  final MorningBriefSectionDisplay display;
  final bool bodyMeasurementDisplay;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (_reportCrt(context))
        Container(
          padding: const EdgeInsets.all(7),
          decoration: _reportLcd,
          child: Text(
            bodyMeasurementDisplay
                ? formatMorningBriefBodyDisplay(display.primaryText)
                : display.primaryText,
            style: _reportBody.copyWith(color: const Color(0xffc5efa8)),
          ),
        )
      else
        _ReadableText(
          bodyMeasurementDisplay
              ? formatMorningBriefBodyDisplay(display.primaryText)
              : display.primaryText,
        ),
      if (display.supportingText != null) ...[
        const SizedBox(height: 8),
        _ReadableText(display.supportingText!, supporting: true),
      ],
    ],
  );
}

class _BriefSection extends StatelessWidget {
  const _BriefSection({
    required this.icon,
    required this.title,
    required this.body,
    this.emphasized = false,
  });

  final IconData icon;
  final String title;
  final String body;
  final bool emphasized;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: EdgeInsets.all(_reportCrt(context) ? 8 : 16),
    decoration: _reportCrt(context)
        ? _reportBox(const Color(0xff102218), _reportDivider)
        : BoxDecoration(
            color: emphasized
                ? Theme.of(
                    context,
                  ).colorScheme.secondaryContainer.withValues(alpha: 0.55)
                : Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
          ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BriefSectionTitle(icon: icon, title: title),
        const SizedBox(height: 12),
        _ReadableText(body),
      ],
    ),
  );
}

class _BriefSectionTitle extends StatelessWidget {
  const _BriefSectionTitle({
    required this.icon,
    required this.title,
    this.color,
  });

  final IconData icon;
  final String title;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(
        icon,
        size: _reportCrt(context) ? 14 : 22,
        color: _reportCrt(context)
            ? const Color(0xffa9d78d)
            : color ?? Theme.of(context).colorScheme.primary,
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          title,
          style: _reportCrt(context)
              ? _reportHeading
              : Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
        ),
      ),
    ],
  );
}

class _ReadableText extends StatelessWidget {
  const _ReadableText(
    this.text, {
    this.emphasized = false,
    this.supporting = false,
    this.color,
  });

  final String text;
  final bool emphasized;
  final bool supporting;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (_reportCrt(context)) {
      return Text(text, style: _reportBody);
    }
    final paragraphs = _visualParagraphs(
      ReportHumanPresentation.analysisText(text),
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < paragraphs.length; index++) ...[
          MixedScriptText(
            paragraphs[index],
            style:
                (supporting
                        ? Theme.of(context).textTheme.bodyMedium
                        : Theme.of(context).textTheme.bodyLarge)
                    ?.copyWith(
                      color: color,
                      height: 1.65,
                      fontSize: emphasized ? 17 : null,
                      fontWeight: emphasized ? FontWeight.w600 : null,
                    ),
          ),
          if (index != paragraphs.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
    return content;
  }
}

List<String> _visualParagraphs(String text) {
  final result = <String>[];
  for (final explicitLine in text.split(RegExp(r'\r?\n+'))) {
    final buffer = StringBuffer();
    for (final rune in explicitLine.runes) {
      final character = String.fromCharCode(rune);
      buffer.write(character);
      if ('。！？'.contains(character)) {
        final value = buffer.toString().trim();
        if (value.isNotEmpty) result.add(value);
        buffer.clear();
      }
    }
    final remainder = buffer.toString().trim();
    if (remainder.isNotEmpty) result.add(remainder);
  }
  return result.isEmpty ? [text] : result;
}

class _OperationStatusSection extends StatelessWidget {
  const _OperationStatusSection({required this.status, required this.reason});

  final MorningBriefOperationStatus status;
  final String? reason;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(_reportCrt(context) ? 8 : 16),
    decoration: _reportCrt(context)
        ? _reportBox(const Color(0xff102218), _reportDivider)
        : BoxDecoration(
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'OPERATION STATUS',
          style: _reportCrt(context)
              ? _reportHeading
              : Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
        ),
        const SizedBox(height: 10),
        _OperationStatusLamp(status: status, prominent: true),
        if (reason != null) ...[
          const SizedBox(height: 14),
          Text(
            '判定理由',
            style: _reportCrt(context)
                ? _reportMeta
                : Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 4),
          _ReadableText(reason!),
        ],
      ],
    ),
  );
}

class _OperationStatusLamp extends StatelessWidget {
  const _OperationStatusLamp({required this.status, this.prominent = false});

  final MorningBriefOperationStatus status;
  final bool prominent;

  Color get _color => switch (status) {
    MorningBriefOperationStatus.green => AppColors.success,
    MorningBriefOperationStatus.yellow => AppColors.operationStatusYellow,
    MorningBriefOperationStatus.red => AppColors.danger,
  };

  @override
  Widget build(BuildContext context) => _ColoredStatusLamp(
    key: ValueKey('morning-brief-status-lamp-${status.stableId}'),
    color: _color,
    label: status.stableId.toUpperCase(),
    prominent: prominent,
  );
}

class _ColoredStatusLamp extends StatelessWidget {
  const _ColoredStatusLamp({
    super.key,
    required this.color,
    required this.label,
    this.prominent = false,
    this.lampKey,
  });

  final Key? lampKey;
  final Color color;
  final String label;
  final bool prominent;

  @override
  Widget build(BuildContext context) => _reportCrt(context)
      ? Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              key: lampKey,
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: color.withValues(alpha: .35), blurRadius: 4),
                ],
              ),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: _reportHeading.copyWith(
                  color: _reportPeak,
                  fontSize: prominent ? 10 : 9,
                ),
              ),
            ),
          ],
        )
      : Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusLamp(color: color, size: prominent ? 20 : 18),
            const SizedBox(width: 9),
            Text(
              label,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: prominent ? 19 : 18,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ],
        );
}

class _StrategicResourceSection extends StatelessWidget {
  const _StrategicResourceSection({required this.decision});

  final MorningBriefStrategicResourceDecision decision;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: EdgeInsets.all(_reportCrt(context) ? 8 : 16),
    decoration: _reportCrt(context)
        ? _reportBox(const Color(0xff102218), _reportDivider)
        : BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
          ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _BriefSectionTitle(
          icon: Icons.track_changes_outlined,
          title: 'STRATEGIC RESOURCE DECISION',
        ),
        const SizedBox(height: 16),
        _DecisionField(label: '判断', value: decision.decision, prominent: true),
        if (decision.targetResource != null)
          _DecisionField(label: '重点資源', value: decision.targetResource!),
        _DecisionField(label: '理由', value: decision.rationale),
        if (decision.execution != null)
          _DecisionField(
            label: '実行方針',
            value: decision.execution!,
            prominent: true,
          ),
      ],
    ),
  );
}

class _DecisionField extends StatelessWidget {
  const _DecisionField({
    required this.label,
    required this.value,
    this.prominent = false,
  });

  final String label;
  final String value;
  final bool prominent;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: _reportCrt(context)
              ? _reportMeta
              : Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
        ),
        const SizedBox(height: 5),
        _ReadableText(value, emphasized: prominent),
      ],
    ),
  );
}

class _CommanderIntentBlock extends StatelessWidget {
  const _CommanderIntentBlock({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => _reportCrt(context)
      ? Container(
          padding: const EdgeInsets.all(8),
          decoration: _reportHousing,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: _reportBox(
              const Color(0xff0a1c0d),
              const Color(0xff91ae6d),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('COMMANDER INTENT', style: _reportHeading),
                const SizedBox(height: 6),
                Text(
                  text,
                  style: _reportBody.copyWith(color: const Color(0xffd0ffb5)),
                ),
              ],
            ),
          ),
        )
      : Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.flag_outlined,
                    size: 24,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'COMMANDER INTENT',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _ReadableText(text, emphasized: true),
            ],
          ),
        );
}

class _PriorityChip extends StatelessWidget {
  const _PriorityChip({required this.priority});

  final String priority;

  @override
  Widget build(BuildContext context) {
    final normalized = priority.toLowerCase();
    final color = switch (normalized) {
      'critical' => Colors.red.shade800,
      'high' => Colors.deepOrange,
      'medium' => Colors.amber.shade800,
      'low' => Colors.blue,
      _ => Theme.of(context).colorScheme.outline,
    };
    return Chip(
      label: Text(priority.toUpperCase()),
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.w700),
      side: BorderSide(color: color),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
    );
  }
}

class _TodayActions extends StatelessWidget {
  const _TodayActions({required this.actions});

  final List<MorningBriefAction> actions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _BriefSectionTitle(
        icon: Icons.checklist_outlined,
        title: 'TODAY’S ACTION',
      ),
      const SizedBox(height: 12),
      for (var index = 0; index < actions.length; index++)
        if (_reportCrt(context))
          _ReportActionRow(action: actions[index], number: index + 1)
        else
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: Theme.of(
                        context,
                      ).colorScheme.primaryContainer,
                      child: Text(
                        '${index + 1}',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: _ReadableText(actions[index].text)),
                  ],
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(left: 38),
                  child: _PriorityChip(priority: actions[index].priority),
                ),
              ],
            ),
          ),
    ],
  );
}

class _ReportActionRow extends StatelessWidget {
  const _ReportActionRow({required this.action, required this.number});
  final MorningBriefAction action;
  final int number;

  @override
  Widget build(BuildContext context) {
    final color = switch (action.priority.toLowerCase()) {
      'high' || 'critical' => const Color(0xffff7665),
      'medium' => const Color(0xffe2b959),
      'low' => const Color(0xffa9d78d),
      _ => const Color(0xffa5af9d),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: _ReportStripe(
        color: color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  '$number',
                  style: _reportHeading.copyWith(color: _reportPeak),
                ),
                Text(
                  action.priority.toUpperCase(),
                  style: _reportMeta.copyWith(color: color),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(action.text, style: _reportBody),
          ],
        ),
      ),
    );
  }
}

class _ReportStripe extends StatelessWidget {
  const _ReportStripe({required this.color, required this.child});
  final Color? color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: _reportBox(const Color(0xff07150b), const Color(0xff56764c)),
    child: Stack(
      children: [
        Positioned(
          left: 0,
          top: 2,
          bottom: 2,
          width: 4,
          child: ColoredBox(color: color ?? _reportDivider),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(12, 7, 8, 7), child: child),
      ],
    ),
  );
}

class _MorningBriefHistory extends StatelessWidget {
  const _MorningBriefHistory({required this.records});
  final List<MorningBriefRecord> records;

  @override
  Widget build(BuildContext context) => _BackNumberSurface(
    child: records.isEmpty
        ? const Row(
            children: [
              Icon(Icons.auto_stories_outlined),
              SizedBox(width: 10),
              Expanded(child: Text('BACK NUMBERはありません')),
            ],
          )
        : Column(
            children: [
              for (
                var index = 0;
                index < records.take(_backNumberPreviewLimit).length;
                index++
              ) ...[
                _BackNumberRow(
                  key: ValueKey(
                    'morning-brief-back-number-${records[index].localDate}',
                  ),
                  date: records[index].localDate,
                  preview: records[index].commanderIntent,
                  statusLabel: records[index].operationStatus.stableId
                      .toUpperCase(),
                  indicatorColor: _morningBriefBackNumberColor(
                    records[index].operationStatus,
                  ),
                  onTap: () => _openMorningBriefDetail(context, records[index]),
                ),
                if (index != records.take(_backNumberPreviewLimit).length - 1)
                  if (_reportCrt(context))
                    const SizedBox(height: 6)
                  else
                    const Divider(),
              ],
            ],
          ),
  );
}

class _DailyDebriefHistory extends StatelessWidget {
  const _DailyDebriefHistory({required this.records});

  final List<({DailyDebriefRecord record, DailyDebriefLifecycleStatus status})>
  records;

  @override
  Widget build(BuildContext context) => _BackNumberSurface(
    child: Column(
      children: [
        for (var index = 0; index < records.length; index++) ...[
          _DailyDebriefBackNumberRow(
            key: ValueKey(
              'daily-debrief-history-${records[index].record.localDate}',
            ),
            historical: records[index],
          ),
          if (index != records.length - 1)
            if (_reportCrt(context))
              const SizedBox(height: 6)
            else
              const Divider(),
        ],
      ],
    ),
  );
}

class _DailyDebriefBackNumberRow extends StatelessWidget {
  const _DailyDebriefBackNumberRow({super.key, required this.historical});

  final ({DailyDebriefRecord record, DailyDebriefLifecycleStatus status})
  historical;

  @override
  Widget build(BuildContext context) {
    final evaluation = historical.record.analysis.commanderIntentEvaluation;
    final preview = evaluation == null
        ? null
        : ReportHumanPresentation.analysisText(evaluation.rationale).trim();
    return _BackNumberRow(
      date: historical.record.localDate,
      preview: preview == null || preview.isEmpty ? null : preview,
      statusLabel: evaluation == null
          ? null
          : _commanderIntentOutcomePresentation(
              context,
              evaluation.outcome,
            ).label,
      indicatorColor: evaluation == null
          ? null
          : _commanderIntentOutcomePresentation(
              context,
              evaluation.outcome,
            ).color,
      onTap: () => _openDailyDebriefDetail(context, historical.record),
    );
  }
}

class _BackNumberRow extends StatelessWidget {
  const _BackNumberRow({
    super.key,
    required this.date,
    required this.preview,
    required this.indicatorColor,
    this.statusLabel,
    required this.onTap,
  });

  final String date;
  final String? preview;
  final Color? indicatorColor;
  final String? statusLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ActionableFeedbackRegion(
    role: ActionableFeedbackRole.silent,
    child: Material(
      color: Colors.transparent,
      child: _reportCrt(context)
          ? InkWell(
              onTap: onTap,
              child: _ReportStripe(
                color: indicatorColor,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 34),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 3,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  date,
                                  style: _reportMeta.copyWith(
                                    color: const Color(0xffc6f6ab),
                                    fontSize: 13,
                                  ),
                                ),
                                if (indicatorColor != null &&
                                    statusLabel != null)
                                  _ColoredStatusLamp(
                                    color: indicatorColor!,
                                    lampKey: const ValueKey(
                                      'back-number-outcome-dot',
                                    ),
                                    label: statusLabel!,
                                  ),
                              ],
                            ),
                            if (preview != null)
                              Text(
                                preview!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: _reportBody.copyWith(
                                  color: const Color(0xffa8cda0),
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: _reportPeak),
                    ],
                  ),
                ),
              ),
            )
          : ListTile(
              contentPadding: EdgeInsets.zero,
              leading: _BackNumberLeading(indicatorColor: indicatorColor),
              title: Text(date),
              subtitle: preview == null
                  ? null
                  : Text(
                      preview!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
              trailing: const Icon(Icons.chevron_right),
              onTap: onTap,
            ),
    ),
  );
}

class _BackNumberLeading extends StatelessWidget {
  const _BackNumberLeading({required this.indicatorColor});

  final Color? indicatorColor;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 34,
    height: 34,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Icon(
          Icons.description_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
        if (indicatorColor != null)
          Positioned(
            right: 1,
            bottom: 1,
            child: Container(
              key: const ValueKey('back-number-outcome-dot'),
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: indicatorColor,
                border: Border.all(
                  color: Theme.of(context).colorScheme.surface,
                  width: 1.5,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

void _openMorningBriefDetail(BuildContext context, MorningBriefRecord record) {
  GlobalTouchRipple.previewFeedback(TouchFeedbackSound.pageFlip);
  Navigator.push<void>(
    context,
    MaterialPageRoute(builder: (_) => _MorningBriefDetailPage(record: record)),
  );
}

void _openDailyDebriefDetail(BuildContext context, DailyDebriefRecord record) {
  GlobalTouchRipple.previewFeedback(TouchFeedbackSound.pageFlip);
  Navigator.push<void>(
    context,
    MaterialPageRoute(builder: (_) => _DailyDebriefDetailPage(record: record)),
  );
}

class _BriefDebriefPageFlipTabBar extends StatefulWidget {
  const _BriefDebriefPageFlipTabBar();

  @override
  State<_BriefDebriefPageFlipTabBar> createState() =>
      _BriefDebriefPageFlipTabBarState();
}

class _BriefDebriefPageFlipTabBarState
    extends State<_BriefDebriefPageFlipTabBar> {
  TabController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = DefaultTabController.of(context);
    if (_controller == controller) return;
    _controller = controller;
  }

  @override
  Widget build(BuildContext context) {
    final tabBar = TabBar(
      key: const ValueKey('brief-debrief-tab-bar'),
      isScrollable: false,
      indicatorSize: TabBarIndicatorSize.label,
      onTap: (index) {
        if (_controller!.indexIsChanging) {
          GlobalTouchRipple.previewFeedback(TouchFeedbackSound.pageFlip);
        }
      },
      tabs: const [
        Tab(text: 'DAILY BRIEF'),
        Tab(text: 'DAILY DEBRIEF'),
      ],
    );
    return ActionableFeedbackRegion(
      role: ActionableFeedbackRole.silent,
      child: tabBar,
    );
  }
}

class _MorningBriefDetailPage extends StatelessWidget {
  const _MorningBriefDetailPage({required this.record});

  final MorningBriefRecord record;

  @override
  Widget build(BuildContext context) => CommandConsoleScreen(
    screenKey: 'daily-brief-detail',
    child: Scaffold(
      appBar: operationAppBar(
        context,
        leading: const ActionableBackButton(),
        title: const Text('DAILY BRIEF'),
      ),
      body: ListView(
        padding: BaseCampPresentation.isActive(context)
            ? const EdgeInsets.all(12)
            : AppSpacing.cardPadding,
        children: [_MorningBriefCard(record: record)],
      ),
    ),
  );
}

class _MorningBriefArchivePage extends StatelessWidget {
  const _MorningBriefArchivePage({required this.records});

  final List<MorningBriefRecord> records;

  @override
  Widget build(BuildContext context) => CommandConsoleScreen(
    screenKey: 'daily-brief-archive',
    child: Scaffold(
      appBar: operationAppBar(
        context,
        leading: const ActionableBackButton(),
        title: const Text('DAILY BRIEF BACK NUMBER'),
      ),
      body: ListView.separated(
        padding: AppSpacing.cardPadding,
        itemCount: records.length,
        separatorBuilder: (context, _) =>
            _reportCrt(context) ? const SizedBox(height: 6) : AppSpacing.gapXS,
        itemBuilder: (context, index) => _reportCrt(context)
            ? _BackNumberRow(
                key: ValueKey(
                  'all-morning-brief-back-number-${records[index].localDate}',
                ),
                date: records[index].localDate,
                preview: records[index].commanderIntent,
                indicatorColor: _morningBriefBackNumberColor(
                  records[index].operationStatus,
                ),
                statusLabel: records[index].operationStatus.stableId
                    .toUpperCase(),
                onTap: () => _openMorningBriefDetail(context, records[index]),
              )
            : _BackNumberSurface(
                standardCard: false,
                child: ActionableFeedbackRegion(
                  role: ActionableFeedbackRole.silent,
                  child: Material(
                    color: Colors.transparent,
                    child: ListTile(
                      key: ValueKey(
                        'all-morning-brief-back-number-${records[index].localDate}',
                      ),
                      leading: _BackNumberLeading(
                        indicatorColor: _morningBriefBackNumberColor(
                          records[index].operationStatus,
                        ),
                      ),
                      title: Text(
                        records[index].localDate,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        records[index].commanderIntent,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () =>
                          _openMorningBriefDetail(context, records[index]),
                    ),
                  ),
                ),
              ),
      ),
    ),
  );
}

class _DailyDebriefArchivePage extends StatelessWidget {
  const _DailyDebriefArchivePage({required this.records});

  final List<({DailyDebriefRecord record, DailyDebriefLifecycleStatus status})>
  records;

  @override
  Widget build(BuildContext context) => CommandConsoleScreen(
    screenKey: 'daily-debrief-archive',
    child: Scaffold(
      appBar: operationAppBar(
        context,
        leading: const ActionableBackButton(),
        title: const Text('DAILY DEBRIEF BACK NUMBER'),
      ),
      body: ListView.separated(
        padding: AppSpacing.cardPadding,
        itemCount: records.length,
        separatorBuilder: (context, _) =>
            _reportCrt(context) ? const SizedBox(height: 6) : AppSpacing.gapXS,
        itemBuilder: (context, index) => _BackNumberSurface(
          standardCard: false,
          child: _DailyDebriefBackNumberRow(
            key: ValueKey(
              'all-daily-debrief-back-number-${records[index].record.localDate}',
            ),
            historical: records[index],
          ),
        ),
      ),
    ),
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: OperationButton(
      text: 'RETRY',
      icon: Icons.refresh,
      onPressed: onRetry,
    ),
  );
}

class _DailyDebriefCreateButton extends StatelessWidget {
  const _DailyDebriefCreateButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _BriefOperationKey(
    text: 'CREATE DAILY DEBRIEF',
    icon: Icons.add_circle_outline,
    onPressed: onPressed,
    deferFeedback: onPressed != null,
    reportUnavailableTap: onPressed == null,
  );
}

class _BackNumberSurface extends StatelessWidget {
  const _BackNumberSurface({required this.child, this.standardCard = true});

  final Widget child;
  final bool standardCard;

  @override
  Widget build(BuildContext context) {
    if (BaseCampTerminalPaletteScope.maybeOf(context) != null) {
      return DefaultTextStyle.merge(
        style: _reportBody,
        child: child is Row
            ? Container(
                padding: const EdgeInsets.all(8),
                decoration: _reportScreen,
                child: child,
              )
            : child,
      );
    }
    return standardCard ? DashboardGlassCard(child: child) : child;
  }
}

class _ReportStateSurface extends StatelessWidget {
  const _ReportStateSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (BaseCampTerminalPaletteScope.maybeOf(context) != null) {
      return Container(
        decoration: consoleRecess,
        padding: const EdgeInsets.all(14),
        child: DefaultTextStyle.merge(
          style: (CommandConsoleTypographyScope.active(context)
              ? CommandConsoleTypography.body
              : consoleBody),
          child: child,
        ),
      );
    }
    return DashboardGlassCard(child: child);
  }
}

class _BriefOperationKey extends StatelessWidget {
  const _BriefOperationKey({
    super.key,
    required this.text,
    required this.icon,
    required this.onPressed,
    this.deferFeedback = false,
    this.reportUnavailableTap = false,
  });

  final String text;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool deferFeedback;
  final bool reportUnavailableTap;

  @override
  Widget build(BuildContext context) {
    if (BaseCampTerminalPaletteScope.maybeOf(context) == null) {
      return OperationButton(
        text: text,
        icon: icon,
        onPressed: onPressed,
        deferFeedback: deferFeedback,
        reportUnavailableTap: reportUnavailableTap,
      );
    }
    final key = BaseCampAccessKey(label: text, onPressed: onPressed);
    if (onPressed != null) {
      return ActionableFeedbackRegion(
        deferResolution: deferFeedback,
        child: key,
      );
    }
    if (!reportUnavailableTap) return key;
    return ActionableFeedbackRegion(
      result: ActionableFeedbackResult.unavailable,
      child: key,
    );
  }
}

class _MessageReceiver extends StatelessWidget {
  const _MessageReceiver({
    required this.mode,
    this.recorded,
    this.failed = false,
  });

  final BriefDebriefTab mode;
  final bool? recorded;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final color = failed
        ? consoleError
        : switch (recorded) {
            true => consoleGreen,
            false => consoleAmber,
            null => consoleMuted,
          };
    final state = failed
        ? 'LOAD FAILED'
        : switch (recorded) {
            true => 'SAVED MESSAGE',
            false => 'STANDBY / NO DATA',
            null => 'UNAVAILABLE',
          };
    return Container(
      key: const ValueKey('brief-debrief-message-receiver'),
      decoration: consoleInstrument(radius: 6),
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            color: const Color(0xff10170f),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    label: mode == BriefDebriefTab.dailyBrief
                        ? 'DAILY BRIEF message receiver'
                        : 'DAILY DEBRIEF message receiver',
                    child: Text(
                      'MESSAGE RECEIVER',
                      style: CommandConsoleTypography.label(
                        9,
                        const Color(0xffcfdab5),
                      ),
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox.square(dimension: 9),
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Container(
            constraints: const BoxConstraints(minHeight: 66),
            decoration: consoleRecess,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            child: Row(
              children: [
                BaseCampVisibleReveal(
                  selected: true,
                  builder: (entry) => FadeTransition(
                    opacity: entry,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: const Size(66, 50),
                        painter: _ReceiverEnvelope(color),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'RECEPTION STATE',
                        style: CommandConsoleTypography.label(8, consoleMuted),
                      ),
                      const SizedBox(height: 5),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          state,
                          style: CommandConsoleTypography.label(15, color),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiverModeKeys extends StatelessWidget {
  const _ReceiverModeKeys();

  @override
  Widget build(BuildContext context) {
    final tabs = DefaultTabController.of(context);
    return AnimatedBuilder(
      animation: tabs,
      builder: (context, _) => Padding(
        key: const ValueKey('brief-debrief-physical-selector'),
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        child: Row(
          children: [
            for (final tab in BriefDebriefTab.values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Semantics(
                    selected: tabs.index == tab.index,
                    child: BaseCampAccessKey(
                      label: tab == BriefDebriefTab.dailyBrief
                          ? 'BRIEF'
                          : 'DEBRIEF',
                      selected: tabs.index == tab.index,
                      visualHeight: 29,
                      onPressed: () {
                        if (tabs.index == tab.index) return;
                        GlobalTouchRipple.previewFeedback(
                          TouchFeedbackSound.pageFlip,
                        );
                        tabs.animateTo(tab.index);
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReceiverEnvelope extends CustomPainter {
  const _ReceiverEnvelope(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.drawCircle(
      center,
      31,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: .30), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: 31)),
    );
    final rect = Rect.fromCenter(center: center, width: 48, height: 31);
    final ink = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(2)),
      ink,
    );
    canvas.drawPath(
      Path()
        ..moveTo(rect.left + 1, rect.top + 2)
        ..lineTo(center.dx, center.dy + 4)
        ..lineTo(rect.right - 1, rect.top + 2),
      ink,
    );
  }

  @override
  bool shouldRepaint(_ReceiverEnvelope oldDelegate) =>
      color != oldDelegate.color;
}
