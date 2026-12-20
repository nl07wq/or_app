import '../../../core/theme/command_console_typography.dart';
import '../../command_center/widgets/command_console_screen.dart';
import '../../themes/base_camp/widgets/base_camp_access_key.dart';
import '../../themes/base_camp/widgets/base_camp_console.dart';

import 'package:flutter/material.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/core/services/touch_ripple_audio.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/widgets/operation_app_bar.dart';

import '../../../core/models/operation_calendar_period.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/operation_button.dart';
import '../../../core/widgets/operation_card.dart';
import '../../../core/widgets/mixed_script_text.dart';
import '../../../core/widgets/section_header.dart';
import '../../body_history/theme/history_metric_color_registry.dart';
import '../../daily_aggregate/models/daily_aggregate_v1.dart';
import '../../repositories/app_repository_container.dart';
import '../../report_sync/models/report_sync_history.dart';
import '../../report_sync/services/report_human_presentation.dart';
import '../../training/services/exercise_name_localization.dart';
import '../../themes/base_camp/base_camp_presentation.dart';
import '../../themes/base_camp/base_camp_retro_terminal.dart';
import '../../themes/base_camp/widgets/base_camp_communication_motion.dart';
import '../models/periodic_report.dart';
import '../services/periodic_report_presentation_formatter.dart';
import '../services/periodic_report_fact_service.dart';
import '../services/periodic_report_service.dart';
import '../widgets/periodic_report_chart.dart';

class PeriodicReportPage extends StatelessWidget {
  const PeriodicReportPage({
    super.key,
    required this.initialType,
    this.initialAnchor,
    this.onImported,
  });

  final PeriodicReportType initialType;
  final DateTime? initialAnchor;
  final VoidCallback? onImported;

  @override
  Widget build(BuildContext context) => CommandConsoleScreen(
    screenKey: 'periodic-report',
    child: Scaffold(
      appBar: operationAppBar(
        context,
        title: Text('${_label(initialType)} REPORT'),
      ),
      // A pushed report must use the same workspace and panel implementation
      // as COMMAND CENTER. The entry point may supply a completed-period
      // anchor, but it must never select a second prompt/import contract.
      body: PeriodicReportWorkspace(
        initialType: initialType,
        initialAnchor: initialAnchor,
        onImported: onImported,
      ),
    ),
  );
}

class PeriodicReportWorkspace extends StatelessWidget {
  const PeriodicReportWorkspace({
    super.key,
    this.initialType = PeriodicReportType.weekly,
    this.initialAnchor,
    this.onImported,
  });

  final PeriodicReportType initialType;
  final DateTime? initialAnchor;
  final VoidCallback? onImported;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    initialIndex: initialType.index,
    child: Builder(
      builder: (context) {
        final baseCamp = BaseCampTerminalPaletteScope.maybeOf(context) != null;
        final workspace = Column(
          children: [
            if (!baseCamp)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: SectionHeader(
                  icon: Symbols.calendar_month,
                  title: 'PERIODIC REPORT',
                ),
              ),
            if (baseCamp)
              const _PeriodKeys()
            else
              const _PeriodicPageFlipTabBar(),
            Expanded(
              child: TabBarView(
                children: [
                  PeriodicReportPanel(
                    reportType: PeriodicReportType.weekly,
                    initialAnchor: initialType == PeriodicReportType.weekly
                        ? initialAnchor
                        : null,
                    onImported: initialType == PeriodicReportType.weekly
                        ? onImported
                        : null,
                  ),
                  PeriodicReportPanel(
                    reportType: PeriodicReportType.monthly,
                    initialAnchor: initialType == PeriodicReportType.monthly
                        ? initialAnchor
                        : null,
                    onImported: initialType == PeriodicReportType.monthly
                        ? onImported
                        : null,
                  ),
                  PeriodicReportPanel(
                    reportType: PeriodicReportType.yearly,
                    initialAnchor: initialType == PeriodicReportType.yearly
                        ? initialAnchor
                        : null,
                    onImported: initialType == PeriodicReportType.yearly
                        ? onImported
                        : null,
                  ),
                ],
              ),
            ),
          ],
        );
        return baseCamp
            ? BaseCampConsole(title: 'ANALYSIS', child: workspace)
            : workspace;
      },
    ),
  );
}

class _PeriodKeys extends StatelessWidget {
  const _PeriodKeys();

  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
        child: Row(
          children: [
            for (final period in PeriodicReportType.values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Semantics(
                    selected: controller.index == period.index,
                    child: BaseCampAccessKey(
                      label: _label(period),
                      selected: controller.index == period.index,
                      onPressed: () {
                        if (period.index == controller.index) return;
                        GlobalTouchRipple.previewFeedback(
                          TouchFeedbackSound.pageFlip,
                        );
                        controller.animateTo(period.index);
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

class _PeriodicPageFlipTabBar extends StatefulWidget {
  const _PeriodicPageFlipTabBar();

  @override
  State<_PeriodicPageFlipTabBar> createState() =>
      _PeriodicPageFlipTabBarState();
}

class _PeriodicPageFlipTabBarState extends State<_PeriodicPageFlipTabBar> {
  TabController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = DefaultTabController.of(context);
    if (_controller == controller) return;
    _controller = controller;
  }

  @override
  Widget build(BuildContext context) => ActionableFeedbackRegion(
    role: ActionableFeedbackRole.silent,
    child: TabBar(
      key: const ValueKey('periodic-report-tab-bar'),
      onTap: (index) {
        if (_controller!.indexIsChanging) {
          GlobalTouchRipple.previewFeedback(TouchFeedbackSound.pageFlip);
        }
      },
      tabs: const [
        Tab(text: 'WEEKLY'),
        Tab(text: 'MONTHLY'),
        Tab(text: 'YEARLY'),
      ],
    ),
  );
}

class PeriodicReportPanel extends StatefulWidget {
  const PeriodicReportPanel({
    super.key,
    required this.reportType,
    this.initialAnchor,
    this.onImported,
  });

  final PeriodicReportType reportType;
  final DateTime? initialAnchor;
  final VoidCallback? onImported;

  @override
  State<PeriodicReportPanel> createState() => _PeriodicReportPanelState();
}

class _PeriodicReportPanelState extends State<PeriodicReportPanel> {
  final _responseController = TextEditingController();
  final _scrollController = ScrollController();
  late Future<_PeriodicReportViewData> _data = _load();
  DateTime? _anchor;
  PeriodicReportPreparation? _preparation;
  PeriodicReportPreview? _preview;
  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    _responseController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<_PeriodicReportViewData> _load() async {
    final container = AppRepositoryRegistry.container;
    final state = await container.operationState.requireCurrent();
    final operationDate = DateTime.parse(state.operationDate.value);
    _anchor ??=
        widget.initialAnchor ??
        _latestCompletedAnchor(widget.reportType, operationDate);
    final selected = _period(widget.reportType, _anchor!);
    final reports = await container.periodicReports.list(
      type: widget.reportType,
    );
    final dailyFacts = widget.reportType == PeriodicReportType.yearly
        ? const <DailyAggregateV1>[]
        : await container.dailyAggregates.getRange(
            _date(selected.start),
            _date(selected.end),
          );
    final monthlyFacts = widget.reportType != PeriodicReportType.yearly
        ? const <PeriodicReportRecord>[]
        : (await container.periodicReports.list(
                type: PeriodicReportType.monthly,
              ))
              .where(
                (report) =>
                    report.periodStart.startsWith('${selected.start.year}-'),
              )
              .toList();
    return _PeriodicReportViewData(
      operationDate: operationDate,
      selected: selected,
      reports: reports,
      dailyFacts: dailyFacts,
      monthlyFacts: monthlyFacts,
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_PeriodicReportViewData>(
    future: _data,
    builder: (context, snapshot) {
      if (!snapshot.hasData) {
        if (snapshot.hasError) {
          return Center(
            child: Text('PERIODIC REPORT UNAVAILABLE\n${snapshot.error}'),
          );
        }
        return const Center(child: CircularProgressIndicator());
      }
      final data = snapshot.requireData;
      final crt = BaseCampTerminalPaletteScope.maybeOf(context) != null;
      final selectedRecord = data.reports
          .where((value) => value.id == data.selected.id)
          .firstOrNull;
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              _ReportHeaderCard(
                reportType: widget.reportType,
                period: data.selected,
                report: selectedRecord,
                busy: _busy,
                canMoveNext: _period(
                  widget.reportType,
                  _moveAnchor(_anchor!, widget.reportType, 1),
                ).isCompleteAt(data.operationDate),
                onPrevious: () => _move(-1),
                onNext: () => _move(1),
                onCreate: _prepare,
              ),
              if (_preparation != null) ...[
                AppSpacing.gapMD,
                OperationCard(
                  key: const ValueKey('periodic-report-import-card'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionHeader(
                        icon: Symbols.auto_awesome,
                        title: 'REPORT IMPORT',
                      ),
                      AppSpacing.gapMD,
                      _ReportKey(
                        label: 'COPY PROMPT',
                        icon: Symbols.content_copy,
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: _preparation!.prompt),
                          );
                          if (mounted) {
                            setState(() => _message = 'PROMPT COPIED');
                          }
                        },
                      ),
                      AppSpacing.gapLG,
                      TextField(
                        key: const ValueKey('periodic-report-response-input'),
                        controller: _responseController,
                        minLines: 5,
                        maxLines: 12,
                        style: crt
                            ? (CommandConsoleTypographyScope.active(context)
                                      ? CommandConsoleTypography.body
                                      : consoleBody)
                                  .copyWith(fontSize: 13)
                            : null,
                        cursorColor: crt ? consoleGreen : null,
                        decoration: crt
                            ? const InputDecoration(
                                labelText: 'PASTE RESPONSE JSON',
                                floatingLabelBehavior:
                                    FloatingLabelBehavior.never,
                                labelStyle: TextStyle(color: Color(0xffa2c5a0)),
                                hintText: 'Strict JSON response only',
                                hintStyle: TextStyle(color: Color(0xffa2c5a0)),
                                filled: true,
                                fillColor: Color(0xff030b05),
                                border: OutlineInputBorder(),
                                enabledBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: consoleDivider),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: consoleGreen),
                                ),
                              )
                            : const InputDecoration(
                                labelText: 'CHATGPT RESPONSE JSON',
                                border: OutlineInputBorder(),
                              ),
                      ).inputFeedback(),
                      AppSpacing.gapMD,
                      _PeriodicResponseActionBar(
                        enabled: !_busy,
                        onPaste: _pasteResponse,
                        onClear: _clearResponse,
                        onValidate: _previewResponse,
                      ),
                    ],
                  ),
                ),
              ],
              if (_preview != null) ...[
                AppSpacing.gapMD,
                _PreviewCard(preview: _preview!, busy: _busy, onApply: _apply),
              ],
              if (selectedRecord != null) ...[
                AppSpacing.gapMD,
                _ReportViewer(
                  report: selectedRecord,
                  dailyFacts: data.dailyFacts,
                  monthlyFacts: data.monthlyFacts,
                  busy: _busy,
                  onCreateRevision: _prepare,
                ),
              ],
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Text(
                    _message!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: crt
                          ? consolePeak
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Future<void> _pasteResponse() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || data?.text == null) return;
    setState(() {
      _responseController.text = data!.text!;
      _preview = null;
      _message = null;
    });
  }

  void _clearResponse() {
    setState(() {
      _responseController.clear();
      _preview = null;
      _message = null;
    });
  }

  Future<void> _prepare() async {
    await _run(() async {
      _preparation = await PeriodicReportService().prepare(
        type: widget.reportType,
        anchor: _anchor!,
      );
      _preview = null;
      _message = 'FORMAL FACT PACKAGE READY';
    });
    if (!mounted || _preparation == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _previewResponse() => _run(() async {
    _preview = await PeriodicReportService().preview(
      type: widget.reportType,
      anchor: _anchor!,
      rawResponse: _responseController.text,
    );
    _message = 'RESPONSE VALIDATED';
  });

  Future<void> _apply() => _run(() async {
    await runPeriodicReportApplyPresentation(
      context,
      reportType: widget.reportType,
      task: () => PeriodicReportService().apply(_preview!),
    );
    _preview = null;
    _preparation = null;
    _responseController.clear();
    _message = 'REPORT IMPORTED';
    _data = _load();
    widget.onImported?.call();
  });

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } catch (error) {
      debugPrint('PERIODIC REPORT IMPORT: $error');
      _message = periodicReportErrorMessage(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _move(int direction) {
    setState(() {
      _anchor = _moveAnchor(_anchor!, widget.reportType, direction);
      _preparation = null;
      _preview = null;
      _message = null;
      _data = _load();
    });
    GlobalTouchRipple.previewFeedback(TouchFeedbackSound.pageFlip);
  }
}

@visibleForTesting
BaseCampCommunicationKind baseCampCommunicationKindForPeriodicReport(
  PeriodicReportType type,
) => switch (type) {
  PeriodicReportType.weekly => BaseCampCommunicationKind.weeklyReport,
  PeriodicReportType.monthly => BaseCampCommunicationKind.monthlyReport,
  PeriodicReportType.yearly => BaseCampCommunicationKind.yearlyReport,
};

@visibleForTesting
Future<T> runPeriodicReportApplyPresentation<T>(
  BuildContext context, {
  required PeriodicReportType reportType,
  required Future<T> Function() task,
}) {
  if (!BaseCampPresentation.isActive(context)) return task();
  return BaseCampCommunicationOverlay.run<T>(
    context,
    kind: baseCampCommunicationKindForPeriodicReport(reportType),
    task: task,
  );
}

@visibleForTesting
String periodicReportErrorMessage(Object error) {
  if (error is IncompletePeriodicReportException) {
    return 'この期間のデータはまだ確定していません。期間最終日の日次FINALIZE完了後に作成できます。';
  }
  if (error is FormatException &&
      error.message.toString().contains('completedAt precedes startedAt')) {
    return 'REPORT TIME INVALID';
  }
  return error.toString();
}

class _ReportHeaderCard extends StatelessWidget {
  const _ReportHeaderCard({
    required this.reportType,
    required this.period,
    required this.report,
    required this.busy,
    required this.canMoveNext,
    required this.onPrevious,
    required this.onNext,
    required this.onCreate,
  });

  final PeriodicReportType reportType;
  final OperationCalendarPeriod period;
  final PeriodicReportRecord? report;
  final bool busy;
  final bool canMoveNext;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseCamp = BaseCampTerminalPaletteScope.maybeOf(context) != null;
    return Container(
      key: const ValueKey('periodic-report-header-card'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: baseCamp
            ? consolePanel
            : theme.colorScheme.surfaceContainerHighest,
        border: baseCamp ? Border.all(color: consoleDivider) : null,
        borderRadius: BorderRadius.circular(baseCamp ? 3 : 16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                Symbols.calendar_month,
                key: const ValueKey('periodic-report-identity-icon'),
                color: theme.colorScheme.primary,
                size: 28,
              ),
              AppSpacing.gapSM,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_label(reportType)} REPORT',
                      key: const ValueKey('periodic-report-identity-title'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                    if (report != null) ...[
                      AppSpacing.gapXS,
                      Text(
                        periodicReportPresentationIdentity(
                          reportType,
                          report!.periodStart,
                          report!.revision,
                        ),
                        key: const ValueKey('periodic-report-presentation-id'),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          AppSpacing.gapMD,
          Container(
            decoration: baseCamp ? consoleRecess : null,
            child: Row(
              children: [
                if (baseCamp)
                  Tooltip(
                    message: 'PREVIOUS PERIOD',
                    child: BaseCampAccessKey(
                      label: '<',
                      width: 44,
                      onPressed: busy ? null : onPrevious,
                    ),
                  )
                else
                  IconButton(
                    tooltip: 'PREVIOUS PERIOD',
                    onPressed: busy ? null : onPrevious,
                    icon: const Icon(Icons.chevron_left),
                  ).actionableFeedback(role: ActionableFeedbackRole.silent),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        _targetPeriodLabel(reportType, period),
                        textAlign: TextAlign.center,
                        key: const ValueKey('periodic-report-navigator-label'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (baseCamp)
                  Tooltip(
                    message: 'NEXT PERIOD',
                    child: BaseCampAccessKey(
                      label: '>',
                      width: 44,
                      onPressed: busy || !canMoveNext ? null : onNext,
                    ),
                  )
                else
                  IconButton(
                    tooltip: 'NEXT PERIOD',
                    onPressed: busy || !canMoveNext ? null : onNext,
                    icon: const Icon(Icons.chevron_right),
                  ).actionableFeedback(role: ActionableFeedbackRole.silent),
              ],
            ),
          ),
          if (report == null) ...[
            AppSpacing.gapLG,
            if (baseCamp)
              BaseCampAccessKey(
                label: 'CREATE REPORT',
                onPressed: busy ? null : onCreate,
              )
            else
              OperationButton(
                text: 'CREATE REPORT',
                icon: Symbols.auto_awesome,
                onPressed: busy ? null : onCreate,
              ),
          ],
        ],
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.preview,
    required this.busy,
    required this.onApply,
  });

  final PeriodicReportPreview preview;
  final bool busy;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) => OperationCard(
    key: const ValueKey('periodic-report-preview-card'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _CardTitle(icon: Symbols.preview, title: 'IMPORT PREVIEW'),
        AppSpacing.gapMD,
        _ReadableText(preview.analysis.overallSummary),
        AppSpacing.gapLG,
        Text(
          'NEXT PERIOD FOCUS',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        AppSpacing.gapSM,
        _ReadableText(preview.analysis.nextPeriodFocus),
        AppSpacing.gapLG,
        _ReportKey(
          label: preview.disposition == ReportSyncHistoryResult.noChange
              ? 'NO CHANGES'
              : 'IMPORT REPORT',
          icon: Symbols.download,
          onPressed:
              busy || preview.disposition == ReportSyncHistoryResult.noChange
              ? null
              : onApply,
        ),
      ],
    ),
  );
}

class _PeriodicResponseActionBar extends StatelessWidget {
  const _PeriodicResponseActionBar({
    required this.enabled,
    required this.onPaste,
    required this.onClear,
    required this.onValidate,
  });

  final bool enabled;
  final VoidCallback onPaste;
  final VoidCallback onClear;
  final VoidCallback onValidate;

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey('periodic-report-response-action-bar'),
    children: [
      Expanded(
        child: _ResponseActionButton(
          icon: Symbols.content_paste,
          label: 'PASTE',
          onPressed: enabled ? onPaste : null,
        ),
      ),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: _ResponseActionButton(
          icon: Symbols.backspace,
          label: 'CLEAR',
          onPressed: enabled ? onClear : null,
        ),
      ),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: _ResponseActionButton(
          icon: Symbols.fact_check,
          label: 'VALIDATE',
          onPressed: enabled ? onValidate : null,
        ),
      ),
    ],
  );
}

class _ResponseActionButton extends StatelessWidget {
  const _ResponseActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) =>
      BaseCampTerminalPaletteScope.maybeOf(context) != null
      ? BaseCampAccessKey(
          label: label,
          onPressed: onPressed,
        ).actionableFeedback(enabled: onPressed != null)
      : SizedBox(
          height: 44,
          child: OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18),
                  const SizedBox(width: AppSpacing.xs),
                  Text(label),
                ],
              ),
            ),
          ).actionableFeedback(),
        );
}

class _ReportKey extends StatelessWidget {
  const _ReportKey({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) =>
      BaseCampTerminalPaletteScope.maybeOf(context) != null
      ? BaseCampAccessKey(
          label: label,
          onPressed: onPressed,
        ).actionableFeedback(enabled: onPressed != null)
      : OperationButton(text: label, icon: icon, onPressed: onPressed);
}

class _ReportViewer extends StatelessWidget {
  const _ReportViewer({
    required this.report,
    required this.dailyFacts,
    required this.monthlyFacts,
    required this.busy,
    required this.onCreateRevision,
  });

  final PeriodicReportRecord report;
  final List<DailyAggregateV1> dailyFacts;
  final List<PeriodicReportRecord> monthlyFacts;
  final bool busy;
  final VoidCallback onCreateRevision;

  @override
  Widget build(BuildContext context) {
    final cards = <Widget?>[
      _section(
        key: 'overall-summary',
        icon: Symbols.summarize,
        title: 'OVERALL SUMMARY',
        text: report.analysis.overallSummary,
      ),
      _section(
        key: 'body',
        icon: Symbols.monitor_weight,
        title: 'BODY',
        text: report.analysis.body,
        children: [
          if (BaseCampTerminalPaletteScope.maybeOf(context) != null)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _metricSummary('weightKg', 'WEIGHT', 'kg')),
                  const VerticalDivider(color: consoleDivider, width: 12),
                  Expanded(
                    child: _metricSummary('bodyFatPercent', 'BODY FAT', '%'),
                  ),
                ],
              ),
            )
          else ...[
            _metricSummary('weightKg', 'WEIGHT', 'kg'),
            _metricSummary('bodyFatPercent', 'BODY FAT', '%'),
          ],
          _metricChart(
            metricKey: 'weightKg',
            title: 'WEIGHT TREND',
            unit: 'kg',
            dailyValue: (fact) => fact.weightKg,
            metricColorKey: HistoryMetricColorKey.weight,
          ),
          _metricChart(
            metricKey: 'bodyFatPercent',
            title: 'BODY FAT TREND',
            unit: '%',
            dailyValue: (fact) => fact.bodyFatPercent,
            metricColorKey: HistoryMetricColorKey.bodyFat,
          ),
        ],
      ),
      _section(
        key: 'nutrition',
        icon: Symbols.restaurant,
        title: 'NUTRITION',
        text: report.analysis.nutrition,
        children: [
          _metricSummary('intakeCaloriesKcal', 'CALORIES', 'kcal'),
          _metricSummary('proteinG', 'PROTEIN', 'g'),
          _metricSummary('fatG', 'FAT', 'g'),
          _metricSummary('carbsG', 'CARBOHYDRATE', 'g'),
          _metricChart(
            metricKey: 'intakeCaloriesKcal',
            title: 'CALORIES',
            unit: 'kcal',
            dailyValue: (fact) => fact.intakeCaloriesKcal,
            metricColorKey: HistoryMetricColorKey.intakeCalories,
          ),
        ],
      ),
      _section(
        key: 'calorie-balance',
        icon: Symbols.balance,
        title: 'CALORIE BALANCE',
        text: report.analysis.calorieBalance,
        children: [
          _weightChangeComparison(),
          _metricSummary('calorieBalanceKcal', 'BALANCE', 'kcal'),
          _metricChart(
            metricKey: 'calorieBalanceKcal',
            title: 'DEFICIT / SURPLUS',
            unit: 'kcal',
            dailyValue: (fact) => fact.estimatedCalorieBalanceKcal,
            yearlyTotal: true,
            metricColorKey: HistoryMetricColorKey.calorieBalance,
          ),
        ],
      ),
      _section(
        key: 'activity',
        icon: Symbols.directions_walk,
        title: 'ACTIVITY',
        text: report.analysis.activity,
        children: [
          _metricSummary('officialSteps', 'STEPS', '', integer: true),
          _metricChart(
            metricKey: 'officialSteps',
            title: 'STEPS',
            unit: 'steps',
            dailyValue: (fact) => fact.officialSteps?.toDouble(),
          ),
        ],
      ),
      _section(
        key: 'recovery',
        icon: Symbols.bedtime,
        title: 'RECOVERY',
        text: report.analysis.recovery,
        children: [
          _durationMetricSummary('sleepDurationMinutes', 'SLEEP DURATION'),
          _metricSummary('sleepScore', 'SLEEP SCORE', ''),
          _metricChart(
            metricKey: 'sleepDurationMinutes',
            title: 'SLEEP DURATION',
            unit: 'H:MM',
            dailyValue: (fact) => fact.sleepDurationMinutes?.toDouble(),
            valueFormatter: periodicReportDurationMinutes,
          ),
          _metricChart(
            metricKey: 'sleepScore',
            title: 'SLEEP SCORE',
            unit: '',
            dailyValue: (fact) => fact.sleepScore?.toDouble(),
          ),
        ],
      ),
      _section(
        key: 'training',
        icon: Symbols.fitness_center,
        title: 'TRAINING',
        text: report.analysis.training,
        children: [
          _integerFacts([
            ('SESSIONS', report.facts.trainingSessionCount),
            ('TRAINING DAYS', report.facts.trainingDays),
          ]),
          _weeklyTrainingChart(),
          if (report.facts.exercisesPerformed.isNotEmpty)
            _FactLine(
              label: 'EXERCISES',
              value: report.facts.exercisesPerformed
                  .map(exerciseDisplayName)
                  .join(' / '),
            ),
          _monthlyCountChart(),
        ],
      ),
      _section(
        key: 'condition',
        icon: Symbols.barefoot,
        title: 'CONDITION',
        text: report.analysis.condition,
        children: [
          _weeklyConditionChart(),
          _metricSummary('conditionLevel', 'CONDITION LEVEL', ''),
        ],
      ),
      _section(
        key: 'operation',
        icon: Symbols.monitor_heart,
        title: 'OPERATION',
        text: report.analysis.operation,
        children: [
          _operationMetricCards(),
          if (report.facts.operationStatusCounts.isNotEmpty)
            _FactLine(
              label: 'STATUS DISTRIBUTION',
              value: report.facts.operationStatusCounts.entries
                  .map((entry) => '${entry.key} ${entry.value}')
                  .join(' / '),
            ),
          if (report.facts.missingDailyDates.isNotEmpty)
            _FactLine(
              label: 'MISSING DAYS',
              value: report.facts.missingDailyDates.join(', '),
            ),
          if (report.facts.missingMonthlyFactIds.isNotEmpty)
            _FactLine(
              label: 'MISSING MONTHS',
              value: report.facts.missingMonthlyFactIds
                  .map((id) => id.substring(id.length - 7))
                  .join(', '),
            ),
        ],
      ),
      _section(
        key: 'next-period-focus',
        icon: Symbols.flag,
        title: 'NEXT PERIOD FOCUS',
        text: report.analysis.nextPeriodFocus,
      ),
    ].whereType<Widget>().toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, card) in cards.indexed) ...[
          if (index > 0) AppSpacing.gapMD,
          card,
        ],
        AppSpacing.gapLG,
        if (BaseCampTerminalPaletteScope.maybeOf(context) != null)
          _ReportKey(
            key: const ValueKey('periodic-report-create-revision'),
            label: 'CREATE REVISION',
            icon: Symbols.auto_awesome,
            onPressed: busy ? null : onCreateRevision,
          )
        else
          OperationButton(
            key: const ValueKey('periodic-report-create-revision'),
            text: 'CREATE REVISION',
            icon: Symbols.auto_awesome,
            onPressed: busy ? null : onCreateRevision,
          ),
        if (report.previousRevisions.isNotEmpty) ...[
          AppSpacing.gapMD,
          OperationCard(
            key: const ValueKey('periodic-report-previous-revisions'),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('PREVIOUS REVISIONS'),
              children: [
                for (final revision in report.previousRevisions.reversed)
                  ListTile(
                    title: Text(
                      ReportHumanPresentation.revisionLabel(revision.revision),
                    ),
                    subtitle: Text(revision.analysis.overallSummary),
                  ),
              ],
            ),
          ),
        ],
        if (report.archivedRevisions.isNotEmpty) ...[
          AppSpacing.gapSM,
          const Text('OLDER REVISION DETAIL ARCHIVED / NOT AVAILABLE'),
        ],
      ],
    );
  }

  Widget? _section({
    required String key,
    required IconData icon,
    required String title,
    required String text,
    List<Widget> children = const [],
  }) {
    final visibleChildren = children.where(_hasContent).toList();
    if (text.trim().isEmpty && visibleChildren.isEmpty) return null;
    return OperationCard(
      key: ValueKey('periodic-report-section-$key'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(icon: icon, title: title),
          if (text.trim().isNotEmpty) ...[
            AppSpacing.gapMD,
            _ReadableText(text),
          ],
          ...visibleChildren,
        ],
      ),
    );
  }

  bool _hasContent(Widget child) =>
      child is! SizedBox ||
      child.width != 0 ||
      child.height != 0 ||
      child.child != null;

  Widget _metricSummary(
    String key,
    String label,
    String unit, {
    bool integer = false,
  }) {
    final metric = report.facts.metrics[key];
    if (metric == null) return const SizedBox.shrink();
    final values = <String>[];
    if (metric.total != null) {
      values.add(
        'TOTAL ${integer ? periodicReportInteger(metric.total!) : periodicReportDecimal(metric.total!)}',
      );
    }
    if (metric.average != null) {
      values.add(
        'AVERAGE ${integer ? periodicReportInteger(metric.average!) : periodicReportDecimal(metric.average!)}',
      );
    }
    if (metric.change != null) {
      values.add('CHANGE ${periodicReportSignedDecimal(metric.change!)}');
    }
    if (values.isEmpty) return const SizedBox.shrink();
    return _FactLine(
      label: label,
      value: '${values.join(' / ')}${unit.isEmpty ? '' : ' $unit'}',
      instrumentValue: (metric.average ?? metric.total ?? metric.change)
          ?.toDouble(),
      unit: unit,
      integer: integer,
      signed: metric.average == null && metric.total == null,
    );
  }

  Widget _durationMetricSummary(String key, String label) {
    final metric = report.facts.metrics[key];
    if (metric == null) return const SizedBox.shrink();
    final values = <String>[];
    if (metric.average != null) {
      values.add('AVERAGE ${periodicReportDurationMinutes(metric.average!)}');
    }
    if (metric.minimum != null) {
      values.add('MIN ${periodicReportDurationMinutes(metric.minimum!)}');
    }
    if (metric.maximum != null) {
      values.add('MAX ${periodicReportDurationMinutes(metric.maximum!)}');
    }
    if (values.isEmpty) return const SizedBox.shrink();
    return _FactLine(label: label, value: values.join(' / '));
  }

  Widget _weightChangeComparison() {
    final theoretical = report.facts.theoreticalWeightChangeKg;
    final actual = report.facts.actualWeightChangeKg;
    if (theoretical == null && actual == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        children: [
          if (theoretical != null)
            _ComparisonValue(
              label: 'THEORETICAL',
              value: '${periodicReportDecimal(theoretical)} kg',
            ),
          if (actual != null)
            _ComparisonValue(
              label: 'ACTUAL',
              value: '${periodicReportDecimal(actual)} kg',
            ),
        ],
      ),
    );
  }

  Widget _integerFacts(List<(String, int)> values) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: Wrap(
      spacing: AppSpacing.lg,
      runSpacing: AppSpacing.sm,
      children: [
        for (final value in values)
          Text('${value.$1}  ${value.$2}', key: ValueKey(value.$1)),
      ],
    ),
  );

  Widget _metricChart({
    required String metricKey,
    required String title,
    required String unit,
    required double? Function(DailyAggregateV1) dailyValue,
    bool yearlyTotal = false,
    String Function(double value)? valueFormatter,
    HistoryMetricColorKey? metricColorKey,
  }) {
    final points = <PeriodicReportChartPoint>[];
    if (report.reportType == PeriodicReportType.yearly) {
      for (final monthly in monthlyFacts) {
        final metric = monthly.facts.metrics[metricKey];
        final value = yearlyTotal ? metric?.total : metric?.average;
        if (value == null) continue;
        final month = DateTime.parse(monthly.periodStart).month;
        points.add(
          PeriodicReportChartPoint(
            x: month - 1,
            label: _months[month - 1],
            value: value,
          ),
        );
      }
    } else {
      final start = DateTime.parse(report.periodStart);
      for (final fact in dailyFacts) {
        final value = dailyValue(fact);
        if (value == null) continue;
        final date = DateTime.parse(fact.operationDate);
        final x = date.difference(start).inDays;
        points.add(
          PeriodicReportChartPoint(
            x: x,
            label: report.reportType == PeriodicReportType.weekly
                ? _weekdays[date.weekday - 1]
                : '${date.day}',
            value: value,
          ),
        );
      }
    }
    if (points.isEmpty) return const SizedBox.shrink();
    points.sort((a, b) => a.x.compareTo(b.x));
    return PeriodicReportChart(
      key: ValueKey('periodic-report-chart-$metricKey'),
      title: title,
      unit: unit,
      points: points,
      maximumIndex: report.reportType == PeriodicReportType.yearly
          ? 11
          : report.facts.expectedDailyCount - 1,
      valueFormatter: valueFormatter,
      metricColorKey: metricColorKey,
    );
  }

  Widget _monthlyCountChart() {
    if (report.reportType != PeriodicReportType.yearly) {
      return const SizedBox.shrink();
    }
    final points = <PeriodicReportChartPoint>[];
    for (final monthly in monthlyFacts) {
      final month = DateTime.parse(monthly.periodStart).month;
      points.add(
        PeriodicReportChartPoint(
          x: month - 1,
          label: _months[month - 1],
          value: monthly.facts.trainingSessionCount.toDouble(),
        ),
      );
    }
    if (points.isEmpty) return const SizedBox.shrink();
    points.sort((a, b) => a.x.compareTo(b.x));
    return PeriodicReportChart(
      key: const ValueKey('periodic-report-chart-trainingSessionCount'),
      title: 'SESSION COUNT',
      unit: 'sessions',
      points: points,
      maximumIndex: 11,
    );
  }

  Widget _weeklyTrainingChart() {
    if (report.reportType != PeriodicReportType.weekly) {
      return const SizedBox.shrink();
    }
    return PeriodicReportBarChart(
      key: const ValueKey('periodic-report-chart-weekly-training'),
      title: 'TRAINING DAYS',
      maximumValue: 1,
      semanticLabel: '週間トレーニング記録',
      points: _weeklyPoints(
        (fact) => fact.trainingPerformed == true ? 1 : 0,
        (fact) => fact.trainingPerformed == true ? '記録あり' : '記録なし',
      ),
    );
  }

  Widget _weeklyConditionChart() {
    if (report.reportType != PeriodicReportType.weekly) {
      return const SizedBox.shrink();
    }
    return PeriodicReportBarChart(
      key: const ValueKey('periodic-report-chart-weekly-condition'),
      title: 'CONDITION LEVEL',
      maximumValue: 5,
      semanticLabel: '週間コンディションレベル',
      points: _weeklyPoints(
        (fact) => fact.plantarFasciitisLevel?.toDouble(),
        (fact) => fact.plantarFasciitisLevel == null
            ? '記録なし'
            : 'LV.${fact.plantarFasciitisLevel}',
      ),
    );
  }

  List<PeriodicReportBarChartPoint> _weeklyPoints(
    double? Function(DailyAggregateV1 fact) valueOf,
    String Function(DailyAggregateV1 fact) tooltipOf,
  ) {
    final start = DateTime.parse(report.periodStart);
    final byDate = {for (final fact in dailyFacts) fact.operationDate: fact};
    return [
      for (var index = 0; index < 7; index++)
        () {
          final date = start.add(Duration(days: index));
          final fact = byDate[_date(date)];
          return PeriodicReportBarChartPoint(
            x: index,
            label: index == 0 || date.month != start.month
                ? '${date.month}/${date.day}'
                : '${date.day}',
            value: fact == null ? null : valueOf(fact),
            tooltip: fact == null ? '記録なし' : tooltipOf(fact),
          );
        }(),
    ];
  }

  Widget _operationMetricCards() {
    final available = report.facts.availableDailyCount;
    final expected = report.facts.expectedDailyCount;
    final rate = expected == 0
        ? '—'
        : '${(available / expected * 100).round()}%';
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Row(
        children: [
          _OperationMetricCard(label: 'AVAILABLE DAYS', value: '$available'),
          const SizedBox(width: AppSpacing.xs),
          _OperationMetricCard(label: 'EXPECTED DAYS', value: '$expected'),
          const SizedBox(width: AppSpacing.xs),
          _OperationMetricCard(label: 'ACHIEVEMENT RATE', value: rate),
        ],
      ),
    );
  }
}

class _OperationMetricCard extends StatelessWidget {
  const _OperationMetricCard({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      height: 72,
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(label, style: Theme.of(context).textTheme.labelSmall),
          ),
          const Spacer(),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    ),
  );
}

class _CardTitle extends StatelessWidget {
  const _CardTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 21, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
      ),
    ],
  );
}

class _ReadableText extends StatelessWidget {
  const _ReadableText(this.value);

  final String value;

  @override
  Widget build(BuildContext context) =>
      BaseCampTerminalPaletteScope.maybeOf(context) != null
      ? Text(
          value,
          style:
              (CommandConsoleTypographyScope.active(context)
                      ? CommandConsoleTypography.body
                      : consoleBody)
                  .copyWith(fontSize: 13),
        )
      : MixedScriptText(
          value,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.55),
        );
}

class _FactLine extends StatelessWidget {
  const _FactLine({
    required this.label,
    required this.value,
    this.instrumentValue,
    this.unit = '',
    this.integer = false,
    this.signed = false,
  });

  final String label;
  final String value;
  final double? instrumentValue;
  final String unit;
  final bool integer, signed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        AppSpacing.gapXS,
        if (BaseCampTerminalPaletteScope.maybeOf(context) != null &&
            instrumentValue != null &&
            instrumentValue!.isFinite)
          BaseCampVisibleReveal(
            selected: true,
            builder: (entry) => AnimatedBuilder(
              animation: entry,
              builder: (context, _) {
                final number = instrumentValue! * entry.value;
                final label = integer
                    ? periodicReportInteger(number)
                    : signed
                    ? periodicReportSignedDecimal(number)
                    : periodicReportDecimal(number);
                return ExcludeSemantics(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '$label $unit',
                      style:
                          (CommandConsoleTypographyScope.active(context)
                                  ? CommandConsoleTypography.label
                                  : consoleLabel)(23, consolePeak)
                              .copyWith(fontStyle: FontStyle.italic),
                    ),
                  ),
                );
              },
            ),
          ),
        MixedScriptText(value),
      ],
    ),
  );
}

class _ComparisonValue extends StatelessWidget {
  const _ComparisonValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 132),
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        AppSpacing.gapXS,
        Text(
          value,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _PeriodicReportViewData {
  const _PeriodicReportViewData({
    required this.operationDate,
    required this.selected,
    required this.reports,
    required this.dailyFacts,
    required this.monthlyFacts,
  });

  final DateTime operationDate;
  final OperationCalendarPeriod selected;
  final List<PeriodicReportRecord> reports;
  final List<DailyAggregateV1> dailyFacts;
  final List<PeriodicReportRecord> monthlyFacts;
}

DateTime _latestCompletedAnchor(PeriodicReportType type, DateTime date) {
  final current = _period(type, date);
  return current.isCompleteAt(date) ? date : current.previous().start;
}

DateTime _moveAnchor(DateTime anchor, PeriodicReportType type, int direction) =>
    switch (type) {
      PeriodicReportType.weekly => anchor.add(Duration(days: 7 * direction)),
      PeriodicReportType.monthly => DateTime(
        anchor.year,
        anchor.month + direction,
        1,
      ),
      PeriodicReportType.yearly => DateTime(anchor.year + direction, 1, 1),
    };

OperationCalendarPeriod _period(PeriodicReportType type, DateTime anchor) =>
    switch (type) {
      PeriodicReportType.weekly => OperationCalendarPeriod.week(anchor),
      PeriodicReportType.monthly => OperationCalendarPeriod.month(anchor),
      PeriodicReportType.yearly => OperationCalendarPeriod.year(anchor),
    };

String _label(PeriodicReportType type) => type.stableId.toUpperCase();
String _date(DateTime value) => value.toIso8601String().substring(0, 10);

@visibleForTesting
String periodicReportPresentationIdentity(
  PeriodicReportType type,
  String periodStart,
  int revision,
) => ReportHumanPresentation.recordIdentity(switch (type) {
  PeriodicReportType.weekly => 'WR-$periodStart',
  PeriodicReportType.monthly => 'MR-${periodStart.substring(0, 7)}',
  PeriodicReportType.yearly => 'YR-${periodStart.substring(0, 4)}',
}, revision);

String _targetPeriodLabel(
  PeriodicReportType type,
  OperationCalendarPeriod period,
) => switch (type) {
  PeriodicReportType.weekly => '${_date(period.start)} — ${_date(period.end)}',
  PeriodicReportType.monthly => _date(period.start).substring(0, 7),
  PeriodicReportType.yearly => '${period.start.year}',
};

const _weekdays = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
const _months = [
  'JAN',
  'FEB',
  'MAR',
  'APR',
  'MAY',
  'JUN',
  'JUL',
  'AUG',
  'SEP',
  'OCT',
  'NOV',
  'DEC',
];
