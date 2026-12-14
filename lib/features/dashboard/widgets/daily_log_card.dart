import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../../core/engine/activity_summary.dart';
import '../../../core/engine/food_summary.dart';
import '../../../core/engine/training_summary.dart';
import '../../../core/models/operation_calendar_period.dart';
import '../../../core/navigation/app_routes.dart';
import '../../../core/services/daily_log_confirmation_validation.dart';
import '../../../core/state/app_initialization_state.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/dashboard_glass_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../import_export/services/backup_file_export_service.dart';
import '../../morning/models/morning_fact.dart';
import '../../operation_date/models/operation_state.dart';
import '../../operation_date/models/daily_finalize_result.dart';
import '../../operation_date/models/operation_local_date.dart';
import '../../operation_date/services/daily_finalize_coordinator_factory.dart';
import '../../periodic_report/models/periodic_report.dart';
import '../../periodic_report/pages/periodic_report_page.dart';
import '../../report_sync/models/daily_debrief_record.dart';
import '../../report_sync/models/daily_debrief_state.dart';
import '../../repositories/app_repository_container.dart';
import '../../themes/base_camp/base_camp_presentation.dart';
import '../../themes/base_camp/base_camp_retro_terminal.dart';
import 'backup_prompt_dialog.dart';
import 'base_camp_finalize_day_dialog.dart';
import '../../themes/base_camp/widgets/base_camp_operation_panel.dart';

typedef DailyLogReviewCompleted =
    Future<void> Function(OperationLocalDate previousOperationDate);
typedef DailyLogFinalizeCompleted = Future<void> Function();

const finalizeDayConfirmationCopy =
    'DAILY DEBRIEFを含むこの日の記録を確定して\n'
    'OPERATION DATEを翌日へ進めますか？';

/// The single post-finalize Backup presentation used by both Dashboard and
/// Command Center. A completed finalize crosses asynchronous formal writes,
/// so iOS PWA no longer has a reliable user-activation token for an automatic
/// share/download. The dialog keeps the established export path directly
/// behind one explicit user gesture instead of silently attempting it.
@visibleForTesting
Future<void> presentDailyFinalizeBackupPrompt({
  required NavigatorState navigator,
  required BackupFileExportService exportService,
}) async {
  if (!navigator.mounted) {
    throw StateError('Backup prompt navigator is unavailable.');
  }
  final route = DialogRoute<void>(
    context: navigator.context,
    barrierDismissible: !BaseCampPresentation.isActive(navigator.context),
    builder: (_) => BackupPromptDialog(exportService: exportService),
  );
  await navigator.push(route);
  // Navigator.pop completes the dialog result before its exit transition has
  // finished. Finalize hands off to Dashboard immediately afterwards, so wait
  // for the DialogRoute itself to leave the overlay before starting that route.
  await route.completed;
}

/// Sunday finalization is the only weekly invitation trigger. It runs before
/// the origin surface advances its Operation Date so the finalized date stays
/// the report anchor and Dashboard navigation remains a fallback.
@visibleForTesting
bool shouldOfferWeeklyReportForFinalizedDate({
  required DateTime finalizedDate,
  required bool reportAlreadyExists,
}) => finalizedDate.weekday == DateTime.sunday && !reportAlreadyExists;

@visibleForTesting
Future<bool> presentWeeklyReportInvitationForFinalizedDate({
  required NavigatorState navigator,
  required OperationLocalDate finalizedDate,
  required Future<bool> Function(String periodId) reportExists,
}) async {
  final date = DateTime.parse(finalizedDate.value);
  final period = OperationCalendarPeriod.week(date);
  final exists = await reportExists(period.id);
  if (!shouldOfferWeeklyReportForFinalizedDate(
    finalizedDate: date,
    reportAlreadyExists: exists,
  )) {
    return false;
  }
  if (!navigator.mounted) {
    throw StateError('Weekly report navigator is unavailable.');
  }
  final approved = await showBaseCampOperationConfirmation(
    navigator.context,
    title: 'CREATE WEEKLY REPORT',
    message: '確定した週のWEEKLY REPORT作成へ進みます。',
    confirmLabel: 'YES',
    cancelLabel: 'NO',
    barrierDismissible: false,
    useRootNavigator: false,
  );
  if (!approved || !navigator.mounted) return false;
  await navigator.push<void>(
    MaterialPageRoute(
      builder: (_) => PeriodicReportPage(
        initialType: PeriodicReportType.weekly,
        initialAnchor: date,
      ),
    ),
  );
  return true;
}

@visibleForTesting
Future<void> executeDailyLogFinalize({
  required Future<void> Function() finalize,
  required OperationLocalDate previousOperationDate,
  DailyLogFinalizeCompleted? afterFinalize,
  required DailyLogReviewCompleted? onReviewCompleted,
}) async {
  await finalize();
  await afterFinalize?.call();
  await onReviewCompleted?.call(previousOperationDate);
}

typedef DailyLogPresentationBuilder =
    Widget Function(
      BuildContext context,
      OperationPhase? phase,
      bool finalizeReady,
      bool isFinalizing,
      bool isReadOnly,
      VoidCallback? onFinalize,
    );

class DailyLogSection extends StatefulWidget {
  const DailyLogSection({
    super.key,
    required this.morningFact,
    required this.foodSummary,
    required this.activitySummary,
    required this.trainingSummary,
    required this.estimatedTotalBurn,
    this.onFinalizeStarted,
    this.onFinalizePresentationReleased,
    this.onReviewCompleted,
    this.backupExportService,
    this.presentationBuilder,
  });

  final MorningFact? morningFact;
  final FoodSummary? foodSummary;
  final ActivitySummary activitySummary;
  final TrainingSummary? trainingSummary;
  final double? estimatedTotalBurn;
  final VoidCallback? onFinalizeStarted;
  final VoidCallback? onFinalizePresentationReleased;
  final DailyLogReviewCompleted? onReviewCompleted;
  final BackupFileExportService? backupExportService;
  final DailyLogPresentationBuilder? presentationBuilder;

  @override
  State<DailyLogSection> createState() => _DailyLogSectionState();
}

class _DailyLogSectionState extends State<DailyLogSection> {
  late Future<_DailyCloseUiState> _closeState = _loadCloseState();
  bool _isFinalizing = false;

  @override
  void initState() {
    super.initState();
    dailyDebriefRevisionNotifier.addListener(_handleDailyDebriefChanged);
  }

  @override
  void dispose() {
    dailyDebriefRevisionNotifier.removeListener(_handleDailyDebriefChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isReadOnly = appInitializationController.value.isReadOnly;
    final content = FutureBuilder<_DailyCloseUiState>(
      future: _closeState,
      builder: (context, closeSnapshot) {
        final closeState = closeSnapshot.data;
        final locked =
            closeState?.phase != OperationPhase.open &&
            closeState?.phase != OperationPhase.awaitingDebrief;
        final onFinalize =
            !isReadOnly &&
                !_isFinalizing &&
                closeState?.phase == OperationPhase.awaitingDebrief &&
                closeState!.finalizeReady
            ? _finalize
            : null;
        final presentation = widget.presentationBuilder;
        if (presentation != null) {
          return presentation(
            context,
            closeState?.phase,
            closeState?.finalizeReady ?? false,
            _isFinalizing,
            isReadOnly,
            onFinalize,
          );
        }
        return DailyLogCard(
          morningFact: widget.morningFact,
          foodSummary: widget.foodSummary,
          activitySummary: widget.activitySummary,
          trainingSummary: widget.trainingSummary,
          phase: closeState?.phase ?? OperationPhase.finalizing,
          finalizeReady: closeState?.finalizeReady ?? false,
          onStatusTap: isReadOnly || locked
              ? null
              : () => Navigator.pushNamed(context, AppRoutes.morning),
          onFoodTap: isReadOnly || locked
              ? null
              : () => Navigator.pushNamed(context, AppRoutes.food),
          onTrainingTap: isReadOnly || locked
              ? null
              : () => Navigator.pushNamed(context, AppRoutes.training),
          onActivityTap: isReadOnly || locked
              ? null
              : () => Navigator.pushNamed(context, AppRoutes.activity),
          onPrimaryAction: onFinalize,
        );
      },
    );
    if (widget.presentationBuilder != null) return content;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(
          icon: Icons.fact_check_outlined,
          title: 'DAILY LOG',
        ),
        AppSpacing.gapXS,
        content,
      ],
    );
  }

  Future<void> _finalize() async {
    if (_isFinalizing) return;
    if (BaseCampPresentation.isActive(context)) {
      await _finalizeBaseCamp();
      return;
    }
    final approved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('FINALIZE DAY'),
        content: const Text(finalizeDayConfirmationCopy),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('YES'),
          ).actionableFeedback(),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('NO'),
          ).actionableFeedback(),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    // Formal Finalize can reconstruct Command Center's DailyLogSection.
    // Capture every dependency used by the post-Finalize path beforehand.
    final promptNavigator = Navigator.of(context, rootNavigator: true);
    final backupExportService =
        widget.backupExportService ?? BackupFileExportService();
    final onReviewCompleted = widget.onReviewCompleted;
    final state = await AppRepositoryRegistry.container.operationState
        .requireCurrent();
    if (!mounted) return;
    final previousDate = state.operationDate;
    widget.onFinalizeStarted?.call();
    setState(() => _isFinalizing = true);
    var formalFinalizeSucceeded = false;
    try {
      await executeDailyLogFinalize(
        finalize: () async {
          await DailyFinalizeCoordinatorFactory.production().finalize(
            targetLocalDate: previousDate,
          );
          formalFinalizeSucceeded = true;
        },
        previousOperationDate: previousDate,
        afterFinalize: () async {
          await presentDailyFinalizeBackupPrompt(
            navigator: promptNavigator,
            exportService: backupExportService,
          );
          await presentWeeklyReportInvitationForFinalizedDate(
            navigator: promptNavigator,
            finalizedDate: previousDate,
            reportExists: (periodId) async =>
                await AppRepositoryRegistry.container.periodicReports.read(
                  periodId,
                ) !=
                null,
          );
        },
        onReviewCompleted: onReviewCompleted,
      );
      if (!mounted) return;
      _reloadCloseState();
    } catch (error) {
      widget.onFinalizePresentationReleased?.call();
      if (formalFinalizeSucceeded && promptNavigator.mounted) {
        showBaseCampOperationNotice(
          promptNavigator.context,
          title: 'BACKUP',
          message: 'BACKUPを表示できませんでした: $error',
          result: BaseCampOperationNoticeResult.failure,
        );
        return;
      }
      if (!mounted) return;
      final diagnostics = error is DailyFinalizeException
          ? error.diagnostics
          : null;
      final diagnosticsNotice =
          diagnostics != null && !diagnostics.detailedFieldComparisonAvailable
          ? '\nDIAGNOSTICS UNAVAILABLE: ${diagnostics.validationStage}'
          : '';
      showBaseCampOperationNotice(
        context,
        title: 'FINALIZE DAY',
        message: 'FINALIZE DAYに失敗しました: $error$diagnosticsNotice',
        result: BaseCampOperationNoticeResult.failure,
        duration: const Duration(seconds: 4),
        actionLabel: diagnostics == null ? null : 'COPY DIAGNOSTICS',
        onAction: diagnostics == null
            ? null
            : () => Clipboard.setData(
                ClipboardData(text: diagnostics.toCopyText()),
              ),
      );
    } finally {
      if (mounted) setState(() => _isFinalizing = false);
    }
  }

  Future<void> _finalizeBaseCamp() async {
    final promptNavigator = Navigator.of(context, rootNavigator: true);
    final backupExportService =
        widget.backupExportService ?? BackupFileExportService();
    final onReviewCompleted = widget.onReviewCompleted;
    OperationLocalDate? previousDate;
    var finalizeStarted = false;
    var formalFinalizeSucceeded = false;

    setState(() => _isFinalizing = true);
    try {
      final approved = await showDialog<bool>(
        context: context,
        useRootNavigator: true,
        barrierDismissible: false,
        builder: (_) => BaseCampFinalizeDayDialog(
          onFinalize: () async {
            final state = await AppRepositoryRegistry.container.operationState
                .requireCurrent();
            previousDate = state.operationDate;
            widget.onFinalizeStarted?.call();
            finalizeStarted = true;
            await DailyFinalizeCoordinatorFactory.production().finalize(
              targetLocalDate: previousDate!,
            );
            formalFinalizeSucceeded = true;
          },
        ),
      );
      if (approved != true || previousDate == null) {
        if (finalizeStarted) widget.onFinalizePresentationReleased?.call();
        return;
      }

      await presentDailyFinalizeBackupPrompt(
        navigator: promptNavigator,
        exportService: backupExportService,
      );
      await presentWeeklyReportInvitationForFinalizedDate(
        navigator: promptNavigator,
        finalizedDate: previousDate!,
        reportExists: (periodId) async =>
            await AppRepositoryRegistry.container.periodicReports.read(
              periodId,
            ) !=
            null,
      );
      await onReviewCompleted?.call(previousDate!);
      if (mounted) _reloadCloseState();
    } catch (error) {
      widget.onFinalizePresentationReleased?.call();
      if (formalFinalizeSucceeded && promptNavigator.mounted) {
        showBaseCampOperationNotice(
          promptNavigator.context,
          title: 'BACKUP',
          message: 'BACKUPを表示できませんでした: $error',
          result: BaseCampOperationNoticeResult.failure,
        );
      }
    } finally {
      if (mounted) setState(() => _isFinalizing = false);
    }
  }

  Future<_DailyCloseUiState> _loadCloseState() async {
    final container = AppRepositoryRegistry.container;
    final state = await container.operationState.requireCurrent();
    var finalizeReady = false;
    if (state.phase == OperationPhase.awaitingDebrief) {
      final debrief = await container.dailyDebriefs.readByLocalDate(
        state.operationDate.value,
      );
      finalizeReady =
          debrief != null &&
          await container.dailyDebriefSources.projectLifecycle(debrief) ==
              DailyDebriefLifecycleStatus.active;
      if (finalizeReady) {
        try {
          await DailyFinalizeCoordinatorFactory.production()
              .validateCurrentSourceSnapshot(state);
        } catch (_) {
          finalizeReady = false;
        }
      }
    }
    return _DailyCloseUiState(phase: state.phase, finalizeReady: finalizeReady);
  }

  void _reloadCloseState() {
    if (!mounted) return;
    setState(() {
      _closeState = _loadCloseState();
    });
  }

  void _handleDailyDebriefChanged() {
    _reloadCloseStateFor(dailyDebriefRevisionNotifier.value.operationDate);
  }

  Future<void> _reloadCloseStateFor(String operationDate) async {
    if (!mounted || !AppRepositoryRegistry.hasContainer) return;
    final state = await AppRepositoryRegistry.container.operationState
        .requireCurrent();
    if (!mounted || state.operationDate.value != operationDate) return;
    _reloadCloseState();
  }
}

class DailyLogCard extends StatelessWidget {
  const DailyLogCard({
    super.key,
    required this.morningFact,
    required this.foodSummary,
    required this.activitySummary,
    required this.trainingSummary,
    required this.phase,
    required this.finalizeReady,
    required this.onPrimaryAction,
    this.onStatusTap,
    this.onFoodTap,
    this.onTrainingTap,
    this.onActivityTap,
  });

  final MorningFact? morningFact;
  final FoodSummary? foodSummary;
  final ActivitySummary activitySummary;
  final TrainingSummary? trainingSummary;
  final OperationPhase phase;
  final bool finalizeReady;
  final VoidCallback? onPrimaryAction;
  final VoidCallback? onStatusTap;
  final VoidCallback? onFoodTap;
  final VoidCallback? onTrainingTap;
  final VoidCallback? onActivityTap;

  @override
  Widget build(BuildContext context) {
    final validation = DailyLogConfirmationValidation.validate(
      morning: morningFact,
      food: foodSummary,
      activity: activitySummary,
      training: trainingSummary,
    );
    final primaryReady =
        validation.canFinalize &&
        phase == OperationPhase.awaitingDebrief &&
        finalizeReady;
    final statusState = validation.statusValid
        ? _DailyLogEntryState.completed
        : _DailyLogEntryState.requiredInvalid;
    final foodState = validation.foodValid
        ? _DailyLogEntryState.completed
        : _DailyLogEntryState.requiredInvalid;
    final activityState = validation.activityValid
        ? _DailyLogEntryState.completed
        : _DailyLogEntryState.requiredInvalid;
    final trainingState = !validation.trainingValid
        ? _DailyLogEntryState.requiredInvalid
        : validation.trainingRecorded
        ? _DailyLogEntryState.completed
        : _DailyLogEntryState.optionalMissing;

    return DashboardGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DailyLogEntryGrid(
            entries: [
              _DailyLogEntry(
                label: 'STATUS',
                state: statusState,
                onTap: onStatusTap,
              ),
              _DailyLogEntry(label: 'FOOD', state: foodState, onTap: onFoodTap),
              _DailyLogEntry(
                label: 'TRAINING',
                state: trainingState,
                onTap: onTrainingTap,
              ),
              _DailyLogEntry(
                label: 'ACTIVITY',
                state: activityState,
                onTap: onActivityTap,
              ),
            ],
          ),
          AppSpacing.gapSM,
          _DailyCloseReadiness(
            validation: validation,
            phase: phase,
            finalizeReady: finalizeReady,
          ),
          if (!primaryReady) AppSpacing.gapSM,
          _DailyCloseActionButton(
            text: phase == OperationPhase.finalizing
                ? 'DAILY CLOSE IN PROGRESS'
                : 'FINALIZE DAY',
            onPressed: primaryReady ? onPrimaryAction : null,
          ),
        ],
      ),
    );
  }
}

enum _DailyLogEntryState { completed, requiredInvalid, optionalMissing }

class _DailyLogEntry {
  const _DailyLogEntry({
    required this.label,
    required this.state,
    required this.onTap,
  });

  final String label;
  final _DailyLogEntryState state;
  final VoidCallback? onTap;
}

class _DailyLogEntryGrid extends StatelessWidget {
  const _DailyLogEntryGrid({required this.entries});

  static const double _minimumTwoColumnCellWidth = 100;

  final List<_DailyLogEntry> entries;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final twoColumnCellWidth = (constraints.maxWidth - AppSpacing.md) / 2;
      final useTwoColumns = twoColumnCellWidth >= _minimumTwoColumnCellWidth;
      return Column(
        key: ValueKey(
          useTwoColumns
              ? 'daily-log-grid-two-column'
              : 'daily-log-grid-one-column',
        ),
        children: [
          for (
            var index = 0;
            index < entries.length;
            index += useTwoColumns ? 2 : 1
          ) ...[
            if (index > 0) AppSpacing.gapXS,
            if (useTwoColumns)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildEntry(entries[index])),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: _buildEntry(entries[index + 1])),
                ],
              )
            else
              _buildEntry(entries[index]),
          ],
        ],
      );
    },
  );

  Widget _buildEntry(_DailyLogEntry entry) => _DailyLogEntryStatus(
    label: entry.label,
    state: entry.state,
    onTap: entry.onTap,
  );
}

class _DailyLogEntryStatus extends StatelessWidget {
  const _DailyLogEntryStatus({
    required this.label,
    required this.state,
    required this.onTap,
  });

  final String label;
  final _DailyLogEntryState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final (icon, color, semanticsState) = switch (state) {
      _DailyLogEntryState.completed => (
        Icons.check_circle_outline,
        colorScheme.primary,
        'completed',
      ),
      _DailyLogEntryState.requiredInvalid => (
        Icons.error_outline,
        colorScheme.error,
        'incomplete',
      ),
      _DailyLogEntryState.optionalMissing => (
        Icons.circle_outlined,
        colorScheme.onSurfaceVariant,
        'not recorded optional',
      ),
    };

    return Semantics(
      key: ValueKey('daily-log-entry-${label.toLowerCase()}'),
      label: '$label $semanticsState',
      container: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color:
                              BaseCampTerminalPaletteScope.maybeOf(context) ==
                                  null
                              ? color
                              : colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (BaseCampTerminalPaletteScope.maybeOf(context) == null)
                      SizedBox(
                        key: ValueKey('daily-log-state-${label.toLowerCase()}'),
                        width: 22,
                        child: Icon(icon, color: color, size: 22),
                      )
                    else ...[
                      SizedBox(
                        key: ValueKey('daily-log-state-${label.toLowerCase()}'),
                        width: 32,
                        height: 28,
                        child: BaseCampInstrumentLcd(
                          preserveGeometry: true,
                          padding: EdgeInsets.zero,
                          child: Center(
                            child: Icon(icon, color: color, size: 20),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    SizedBox(
                      key: ValueKey('daily-log-chevron-${label.toLowerCase()}'),
                      width: 22,
                      child: Icon(
                        Icons.chevron_right,
                        color: colorScheme.onSurfaceVariant,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ).actionableFeedback(),
      ),
    );
  }
}

class _DailyCloseReadiness extends StatelessWidget {
  const _DailyCloseReadiness({
    required this.validation,
    required this.phase,
    required this.finalizeReady,
  });

  final DailyLogValidationResult validation;
  final OperationPhase phase;
  final bool finalizeReady;

  @override
  Widget build(BuildContext context) {
    final ready =
        validation.canFinalize &&
        phase == OperationPhase.awaitingDebrief &&
        finalizeReady;
    if (ready) return const SizedBox.shrink();

    final blockers = <_DailyCloseBlocker>[
      if (!validation.statusCompleteness.isComplete)
        _DailyCloseBlocker(
          label: 'STATUS',
          completeness: validation.statusCompleteness,
        ),
      if (!validation.foodCompleteness.isComplete)
        _DailyCloseBlocker(
          label: 'FOOD',
          completeness: validation.foodCompleteness,
        ),
      if (!validation.activityCompleteness.isComplete)
        _DailyCloseBlocker(
          label: 'ACTIVITY',
          completeness: validation.activityCompleteness,
        ),
      if (phase != OperationPhase.awaitingDebrief || !finalizeReady)
        const _DailyCloseBlocker(label: 'DAILY DEBRIEF'),
    ];
    const action = 'FINALIZE';
    final colorScheme = Theme.of(context).colorScheme;
    final color = BaseCampTerminalPaletteScope.maybeOf(context) == null
        ? colorScheme.error
        : const Color(0xff6b1515);
    return Semantics(
      key: const ValueKey('daily-log-finalize-readiness'),
      label: '$action BLOCKED ${blockers.map((item) => item.label).join(', ')}',
      container: true,
      child: ExcludeSemantics(
        child: BaseCampInstrumentLcd(
          preserveGeometry: true,
          padding: const EdgeInsets.all(9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline, color: color),
              AppSpacing.gapSM,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$action BLOCKED',
                          style: Theme.of(
                            context,
                          ).textTheme.titleSmall?.copyWith(color: color),
                        ),
                      ),
                    ),
                    AppSpacing.gapXS,
                    _DailyCloseBlockerGrid(blockers: blockers),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyCloseBlockerGrid extends StatelessWidget {
  const _DailyCloseBlockerGrid({required this.blockers});

  final List<_DailyCloseBlocker> blockers;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var index = 0; index < blockers.length; index += 2) ...[
        if (index > 0) AppSpacing.gapXS,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _DailyCloseBlockerCell(blocker: blockers[index])),
            const SizedBox(width: 16),
            Expanded(
              child: index + 1 < blockers.length
                  ? _DailyCloseBlockerCell(blocker: blockers[index + 1])
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ],
    ],
  );
}

class _DailyCloseBlockerCell extends StatelessWidget {
  const _DailyCloseBlockerCell({required this.blocker});

  final _DailyCloseBlocker blocker;

  @override
  Widget build(BuildContext context) => Column(
    key: ValueKey('daily-log-blocker-${blocker.label}'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        blocker.label,
        style: Theme.of(
          context,
        ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      Text(blocker.stateLabel, style: Theme.of(context).textTheme.labelSmall),
      if (blocker.missingRequirements.isNotEmpty)
        Text(
          'Missing: ${blocker.missingRequirements.join(', ')}',
          style: Theme.of(context).textTheme.labelSmall,
        ),
    ],
  );
}

class _DailyCloseBlocker {
  const _DailyCloseBlocker({this.completeness, required this.label});

  final String label;
  final DailyLogModuleCompleteness? completeness;

  String get stateLabel => switch (completeness?.state) {
    DailyLogCompletenessState.notRecorded => 'NO DATA',
    DailyLogCompletenessState.incomplete => 'INCOMPLETE',
    DailyLogCompletenessState.complete => 'COMPLETE',
    null => 'REQUIRED',
  };

  List<String> get missingRequirements =>
      completeness?.missingRequirements ?? const [];
}

class _DailyCloseActionButton extends StatelessWidget {
  const _DailyCloseActionButton({required this.text, required this.onPressed});

  final String text;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    if (BaseCampTerminalPaletteScope.maybeOf(context) != null) {
      return ActionableFeedbackRegion(
        enabled: true,
        result: onPressed == null
            ? ActionableFeedbackResult.unavailable
            : ActionableFeedbackResult.accepted,
        child: BaseCampTerminalMechanicalKey(
          width: double.infinity,
          height: 52,
          onPressed: onPressed,
          child: Text(text, maxLines: 2),
        ),
      );
    }
    return SizedBox(
      width: double.infinity,
      height: 52,
      child:
          ElevatedButton(
            onPressed: onPressed,
            style: ElevatedButton.styleFrom(
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: AppRadius.medium),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(text, style: AppTextStyles.label),
            ),
          ).actionableFeedback(
            enabled: true,
            result: onPressed == null
                ? ActionableFeedbackResult.unavailable
                : ActionableFeedbackResult.accepted,
          ),
    );
  }
}

class _DailyCloseUiState {
  const _DailyCloseUiState({required this.phase, required this.finalizeReady});

  final OperationPhase phase;
  final bool finalizeReady;
}
