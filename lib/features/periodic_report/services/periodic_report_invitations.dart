import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/models/operation_calendar_period.dart';
import '../../../core/services/system_diagnostics.dart';
import '../../../core/widgets/startup_gate.dart';
import '../../operation_date/models/operation_local_date.dart';
import '../../repositories/app_repository_container.dart';
import '../../report_sync/models/formal_record_change.dart';
import '../../themes/base_camp/widgets/base_camp_operation_panel.dart';
import '../models/periodic_report.dart';
import '../pages/periodic_report_page.dart';
import 'periodic_report_service.dart';

class PeriodicReportRequirement {
  const PeriodicReportRequirement(this.type, this.period);

  final PeriodicReportType type;
  final OperationCalendarPeriod period;
}

/// Bounded to the latest completed period of each type.
Future<List<PeriodicReportRequirement>> outstandingPeriodicReports({
  required OperationLocalDate operationDate,
  required DateTime now,
  required Future<bool> Function(String id) reportExists,
  required Future<bool> Function(
    PeriodicReportType type,
    DateTime anchor,
    DateTime operationDate,
  )
  hasSource,
  Set<String> suppressed = const {},
}) async {
  final tokyo = now.toUtc().add(const Duration(hours: 9));
  final civilDate = DateTime.utc(tokyo.year, tokyo.month, tokyo.day);
  final date = operationDate.asUtcDate;
  final boundary = date.isBefore(civilDate) ? date : civilDate;
  return [
    for (final (type, period) in _completedPeriods(boundary))
      if (!suppressed.contains(period.id) &&
          !await reportExists(period.id) &&
          await hasSource(type, period.start, boundary))
        PeriodicReportRequirement(type, period),
  ];
}

List<(PeriodicReportType, OperationCalendarPeriod)> _completedPeriods(
  DateTime boundary,
) => [
  (
    PeriodicReportType.weekly,
    OperationCalendarPeriod.week(boundary).previous(),
  ),
  (
    PeriodicReportType.monthly,
    OperationCalendarPeriod.month(boundary).previous(),
  ),
  (
    PeriodicReportType.yearly,
    OperationCalendarPeriod.year(boundary).previous(),
  ),
];

/// Existing foreground confirmation channel, shared by both Dashboard
/// presentations. No work is awaited by initial layout or repository setup.
class PeriodicReportInvitations extends StatefulWidget {
  const PeriodicReportInvitations({
    super.key,
    required this.child,
    required this.dashboardReady,
    required this.presentedThisSession,
    this.clock,
  });

  final Widget child;
  final ValueListenable<bool> dashboardReady;
  final Set<String> presentedThisSession;
  final DateTime Function()? clock;

  @override
  State<PeriodicReportInvitations> createState() =>
      _PeriodicReportInvitationsState();
}

class _PeriodicReportInvitationsState extends State<PeriodicReportInvitations>
    with WidgetsBindingObserver {
  bool _scheduled = false;
  bool _running = false;
  bool _dirty = false;
  bool _visible = false;
  Timer? _deferredReconciliation;
  Timer? _midnight;
  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    formalRecordChangeNotifier.addListener(_onFormalRecordChange);
    widget.dashboardReady.addListener(_request);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        !StartupGate.blocksDashboard(context);
    if (_visible != current) {
      _visible = current;
      if (current) _request();
      _scheduleMidnight();
    }
  }

  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  void _onFormalRecordChange() {
    final kind = formalRecordChangeNotifier.value.kind;
    if (kind == FormalRecordKind.dailyFinalized ||
        kind == FormalRecordKind.periodicReport) {
      _request();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _scheduleMidnight();
    if (state == AppLifecycleState.resumed) _request();
  }

  // One shot at the next JST boundary, only while the Dashboard is visible.
  void _scheduleMidnight() {
    _midnight?.cancel();
    if (!_visible || !_foreground) return;
    final now = _now.toUtc();
    final tokyo = now.add(const Duration(hours: 9));
    final next = DateTime.utc(
      tokyo.year,
      tokyo.month,
      tokyo.day + 1,
    ).subtract(const Duration(hours: 9));
    _midnight = Timer(next.difference(now), () {
      _request();
      _scheduleMidnight();
    });
  }

  void _request() {
    if (!widget.dashboardReady.value ||
        !_visible ||
        !_foreground ||
        !AppRepositoryRegistry.hasContainer) {
      return;
    }
    _dirty = true;
    if (_running || _scheduled) return;
    _scheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      // Give the first Dashboard frame a chance to reach the compositor
      // before starting repository acquisition.
      if (!mounted) return;
      _deferredReconciliation = Timer(Duration.zero, () {
        _scheduled = false;
        unawaited(_reconcile());
      });
    });
    binding.ensureVisualUpdate();
  }

  Future<void> _reconcile() async {
    if (!_visible || !_foreground) return;
    _running = true;
    _dirty = false;
    final stopwatch = Stopwatch()..start();
    try {
      final repositories = AppRepositoryRegistry.container;
      final state = await repositories.operationState.requireCurrent();
      final service = PeriodicReportService(container: repositories);
      final outstanding = await outstandingPeriodicReports(
        operationDate: state.operationDate,
        now: _now,
        reportExists: (id) async =>
            await repositories.periodicReports.read(id) != null,
        hasSource: service.hasInvitationSource,
        suppressed: widget.presentedThisSession,
      );
      if (outstanding.isEmpty || !mounted || !_visible || !_foreground) return;
      final next = outstanding.first;
      if (await repositories.periodicReports.read(next.period.id) != null) {
        _dirty = true;
        return;
      }
      if (!mounted ||
          !_visible ||
          !_foreground ||
          ModalRoute.isCurrentOf(context) == false ||
          !widget.presentedThisSession.add(next.period.id)) {
        return;
      }
      final name = next.type.stableId.toUpperCase();
      stopwatch.stop();
      var presented = false;
      final bool opened;
      try {
        opened = await showBaseCampOperationConfirmation(
          context,
          title: 'CREATE $name REPORT',
          message:
              '確定した期間（${_date(next.period.start)} ～ ${_date(next.period.end)}）のレポート作成へ進みます。',
          confirmLabel: 'YES',
          cancelLabel: 'NO',
          barrierDismissible: false,
          useRootNavigator: false,
          onPresented: () => presented = true,
        );
      } finally {
        if (!presented) widget.presentedThisSession.remove(next.period.id);
      }
      if (!mounted || !_foreground) return;
      if (opened) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => PeriodicReportPage(
              initialType: next.type,
              initialAnchor: next.period.start,
            ),
          ),
        );
      }
      // Keep concurrent periods independent and present at most one at a time.
      _dirty = _dirty || presented;
    } catch (_) {
      SystemDiagnostics.instance.record(
        'PERIODIC_REPORT',
        'RECONCILIATION_FAILED',
      );
    } finally {
      _running = false;
      SystemDiagnostics.instance.record(
        'PERIODIC_REPORT',
        'RECONCILIATION_COMPLETE',
        fields: {'durationMs': stopwatch.elapsedMilliseconds},
      );
      if (mounted && _dirty) _request();
    }
  }

  static String _date(DateTime date) => date.toIso8601String().substring(0, 10);

  @override
  void dispose() {
    _midnight?.cancel();
    _deferredReconciliation?.cancel();
    widget.dashboardReady.removeListener(_request);
    formalRecordChangeNotifier.removeListener(_onFormalRecordChange);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
