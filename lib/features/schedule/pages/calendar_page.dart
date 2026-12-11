import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/widgets/operation_app_bar.dart';
import '../../../core/widgets/presentation_capabilities.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/navigation/app_routes.dart';
import '../../../core/services/touch_ripple_audio.dart';
import '../../../core/widgets/holographic_ambient_background.dart';
import '../../../core/widgets/global_touch_ripple.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/loading/or_loading_surface.dart';
import '../../repositories/app_repository_container.dart';
import '../../operation_date/services/japanese_holiday_reference_service.dart';
import '../../reminders/models/reminder_occurrence.dart';
import '../../reminders/models/reminder_definition.dart';
import '../../reminders/services/legacy_reminder_migration_service.dart';
import '../../reminders/services/reminder_occurrence_service.dart';
import '../../notifications/models/notification_configuration.dart';
import '../../notifications/services/notification_profile_controller.dart';
import '../../notifications/widgets/shared_notification_editor.dart';
import '../widgets/shared_time_picker.dart';
import '../widgets/shared_date_time_recurrence_editor.dart';
import '../../weather/weather_models.dart';
import '../../weather/weather_link.dart';
import '../../weather/weather_service.dart';
import '../../themes/base_camp/base_camp_presentation.dart';
import '../../themes/base_camp/base_camp_retro_terminal.dart';
import '../../themes/base_camp/widgets/base_camp_operation_panel.dart';
import '../../themes/base_camp/widgets/base_camp_terminal_popup.dart';
import '../clock_dial_geometry.dart';
import '../models/schedule_record.dart';
import '../models/schedule_plan_revision.dart';
import '../services/schedule_recurrence_service.dart';
import '../weather_forecast_summary.dart';

enum CalendarAmbientContext { status }

/// Static AppBar title shared by the Dashboard and STATUS calendar routes.
/// It only draws within the existing centered title slot.
class CalendarRingBinderTitle extends StatelessWidget {
  const CalendarRingBinderTitle({super.key});

  static const Size preferredSize = Size(164, 46);

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'CALENDAR',
    child: ExcludeSemantics(
      child: SizedBox(
        width: preferredSize.width,
        height: preferredSize.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const RepaintBoundary(
              child: CustomPaint(painter: _CalendarRingBinderPainter()),
            ),
            const Positioned(
              left: 10,
              top: 15,
              right: 10,
              bottom: 3,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'CALENDAR',
                    style: TextStyle(
                      color: Color(0xffe2f9ff),
                      fontFamily: 'ShareTechMono',
                      fontSize: 18,
                      fontWeight: FontWeight.w400,
                      letterSpacing: 1.6,
                      height: 1,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CalendarRingBinderPainter extends CustomPainter {
  const _CalendarRingBinderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const ringCount = 5;
    const ringHalfWidth = 2.15;
    const ringTop = 5.0;
    const ringShoulder = 6.8;
    const ringFoot = 14.1;
    final first = size.width * .17;
    final spacing = size.width * .165;

    // The rear arch sits behind the paper. The exposed 3.0px section above
    // the plate gives each binder a compact vertical U rather than a clip.
    for (var index = 0; index < ringCount; index++) {
      final x = first + spacing * index;
      final rearArch = Path()
        ..moveTo(x - ringHalfWidth, ringShoulder)
        ..cubicTo(
          x - ringHalfWidth,
          ringTop,
          x + ringHalfWidth,
          ringTop,
          x + ringHalfWidth,
          ringShoulder,
        );
      canvas.drawPath(
        rearArch,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.05
          ..shader =
              const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Color(0xff536f7e),
                  Color(0xffc3e4ed),
                  Color(0xff4e6c7b),
                ],
              ).createShader(
                Rect.fromCenter(
                  center: Offset(x, ringShoulder),
                  width: ringHalfWidth * 2 + 1,
                  height: 4,
                ),
              ),
      );
    }

    final plate = RRect.fromRectAndRadius(
      Rect.fromLTWH(3.5, 8, size.width - 7, size.height - 10),
      const Radius.circular(5),
    );
    final header = Rect.fromLTWH(4.5, 8.8, size.width - 9, 8.5);

    canvas.drawRRect(
      plate,
      Paint()
        ..color = const Color(0xff1b2d3a).withValues(alpha: .82)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawRRect(
      plate,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xe92e4658), Color(0xe914222f)],
        ).createShader(plate.outerRect),
    );
    canvas.save();
    canvas.clipRRect(plate);
    canvas.drawRect(
      header,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xd94f6c7e), Color(0xc52b4354)],
        ).createShader(header),
    );
    canvas.drawLine(
      Offset(header.left, header.bottom),
      Offset(header.right, header.bottom),
      Paint()
        ..color = const Color(0xff48cce6).withValues(alpha: .72)
        ..strokeWidth = .8,
    );
    canvas.drawLine(
      Offset(18, size.height - 6.5),
      Offset(size.width - 18, size.height - 6.5),
      Paint()
        ..color = const Color(0xff87dced).withValues(alpha: .22)
        ..strokeWidth = .7,
    );
    canvas.restore();
    canvas.drawRRect(
      plate,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9
        ..color = const Color(0xff65cee8).withValues(alpha: .58),
    );

    for (var index = 0; index < ringCount; index++) {
      final x = first + spacing * index;
      for (final holeX in [x - ringHalfWidth, x + ringHalfWidth]) {
        final rim = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(holeX, 11.2),
            width: 2.25,
            height: 4.6,
          ),
          const Radius.circular(1.1),
        );
        final hole = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(holeX, 11.2),
            width: 1.25,
            height: 3.35,
          ),
          const Radius.circular(.65),
        );
        canvas.drawRRect(
          rim,
          Paint()..color = const Color(0xff6f94a5).withValues(alpha: .62),
        );
        canvas.drawRRect(
          hole,
          Paint()..color = const Color(0xff0c1721).withValues(alpha: .94),
        );
      }

      // The front legs overlap the two holes, making the metal line read as
      // passing through the paper instead of sitting on top of it.
      final frontLegs = Path()
        ..moveTo(x - ringHalfWidth, ringShoulder)
        ..lineTo(x - ringHalfWidth, ringFoot)
        ..moveTo(x + ringHalfWidth, ringShoulder)
        ..lineTo(x + ringHalfWidth, ringFoot);
      canvas.drawPath(
        frontLegs,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.05
          ..shader =
              const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Color(0xff607f8d),
                  Color(0xffd3f0f5),
                  Color(0xff587786),
                ],
                stops: [0, .5, 1],
              ).createShader(
                Rect.fromCenter(
                  center: Offset(x, 10.5),
                  width: ringHalfWidth * 2 + 1,
                  height: 9,
                ),
              ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CalendarRingBinderPainter oldDelegate) => false;
}

class WeatherLoadGeneration {
  int _value = 0;

  int begin() => ++_value;

  bool owns(int generation) => generation == _value;
}

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key, this.initialDate, this.ambientContext});
  final DateTime? initialDate;
  final CalendarAmbientContext? ambientContext;

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

/// Calendar receives this presentation record from the independent reminder
/// subsystem. It is deliberately never written through ScheduleRepository.
ScheduleRecord _projectReminder(ReminderOccurrence occurrence) =>
    ScheduleRecord(
      id: occurrence.id,
      localDate: occurrence.localDate,
      type: ScheduleType.other,
      title: occurrence.definition.title,
      kind: ScheduleEntryKind.reminder,
      allDay: occurrence.definition.allDay,
      startTime: occurrence.definition.time,
      endTime: occurrence.definition.endTime,
      memo: occurrence.definition.note,
      completed: occurrence.status == ReminderOccurrenceStatus.completed,
      createdAt: occurrence.definition.createdAt,
      updatedAt: occurrence.definition.updatedAt,
    );

String _scheduleTypeLabel(ScheduleType value) => switch (value) {
  ScheduleType.work => '勤務',
  ScheduleType.personal => 'プライベート',
  ScheduleType.appointment => 'アポイント',
  ScheduleType.training => 'トレーニング',
  ScheduleType.other => 'その他',
};

String _displayEndTime(ScheduleRecord record) {
  final end = record.endTime;
  if (end == null || record.endDate == null) return end ?? '';
  final startDate = DateTime.tryParse(record.localDate);
  final endDate = DateTime.tryParse(record.endDate!);
  if (startDate == null || endDate == null) return end;
  final days = DateUtils.dateOnly(
    endDate,
  ).difference(DateUtils.dateOnly(startDate)).inDays;
  if (days != 1) return end;
  final parts = end.split(':');
  if (parts.length != 2) return end;
  final hour = int.tryParse(parts.first);
  return hour == null ? end : '${hour + 24}:${parts.last}';
}

class _CalendarPageState extends State<CalendarPage> {
  late DateTime _selected = _dateOnly(widget.initialDate ?? DateTime.now());
  late DateTime _month = DateTime(_selected.year, _selected.month);
  Map<String, List<ScheduleRecord>> _byDate = const {};
  Map<String, ReminderOccurrence> _projectedReminders = const {};
  List<ScheduleRecord> _todayCarriedOverReminders = const [];
  final _dailyTimelineKey = GlobalKey();
  final _timelineMarkerKeys = <String, GlobalKey>{};
  final _timelineDescriptionKeys = <String, GlobalKey>{};
  List<Rect> _dailyTimelineMarkerBounds = const [];
  List<Rect> _dailyTimelineDescriptionBounds = const [];
  bool _loading = true;
  int _loadGeneration = 0;
  Timer? _dayRollover;
  final WeatherService _weatherService = WeatherService();
  WeatherLocationPreferences _weatherPreferences =
      const WeatherLocationPreferences(locations: [], activeLocationId: null);
  WeatherSnapshot? _weatherSnapshot;
  bool _weatherLoading = false;
  final WeatherLoadGeneration _weatherLoadGeneration = WeatherLoadGeneration();
  bool _weatherRefreshing = false;
  bool _weatherStale = false;
  String? _weatherError;
  // The Weather surface has a master disclosure, while its console sections
  // retain their own state during a Calendar session. Keeping these concerns
  // separate prevents a date selection from implicitly changing a section.
  bool _weatherExpanded = false;
  bool _weatherHourlyExpanded = true;
  bool _weatherDetailsExpanded = false;
  bool _weatherSevenDayExpanded = true;

  @override
  void initState() {
    super.initState();
    schedulePlanRevisionNotifier.addListener(_handlePlanRevision);
    _load();
    _scheduleDayRollover();
    _loadWeather();
  }

  @override
  void dispose() {
    schedulePlanRevisionNotifier.removeListener(_handlePlanRevision);
    _dayRollover?.cancel();
    super.dispose();
  }

  void _handlePlanRevision() {
    if (!mounted) return;
    unawaited(_load(showLoading: false));
  }

  void _scheduleDayRollover() {
    _dayRollover?.cancel();
    final now = DateTime.now();
    final nextDay = DateTime(now.year, now.month, now.day + 1);
    _dayRollover = Timer(
      nextDay.difference(now) + const Duration(seconds: 1),
      () {
        if (mounted) unawaited(_load(showLoading: false));
        _scheduleDayRollover();
      },
    );
  }

  Future<void> _loadWeather({bool forceRefresh = false}) async {
    final generation = _weatherLoadGeneration.begin();
    var locationStateResolved = false;
    setState(() {
      _weatherLoading = true;
      _weatherRefreshing = forceRefresh;
      _weatherError = null;
    });
    try {
      final preferences = await _weatherService.loadLocations();
      if (!mounted || !_weatherLoadGeneration.owns(generation)) return;
      locationStateResolved = true;
      final selectedLocation = preferences.activeLocation;
      setState(() {
        _weatherPreferences = preferences;
        if (selectedLocation == null ||
            _weatherSnapshot?.location.stableId != selectedLocation.stableId) {
          _weatherSnapshot = null;
          _weatherStale = false;
        }
      });
      if (selectedLocation == null) return;
      final result = await _weatherService.load(
        selectedLocation,
        forceRefresh: forceRefresh,
      );
      if (!mounted || !_weatherLoadGeneration.owns(generation)) return;
      setState(() {
        _weatherSnapshot = result.snapshot;
        _weatherStale = result.isStale;
        _weatherError = result.snapshot == null
            ? 'FORECAST SYNC UNAVAILABLE'
            : null;
      });
    } catch (_) {
      if (!mounted || !_weatherLoadGeneration.owns(generation)) return;
      setState(() {
        _weatherError = locationStateResolved
            ? 'FORECAST SYNC UNAVAILABLE'
            : 'WEATHER LOCATION UNAVAILABLE';
      });
    } finally {
      if (mounted && _weatherLoadGeneration.owns(generation)) {
        setState(() {
          _weatherLoading = false;
          _weatherRefreshing = false;
        });
      }
    }
  }

  Future<void> _openWeatherSettings() async {
    await Navigator.of(context).pushNamed(AppRoutes.weatherSettings);
    if (!mounted) return;
    setState(() => _weatherExpanded = false);
    await _loadWeather();
  }

  Future<void> _switchWeatherLocation(int direction) async {
    final locations = _weatherPreferences.locations;
    if (locations.length < 2) return;
    final activeId = _weatherPreferences.activeLocationId;
    final index = locations.indexWhere(
      (location) => location.stableId == activeId,
    );
    final next =
        locations[(index + direction + locations.length) % locations.length];
    if (next.stableId == activeId) return;
    GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
    await _weatherService.setActiveLocation(next.stableId);
    if (!mounted) return;
    setState(() {
      _weatherPreferences = WeatherLocationPreferences(
        locations: locations,
        activeLocationId: next.stableId,
      );
      _weatherSnapshot = null;
      _weatherStale = false;
    });
    await _loadWeather();
  }

  void _selectWeatherDate(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return;
    final next = _dateOnly(date);
    if (_sameDay(_selected, next) &&
        _month.year == next.year &&
        _month.month == next.month) {
      return;
    }
    GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
    setState(() {
      _selected = next;
      _month = DateTime(date.year, date.month);
    });
    _load();
  }

  void _shiftWeatherDate(int direction) {
    final days = _weatherSnapshot?.daily ?? const <WeatherDaily>[];
    final index = days.indexWhere((day) => day.date == _selectedKey);
    if (index < 0) return;
    final next = (index + direction).clamp(0, days.length - 1);
    if (next == index) return;
    _selectWeatherDate(days[next].date);
  }

  void _toggleWeatherDisclosure() {
    GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
    setState(() => _weatherExpanded = !_weatherExpanded);
  }

  void _toggleWeatherHourly() {
    GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
    setState(() => _weatherHourlyExpanded = !_weatherHourlyExpanded);
  }

  void _toggleWeatherDetails() {
    GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
    setState(() => _weatherDetailsExpanded = !_weatherDetailsExpanded);
  }

  void _toggleWeatherSevenDay() {
    GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
    setState(() => _weatherSevenDayExpanded = !_weatherSevenDayExpanded);
  }

  /// Calendar actions retain their normal callback path; this only folds the
  /// contextual Weather layer before that action proceeds.
  void _collapseWeatherForCalendarAction() {
    if (_weatherExpanded) {
      setState(() => _weatherExpanded = false);
    }
  }

  Future<void> _load({bool showLoading = true}) async {
    final generation = ++_loadGeneration;
    if (showLoading) setState(() => _loading = true);
    final container = AppRepositoryRegistry.container;
    await LegacyReminderMigrationService(
      container.schedules,
      container.reminders,
    ).migrate();
    final first = DateTime(_month.year, _month.month, 1);
    final last = DateTime(_month.year, _month.month + 1, 0);
    final values = await ScheduleRecurrenceService(
      container.schedules,
    ).inRange(DateTimeRange(start: first, end: last));
    final reminderService = ReminderOccurrenceService(container.reminders);
    final occurrences = await reminderService.inRange(
      DateTimeRange(start: first, end: last),
    );
    final now = DateTime.now();
    final today = _dateOnly(now);
    final todayKey = _key(today);
    final pendingThroughToday = await reminderService.pendingThrough(today);
    final carryovers = pendingThroughToday
        .where((value) => value.localDate.compareTo(todayKey) < 0)
        .toList();
    final projected = <String, ReminderOccurrence>{
      for (final value in [...occurrences, ...carryovers]) value.id: value,
    };
    final calendarValues = <ScheduleRecord>[
      ...values.where((value) => value.kind == ScheduleEntryKind.schedule),
      ...occurrences.map(_projectReminder),
    ];
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _byDate = {
        for (final value in calendarValues)
          value.localDate: [
            ...(calendarValues.where(
              (candidate) => candidate.localDate == value.localDate,
            )),
          ],
      };
      _projectedReminders = projected;
      _todayCarriedOverReminders = carryovers.map(_projectReminder).toList();
      _loading = false;
    });
    unawaited(
      NotificationProfileController.instance.reconcileFromRepositories(),
    );
  }

  String get _selectedKey => _key(_selected);
  List<ScheduleRecord> get _selectedSchedules {
    final selected = _byDate[_selectedKey] ?? const <ScheduleRecord>[];
    if (!_sameDay(_selected, DateTime.now())) return selected;
    final merged = <String, ScheduleRecord>{
      for (final value in _todayCarriedOverReminders) value.id: value,
      for (final value in selected) value.id: value,
    };
    return merged.values.toList();
  }

  bool _isSelectedReminderOverdue(ScheduleRecord record) {
    final occurrence = _projectedReminders[record.id];
    return _sameDay(_selected, DateTime.now()) &&
        occurrence != null &&
        reminderOccurrenceIsOverdue(occurrence, DateTime.now());
  }

  void _measureDailyTimeline(List<ScheduleRecord> records) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final parent =
          _dailyTimelineKey.currentContext?.findRenderObject() as RenderBox?;
      if (parent == null) return;
      final markerBounds = <Rect>[];
      final descriptionBounds = <Rect>[];
      for (final record in records) {
        final box =
            _timelineMarkerKeys[record.id]?.currentContext?.findRenderObject()
                as RenderBox?;
        if (box != null) {
          final origin = box.localToGlobal(Offset.zero, ancestor: parent);
          markerBounds.add(origin & box.size);
        }
        final descriptionBox =
            _timelineDescriptionKeys[record.id]?.currentContext
                    ?.findRenderObject()
                as RenderBox?;
        if (descriptionBox != null) {
          final origin = descriptionBox.localToGlobal(
            Offset.zero,
            ancestor: parent,
          );
          descriptionBounds.add(origin & descriptionBox.size);
        }
      }
      bool differs(List<Rect> next, List<Rect> current) =>
          next.length != current.length ||
          next.indexed.any((entry) {
            final previous = current[entry.$1];
            return (entry.$2.center - previous.center).distance > .1 ||
                (entry.$2.width - previous.width).abs() > .1 ||
                (entry.$2.height - previous.height).abs() > .1;
          });
      if (differs(markerBounds, _dailyTimelineMarkerBounds) ||
          differs(descriptionBounds, _dailyTimelineDescriptionBounds)) {
        setState(() {
          _dailyTimelineMarkerBounds = markerBounds;
          _dailyTimelineDescriptionBounds = descriptionBounds;
        });
      }
    });
  }

  Future<ScheduleRecurrenceScope?> _chooseScope({
    required bool deleting,
  }) => showDialog<ScheduleRecurrenceScope>(
    context: context,
    builder: (dialogContext) {
      if (BaseCampPresentation.isActive(context)) {
        return BaseCampTerminalPopup(
          title: deleting ? 'DELETE SCHEDULE' : 'EDIT SCHEDULE',
          stateLabel: 'SELECT',
          message: '変更する範囲を選択してください。',
          actions: <Widget>[
            BaseCampTerminalPopupButton(
              label: 'キャンセル',
              onPressed: () => Navigator.pop(dialogContext),
            ),
            BaseCampTerminalPopupButton(
              label: 'この予定のみ',
              onPressed: () => Navigator.pop(
                dialogContext,
                ScheduleRecurrenceScope.occurrence,
              ),
            ),
            BaseCampTerminalPopupButton(
              label: 'これ以降の予定',
              onPressed: () =>
                  Navigator.pop(dialogContext, ScheduleRecurrenceScope.future),
            ),
            BaseCampTerminalPopupButton(
              label: 'すべての予定',
              primary: true,
              onPressed: () =>
                  Navigator.pop(dialogContext, ScheduleRecurrenceScope.all),
            ),
          ],
        );
      }
      return AlertDialog(
        title: Text(deleting ? '予定を削除' : '予定を編集'),
        content: const Text('変更する範囲を選択してください。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('キャンセル'),
          ).actionableFeedback(role: ActionableFeedbackRole.exit),
          TextButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              ScheduleRecurrenceScope.occurrence,
            ),
            child: const Text('この予定のみ'),
          ).actionableFeedback(role: ActionableFeedbackRole.silent),
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, ScheduleRecurrenceScope.future),
            child: const Text('これ以降の予定'),
          ).actionableFeedback(role: ActionableFeedbackRole.silent),
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, ScheduleRecurrenceScope.all),
            child: const Text('すべての予定'),
          ).actionableFeedback(role: ActionableFeedbackRole.silent),
        ],
      );
    },
  );

  Future<void> _openEditor([ScheduleRecord? record]) async {
    final recurringOccurrence =
        record?.isOccurrenceOverride == true && record?.seriesId != null;
    final scope = recurringOccurrence
        ? await _chooseScope(deleting: false)
        : null;
    if (!mounted) return;
    if (recurringOccurrence && scope == null) return;
    ScheduleRecord? recurrenceSource;
    if (recurringOccurrence && scope != ScheduleRecurrenceScope.occurrence) {
      try {
        final records = await AppRepositoryRegistry.container.schedules
            .findAll();
        if (!mounted) return;
        for (final candidate in records) {
          if (candidate.isRecurringSeries &&
              candidate.effectiveSeriesId == record!.effectiveSeriesId) {
            recurrenceSource = candidate;
            break;
          }
        }
        if (recurrenceSource == null) {
          throw StateError('The original Schedule series is unavailable.');
        }
      } catch (error) {
        if (mounted) {
          showBaseCampOperationNotice(
            context,
            title: 'SCHEDULE',
            message: error.toString(),
            result: BaseCampOperationNoticeResult.failure,
          );
        }
        return;
      }
    }
    final result = await Navigator.of(context).push<ScheduleRecord>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _ScheduleEditor(
          record: record,
          recurrenceSource: recurrenceSource,
          initialDate: _selected,
          ambientContext: widget.ambientContext,
          onDelete: record == null ? null : _deleteRecord,
        ),
      ),
    );
    if (result == null) {
      return;
    }
    try {
      if (record == null || !recurringOccurrence) {
        await AppRepositoryRegistry.container.schedules.save(result);
      } else {
        await ScheduleRecurrenceService(
          AppRepositoryRegistry.container.schedules,
        ).editOccurrence(occurrence: record, draft: result, scope: scope!);
      }
      notifySchedulePlanChanged();
    } catch (error) {
      if (mounted) {
        showBaseCampOperationNotice(
          context,
          title: 'SCHEDULE',
          message: error.toString(),
          result: BaseCampOperationNoticeResult.failure,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _measureDailyTimeline(_selectedSchedules);
    final isStatusAmbient =
        widget.ambientContext == CalendarAmbientContext.status;
    final baseCamp = BaseCampPresentation.isActive(context);
    final transparentStatusAppBar = isStatusAmbient && !baseCamp;
    final topInset = MediaQuery.paddingOf(context).top + kToolbarHeight;
    return BaseCampRetroTerminalScreen(
      screenKey: 'calendar',
      child: Scaffold(
        extendBodyBehindAppBar: transparentStatusAppBar,
        appBar: operationAppBar(
          context,
          backgroundColor: transparentStatusAppBar ? Colors.transparent : null,
          surfaceTintColor: transparentStatusAppBar ? Colors.transparent : null,
          shadowColor: transparentStatusAppBar ? Colors.transparent : null,
          scrolledUnderElevation: transparentStatusAppBar ? 0 : null,
          forceMaterialTransparency: transparentStatusAppBar,
          leading: Navigator.of(context).canPop()
              ? (PresentationCapabilities.staticAppBarOf(context)
                    ? const ClassicBackButton()
                    : BackButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                      ).actionableFeedback(role: ActionableFeedbackRole.exit))
              : null,
          title: baseCamp || PresentationCapabilities.staticAppBarOf(context)
              ? const Text('CALENDAR')
              : const CalendarRingBinderTitle(),
          centerTitle: true,
          actions: [
            ActionableFeedbackButton(
              enabled: true,
              child: IconButton(
                tooltip: 'REMINDERS',
                icon: const Icon(Icons.notifications_outlined),
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.reminders),
              ).actionableFeedback(),
            ),
          ],
        ),
        body: Stack(
          children: [
            // Calendar and Schedule always retain their own CIRCUIT ambient.
            // The STATUS context only preserves the V1 transparent Glass route
            // surface; it must never replace this feature-owned background.
            if (!BaseCampPresentation.isActive(context) &&
                PresentationCapabilities.decorationsOf(context))
              const Positioned.fill(child: HolographicAmbientBackground()),
            Positioned.fill(
              child: BaseCampTerminalDisplay(
                key: const ValueKey('calendar-bounded-lcd-display'),
                margin: const EdgeInsets.all(8),
                child: _loading
                    ? const OrLoadingSurface(title: 'LOADING SCHEDULE')
                    : SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.cardPadding.left,
                          AppSpacing.cardPadding.top +
                              (transparentStatusAppBar ? topInset : 0),
                          AppSpacing.cardPadding.right,
                          AppSpacing.cardPadding.bottom,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _CalendarWeatherHud(
                              preferences: _weatherPreferences,
                              snapshot: _weatherSnapshot,
                              selectedDate: _selectedKey,
                              loading: _weatherLoading,
                              stale: _weatherStale,
                              error: _weatherError,
                              refreshing: _weatherRefreshing,
                              expanded: _weatherExpanded,
                              hourlyExpanded: _weatherHourlyExpanded,
                              detailsExpanded: _weatherDetailsExpanded,
                              sevenDayExpanded: _weatherSevenDayExpanded,
                              onSettings: _openWeatherSettings,
                              onRefresh: () => _loadWeather(forceRefresh: true),
                              onSelectDate: _selectWeatherDate,
                              onSwipeDate: _shiftWeatherDate,
                              onSwipeLocation: _switchWeatherLocation,
                              onToggleDisclosure: _toggleWeatherDisclosure,
                              onToggleHourly: _toggleWeatherHourly,
                              onToggleDetails: _toggleWeatherDetails,
                              onToggleSevenDay: _toggleWeatherSevenDay,
                            ),
                            GestureDetector(
                              behavior: HitTestBehavior.translucent,
                              onTap: _collapseWeatherForCalendarAction,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  AppSpacing.gapLG,
                                  _MonthGrid(
                                    month: _month,
                                    selected: _selected,
                                    byDate: _byDate,
                                    onPrevious: () {
                                      _collapseWeatherForCalendarAction();
                                      GlobalTouchRipple.previewFeedback(
                                        TouchFeedbackSound.cursor,
                                      );
                                      setState(
                                        () => _month = DateTime(
                                          _month.year,
                                          _month.month - 1,
                                        ),
                                      );
                                      _load();
                                    },
                                    onNext: () {
                                      _collapseWeatherForCalendarAction();
                                      GlobalTouchRipple.previewFeedback(
                                        TouchFeedbackSound.cursor,
                                      );
                                      setState(
                                        () => _month = DateTime(
                                          _month.year,
                                          _month.month + 1,
                                        ),
                                      );
                                      _load();
                                    },
                                    onToday: () {
                                      final now = _dateOnly(DateTime.now());
                                      final changed =
                                          !_sameDay(_selected, now) ||
                                          _month.year != now.year ||
                                          _month.month != now.month;
                                      if (!changed) return;
                                      _collapseWeatherForCalendarAction();
                                      GlobalTouchRipple.previewFeedback(
                                        TouchFeedbackSound.cursor,
                                      );
                                      setState(() {
                                        _selected = now;
                                        _month = DateTime(now.year, now.month);
                                      });
                                      _load();
                                    },
                                    onSelect: (date) {
                                      if (_sameDay(_selected, date)) return;
                                      _collapseWeatherForCalendarAction();
                                      GlobalTouchRipple.previewFeedback(
                                        TouchFeedbackSound.cursor,
                                      );
                                      setState(() => _selected = date);
                                    },
                                  ),
                                  AppSpacing.gapLG,
                                  _CalendarFloatingSurface(
                                    key: const ValueKey(
                                      'calendar-timeline-floating-surface',
                                    ),
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        SectionHeader(
                                          icon: Icons.timeline,
                                          title:
                                              DateUtils.isSameDay(
                                                _selected,
                                                DateTime.now(),
                                              )
                                              ? '今日の予定'
                                              : '選択日の予定',
                                        ),
                                        Text(
                                          '${_selected.month.toString().padLeft(2, '0')} / ${_selected.day.toString().padLeft(2, '0')}',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                        AppSpacing.gapSM,
                                        if (_selectedSchedules.isEmpty)
                                          const Padding(
                                            padding: EdgeInsets.symmetric(
                                              vertical: 24,
                                            ),
                                            child: Text(
                                              '予定はありません',
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                        if (_selectedSchedules.isNotEmpty)
                                          KeyedSubtree(
                                            key: const ValueKey(
                                              'calendar-daily-timeline-stack',
                                            ),
                                            child: Stack(
                                              key: _dailyTimelineKey,
                                              children: [
                                                Positioned.fill(
                                                  child: IgnorePointer(
                                                    child: CustomPaint(
                                                      key: const ValueKey(
                                                        'calendar-daily-timeline-rail',
                                                      ),
                                                      painter: _DailyTimelineRailPainter(
                                                        color: Theme.of(
                                                          context,
                                                        ).colorScheme.primary,
                                                        markerBounds:
                                                            _dailyTimelineMarkerBounds,
                                                        descriptionBounds:
                                                            _dailyTimelineDescriptionBounds,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                Column(
                                                  children: [
                                                    for (final entry
                                                        in _selectedSchedules
                                                            .indexed)
                                                      Dismissible(
                                                        key: ValueKey(
                                                          'schedule-entry-${entry.$2.id}',
                                                        ),
                                                        direction:
                                                            DismissDirection
                                                                .endToStart,
                                                        background:
                                                            const _TimelineDeleteBackground(),
                                                        confirmDismiss:
                                                            (_) async {
                                                              await _deleteRecord(
                                                                entry.$2,
                                                              );
                                                              return false;
                                                            },
                                                        child: _TimelineEntry(
                                                          record: entry.$2,
                                                          overdue:
                                                              _isSelectedReminderOverdue(
                                                                entry.$2,
                                                              ),
                                                          markerKey:
                                                              _timelineMarkerKeys
                                                                  .putIfAbsent(
                                                                    entry.$2.id,
                                                                    GlobalKey
                                                                        .new,
                                                                  ),
                                                          descriptionKey:
                                                              _timelineDescriptionKeys
                                                                  .putIfAbsent(
                                                                    entry.$2.id,
                                                                    GlobalKey
                                                                        .new,
                                                                  ),
                                                          onTap: () {
                                                            _collapseWeatherForCalendarAction();
                                                            if (_projectedReminders
                                                                .containsKey(
                                                                  entry.$2.id,
                                                                )) {
                                                              Navigator.of(
                                                                context,
                                                              ).pushNamed(
                                                                AppRoutes
                                                                    .reminders,
                                                              );
                                                              return;
                                                            }
                                                            _openEditor(
                                                              entry.$2,
                                                            );
                                                          },
                                                          onToggle: () =>
                                                              _toggleCompletion(
                                                                entry.$2,
                                                              ),
                                                          onMove: (minutes) =>
                                                              _moveTimed(
                                                                entry.$2,
                                                                minutes,
                                                              ),
                                                        ),
                                                      ),
                                                    const SizedBox(
                                                      height:
                                                          calendarTimelineTailAreaHeight,
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        AppSpacing.gapMD,
                                        Center(
                                          child: _CalendarTimelineAddControl(
                                            onPressed: () {
                                              _collapseWeatherForCalendarAction();
                                              _openEditor();
                                            },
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
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleCompletion(ScheduleRecord record) async {
    final occurrence = _projectedReminders[record.id];
    if (occurrence != null) {
      final service = ReminderOccurrenceService(
        AppRepositoryRegistry.container.reminders,
      );
      if (occurrence.status == ReminderOccurrenceStatus.completed) {
        await service.restore(occurrence);
      } else {
        await service.complete(occurrence, DateTime.now());
      }
      notifySchedulePlanChanged();
      return;
    }
    await AppRepositoryRegistry.container.schedules.save(
      ScheduleRecord(
        id: record.id,
        localDate: record.localDate,
        type: record.type,
        title: record.title,
        kind: record.kind,
        allDay: record.allDay,
        startTime: record.startTime,
        endTime: record.endTime,
        endDate: record.endDate,
        breakDuration: record.breakDuration,
        memo: record.memo,
        completed: !record.completed,
        recurrence: record.recurrence,
        recurrenceEnd: record.recurrenceEnd,
        recurrenceWeekdays: record.recurrenceWeekdays,
        recurrenceMonthDays: record.recurrenceMonthDays,
        recurrenceMonthEnd: record.recurrenceMonthEnd,
        recurrenceMonthWeek: record.recurrenceMonthWeek,
        recurrenceMonthWeeks: record.recurrenceMonthWeeks,
        notificationOffsetsMinutes: record.notificationOffsetsMinutes,
        notificationTimeZone: record.notificationTimeZone,
        seriesId: record.seriesId,
        occurrenceDate: record.occurrenceDate,
        occurrenceExcluded: record.occurrenceExcluded,
        createdAt: record.createdAt,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    notifySchedulePlanChanged();
  }

  Future<void> _moveTimed(ScheduleRecord record, int minutes) async {
    final start = _parseClock(record.startTime ?? '');
    if (start == null) return;
    final shifted = _formatClock((start + minutes) % 1440);
    final end = _parseClock(record.endTime ?? '');
    final shiftedEnd = end == null
        ? null
        : _formatClock((end + minutes) % 1440);
    await AppRepositoryRegistry.container.schedules.save(
      ScheduleRecord(
        id: record.id,
        localDate: record.localDate,
        type: record.type,
        title: record.title,
        kind: record.kind,
        allDay: record.allDay,
        startTime: shifted,
        endTime: shiftedEnd,
        endDate: record.endDate,
        breakDuration: record.breakDuration,
        memo: record.memo,
        completed: record.completed,
        recurrence: record.recurrence,
        recurrenceEnd: record.recurrenceEnd,
        recurrenceWeekdays: record.recurrenceWeekdays,
        recurrenceMonthDays: record.recurrenceMonthDays,
        recurrenceMonthEnd: record.recurrenceMonthEnd,
        recurrenceMonthWeek: record.recurrenceMonthWeek,
        recurrenceMonthWeeks: record.recurrenceMonthWeeks,
        notificationOffsetsMinutes: record.notificationOffsetsMinutes,
        notificationTimeZone: record.notificationTimeZone,
        seriesId: record.seriesId,
        occurrenceDate: record.occurrenceDate,
        occurrenceExcluded: record.occurrenceExcluded,
        createdAt: record.createdAt,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    notifySchedulePlanChanged();
  }

  Future<bool> _confirmDelete(ScheduleRecord record) async {
    return showBaseCampOperationConfirmation(
      context,
      title: 'DELETE SCHEDULE',
      message: '「${record.title}」を削除しますか？',
      confirmLabel: '削除',
      cancelLabel: 'キャンセル',
    );
  }

  Future<bool> _deleteRecord(ScheduleRecord record) async {
    if (_projectedReminders.containsKey(record.id)) return false;
    final repository = AppRepositoryRegistry.container.schedules;
    if (!record.isOccurrenceOverride || record.seriesId == null) {
      if (!await _confirmDelete(record)) return false;
      await repository.delete(record.id);
    } else {
      final scope = await _chooseScope(deleting: true);
      if (scope == null) return false;
      await ScheduleRecurrenceService(
        repository,
      ).deleteOccurrence(occurrence: record, scope: scope);
    }
    notifySchedulePlanChanged();
    return true;
  }
}

class _TimelineDeleteBackground extends StatelessWidget {
  const _TimelineDeleteBackground();

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.centerRight,
    padding: const EdgeInsets.only(right: 20),
    color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: .5),
    child: Icon(
      Icons.delete_outline,
      color: Theme.of(context).colorScheme.onErrorContainer,
    ),
  );
}

class _CalendarWeatherHud extends StatelessWidget {
  const _CalendarWeatherHud({
    required this.preferences,
    required this.snapshot,
    required this.selectedDate,
    required this.loading,
    required this.stale,
    required this.error,
    required this.refreshing,
    required this.expanded,
    required this.hourlyExpanded,
    required this.detailsExpanded,
    required this.sevenDayExpanded,
    required this.onSettings,
    required this.onRefresh,
    required this.onSelectDate,
    required this.onSwipeDate,
    required this.onSwipeLocation,
    required this.onToggleDisclosure,
    required this.onToggleHourly,
    required this.onToggleDetails,
    required this.onToggleSevenDay,
  });

  final WeatherLocationPreferences preferences;
  final WeatherSnapshot? snapshot;
  final String selectedDate;
  final bool loading;
  final bool stale;
  final String? error;
  final bool refreshing;
  final bool expanded;
  final bool hourlyExpanded;
  final bool detailsExpanded;
  final bool sevenDayExpanded;
  final VoidCallback onSettings;
  final VoidCallback onRefresh;
  final ValueChanged<String> onSelectDate;
  final ValueChanged<int> onSwipeDate;
  final ValueChanged<int> onSwipeLocation;
  final VoidCallback onToggleDisclosure;
  final VoidCallback onToggleHourly;
  final VoidCallback onToggleDetails;
  final VoidCallback onToggleSevenDay;

  @override
  Widget build(BuildContext context) {
    final location = preferences.activeLocation;
    final scheme = Theme.of(context).colorScheme;
    final classicTerminal = BaseCampPresentation.isActive(context);
    final weatherSnapshot = snapshot;
    final selected = weatherSnapshot == null
        ? null
        : weatherDailyForDate(weatherSnapshot, selectedDate);
    final hourly = selected == null
        ? const <WeatherHourly>[]
        : weatherHourlyForDay(weatherSnapshot!, selected);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: classicTerminal
                ? scheme.outline
                : scheme.primary.withValues(alpha: .42),
          ),
          bottom: BorderSide(
            color: classicTerminal
                ? scheme.outline
                : scheme.primary.withValues(alpha: .24),
          ),
        ),
        color: classicTerminal ? scheme.surfaceContainer : null,
        gradient: classicTerminal
            ? null
            : LinearGradient(
                colors: [
                  scheme.primary.withValues(alpha: .07),
                  Colors.transparent,
                ],
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WeatherSurfaceGesture(
            enabled: preferences.locations.length > 1,
            onSwipeLocation: onSwipeLocation,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _WeatherHeader(
                  preferences: preferences,
                  location: location,
                  expanded: expanded,
                  loading: refreshing,
                  canRefresh: location != null,
                  onRefresh: onRefresh,
                  onSettings: onSettings,
                  onSwitchLocation: onSwipeLocation,
                  onToggleDisclosure: onToggleDisclosure,
                ),
                if (location == null)
                  _WeatherMessage(
                    text: 'SET A WEATHER LOCATION TO START FORECAST SYNC.',
                    action: 'SET LOCATION',
                    onAction: onSettings,
                  )
                else if (snapshot == null)
                  _WeatherMessage(
                    text: loading
                        ? 'SYNCING WEATHER...'
                        : error ?? 'WEATHER UNAVAILABLE',
                    action: 'RETRY',
                    onAction: onRefresh,
                  )
                else ...[
                  if (selected != null)
                    _WeatherSummary(
                      day: selected,
                      snapshot: snapshot!,
                      onSwipeDate: onSwipeDate,
                      onTap: expanded
                          ? () => _showDailyForecastDetail(
                              context,
                              selected,
                              snapshot!,
                            )
                          : onToggleDisclosure,
                    ),
                  if (expanded && selected != null) ...[
                    const SizedBox(height: 5),
                    _WeatherConsoleSectionHeader(
                      title: '時間別予報',
                      expanded: hourlyExpanded,
                      onTap: onToggleHourly,
                    ),
                    if (hourlyExpanded)
                      _WeatherHourlyTimeline(day: selected, values: hourly),
                    const SizedBox(height: 6),
                    _WeatherConsoleSectionHeader(
                      title: '気象詳細',
                      expanded: detailsExpanded,
                      onTap: onToggleDetails,
                    ),
                    if (detailsExpanded)
                      _WeatherDetails(day: selected, snapshot: snapshot!),
                    const SizedBox(height: 6),
                    _WeatherConsoleSectionHeader(
                      title: '週間天気予報',
                      expanded: sevenDayExpanded,
                      onTap: onToggleSevenDay,
                    ),
                    if (sevenDayExpanded)
                      _WeatherForecastList(
                        values: weatherSevenDayForecastValues(
                          snapshot!.daily,
                          today: DateTime.now(),
                        ),
                        snapshot: snapshot!,
                        selectedDate: selectedDate,
                        onSelectDate: onSelectDate,
                      ),
                  ],
                  if (stale)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 5, 12, 0),
                      child: Text(
                        'OFFLINE / CACHED · UPDATED UTC ${_displayFetchedAt(snapshot!.fetchedAt)}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.secondary,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
          if (snapshot != null && expanded)
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 5, 12, 0),
              child: _OpenMeteoAttribution(),
            ),
        ],
      ),
    );
  }
}

/// Owns a drag that starts on the visible Weather surface, even when its
/// pointer ends beyond that surface. Calendar outside-tap handling must not
/// reinterpret this sequence as a collapse action.
class WeatherSurfaceGesture extends StatelessWidget {
  const WeatherSurfaceGesture({
    super.key,
    required this.enabled,
    required this.onSwipeLocation,
    required this.child,
  });

  final bool enabled;
  final ValueChanged<int> onSwipeLocation;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onHorizontalDragEnd: enabled
        ? (details) {
            final velocity = details.primaryVelocity ?? 0;
            if (velocity.abs() > 120) {
              onSwipeLocation(velocity < 0 ? 1 : -1);
            }
          }
        : null,
    child: child,
  ).actionableFeedback(role: ActionableFeedbackRole.silent);
}

class _WeatherHeader extends StatelessWidget {
  const _WeatherHeader({
    required this.preferences,
    required this.location,
    required this.expanded,
    required this.loading,
    required this.canRefresh,
    required this.onRefresh,
    required this.onSettings,
    required this.onSwitchLocation,
    required this.onToggleDisclosure,
  });

  final WeatherLocationPreferences preferences;
  final WeatherLocation? location;
  final bool expanded;
  final bool loading;
  final bool canRefresh;
  final VoidCallback onRefresh;
  final VoidCallback onSettings;
  final ValueChanged<int> onSwitchLocation;
  final VoidCallback onToggleDisclosure;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeIndex = preferences.locations.indexWhere(
      (value) => value.stableId == preferences.activeLocationId,
    );
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggleDisclosure,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 7, 2, 7),
              child: Row(
                children: [
                  Icon(Icons.cloud_outlined, color: scheme.primary, size: 17),
                  const SizedBox(width: 6),
                  Text(
                    '天気',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      letterSpacing: .5,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      weatherHeaderLocationText(location?.displayName),
                      key: const ValueKey('weather-header-location'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.labelLarge?.copyWith(letterSpacing: 0.7),
                    ),
                  ),
                  if (preferences.locations.length > 1) ...[
                    _HeaderArrow(
                      icon: Icons.chevron_left,
                      tooltip: 'Previous weather location',
                      onPressed: () => onSwitchLocation(-1),
                    ),
                    Text(
                      '${activeIndex + 1}/${preferences.locations.length}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    _HeaderArrow(
                      icon: Icons.chevron_right,
                      tooltip: 'Next weather location',
                      onPressed: () => onSwitchLocation(1),
                    ),
                  ],
                  Icon(
                    !expanded ? Icons.expand_more : Icons.expand_less,
                    size: 18,
                  ),
                ],
              ),
            ),
          ).actionableFeedback(role: ActionableFeedbackRole.silent),
        ),
        IconButton(
          tooltip: '天気を更新',
          visualDensity: VisualDensity.compact,
          icon: loading
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh, size: 18),
          onPressed: loading || !canRefresh ? null : onRefresh,
        ).actionableFeedback(),
        IconButton(
          tooltip: '天気の場所',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.settings_outlined, size: 18),
          onPressed: onSettings,
        ).actionableFeedback(),
      ],
    );
  }
}

class _HeaderArrow extends StatelessWidget {
  const _HeaderArrow({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
    padding: EdgeInsets.zero,
    icon: Icon(icon, size: 16),
    onPressed: onPressed,
  ).actionableFeedback(role: ActionableFeedbackRole.silent);
}

/// Header space belongs to the active city/area. Saved locations may carry a
/// wider regional suffix for settings, but that suffix is intentionally not
/// allowed to turn the primary name into a misleading partial truncation.
String weatherHeaderLocationText(String? displayName) {
  if (displayName == null || displayName.trim().isEmpty) return '場所未設定';
  return displayName.split(RegExp(r'\s*/\s*|\s*,\s*')).first.trim();
}

class _WeatherMessage extends StatelessWidget {
  const _WeatherMessage({
    required this.text,
    required this.action,
    required this.onAction,
  });

  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodySmall),
        ),
        TextButton(
          onPressed: onAction,
          child: Text(action),
        ).actionableFeedback(),
      ],
    ),
  );
}

class _WeatherConsoleSectionHeader extends StatelessWidget {
  const _WeatherConsoleSectionHeader({
    required this.title,
    required this.expanded,
    required this.onTap,
  });

  final String title;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      expanded: expanded,
      label: title,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: scheme.primary,
                    letterSpacing: .8,
                  ),
                ),
              ),
              Icon(
                expanded ? Icons.expand_less : Icons.expand_more,
                size: 18,
                color: scheme.primary,
              ),
            ],
          ),
        ),
      ).actionableFeedback(role: ActionableFeedbackRole.silent),
    );
  }
}

class _WeatherForecastList extends StatelessWidget {
  const _WeatherForecastList({
    required this.values,
    required this.snapshot,
    required this.selectedDate,
    required this.onSelectDate,
  });

  final List<WeatherDaily> values;
  final WeatherSnapshot snapshot;
  final String selectedDate;
  final ValueChanged<String> onSelectDate;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const SizedBox.shrink();
    final globalLow = values.map((value) => value.low).reduce(math.min);
    final globalHigh = values.map((value) => value.high).reduce(math.max);
    final today = DateTime.now();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 3, 12, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Column(
          children: [
            for (final value in values)
              _WeatherForecastRow(
                value: value,
                snapshot: snapshot,
                selected: value.date == selectedDate,
                today: _sameDay(DateTime.parse(value.date), today),
                yesterday: _sameDay(
                  DateTime.parse(value.date),
                  today.subtract(const Duration(days: 1)),
                ),
                globalLow: globalLow,
                globalHigh: globalHigh,
                onTap: () => onSelectDate(value.date),
              ),
          ],
        ),
      ),
    );
  }
}

class _WeatherForecastRow extends StatelessWidget {
  const _WeatherForecastRow({
    required this.value,
    required this.snapshot,
    required this.selected,
    required this.today,
    required this.yesterday,
    required this.globalLow,
    required this.globalHigh,
    required this.onTap,
  });

  final WeatherDaily value;
  final WeatherSnapshot snapshot;
  final bool selected;
  final bool today;
  final bool yesterday;
  final double globalLow;
  final double globalHigh;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = DateTime.parse(value.date);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: '${value.date}, ${_weatherConditionJapanese(value.code)}',
      child: InkWell(
        onTap: () {
          // A new date selection is a state change only. Re-tapping the
          // already selected row is the explicit request for its forecast.
          if (!weatherForecastRowOpensDetail(selected: selected)) {
            onTap();
            return;
          }
          _showDailyForecastDetail(context, value, snapshot);
        },
        // Detail peek deliberately bypasses selection. This lets a user read
        // another day without moving the Selected Day or Calendar authority.
        onLongPress: () => _showDailyForecastDetail(context, value, snapshot),
        child: Container(
          key: ValueKey('weather-forecast-row-${value.date}'),
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
          decoration: BoxDecoration(
            color: selected ? scheme.surface.withValues(alpha: .30) : null,
            border: Border.all(
              color: selected
                  ? scheme.primary.withValues(alpha: .78)
                  : scheme.primary.withValues(alpha: .18),
            ),
            borderRadius: BorderRadius.circular(7),
            gradient: selected
                ? LinearGradient(
                    colors: [
                      scheme.primary.withValues(alpha: .12),
                      Colors.transparent,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: scheme.primary.withValues(alpha: .10),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final railWidth = weatherTemperatureRailWidth(
                constraints.maxWidth * .68,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    key: ValueKey('weather-forecast-left-${value.date}'),
                    width: weatherForecastIdentityBlockWidth,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Transform.translate(
                          offset: const Offset(
                            0,
                            weatherForecastDateVerticalOffset,
                          ),
                          child: SizedBox(
                            key: ValueKey(
                              'weather-forecast-date-${value.date}',
                            ),
                            width: weatherForecastDateBlockWidth,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment:
                                  weatherForecastDateBlockAlignment,
                              children: [
                                Text(
                                  weatherForecastDateLabel(
                                    date,
                                    today: today,
                                    yesterday: yesterday,
                                  ),
                                  textAlign: weatherForecastDateTextAlignment,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.labelMedium?.copyWith(height: .9),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${date.month}/${date.day}',
                                  textAlign: weatherForecastDateTextAlignment,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        fontSize: weatherForecastDateFontSize,
                                        height: .9,
                                        fontWeight: FontWeight.w600,
                                        color: scheme.onSurface.withValues(
                                          alpha: .72,
                                        ),
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          key: ValueKey(
                            'weather-forecast-weather-${value.date}',
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment:
                                weatherForecastWeatherBlockAlignment,
                            children: [
                              Icon(
                                _weatherIcon(value.code),
                                color: scheme.primary,
                                size: 28,
                              ),
                              Text(
                                _weatherConditionJapanese(value.code),
                                textAlign: weatherForecastWeatherTextAlignment,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      height: .95,
                                      color: scheme.onSurface.withValues(
                                        alpha: .72,
                                      ),
                                    ),
                              ),
                              const SizedBox(height: 1),
                              Row(
                                mainAxisAlignment:
                                    weatherForecastLowHighPairAlignment,
                                children: [
                                  _WeeklyTemperatureValue(
                                    label: '低',
                                    value: '${value.low.round()}℃',
                                  ),
                                  const SizedBox(width: 7),
                                  _WeeklyTemperatureValue(
                                    label: '高',
                                    value: '${value.high.round()}℃',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    key: ValueKey('weather-forecast-right-${value.date}'),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Text(
                              '${value.low.round()}℃',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: SizedBox(
                                key: ValueKey(
                                  'weather-temperature-rail-${value.date}',
                                ),
                                width: railWidth,
                                height: 18,
                                child: CustomPaint(
                                  painter: _TemperatureRangePainter(
                                    color: scheme.primary,
                                    low: value.low,
                                    high: value.high,
                                    globalLow: globalLow,
                                    globalHigh: globalHigh,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${value.high.round()}℃',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.umbrella_outlined,
                                size: 14,
                                color: scheme.secondary,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '${value.precipitationProbability}%',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: scheme.secondary),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                '${value.precipitation.toStringAsFixed(1)}mm',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                              const SizedBox(width: 7),
                              Tooltip(
                                message: '最大風速',
                                child: Row(
                                  key: ValueKey(
                                    'weather-forecast-wind-${value.date}',
                                  ),
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.air,
                                      size: 14,
                                      color: scheme.primary,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      weatherDailyMaxWindLabel(
                                        value.windSpeedMax,
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(color: scheme.primary),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.chevron_right,
                                key: ValueKey(
                                  'weather-forecast-detail-${value.date}',
                                ),
                                size: 15,
                                color: scheme.primary.withValues(alpha: .48),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ).actionableFeedback(role: ActionableFeedbackRole.silent),
    );
  }
}

String weatherDailyMaxWindLabel(double? windSpeedMax) =>
    windSpeedMax == null ? '--' : '${windSpeedMax.round()}km/h';

class _TemperatureRangePainter extends CustomPainter {
  const _TemperatureRangePainter({
    required this.color,
    required this.low,
    required this.high,
    required this.globalLow,
    required this.globalHigh,
  });
  final Color color;
  final double low;
  final double high;
  final double globalLow;
  final double globalHigh;

  @override
  void paint(Canvas canvas, Size size) {
    final track = Paint()
      ..color = color.withValues(alpha: .16)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final active = Paint()
      ..color = color.withValues(alpha: .8)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final centerY = size.height / 2;
    final span = math.max(1, globalHigh - globalLow);
    final start = ((low - globalLow) / span) * size.width;
    final end = ((high - globalLow) / span) * size.width;
    canvas.drawLine(
      Offset.zero.translate(0, centerY),
      Offset(size.width, centerY),
      track,
    );
    canvas.drawLine(Offset(start, centerY), Offset(end, centerY), active);
  }

  @override
  bool shouldRepaint(covariant _TemperatureRangePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.low != low ||
      oldDelegate.high != high ||
      oldDelegate.globalLow != globalLow ||
      oldDelegate.globalHigh != globalHigh;
}

class _WeeklyTemperatureValue extends StatelessWidget {
  const _WeeklyTemperatureValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          value,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            height: 1,
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontSize: 10,
            color: scheme.onSurface.withValues(alpha: .58),
            height: 1,
          ),
        ),
      ],
    );
  }
}

/// Keeps the temperature rail within its own logical column. The 208px
/// reservation covers day/icon, low/high values, precipitation, and explicit
/// gaps so the painter cannot draw beneath numeric telemetry.
double weatherTemperatureRailWidth(double rowWidth) =>
    (rowWidth - 208).clamp(44.0, 250.0).toDouble();

/// Weekly rows have separate horizontal identities: a compact date column and
/// a weather column. Each is centered internally, but they intentionally do
/// not share one all-content center axis.
const weatherForecastLowHighPairAlignment = MainAxisAlignment.center;
const weatherForecastDateBlockAlignment = CrossAxisAlignment.center;
const weatherForecastDateTextAlignment = TextAlign.center;
const weatherForecastIdentityBlockWidth = 124.0;
const weatherForecastDateBlockWidth = 44.0;
// LEFT-A is an identity block, not a vertically centered peer of the weather
// block. The wider fixed slot keeps five-character dates such as 11/16 inside
// the compact row without the former negative-offset overlap.
const weatherForecastDateVerticalOffset = 0.0;
const weatherForecastDateInternalGap = 2.0;
const weatherForecastDateFontSize = 14.0;
const weatherForecastWeatherBlockAlignment = CrossAxisAlignment.center;
const weatherForecastWeatherTextAlignment = TextAlign.center;
const weatherForecastUsesSplitLeftBlocks = true;

String weatherForecastDateLabel(
  DateTime date, {
  required bool today,
  required bool yesterday,
}) => today
    ? '今日'
    : yesterday
    ? '昨日'
    : _weekdayJapanese(date.weekday);

/// Describes the daily LOW→HIGH rail and only the extension needed for a
/// displayed apparent temperature outside that formal daily range.
class WeatherTemperatureDetailScale {
  const WeatherTemperatureDetailScale({
    required this.minimum,
    required this.maximum,
    required this.lowFraction,
    required this.highFraction,
    required this.apparentFraction,
  });

  final double minimum;
  final double maximum;
  final double lowFraction;
  final double highFraction;
  final double? apparentFraction;
}

WeatherTemperatureDetailScale? weatherTemperatureDetailScale({
  required double? low,
  required double? high,
  required double? apparent,
}) {
  if (low == null || high == null) return null;
  final dailyLow = math.min(low, high);
  final dailyHigh = math.max(low, high);
  final minimum = apparent == null ? dailyLow : math.min(dailyLow, apparent);
  final maximum = apparent == null ? dailyHigh : math.max(dailyHigh, apparent);
  final span = maximum - minimum;
  if (span <= 0) {
    return WeatherTemperatureDetailScale(
      minimum: minimum,
      maximum: maximum,
      lowFraction: 0,
      highFraction: 1,
      apparentFraction: apparent == null ? null : .5,
    );
  }
  return WeatherTemperatureDetailScale(
    minimum: minimum,
    maximum: maximum,
    lowFraction: ((dailyLow - minimum) / span).clamp(0.0, 1.0).toDouble(),
    highFraction: ((dailyHigh - minimum) / span).clamp(0.0, 1.0).toDouble(),
    apparentFraction: apparent == null || span <= 0
        ? null
        : ((apparent - minimum) / span).clamp(0.0, 1.0).toDouble(),
  );
}

/// Uses the formal percentage exactly. Non-zero visibility is supplied by the
/// meter's leading edge rather than inflating a low probability's fill width.
double weatherProbabilityMeterFillFraction(double fraction) {
  return fraction.clamp(0.0, 1.0).toDouble();
}

/// Humidity uses the same exact-fill rule as precipitation probability.
double weatherHumidityMeterFillFraction(double fraction) =>
    fraction.clamp(0.0, 1.0).toDouble();

/// Resolves the rendered left-to-right fill width without altering the formal
/// percentage. Keeping this as a pixel value avoids a zero-width flex child
/// masking the low-percentage fill on compact detail layouts.
double weatherDetailMeterFillWidth({
  required double trackWidth,
  required double fraction,
}) => trackWidth * fraction.clamp(0.0, 1.0).toDouble();

/// Retains every formal daily entry in the snapshot for selected-date
/// surfaces, including the 31-day recent-past window.
WeatherDaily? weatherDailyForDate(WeatherSnapshot snapshot, String date) {
  for (final day in snapshot.daily) {
    if (day.date == date) return day;
  }
  return null;
}

/// The weekly comparison surface is deliberately independent from the recent
/// past: it always starts today and exposes exactly the next seven daily
/// entries supplied by the forecast authority.
List<WeatherDaily> weatherSevenDayForecastValues(
  List<WeatherDaily> values, {
  required DateTime today,
}) {
  final start = DateTime(today.year, today.month, today.day);
  return values
      .where((value) {
        final date = DateTime.tryParse(value.date);
        return date != null && !date.isBefore(start);
      })
      .take(7)
      .toList(growable: false);
}

/// A row owns both its date selection and its visual rail. A different date
/// never opens a surface; a second, deliberate tap requests the daily detail.
bool weatherForecastRowOpensDetail({required bool selected}) => selected;

/// The daily weather code is the formal Open-Meteo authority for the kind and
/// intensity of precipitation. This intentionally does not infer either value
/// from daily totals or hourly samples.
class WeatherPrecipitationDescriptor {
  const WeatherPrecipitationDescriptor({
    required this.type,
    required this.intensity,
    this.activeSegments = 0,
    this.totalSegments = 0,
  });

  final String type;
  final String intensity;
  final int activeSegments;
  final int totalSegments;

  bool get hasType => type != '-' && type != '--';
  bool get hasComparableIntensity =>
      activeSegments > 0 && totalSegments >= activeSegments;
}

WeatherPrecipitationDescriptor weatherPrecipitationDescriptorForCode(
  int? weatherCode,
) => switch (weatherCode) {
  51 => const WeatherPrecipitationDescriptor(
    type: '霧雨',
    intensity: '弱',
    activeSegments: 1,
    totalSegments: 3,
  ),
  53 => const WeatherPrecipitationDescriptor(
    type: '霧雨',
    intensity: '中',
    activeSegments: 2,
    totalSegments: 3,
  ),
  55 => const WeatherPrecipitationDescriptor(
    type: '霧雨',
    intensity: '強',
    activeSegments: 3,
    totalSegments: 3,
  ),
  56 => const WeatherPrecipitationDescriptor(
    type: '凍る霧雨',
    intensity: '弱',
    activeSegments: 1,
    totalSegments: 2,
  ),
  57 => const WeatherPrecipitationDescriptor(
    type: '凍る霧雨',
    intensity: '強',
    activeSegments: 2,
    totalSegments: 2,
  ),
  61 => const WeatherPrecipitationDescriptor(
    type: '雨',
    intensity: '弱',
    activeSegments: 1,
    totalSegments: 3,
  ),
  63 => const WeatherPrecipitationDescriptor(
    type: '雨',
    intensity: '中',
    activeSegments: 2,
    totalSegments: 3,
  ),
  65 => const WeatherPrecipitationDescriptor(
    type: '雨',
    intensity: '強',
    activeSegments: 3,
    totalSegments: 3,
  ),
  66 => const WeatherPrecipitationDescriptor(
    type: '凍雨',
    intensity: '弱',
    activeSegments: 1,
    totalSegments: 2,
  ),
  67 => const WeatherPrecipitationDescriptor(
    type: '凍雨',
    intensity: '強',
    activeSegments: 2,
    totalSegments: 2,
  ),
  71 => const WeatherPrecipitationDescriptor(
    type: '雪',
    intensity: '弱',
    activeSegments: 1,
    totalSegments: 3,
  ),
  73 => const WeatherPrecipitationDescriptor(
    type: '雪',
    intensity: '中',
    activeSegments: 2,
    totalSegments: 3,
  ),
  75 => const WeatherPrecipitationDescriptor(
    type: '雪',
    intensity: '強',
    activeSegments: 3,
    totalSegments: 3,
  ),
  77 => const WeatherPrecipitationDescriptor(type: '雪粒', intensity: '--'),
  80 => const WeatherPrecipitationDescriptor(
    type: 'にわか雨',
    intensity: '弱',
    activeSegments: 1,
    totalSegments: 3,
  ),
  81 => const WeatherPrecipitationDescriptor(
    type: 'にわか雨',
    intensity: '中',
    activeSegments: 2,
    totalSegments: 3,
  ),
  82 => const WeatherPrecipitationDescriptor(
    type: 'にわか雨',
    intensity: '強',
    activeSegments: 3,
    totalSegments: 3,
  ),
  85 => const WeatherPrecipitationDescriptor(
    type: 'にわか雪',
    intensity: '弱',
    activeSegments: 1,
    totalSegments: 2,
  ),
  86 => const WeatherPrecipitationDescriptor(
    type: 'にわか雪',
    intensity: '強',
    activeSegments: 2,
    totalSegments: 2,
  ),
  95 => const WeatherPrecipitationDescriptor(type: '雷雨', intensity: '-'),
  96 => const WeatherPrecipitationDescriptor(type: '雹を伴う雷雨', intensity: '-'),
  99 => const WeatherPrecipitationDescriptor(type: '雹を伴う雷雨', intensity: '-'),
  0 ||
  1 ||
  2 ||
  3 ||
  45 ||
  48 => const WeatherPrecipitationDescriptor(type: '-', intensity: '-'),
  _ => const WeatherPrecipitationDescriptor(type: '--', intensity: '--'),
};

/// Reuses the Weather surface's existing Material Symbol families without
/// changing the production condition-to-symbol authority. The type supplied
/// here is already the WMO weather-code descriptor above.
IconData? weatherPrecipitationSymbolForType(String? type) => switch (type) {
  '雪' || 'にわか雪' || '雪粒' => Icons.ac_unit,
  '雷雨' || '雹を伴う雷雨' => Icons.thunderstorm_outlined,
  '-' || '--' || null => null,
  _ => Icons.umbrella_outlined,
};

/// Intensity is a visual restatement of the formal WMO label only. It never
/// derives a level from probability, precipitation amount, or hourly values.
int weatherPrecipitationIntensitySegments(String? intensity) =>
    switch (intensity) {
      '弱' => 1,
      '中' => 2,
      '強' => 3,
      _ => 0,
    };

/// The four-axis telemetry stays on one line at its primary 390px surface and
/// safely becomes a 2×2 grid only for narrow available content widths.
bool weatherPrecipitationUsesCompactGrid(double availableWidth) =>
    availableWidth < 300;

/// Reuses the existing forecast-intelligence output for the compact weekly
/// daypart cue. It never derives a new precipitation claim from raw values.
String? weatherForecastPeakPrecipitationTiming(WeatherForecastSummary summary) {
  final timing = RegExp(
    r'最大降水確率\s*\d+%（([^）]+)）',
  ).firstMatch(summary.supporting.join(' '));
  return timing?.group(1);
}

Future<void> _showDailyForecastDetail(
  BuildContext context,
  WeatherDaily day,
  WeatherSnapshot snapshot,
) {
  final date = DateTime.parse(day.date);
  final hourly = weatherHourlyForDay(snapshot, day);
  final forecast = _representativeHourly(hourly);
  final summary = WeatherForecastSummaryEngine.summarize(
    day: day,
    hourly: hourly,
  );
  final observationLabel = forecast == null
      ? null
      : '${DateTime.parse(forecast.time).hour}時の予報';
  final uvValue = day.uvIndexMax ?? forecast?.uvIndex;
  final precipitation = weatherPrecipitationDescriptorForCode(day.code);
  final peakTiming = day.precipitation > 0
      ? weatherForecastPeakPrecipitationTiming(summary)
      : null;
  return _showWeatherExplanation(
    context,
    _WeatherExplanation(
      title: '${date.month}月${date.day}日（${_weekdayJapanese(date.weekday)}）',
      headerSubtitle: _weatherConditionJapanese(day.code),
      headerIcon: _weatherIcon(day.code),
      prominentHeaderIcon: true,
      value: '--',
      body: '日次の予報値と、表示可能な時間別予報値をまとめています。',
      forecastSummary: summary.primary,
      supportingData: summary.supporting,
      detailSections: [
        _WeatherDetailSection(
          title: '気温',
          visualKind: _WeatherDetailVisualKind.temperature,
          tonalStrength: .035,
          metrics: [
            _WeatherDetailMetric(label: '最低気温', value: '${day.low.round()}℃'),
            _WeatherDetailMetric(label: '最高気温', value: '${day.high.round()}℃'),
            if (forecast != null)
              _WeatherDetailMetric(
                label: '体感温度',
                value: '${forecast.apparentTemperature.round()}℃',
                context:
                    '$observationLabel（気温 ${forecast.temperature.round()}℃）',
              ),
          ],
        ),
        _WeatherDetailSection(
          title: '降水',
          visualKind: _WeatherDetailVisualKind.precipitation,
          tonalStrength: .022,
          metrics: [
            _WeatherDetailMetric(
              label: '種類',
              value: precipitation.type,
              precipitationDescriptor: precipitation,
            ),
            _WeatherDetailMetric(
              label: '強さ',
              value: precipitation.intensity,
              precipitationDescriptor: precipitation,
            ),
            _WeatherDetailMetric(
              label: '降水量',
              value: '${day.precipitation.toStringAsFixed(1)}mm',
            ),
            _WeatherDetailMetric(
              label: '最大降水確率',
              value: '${day.precipitationProbability}%',
              context: peakTiming,
              meterFraction: day.precipitationProbability / 100,
            ),
          ],
        ),
        if (forecast != null)
          _WeatherDetailSection(
            title: '風・湿度・露点',
            visualKind: _WeatherDetailVisualKind.windHumidity,
            tonalStrength: .022,
            metrics: [
              _WeatherDetailMetric(
                label: '風向',
                value: _windDirection(forecast.windDirection),
                context: observationLabel,
                icon: Icons.explore_outlined,
              ),
              _WeatherDetailMetric(
                label: '風速',
                value: '${forecast.windSpeed.round()}km/h',
              ),
              _WeatherDetailMetric(
                label: '突風',
                value: '${forecast.windGust.round()}km/h',
              ),
              _WeatherDetailMetric(
                label: '湿度',
                value: '${forecast.humidity}%',
                meterFraction: forecast.humidity / 100,
              ),
              if (forecast.dewPoint != null)
                _WeatherDetailMetric(
                  label: '露点',
                  value: '${forecast.dewPoint!.round()}℃',
                ),
            ],
          ),
        _WeatherDetailSection(
          title: '観測指標',
          visualKind: _WeatherDetailVisualKind.observation,
          tonalStrength: .035,
          metrics: [
            if (forecast?.visibility != null)
              _WeatherDetailMetric(
                label: '視程',
                value: _visibilityValue(forecast!.visibility!),
                context: _visibilityCategoryJapanese(forecast.visibility!),
              ),
            if (uvValue != null)
              _WeatherDetailMetric(
                label: 'UV指数',
                value: uvValue.toStringAsFixed(0),
                context: _uvCategoryJapanese(uvValue),
                meterFraction: uvValue / 11,
              ),
            if (forecast != null)
              _WeatherDetailMetric(
                label: '雲量',
                value: '${forecast.cloudCover}%',
                context: _cloudCoverCategoryJapanese(forecast.cloudCover),
                meterFraction: forecast.cloudCover / 100,
              ),
            if (forecast?.surfacePressure != null)
              _WeatherDetailMetric(
                label: '気圧',
                value: '${forecast!.surfacePressure!.round()}hPa',
                context: _pressureCategoryJapanese(forecast.surfacePressure!),
              ),
          ],
        ),
        _WeatherDetailSection(
          title: '日の出・日の入り',
          visualKind: _WeatherDetailVisualKind.daylight,
          tonalStrength: .022,
          metrics: [
            _WeatherDetailMetric(label: '日の出', value: _shortTime(day.sunrise)),
            _WeatherDetailMetric(label: '日の入り', value: _shortTime(day.sunset)),
            _WeatherDetailMetric(
              label: 'DAYLIGHT',
              value: _daylightDuration(day.sunrise, day.sunset),
            ),
          ],
        ),
      ].where((section) => section.metrics.isNotEmpty).toList(growable: false),
    ),
  );
}

class _WeatherSummary extends StatelessWidget {
  const _WeatherSummary({
    required this.day,
    required this.snapshot,
    required this.onSwipeDate,
    required this.onTap,
  });

  final WeatherDaily day;
  final WeatherSnapshot snapshot;
  final ValueChanged<int> onSwipeDate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hourly = weatherHourlyForDay(snapshot, day);
    final representative = _representativeHourly(hourly);
    final summary = WeatherForecastSummaryEngine.summarize(
      day: day,
      hourly: hourly,
    );
    final date = DateTime.parse(day.date);
    final isToday = _sameDay(date, DateTime.now());
    final tomorrow = _sameDay(
      date,
      DateTime.now().add(const Duration(days: 1)),
    );
    final yesterday = _sameDay(
      date,
      DateTime.now().subtract(const Duration(days: 1)),
    );
    final label = isToday
        ? '今日'
        : yesterday
        ? '昨日'
        : tomorrow
        ? '明日'
        : '${date.month}/${date.day}（${_weekdayJapanese(date.weekday)}）';
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      // feedback-guard: drag-only; the nested InkWell owns the discrete tap.
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity.abs() > 120) onSwipeDate(velocity < 0 ? 1 : -1);
      },
      child: InkWell(
        onTap: onTap,
        child: Container(
          key: const ValueKey('weather-selected-day'),
          margin: const EdgeInsets.fromLTRB(12, 3, 12, 2),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            border: Border.all(color: scheme.primary.withValues(alpha: .35)),
            borderRadius: BorderRadius.circular(8),
            gradient: LinearGradient(
              colors: [
                scheme.primary.withValues(alpha: .12),
                Colors.transparent,
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$label  ${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: scheme.primary,
                  letterSpacing: .7,
                ),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Icon(_weatherIcon(day.code), color: scheme.primary, size: 23),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _weatherConditionJapanese(day.code),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  Text('最低 ${day.low.round()}℃ · 最高 ${day.high.round()}℃'),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '降水 ${day.precipitationProbability}% · ${day.precipitation.toStringAsFixed(1)}mm${representative == null ? '' : ' · 風 ${representative.windSpeed.round()}km/h'}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              const SizedBox(height: 5),
              Text(
                summary.primary,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurface),
              ),
            ],
          ),
        ),
      ).actionableFeedback(role: ActionableFeedbackRole.silent),
    );
  }
}

class _WeatherDetails extends StatelessWidget {
  const _WeatherDetails({required this.day, required this.snapshot});

  final WeatherDaily day;
  final WeatherSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final hourly = weatherHourlyForDay(snapshot, day);
    final forecast = _representativeHourly(hourly);
    final daySummary = WeatherForecastSummaryEngine.summarize(
      day: day,
      hourly: hourly,
    );
    final uvValue = day.uvIndexMax ?? forecast?.uvIndex;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Text('カードをタップすると詳細を表示'),
          ),
          const SizedBox(height: 5),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoColumns = constraints.maxWidth >= 300;
              return Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _TelemetryGrid(
                        columns: twoColumns ? 2 : 1,
                        children: [
                          _TelemetryModule(
                            label: '体感温度',
                            value: forecast == null
                                ? '--'
                                : '${forecast.apparentTemperature.round()}℃',
                            detail: forecast == null
                                ? '--'
                                : '気温 ${forecast.temperature.round()}℃',
                            icon: Icons.thermostat_outlined,
                            supplementalVisual: _WeatherTemperatureRail(
                              low: _WeatherDetailMetric(
                                label: '最低気温',
                                value: '${day.low.round()}℃',
                              ),
                              high: _WeatherDetailMetric(
                                label: '最高気温',
                                value: '${day.high.round()}℃',
                              ),
                              apparent: forecast == null
                                  ? null
                                  : _WeatherDetailMetric(
                                      label: '体感温度',
                                      value:
                                          '${forecast.apparentTemperature.round()}℃',
                                    ),
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            onExplain: () => _showWeatherExplanation(
                              context,
                              _WeatherExplanation(
                                title: '体感温度',
                                value: forecast == null
                                    ? '--'
                                    : '体感 ${forecast.apparentTemperature.round()}℃ / 気温 ${forecast.temperature.round()}℃',
                                body: '気温だけでなく、湿度や風などを考慮した体感上の温度です。',
                                forecastSummary: forecast == null
                                    ? daySummary.primary
                                    : _feelsLikeSummary(forecast),
                                supportingData: daySummary.supporting,
                              ),
                            ),
                          ),
                          _TelemetryModule(
                            label: '湿度',
                            value: forecast == null
                                ? '--'
                                : '${forecast.humidity}%',
                            detail: forecast?.dewPoint == null
                                ? '露点 --'
                                : '露点 ${forecast!.dewPoint!.round()}℃',
                            icon: Icons.water_drop_outlined,
                            microHud: _MicroHudKind.humidity,
                            instrumentValue: forecast?.humidity.toDouble(),
                            onExplain: () => _showWeatherExplanation(
                              context,
                              _WeatherExplanation(
                                title: '湿度・露点',
                                value: forecast == null
                                    ? '--'
                                    : '湿度 ${forecast.humidity}% / 露点 ${forecast.dewPoint?.round() ?? '--'}℃',
                                body: '湿度は空気中の水分量の割合です。露点は空気中の水蒸気が結露し始める温度です。',
                                forecastSummary: forecast == null
                                    ? daySummary.primary
                                    : 'この日の湿度は ${forecast.humidity}%、露点は ${forecast.dewPoint?.round() ?? '--'}℃ の予報です。',
                                supportingData: daySummary.supporting,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _TelemetryGrid(
                        columns: twoColumns ? 2 : 1,
                        children: [
                          _TelemetryModule(
                            label: '降水',
                            value: '${day.precipitation.toStringAsFixed(1)} mm',
                            detail: '${day.precipitationProbability}%',
                            icon: Icons.umbrella_outlined,
                            microHud: _MicroHudKind.precipitation,
                            instrumentValue: day.precipitationProbability
                                .toDouble(),
                            onExplain: () => _showWeatherExplanation(
                              context,
                              _WeatherExplanation(
                                title: '降水',
                                value:
                                    '${day.precipitation.toStringAsFixed(1)} mm / ${day.precipitationProbability}%',
                                body: 'mmは予想される降水量、%はその日の降水確率を示します。',
                                forecastSummary:
                                    'この日の降水量は ${day.precipitation.toStringAsFixed(1)}mm、最大降水確率は ${day.precipitationProbability}% の予報です。',
                                supportingData: daySummary.supporting,
                              ),
                            ),
                          ),
                          _TelemetryModule(
                            label: '視程',
                            value: forecast?.visibility == null
                                ? '--'
                                : _visibilityValue(forecast!.visibility!),
                            detail: forecast?.visibility == null
                                ? '--'
                                : _visibilityCategoryJapanese(
                                    forecast!.visibility!,
                                  ),
                            icon: Icons.visibility_outlined,
                            microHud: _MicroHudKind.visibility,
                            instrumentValue: forecast?.visibility,
                            onExplain: () => _showWeatherExplanation(
                              context,
                              _WeatherExplanation(
                                title: '視程',
                                value: forecast?.visibility == null
                                    ? '--'
                                    : '${_visibilityValue(forecast!.visibility!)} / ${_visibilityCategoryJapanese(forecast.visibility!)}',
                                body: '水平方向にどの程度遠くまで見通せるかを示します。',
                                forecastSummary: forecast?.visibility == null
                                    ? daySummary.primary
                                    : 'この日の視程は ${_visibilityValue(forecast!.visibility!)}で、見通しは ${_visibilityCategoryJapanese(forecast.visibility!)}の予報です。',
                                supportingData: daySummary.supporting,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _TelemetryGrid(
                        columns: twoColumns ? 2 : 1,
                        children: [
                          _UvTelemetryModule(
                            value: uvValue,
                            onExplain: () => _showWeatherExplanation(
                              context,
                              _WeatherExplanation(
                                title: 'UV指数',
                                value: uvValue == null
                                    ? '--'
                                    : '${uvValue.toStringAsFixed(0)} / ${_uvCategoryJapanese(uvValue)}',
                                body: '紫外線の強さを表す指数です。値が高いほど紫外線が強くなります。',
                                forecastSummary: uvValue == null
                                    ? daySummary.primary
                                    : 'この日のUV指数は ${uvValue.toStringAsFixed(0)}（${_uvCategoryJapanese(uvValue)}）の予報です。',
                                supportingData: daySummary.supporting,
                              ),
                            ),
                          ),
                          _TelemetryModule(
                            label: '雲量',
                            value: forecast == null
                                ? '--'
                                : '${forecast.cloudCover}%',
                            detail: '',
                            icon: Icons.cloud_outlined,
                            microHud: _MicroHudKind.cloud,
                            instrumentValue: forecast?.cloudCover.toDouble(),
                            onExplain: () => _showWeatherExplanation(
                              context,
                              _WeatherExplanation(
                                title: '雲量',
                                value: forecast == null
                                    ? '--'
                                    : '${forecast.cloudCover}%',
                                body: '空全体のうち雲に覆われている割合の目安です。',
                                forecastSummary: forecast == null
                                    ? daySummary.primary
                                    : 'この日の雲量は ${forecast.cloudCover}% の予報です。',
                                supportingData: daySummary.supporting,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _PressureTelemetryModule(
                        value: forecast?.surfacePressure,
                        onExplain: () => _showWeatherExplanation(
                          context,
                          _WeatherExplanation(
                            title: '気圧',
                            value: forecast?.surfacePressure == null
                                ? '--'
                                : '${forecast!.surfacePressure!.round()} hPa',
                            body: 'この地点付近の地表面気圧の予報値です。',
                            forecastSummary: forecast?.surfacePressure == null
                                ? daySummary.primary
                                : 'この日の地表面気圧は ${forecast!.surfacePressure!.round()} hPa の予報です。',
                            supportingData: daySummary.supporting,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      _WindTelemetryModule(
                        value: forecast,
                        onExplain: () => _showWeatherExplanation(
                          context,
                          _WeatherExplanation(
                            title: '風',
                            value: forecast == null
                                ? '--'
                                : '風速 ${forecast.windSpeed.round()} km/h / 突風 ${forecast.windGust.round()} km/h / ${_windDirection(forecast.windDirection)}',
                            body: '風速は通常の風の強さ、突風は一時的に強く吹く風です。風向は風が吹いてくる方向です。',
                            forecastSummary: _windForecastSummary(daySummary),
                            supportingData: daySummary.supporting,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      _SunTelemetryModule(
                        sunrise: day.sunrise,
                        sunset: day.sunset,
                        isToday: _sameDay(
                          DateTime.parse(day.date),
                          DateTime.now(),
                        ),
                        onExplain: () => _showWeatherExplanation(
                          context,
                          _WeatherExplanation(
                            title: '日の出・日の入り',
                            value:
                                '日の出 ${_shortTime(day.sunrise)} / 日の入り ${_shortTime(day.sunset)}',
                            body: '曲線は、日の出から日の入りまでの日中時間帯を示しています。',
                            forecastSummary:
                                '日照可能時間は約 ${_daylightDuration(day.sunrise, day.sunset)} です。',
                            supportingData: daySummary.supporting,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _WeatherExplanation {
  const _WeatherExplanation({
    required this.title,
    required this.value,
    required this.body,
    this.headerIcon = Icons.info_outline,
    this.prominentHeaderIcon = false,
    this.headerSubtitle,
    this.forecastSummary,
    this.forecastSummaryLabel = '選択日の予報',
    this.supportingData = const [],
    this.detailSections = const [],
  });

  final String title;
  final String value;
  final String body;
  final IconData headerIcon;
  final bool prominentHeaderIcon;
  final String? headerSubtitle;
  final String? forecastSummary;
  final String forecastSummaryLabel;
  final List<String> supportingData;
  final List<_WeatherDetailSection> detailSections;
}

class _WeatherDetailSection {
  const _WeatherDetailSection({
    required this.title,
    required this.metrics,
    this.tonalStrength = .025,
    this.visualKind = _WeatherDetailVisualKind.standard,
  });

  final String title;
  final List<_WeatherDetailMetric> metrics;
  final double tonalStrength;
  final _WeatherDetailVisualKind visualKind;
}

enum _WeatherDetailVisualKind {
  standard,
  temperature,
  precipitation,
  windHumidity,
  observation,
  daylight,
}

class _WeatherDetailMetric {
  const _WeatherDetailMetric({
    required this.label,
    required this.value,
    this.context,
    this.meterFraction,
    this.icon,
    this.precipitationDescriptor,
  });

  final String label;
  final String value;
  final String? context;
  final double? meterFraction;
  final IconData? icon;
  final WeatherPrecipitationDescriptor? precipitationDescriptor;
}

Future<void> _showWeatherExplanation(
  BuildContext context,
  _WeatherExplanation explanation,
) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: Colors.transparent,
  barrierColor: Colors.black.withValues(alpha: .28),
  isScrollControlled: true,
  builder: (context) {
    final scheme = Theme.of(context).colorScheme;
    final classicTerminal = BaseCampPresentation.isActive(context);
    final sheet = Container(
      constraints: const BoxConstraints(maxWidth: 560),
      decoration: BoxDecoration(
        color: classicTerminal
            ? scheme.surface
            : scheme.surface.withValues(alpha: .92),
        border: Border.all(
          color: classicTerminal
              ? scheme.outline
              : scheme.primary.withValues(alpha: .62),
        ),
        borderRadius: BorderRadius.circular(classicTerminal ? 4 : 12),
        boxShadow: classicTerminal
            ? const <BoxShadow>[]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .42),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
        gradient: classicTerminal
            ? null
            : LinearGradient(
                colors: [
                  scheme.primary.withValues(alpha: .14),
                  Colors.black.withValues(alpha: .18),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .78,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: Alignment.center,
                child: Container(
                  width: 34,
                  height: 2,
                  color: scheme.primary.withValues(alpha: .45),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: explanation.prominentHeaderIcon ? 48 : 24,
                    height: explanation.prominentHeaderIcon ? 48 : 24,
                    alignment: Alignment.center,
                    decoration: explanation.prominentHeaderIcon
                        ? BoxDecoration(
                            color: classicTerminal
                                ? scheme.surfaceContainer
                                : scheme.primary.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(
                              classicTerminal ? 4 : 8,
                            ),
                          )
                        : null,
                    child: Icon(
                      explanation.headerIcon,
                      color: scheme.primary,
                      size: explanation.prominentHeaderIcon ? 32 : 18,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          explanation.title,
                          style: explanation.headerSubtitle != null
                              ? Theme.of(context).textTheme.titleMedium
                              : explanation.prominentHeaderIcon
                              ? Theme.of(context).textTheme.titleLarge
                              : Theme.of(context).textTheme.titleMedium,
                        ),
                        if (explanation.headerSubtitle case final subtitle?)
                          Text(
                            subtitle,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: scheme.onSurface.withValues(
                                    alpha: .76,
                                  ),
                                ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '閉じる',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ).actionableFeedback(role: ActionableFeedbackRole.exit),
                ],
              ),
              if (explanation.value != '--')
                Text(
                  explanation.value,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: scheme.primary),
                ),
              if (explanation.forecastSummary != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                  decoration: BoxDecoration(
                    color: classicTerminal
                        ? scheme.surfaceContainer
                        : scheme.primary.withValues(alpha: .10),
                    border: Border(
                      left: BorderSide(
                        color: classicTerminal
                            ? scheme.outline
                            : scheme.primary.withValues(alpha: .72),
                        width: 2,
                      ),
                    ),
                    borderRadius: BorderRadius.circular(
                      classicTerminal ? 4 : 6,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        explanation.forecastSummaryLabel,
                        style: Theme.of(
                          context,
                        ).textTheme.labelSmall?.copyWith(color: scheme.primary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        explanation.forecastSummary!,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 16,
                          height: 1.42,
                          color: scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                for (final item in explanation.supportingData)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      item,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: .9),
                      ),
                    ),
                  ),
              ],
              for (final section in explanation.detailSections)
                _WeatherDetailTelemetrySection(section: section),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(),
              ),
              Text(
                '指標について',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: .62),
                ),
              ),
              const SizedBox(height: weatherForecastDateInternalGap),
              Text(
                explanation.body,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: .72),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(classicTerminal ? 4 : 12),
          child: classicTerminal
              ? sheet
              : BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: sheet,
                ),
        ),
      ),
    );
  },
);

class _WeatherDetailTelemetrySection extends StatelessWidget {
  const _WeatherDetailTelemetrySection({required this.section});

  final _WeatherDetailSection section;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        key: ValueKey('weather-detail-${section.visualKind.name}-block'),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: scheme.onSurface.withValues(alpha: section.tonalStrength),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              section.title,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.primary,
                letterSpacing: .5,
              ),
            ),
            const SizedBox(height: 4),
            _WeatherDetailGraphicBlock(section: section),
          ],
        ),
      ),
    );
  }
}

class _WeatherDetailGraphicBlock extends StatelessWidget {
  const _WeatherDetailGraphicBlock({required this.section});

  final _WeatherDetailSection section;

  _WeatherDetailMetric? _metric(String label) {
    for (final metric in section.metrics) {
      if (metric.label == label) return metric;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    switch (section.visualKind) {
      case _WeatherDetailVisualKind.temperature:
        return _WeatherTemperatureBlock(
          low: _metric('最低気温'),
          high: _metric('最高気温'),
          apparent: _metric('体感温度'),
        );
      case _WeatherDetailVisualKind.precipitation:
        return _WeatherPrecipitationBlock(
          type: _metric('種類'),
          intensity: _metric('強さ'),
          amount: _metric('降水量'),
          probability: _metric('最大降水確率'),
        );
      case _WeatherDetailVisualKind.windHumidity:
        return _WeatherWindHumidityBlock(
          direction: _metric('風向'),
          speed: _metric('風速'),
          gust: _metric('突風'),
          humidity: _metric('湿度'),
          dewPoint: _metric('露点'),
        );
      case _WeatherDetailVisualKind.observation:
        return _WeatherObservationStrip(metrics: section.metrics);
      case _WeatherDetailVisualKind.daylight:
        return _WeatherDaylightTimeline(metrics: section.metrics);
      case _WeatherDetailVisualKind.standard:
        return _WeatherDetailMetricStrip(metrics: section.metrics);
    }
  }
}

class _WeatherTemperatureBlock extends StatelessWidget {
  const _WeatherTemperatureBlock({
    required this.low,
    required this.high,
    required this.apparent,
  });

  final _WeatherDetailMetric? low;
  final _WeatherDetailMetric? high;
  final _WeatherDetailMetric? apparent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _WeatherTemperatureRail(
      low: low,
      high: high,
      apparent: apparent,
      color: scheme.primary,
    );
  }
}

class _WeatherTemperatureRail extends StatelessWidget {
  const _WeatherTemperatureRail({
    required this.low,
    required this.high,
    required this.apparent,
    required this.color,
  });

  final _WeatherDetailMetric? low;
  final _WeatherDetailMetric? high;
  final _WeatherDetailMetric? apparent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final lowValue = _weatherNumericValue(low?.value);
    final highValue = _weatherNumericValue(high?.value);
    final apparentValue = _weatherNumericValue(apparent?.value);
    final scale = weatherTemperatureDetailScale(
      low: lowValue,
      high: highValue,
      apparent: apparentValue,
    );
    final markerFraction = scale?.apparentFraction;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final lowFraction = scale?.lowFraction ?? 0.0;
        final highFraction = scale?.highFraction ?? 1.0;
        final dayRangeWidth = math.max(0.0, highFraction - lowFraction);
        final markerLeft = markerFraction == null
            ? 0.0
            : ((width - 8) * markerFraction)
                  .clamp(0.0, math.max(0.0, width - 8))
                  .toDouble();
        return SizedBox(
          height: 12,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 4,
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Positioned(
                left: width * lowFraction,
                top: 3,
                width: width * dayRangeWidth,
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .92),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              if (markerFraction != null)
                Positioned(
                  left: markerLeft,
                  top: 2,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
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
      },
    );
  }
}

double? _weatherNumericValue(String? value) {
  if (value == null) return null;
  return double.tryParse(
    RegExp(r'-?\d+(?:\.\d+)?').firstMatch(value)?.group(0) ?? '',
  );
}

class _WeatherPrecipitationBlock extends StatelessWidget {
  const _WeatherPrecipitationBlock({
    required this.type,
    required this.intensity,
    required this.amount,
    required this.probability,
  });

  final _WeatherDetailMetric? type;
  final _WeatherDetailMetric? intensity;
  final _WeatherDetailMetric? amount;
  final _WeatherDetailMetric? probability;

  @override
  Widget build(BuildContext context) {
    final typeReadout = _WeatherPrecipitationTypeReadout(metric: type);
    final intensityReadout = _WeatherPrecipitationIntensityReadout(
      metric: intensity,
    );
    final probabilityReadout = _WeatherCompactProbabilityReadout(
      metric: probability,
    );
    final amountReadout = _WeatherPrecipitationAmountReadout(metric: amount);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (weatherPrecipitationUsesCompactGrid(constraints.maxWidth)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: typeReadout),
                  const SizedBox(width: 10),
                  Expanded(child: intensityReadout),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: probabilityReadout),
                  const SizedBox(width: 10),
                  Expanded(child: amountReadout),
                ],
              ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: typeReadout),
            const SizedBox(width: 8),
            Expanded(flex: 3, child: intensityReadout),
            const SizedBox(width: 8),
            Expanded(flex: 4, child: probabilityReadout),
            const SizedBox(width: 8),
            Expanded(flex: 4, child: amountReadout),
          ],
        );
      },
    );
  }
}

class _WeatherPrecipitationTypeReadout extends StatelessWidget {
  const _WeatherPrecipitationTypeReadout({required this.metric});

  final _WeatherDetailMetric? metric;

  @override
  Widget build(BuildContext context) {
    final descriptor = metric?.precipitationDescriptor;
    final type = descriptor?.type ?? metric?.value ?? '--';
    final symbol = weatherPrecipitationSymbolForType(type);
    return _WeatherPrecipitationTelemetryValue(
      label: '種類',
      child: symbol == null
          ? Text(type, style: Theme.of(context).textTheme.titleSmall)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  symbol,
                  size: 25,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 2),
                Text(
                  type,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
    );
  }
}

class _WeatherPrecipitationIntensityReadout extends StatelessWidget {
  const _WeatherPrecipitationIntensityReadout({required this.metric});

  final _WeatherDetailMetric? metric;

  @override
  Widget build(BuildContext context) {
    final descriptor = metric?.precipitationDescriptor;
    final segments =
        descriptor?.activeSegments ??
        weatherPrecipitationIntensitySegments(metric?.value);
    final segmentCount = descriptor?.totalSegments ?? 0;
    final scheme = Theme.of(context).colorScheme;
    return _WeatherPrecipitationTelemetryValue(
      label: '強さ',
      child: segments == 0 || segmentCount == 0
          ? Text(
              metric?.value ?? '--',
              style: Theme.of(context).textTheme.titleSmall,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var index = 0; index < segmentCount; index++) ...[
                      Container(
                        width: 9,
                        height: 7,
                        decoration: BoxDecoration(
                          color: index < segments
                              ? scheme.primary
                              : scheme.onSurface.withValues(alpha: .18),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                      if (index < segmentCount - 1) const SizedBox(width: 2),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  descriptor?.intensity ?? metric?.value ?? '--',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
    );
  }
}

class _WeatherCompactProbabilityReadout extends StatelessWidget {
  const _WeatherCompactProbabilityReadout({required this.metric});

  final _WeatherDetailMetric? metric;

  @override
  Widget build(BuildContext context) => _WeatherPrecipitationTelemetryValue(
    label: '確率',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          metric?.value ?? '--',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        _WeatherDetailMeter(
          fraction: weatherProbabilityMeterFillFraction(
            metric?.meterFraction ?? 0,
          ),
          color: Theme.of(context).colorScheme.primary,
          height: 5,
        ),
        if (metric?.context case final metricContext?) ...[
          const SizedBox(height: 3),
          Text(
            metricContext,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ],
    ),
  );
}

class _WeatherPrecipitationAmountReadout extends StatelessWidget {
  const _WeatherPrecipitationAmountReadout({required this.metric});

  final _WeatherDetailMetric? metric;

  @override
  Widget build(BuildContext context) => _WeatherPrecipitationTelemetryValue(
    label: '量',
    child: Text(
      metric?.value ?? '--',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.titleSmall,
    ),
  );
}

class _WeatherPrecipitationTelemetryValue extends StatelessWidget {
  const _WeatherPrecipitationTelemetryValue({
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelSmall),
      const SizedBox(height: 5),
      child,
    ],
  );
}

class _WeatherWindHumidityBlock extends StatelessWidget {
  const _WeatherWindHumidityBlock({
    required this.direction,
    required this.speed,
    required this.gust,
    required this.humidity,
    required this.dewPoint,
  });

  final _WeatherDetailMetric? direction;
  final _WeatherDetailMetric? speed;
  final _WeatherDetailMetric? gust;
  final _WeatherDetailMetric? humidity;
  final _WeatherDetailMetric? dewPoint;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Row(
          children: [
            Icon(
              Icons.explore_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: _WeatherDetailValue(label: '風向', metric: direction),
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: _WeatherDetailStack(
          first: _WeatherDetailMetric(label: '風速', value: speed?.value ?? '--'),
          second: _WeatherDetailMetric(label: '突風', value: gust?.value ?? '--'),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: _WeatherDetailStack(
          first:
              humidity ?? const _WeatherDetailMetric(label: '湿度', value: '--'),
          second:
              dewPoint ?? const _WeatherDetailMetric(label: '露点', value: '--'),
          meter: humidity == null
              ? null
              : weatherHumidityMeterFillFraction(humidity!.meterFraction ?? 0),
        ),
      ),
    ],
  );
}

class _WeatherObservationStrip extends StatelessWidget {
  const _WeatherObservationStrip({required this.metrics});

  final List<_WeatherDetailMetric> metrics;

  @override
  Widget build(BuildContext context) =>
      _WeatherDetailMetricStrip(metrics: metrics, preferFourAcross: true);
}

class _WeatherDetailMetricStrip extends StatelessWidget {
  const _WeatherDetailMetricStrip({
    required this.metrics,
    this.preferFourAcross = false,
  });

  final List<_WeatherDetailMetric> metrics;
  final bool preferFourAcross;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth < 300
          ? math.min(2, metrics.length)
          : math.min(preferFourAcross ? 4 : 3, metrics.length);
      return Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final metric in metrics)
            SizedBox(
              width: (constraints.maxWidth - ((columns - 1) * 8)) / columns,
              child: _WeatherDetailValue(label: metric.label, metric: metric),
            ),
        ],
      );
    },
  );
}

class _WeatherDetailStack extends StatelessWidget {
  const _WeatherDetailStack({
    required this.first,
    required this.second,
    this.meter,
  });

  final _WeatherDetailMetric first;
  final _WeatherDetailMetric second;
  final double? meter;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _WeatherDetailValue(label: first.label, metric: first),
      if (meter != null) ...[
        const SizedBox(height: 3),
        _WeatherDetailMeter(
          fraction: meter!,
          color: Theme.of(context).colorScheme.primary,
        ),
      ],
      const SizedBox(height: 4),
      _WeatherDetailValue(label: second.label, metric: second),
    ],
  );
}

class _WeatherDetailValue extends StatelessWidget {
  const _WeatherDetailValue({required this.label, required this.metric});

  final String label;
  final _WeatherDetailMetric? metric;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelSmall),
      Text(
        metric?.value ?? '--',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      if (metric?.context case final metricContext?)
        Text(
          metricContext,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall,
        ),
    ],
  );
}

class _WeatherDetailMeter extends StatelessWidget {
  const _WeatherDetailMeter({
    required this.fraction,
    required this.color,
    this.height = 6,
  });

  final double fraction;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final safeFraction = fraction.clamp(0.0, 1.0).toDouble();
    // The detail meters share the existing Weather primary blue. Do not blend
    // in a separate cyan family: only the formal fill ratio should vary.
    final fillColor = color;
    return LayoutBuilder(
      builder: (context, constraints) {
        final fillWidth = weatherDetailMeterFillWidth(
          trackWidth: constraints.maxWidth,
          fraction: safeFraction,
        );
        return ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: SizedBox(
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF07131D),
                    border: Border.all(color: fillColor.withValues(alpha: .42)),
                  ),
                ),
                if (fillWidth > 0)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: fillWidth,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [fillColor, fillColor.withValues(alpha: .84)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: fillColor.withValues(alpha: .32),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _WeatherDaylightTimeline extends StatelessWidget {
  const _WeatherDaylightTimeline({required this.metrics});

  final List<_WeatherDetailMetric> metrics;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sunrise = metrics.firstWhere((metric) => metric.label == '日の出');
    final sunset = metrics.firstWhere((metric) => metric.label == '日の入り');
    final daylight = metrics.firstWhere((metric) => metric.label == 'DAYLIGHT');
    return Column(
      children: [
        Row(
          children: [
            _DaylightEndpoint(label: '日の出', value: sunrise.value),
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 7),
                color: scheme.primary.withValues(alpha: .30),
              ),
            ),
            Icon(Icons.wb_sunny_outlined, size: 17, color: scheme.primary),
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 7),
                color: scheme.primary.withValues(alpha: .30),
              ),
            ),
            _DaylightEndpoint(label: '日の入り', value: sunset.value),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          'DAYLIGHT ${daylight.value}',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: scheme.primary.withValues(alpha: .88),
            letterSpacing: .45,
          ),
        ),
      ],
    );
  }
}

class _DaylightEndpoint extends StatelessWidget {
  const _DaylightEndpoint({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelSmall),
      Text(value, style: Theme.of(context).textTheme.titleSmall),
    ],
  );
}

class _TelemetryGrid extends StatelessWidget {
  const _TelemetryGrid({required this.columns, required this.children});

  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 6.0;
      final width = (constraints.maxWidth - (columns - 1) * gap) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

enum _MicroHudKind { feelsLike, humidity, precipitation, visibility, uv, cloud }

class _TelemetryModule extends StatelessWidget {
  const _TelemetryModule({
    required this.label,
    required this.value,
    required this.detail,
    required this.icon,
    required this.onExplain,
    this.microHud,
    this.instrumentValue,
    this.supplementalVisual,
  });

  final String label;
  final String value;
  final String detail;
  final IconData icon;
  final VoidCallback onExplain;
  final _MicroHudKind? microHud;
  final double? instrumentValue;
  final Widget? supplementalVisual;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final classicTerminal = BaseCampPresentation.isActive(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onExplain,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 88),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: classicTerminal
                ? scheme.surfaceContainerHighest
                : scheme.surface.withValues(alpha: .46),
            border: Border.all(
              color: classicTerminal
                  ? scheme.outline
                  : scheme.primary.withValues(alpha: .25),
            ),
            borderRadius: BorderRadius.circular(classicTerminal ? 4 : 8),
            gradient: classicTerminal
                ? null
                : LinearGradient(
                    colors: [
                      scheme.primary.withValues(alpha: .07),
                      Colors.transparent,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(icon, size: 14, color: scheme.primary),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ],
              ),
              Text(
                value,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (detail.isNotEmpty)
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              if (microHud != null)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: SizedBox(
                    key: ValueKey('weather-micro-hud-${microHud!.name}'),
                    width: double.infinity,
                    height: 9,
                    child: CustomPaint(
                      painter: _MicroHudPainter(
                        color: scheme.primary,
                        kind: microHud!,
                        value: instrumentValue,
                      ),
                    ),
                  ),
                ),
              if (supplementalVisual != null)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: supplementalVisual,
                ),
            ],
          ),
        ),
      ).actionableFeedback(),
    );
  }
}

class _MicroHudPainter extends CustomPainter {
  const _MicroHudPainter({
    required this.color,
    required this.kind,
    required this.value,
  });

  final Color color;
  final _MicroHudKind kind;
  final double? value;

  @override
  void paint(Canvas canvas, Size size) {
    final track = Paint()
      ..color = color.withValues(alpha: .16)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final active = Paint()
      ..color = color.withValues(alpha: .78)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    final left = 2.0;
    final right = size.width - 2;
    canvas.drawLine(Offset(left, y), Offset(right, y), track);
    if (value == null) return;
    final normalized = switch (kind) {
      _MicroHudKind.feelsLike => ((value! + 6) / 12).clamp(0.0, 1.0),
      _MicroHudKind.humidity ||
      _MicroHudKind.precipitation ||
      _MicroHudKind.cloud => (value! / 100).clamp(0.0, 1.0),
      _MicroHudKind.visibility => (value! / 30000).clamp(0.0, 1.0),
      _MicroHudKind.uv => (value! / 11).clamp(0.0, 1.0),
    };
    if (kind == _MicroHudKind.uv || kind == _MicroHudKind.cloud) {
      const segments = 6;
      final width = (right - left - (segments - 1) * 2) / segments;
      for (var index = 0; index < segments; index += 1) {
        final isActive = normalized * segments > index;
        final paint = Paint()
          ..color = color.withValues(alpha: isActive ? .72 : .16);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              left + index * (width + 2),
              y - (kind == _MicroHudKind.cloud ? 2 : 2.5),
              width,
              kind == _MicroHudKind.cloud ? 4 : 5,
            ),
            const Radius.circular(1),
          ),
          paint,
        );
      }
      return;
    }
    final x = left + (right - left) * normalized;
    if (kind == _MicroHudKind.feelsLike) {
      final middle = (left + right) / 2;
      canvas.drawLine(Offset(middle, y - 3.5), Offset(middle, y + 3.5), track);
      canvas.drawCircle(Offset(x, y), 3, active);
      return;
    }
    canvas.drawLine(Offset(left, y), Offset(x, y), active);
    canvas.drawCircle(Offset(x, y), 2.6, active);
  }

  @override
  bool shouldRepaint(covariant _MicroHudPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.kind != kind ||
      oldDelegate.value != value;
}

class _WindTelemetryModule extends StatelessWidget {
  const _WindTelemetryModule({required this.value, required this.onExplain});
  final WeatherHourly? value;
  final VoidCallback onExplain;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final classicTerminal = BaseCampPresentation.isActive(context);
    final direction = value?.windDirection;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onExplain,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 112),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: classicTerminal
                ? scheme.surfaceContainerHighest
                : scheme.surface.withValues(alpha: .46),
            border: Border.all(
              color: classicTerminal
                  ? scheme.outline
                  : scheme.primary.withValues(alpha: .32),
            ),
            borderRadius: BorderRadius.circular(classicTerminal ? 4 : 8),
          ),
          child: Row(
            children: [
              CustomPaint(
                size: const Size(82, 82),
                painter: _WindCompassPainter(
                  color: scheme.primary,
                  direction: direction,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('風', style: Theme.of(context).textTheme.labelSmall),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          value == null ? '--' : '${value!.windSpeed.round()}',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w500),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(left: 4, bottom: 4),
                          child: Text('km/h'),
                        ),
                      ],
                    ),
                    Text(
                      value == null
                          ? 'GUST -- · 風向 --'
                          : 'GUST ${value!.windGust.round()} km/h · ${_windDirection(direction)}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ).actionableFeedback(),
    );
  }
}

class _WindCompassPainter extends CustomPainter {
  const _WindCompassPainter({required this.color, required this.direction});
  final Color color;
  final double? direction;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 4;
    final fine = Paint()
      ..color = color.withValues(alpha: .38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, radius, fine);
    canvas.drawCircle(
      center,
      radius - 7,
      Paint()
        ..color = color.withValues(alpha: .2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    for (var index = 0; index < 36; index++) {
      final angle = index * math.pi * 2 / 36 - math.pi / 2;
      final outer = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      final inner =
          center +
          Offset(math.cos(angle), math.sin(angle)) *
              (radius - (index % 9 == 0 ? 6 : 3));
      canvas.drawLine(inner, outer, fine);
    }
    final textStyle = TextStyle(
      color: color.withValues(alpha: .8),
      fontSize: 9,
    );
    for (final item in <(String, Offset)>[
      ('N', Offset(0, -radius + 8)),
      ('E', Offset(radius - 8, 0)),
      ('S', Offset(0, radius - 8)),
      ('W', Offset(-radius + 8, 0)),
    ]) {
      final painter = TextPainter(
        text: TextSpan(text: item.$1, style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        center + item.$2 - Offset(painter.width / 2, painter.height / 2),
      );
    }
    if (direction == null) return;
    final angle = direction! * math.pi / 180 - math.pi / 2;
    final tip =
        center + Offset(math.cos(angle), math.sin(angle)) * (radius - 10);
    final pointer = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center, tip, pointer);
    canvas.drawCircle(tip, 2.8, pointer);
    canvas.drawCircle(center, 3, pointer);
  }

  @override
  bool shouldRepaint(covariant _WindCompassPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.direction != direction;
}

class _UvTelemetryModule extends StatelessWidget {
  const _UvTelemetryModule({required this.value, required this.onExplain});
  final double? value;
  final VoidCallback onExplain;

  @override
  Widget build(BuildContext context) {
    return _TelemetryModule(
      label: 'UV指数',
      value: value == null ? '--' : value!.toStringAsFixed(0),
      detail: value == null ? '--' : _uvCategoryJapanese(value!),
      icon: Icons.wb_sunny_outlined,
      microHud: _MicroHudKind.uv,
      instrumentValue: value,
      onExplain: onExplain,
    );
  }
}

class _SunTelemetryModule extends StatelessWidget {
  const _SunTelemetryModule({
    required this.sunrise,
    required this.sunset,
    required this.isToday,
    required this.onExplain,
  });
  final String sunrise;
  final String sunset;
  final bool isToday;
  final VoidCallback onExplain;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final classicTerminal = BaseCampPresentation.isActive(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onExplain,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 104),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: classicTerminal
                ? scheme.surfaceContainerHighest
                : scheme.surface.withValues(alpha: .46),
            border: Border.all(
              color: classicTerminal
                  ? scheme.outline
                  : scheme.primary.withValues(alpha: .25),
            ),
            borderRadius: BorderRadius.circular(classicTerminal ? 4 : 8),
            gradient: classicTerminal
                ? null
                : LinearGradient(
                    colors: [
                      scheme.primary.withValues(alpha: .07),
                      Colors.transparent,
                    ],
                  ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '日の出・日の入り',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const Spacer(),
                  Text(
                    'DAYLIGHT ${_daylightDuration(sunrise, sunset)}',
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: scheme.primary),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                height: 58,
                child: CustomPaint(
                  painter: _SolarArcPainter(
                    color: scheme.primary,
                    sunrise: sunrise,
                    sunset: sunset,
                    progress: isToday
                        ? weatherSolarProgress(sunrise, sunset)
                        : null,
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('日の出 ${_shortTime(sunrise)}'),
                  Text('日の入り ${_shortTime(sunset)}'),
                ],
              ),
            ],
          ),
        ),
      ).actionableFeedback(),
    );
  }
}

class _PressureTelemetryModule extends StatelessWidget {
  const _PressureTelemetryModule({
    required this.value,
    required this.onExplain,
  });
  final double? value;
  final VoidCallback onExplain;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final classicTerminal = BaseCampPresentation.isActive(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onExplain,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 104),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: classicTerminal
                ? scheme.surfaceContainerHighest
                : scheme.surface.withValues(alpha: .46),
            border: Border.all(
              color: classicTerminal
                  ? scheme.outline
                  : scheme.primary.withValues(alpha: .3),
            ),
            borderRadius: BorderRadius.circular(classicTerminal ? 4 : 8),
          ),
          child: Row(
            children: [
              CustomPaint(
                size: const Size(108, 58),
                painter: _PressureGaugePainter(
                  color: scheme.primary,
                  pressure: value,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('気圧', style: Theme.of(context).textTheme.labelSmall),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          value == null ? '--' : '${value!.round()}',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w500),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(left: 4, bottom: 4),
                          child: Text('hPa'),
                        ),
                      ],
                    ),
                    Text(
                      'REF 1013',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ).actionableFeedback(),
    );
  }
}

class _PressureGaugePainter extends CustomPainter {
  const _PressureGaugePainter({required this.color, required this.pressure});
  final Color color;
  final double? pressure;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height - 4);
    final radius = math.min(size.width / 2 - 6, size.height - 8);
    final normalized = pressure == null
        ? .5
        : ((pressure! - 980) / 70).clamp(0.0, 1.0);
    for (var index = 0; index < 30; index += 1) {
      final progress = index / 29;
      final angle = math.pi + math.pi * progress;
      final outer = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      final segmentLength = index % 5 == 0 ? 7.0 : 4.0;
      final inner =
          center +
          Offset(math.cos(angle), math.sin(angle)) * (radius - segmentLength);
      final active = (progress - normalized).abs() < .055;
      final paint = Paint()
        ..color = color.withValues(alpha: active ? .88 : .25)
        ..strokeWidth = active ? 2.2 : 1.1
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(inner, outer, paint);
    }
    final refAngle = math.pi + math.pi * ((1013 - 980) / 70);
    final ref =
        center + Offset(math.cos(refAngle), math.sin(refAngle)) * (radius - 10);
    canvas.drawCircle(ref, 1.8, Paint()..color = color.withValues(alpha: .55));
    final pointer = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final angle = math.pi + math.pi * normalized;
    canvas.drawLine(
      center,
      center + Offset(math.cos(angle), math.sin(angle)) * (radius - 13),
      pointer,
    );
  }

  @override
  bool shouldRepaint(covariant _PressureGaugePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.pressure != pressure;
}

class _SolarArcPainter extends CustomPainter {
  const _SolarArcPainter({
    required this.color,
    required this.sunrise,
    required this.sunset,
    required this.progress,
  });
  final Color color;
  final String sunrise;
  final String sunset;
  final double? progress;

  @override
  void paint(Canvas canvas, Size size) {
    final sunriseFraction = weatherSolarDayFraction(sunrise) ?? .25;
    final sunsetFraction = weatherSolarDayFraction(sunset) ?? .75;
    const horizontalInset = 5.0;
    const horizonY = 31.0;
    final horizon = Paint()
      ..color = color.withValues(alpha: .28)
      ..strokeWidth = 1;
    canvas.drawLine(
      const Offset(horizontalInset, horizonY),
      Offset(size.width - horizontalInset, horizonY),
      horizon,
    );
    for (final hour in [0, 6, 12, 18, 24]) {
      final x =
          horizontalInset + (size.width - horizontalInset * 2) * (hour / 24);
      canvas.drawLine(
        Offset(x, horizonY - 3),
        Offset(x, horizonY + 3),
        horizon,
      );
      final label = TextPainter(
        text: TextSpan(
          text: hour == 24 ? '24' : hour.toString().padLeft(2, '0'),
          style: TextStyle(color: color.withValues(alpha: .55), fontSize: 8),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(x - label.width / 2, horizonY + 5));
    }
    final curve = Paint()
      ..color = color.withValues(alpha: .65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final start = weatherSolarDaylightPoint(
      size,
      sunriseFraction,
      sunsetFraction,
      0,
    );
    final end = weatherSolarDaylightPoint(
      size,
      sunriseFraction,
      sunsetFraction,
      1,
    );
    final path = Path()..moveTo(start.dx, start.dy);
    for (var step = 1; step <= 24; step++) {
      final point = weatherSolarDaylightPoint(
        size,
        sunriseFraction,
        sunsetFraction,
        step / 24,
      );
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(path, curve);
    canvas.drawCircle(start, 2, Paint()..color = color.withValues(alpha: .7));
    canvas.drawCircle(end, 2, Paint()..color = color.withValues(alpha: .7));
    if (progress != null) {
      final point = Paint()..color = color;
      canvas.drawCircle(
        weatherSolarDaylightPoint(
          size,
          sunriseFraction,
          sunsetFraction,
          progress!,
        ),
        3,
        point,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SolarArcPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.sunrise != sunrise ||
      oldDelegate.sunset != sunset ||
      oldDelegate.progress != progress;
}

double? weatherSolarDayFraction(String time) {
  final parsed = DateTime.tryParse(time);
  if (parsed == null) return null;
  return (parsed.hour * 60 + parsed.minute) / (24 * 60);
}

/// Maps daylight progress to the compact temporal curve. It is deliberately
/// not a solar-altitude calculation: the X position remains real local time.
Offset weatherSolarDaylightPoint(
  Size size,
  double sunriseFraction,
  double sunsetFraction,
  double progress,
) {
  final safe = progress.clamp(0.0, 1.0);
  const inset = 5.0;
  const horizonY = 31.0;
  // This is a compact daylight-progression curve, not solar altitude. The
  // A restrained 30px amplitude keeps the compact curve legible without
  // giving this temporal instrument more visual weight than pressure or wind.
  const amplitude = 30.0;
  final startX = inset + (size.width - inset * 2) * sunriseFraction;
  final endX = inset + (size.width - inset * 2) * sunsetFraction;
  return Offset(
    startX + (endX - startX) * safe,
    horizonY - math.sin(math.pi * safe) * amplitude,
  );
}

class _WeatherHourlyTimeline extends StatelessWidget {
  const _WeatherHourlyTimeline({required this.day, required this.values});

  final WeatherDaily day;
  final List<WeatherHourly> values;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final classicTerminal = BaseCampPresentation.isActive(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Container(
          decoration: BoxDecoration(
            color: classicTerminal
                ? scheme.surfaceContainerHighest
                : scheme.surface.withValues(alpha: .26),
            border: Border.all(
              color: classicTerminal
                  ? scheme.outline
                  : scheme.primary.withValues(alpha: .20),
            ),
            borderRadius: BorderRadius.circular(classicTerminal ? 4 : 8),
          ),
          child: SingleChildScrollView(
            key: ValueKey(
              'weather-hourly-${values.isEmpty ? 'empty' : values.first.time.substring(0, 10)}',
            ),
            scrollDirection: Axis.horizontal,
            // Keep direction resolution in Flutter's normal scroll gesture
            // arena: horizontal drags belong here, while vertical drags are
            // rejected and continue to the Calendar page ScrollView.
            dragStartBehavior: DragStartBehavior.start,
            physics: const ClampingScrollPhysics(),
            child: _WeatherHourlySharedGrid(day: day, values: values),
          ),
        ),
      ),
    );
  }
}

class _WeatherHourlySharedGrid extends StatelessWidget {
  const _WeatherHourlySharedGrid({required this.day, required this.values});

  final WeatherDaily day;
  final List<WeatherHourly> values;

  static const _columnWidth = 72.0;
  static const _height = 210.0;
  static const _labelWidth = 46.0;
  // Natural panel inset, not an eighth visual band.
  static const _verticalPadding = 2.0;
  static const _timeRowHeight = 25.0;
  static const _weatherRowHeight = 27.0;
  static const _temperatureRowHeight = 58.0;
  static const _metricRowHeight = 24.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final temperatures = values.map((value) => value.temperature).toList();
    final temperatureLow = temperatures.reduce(math.min).toDouble();
    final temperatureSpan = math
        .max(4.0, temperatures.reduce(math.max) - temperatureLow)
        .toDouble();
    return SizedBox(
      width: _labelWidth + values.length * _columnWidth,
      height: _height,
      child: Stack(
        children: [
          // The timeline is organized by weather metric. These faint bands
          // intentionally span both the label and hour-value areas; individual
          // hour columns remain transparent so this never becomes striping.
          _HourlyRowBand(
            top: _verticalPadding,
            height: _timeRowHeight,
            color: scheme.onSurface.withValues(alpha: .018),
          ),
          _HourlyRowBand(
            top: _verticalPadding + _timeRowHeight,
            height: _weatherRowHeight,
            color: scheme.onSurface.withValues(alpha: .035),
          ),
          _HourlyRowBand(
            top: _verticalPadding + _timeRowHeight + _weatherRowHeight,
            height: _temperatureRowHeight,
            color: scheme.onSurface.withValues(alpha: .018),
          ),
          _HourlyRowBand(
            top:
                _verticalPadding +
                _timeRowHeight +
                _weatherRowHeight +
                _temperatureRowHeight,
            height: _metricRowHeight,
            color: scheme.onSurface.withValues(alpha: .035),
          ),
          _HourlyRowBand(
            top:
                _verticalPadding +
                _timeRowHeight +
                _weatherRowHeight +
                _temperatureRowHeight +
                _metricRowHeight,
            height: _metricRowHeight,
            color: scheme.onSurface.withValues(alpha: .018),
          ),
          _HourlyRowBand(
            top:
                _verticalPadding +
                _timeRowHeight +
                _weatherRowHeight +
                _temperatureRowHeight +
                _metricRowHeight * 2,
            height: _metricRowHeight,
            color: scheme.onSurface.withValues(alpha: .035),
          ),
          _HourlyRowBand(
            top:
                _verticalPadding +
                _timeRowHeight +
                _weatherRowHeight +
                _temperatureRowHeight +
                _metricRowHeight * 3,
            height: _metricRowHeight,
            color: scheme.onSurface.withValues(alpha: .018),
          ),
          Positioned(
            left: _labelWidth,
            right: 0,
            top: _verticalPadding + _timeRowHeight + _weatherRowHeight,
            height: _temperatureRowHeight,
            child: IgnorePointer(
              child: CustomPaint(
                painter: _HourlyTemperatureTrendPainter(
                  color: scheme.primary,
                  values: temperatures,
                  columnWidth: _columnWidth,
                  low: temperatureLow,
                  span: temperatureSpan,
                ),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _HourlyMetricLabels(),
              for (var index = 0; index < values.length; index++)
                _WeatherHourlyTimelineColumn(
                  day: day,
                  values: values,
                  index: index,
                  width: _columnWidth,
                  temperatureLow: temperatureLow,
                  temperatureSpan: temperatureSpan,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HourlyMetricLabels extends StatelessWidget {
  const _HourlyMetricLabels();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: _WeatherHourlySharedGrid._labelWidth,
    height: _WeatherHourlySharedGrid._height,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        6,
        _WeatherHourlySharedGrid._verticalPadding,
        2,
        _WeatherHourlySharedGrid._verticalPadding,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          _HourlyLabelRow('時間', _WeatherHourlySharedGrid._timeRowHeight),
          _HourlyLabelRow('天気', _WeatherHourlySharedGrid._weatherRowHeight),
          _HourlyLabelRow('気温', _WeatherHourlySharedGrid._temperatureRowHeight),
          _HourlyLabelRow('降水', _WeatherHourlySharedGrid._metricRowHeight),
          _HourlyLabelRow('湿度', _WeatherHourlySharedGrid._metricRowHeight),
          _HourlyLabelRow('雨量', _WeatherHourlySharedGrid._metricRowHeight),
          _HourlyLabelRow('風速', _WeatherHourlySharedGrid._metricRowHeight),
        ],
      ),
    ),
  );
}

class _HourlyLabelRow extends StatelessWidget {
  const _HourlyLabelRow(this.label, this.height);

  final String label;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(label, style: Theme.of(context).textTheme.bodySmall),
    ),
  );
}

class _WeatherHourlyTimelineColumn extends StatelessWidget {
  const _WeatherHourlyTimelineColumn({
    required this.day,
    required this.values,
    required this.index,
    required this.width,
    required this.temperatureLow,
    required this.temperatureSpan,
  });

  final WeatherDaily day;
  final List<WeatherHourly> values;
  final int index;
  final double width;
  final double temperatureLow;
  final double temperatureSpan;

  @override
  Widget build(BuildContext context) {
    final value = values[index];
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      key: ValueKey('weather-hourly-column-${value.time}'),
      onTap: () => _showHourlyForecastDetail(context, day, values, index),
      child: Container(
        width: width,
        height: _WeatherHourlySharedGrid._height,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: scheme.primary.withValues(alpha: .12)),
          ),
        ),
        child: Padding(
          // Keep the two-pixel panel inset outside all seven metric bands.
          padding: const EdgeInsets.symmetric(
            vertical: _WeatherHourlySharedGrid._verticalPadding,
          ),
          child: Column(
            children: [
              _HourlyValueRow(
                height: _WeatherHourlySharedGrid._timeRowHeight,
                child: Text(
                  _hourJapanese(value.time),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
              _HourlyValueRow(
                height: _WeatherHourlySharedGrid._weatherRowHeight,
                child: Icon(
                  _weatherIcon(value.code),
                  size: 17,
                  color: scheme.primary,
                ),
              ),
              _HourlyTemperatureValue(
                value: value.temperature,
                low: temperatureLow,
                span: temperatureSpan,
              ),
              _HourlyValueRow(
                height: _WeatherHourlySharedGrid._metricRowHeight,
                child: Text('${value.precipitationProbability}%'),
              ),
              _HourlyValueRow(
                height: _WeatherHourlySharedGrid._metricRowHeight,
                child: Text('${value.humidity}%'),
              ),
              _HourlyValueRow(
                height: _WeatherHourlySharedGrid._metricRowHeight,
                child: Text(
                  value.precipitation == 0
                      ? '0mm'
                      : '${value.precipitation.toStringAsFixed(1)}mm',
                ),
              ),
              _HourlyValueRow(
                height: _WeatherHourlySharedGrid._metricRowHeight,
                child: Text('${value.windSpeed.round()}km/h'),
              ),
            ],
          ),
        ),
      ),
    ).actionableFeedback();
  }
}

class _HourlyRowBand extends StatelessWidget {
  const _HourlyRowBand({
    required this.top,
    required this.height,
    required this.color,
  });

  final double top;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    top: top,
    height: height,
    child: IgnorePointer(child: ColoredBox(color: color)),
  );
}

class _HourlyValueRow extends StatelessWidget {
  const _HourlyValueRow({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Center(child: child),
  );
}

/// Keeps the numeric temperature and its painted trend point on one shared
/// geometry. The value remains readable above its point instead of occupying a
/// separate metric row below the graph.
class _HourlyTemperatureValue extends StatelessWidget {
  const _HourlyTemperatureValue({
    required this.value,
    required this.low,
    required this.span,
  });

  final double value;
  final double low;
  final double span;

  @override
  Widget build(BuildContext context) {
    final pointY = _HourlyTemperatureTrendPainter.pointY(
      value: value,
      low: low,
      span: span,
    );
    return SizedBox(
      height: _WeatherHourlySharedGrid._temperatureRowHeight,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: math.max(1.0, pointY - 18).toDouble(),
            child: Text('${value.round()}℃', textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

class _HourlyTemperatureTrendPainter extends CustomPainter {
  const _HourlyTemperatureTrendPainter({
    required this.color,
    required this.values,
    required this.columnWidth,
    required this.low,
    required this.span,
  });

  static const _pointTop = 20.0;
  static const _pointBottom = 54.0;

  final Color color;
  final List<double> values;
  final double columnWidth;
  final double low;
  final double span;

  static double pointY({
    required double value,
    required double low,
    required double span,
  }) =>
      _pointBottom -
      (((value - low) / span).clamp(0.0, 1.0) * (_pointBottom - _pointTop))
          .toDouble();

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final path = Path();
    for (var index = 0; index < values.length; index++) {
      final x = index * columnWidth + columnWidth / 2;
      final y = pointY(value: values[index], low: low, span: span);
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: .75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );
    for (var index = 0; index < values.length; index++) {
      final x = index * columnWidth + columnWidth / 2;
      final y = pointY(value: values[index], low: low, span: span);
      canvas.drawCircle(Offset(x, y), 2, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _HourlyTemperatureTrendPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.columnWidth != columnWidth ||
      oldDelegate.low != low ||
      oldDelegate.span != span ||
      oldDelegate.values != values;
}

Future<void> _showHourlyForecastDetail(
  BuildContext context,
  WeatherDaily day,
  List<WeatherHourly> values,
  int index,
) {
  final value = values[index];
  final summary = WeatherHourlyForecastSummaryEngine.summarize(
    hourly: values,
    index: index,
  );
  return _showWeatherExplanation(
    context,
    _WeatherExplanation(
      title: _hourlyDetailTitle(day, value.time),
      value:
          '${_weatherConditionJapanese(value.code)} · ${value.temperature.round()}℃',
      body: '時間別予報は、その時刻の予報値です。',
      forecastSummaryLabel: 'この時間の予報',
      forecastSummary: summary.primary,
      supportingData: [
        '体感 ${value.apparentTemperature.round()}℃ · 降水 ${value.precipitationProbability}%${value.precipitation > 0 ? ' / ${value.precipitation.toStringAsFixed(1)}mm' : ''}',
        '風 ${value.windSpeed.round()} km/h · 突風 ${value.windGust.round()} km/h${value.windDirection == null ? '' : ' · ${_windDirection(value.windDirection)}'}',
        '湿度 ${value.humidity}% · 雲量 ${value.cloudCover}%',
        if (value.dewPoint != null) '露点 ${value.dewPoint!.round()}℃',
        if (value.visibility != null)
          '視程 ${_visibilityValue(value.visibility!)}',
        if (value.surfacePressure != null)
          '気圧 ${value.surfacePressure!.round()} hPa',
        if (value.uvIndex != null) 'UV指数 ${value.uvIndex!.toStringAsFixed(0)}',
        ...summary.supporting,
      ],
    ),
  );
}

// Retained temporarily for source compatibility with older widget tests; the
// production timeline above is the sole rendered hourly implementation.
// ignore: unused_element
class _WeatherHourlyCell extends StatelessWidget {
  const _WeatherHourlyCell({
    required this.day,
    required this.values,
    required this.index,
  });

  final WeatherDaily day;
  final List<WeatherHourly> values;
  final int index;

  @override
  Widget build(BuildContext context) {
    final value = values[index];
    final scheme = Theme.of(context).colorScheme;
    final classicTerminal = BaseCampPresentation.isActive(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        final summary = WeatherHourlyForecastSummaryEngine.summarize(
          hourly: values,
          index: index,
        );
        _showWeatherExplanation(
          context,
          _WeatherExplanation(
            title: _hourlyDetailTitle(day, value.time),
            value:
                '${_weatherConditionJapanese(value.code)} · ${value.temperature.round()}℃',
            body: '時間別予報は、その時刻の予報値です。',
            forecastSummaryLabel: 'この時間の予報',
            forecastSummary: summary.primary,
            supportingData: [
              '体感 ${value.apparentTemperature.round()}℃ · 降水 ${value.precipitationProbability}%${value.precipitation > 0 ? ' / ${value.precipitation.toStringAsFixed(1)}mm' : ''}',
              '風 ${value.windSpeed.round()} km/h · 突風 ${value.windGust.round()} km/h${value.windDirection == null ? '' : ' · ${_windDirection(value.windDirection)}'}',
              '湿度 ${value.humidity}% · 雲量 ${value.cloudCover}%',
              if (value.dewPoint != null) '露点 ${value.dewPoint!.round()}℃',
              if (value.visibility != null)
                '視程 ${_visibilityValue(value.visibility!)}',
              if (value.surfacePressure != null)
                '気圧 ${value.surfacePressure!.round()} hPa',
              if (value.uvIndex != null)
                'UV指数 ${value.uvIndex!.toStringAsFixed(0)}',
              ...summary.supporting,
            ],
          ),
        );
      },
      child: Container(
        width: 120,
        height: 166,
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 8),
        decoration: BoxDecoration(
          color: classicTerminal
              ? scheme.surfaceContainerHighest
              : scheme.surface.withValues(alpha: .4),
          border: Border.all(
            color: classicTerminal
                ? scheme.outline
                : scheme.primary.withValues(alpha: .2),
          ),
          borderRadius: BorderRadius.circular(classicTerminal ? 4 : 10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _hourJapanese(value.time),
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(height: 6),
            Icon(_weatherIcon(value.code), size: 24, color: scheme.primary),
            const SizedBox(height: 5),
            Text(
              '${value.temperature.round()}℃',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 3),
            Text(
              '体感 ${value.apparentTemperature.round()}℃',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            Text(
              '降水 ${value.precipitationProbability}%',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            Text(
              '風 ${value.windSpeed.round()} km/h',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
      ),
    ).actionableFeedback();
  }
}

List<WeatherHourly> weatherHourlyForDay(
  WeatherSnapshot snapshot,
  WeatherDaily day,
) => snapshot.hourly
    .where((value) => value.time.startsWith('${day.date}T'))
    .toList(growable: false);

String _hourlyDetailTitle(WeatherDaily day, String time) {
  final parsed = DateTime.tryParse(time);
  if (parsed == null) return '時間別予報';
  final today = _sameDay(DateTime.parse(day.date), DateTime.now());
  return today
      ? '${parsed.hour}時の予報'
      : '${parsed.month}月${parsed.day}日（${_weekdayJapanese(parsed.weekday)}）${parsed.hour}時';
}

WeatherHourly? _firstHourly(List<WeatherHourly> values) =>
    values.isEmpty ? null : values.first;

WeatherHourly? _representativeHourly(List<WeatherHourly> values) {
  for (final value in values) {
    if (value.time.endsWith('T12:00')) return value;
  }
  return _firstHourly(values);
}

String _feelsLikeSummary(WeatherHourly forecast) =>
    'この日の体感温度は ${forecast.apparentTemperature.round()}℃の予報です。';

String _windForecastSummary(WeatherForecastSummary summary) {
  for (final item in summary.supporting) {
    if (item.contains('風が強まり')) return item;
  }
  return summary.primary;
}

String _daylightDuration(String sunrise, String sunset) {
  final start = DateTime.tryParse(sunrise);
  final end = DateTime.tryParse(sunset);
  if (start == null || end == null) return '--';
  final duration = end.difference(start);
  return '${duration.inHours}時間${duration.inMinutes.remainder(60).toString().padLeft(2, '0')}分';
}

/// A time-progress marker only: this intentionally does not claim solar
/// altitude or introduce astronomical data beyond the provider timestamps.
double? weatherSolarProgress(String sunrise, String sunset, {DateTime? now}) {
  final start = DateTime.tryParse(sunrise);
  final end = DateTime.tryParse(sunset);
  if (start == null || end == null || !end.isAfter(start)) return null;
  final current = now ?? DateTime.now();
  if (current.isBefore(start) || current.isAfter(end)) return null;
  return current.difference(start).inMilliseconds /
      end.difference(start).inMilliseconds;
}

String _windDirection(double? degrees) {
  if (degrees == null) return '風向 --';
  const labels = [
    'N',
    'NNE',
    'NE',
    'ENE',
    'E',
    'ESE',
    'SE',
    'SSE',
    'S',
    'SSW',
    'SW',
    'WSW',
    'W',
    'WNW',
    'NW',
    'NNW',
  ];
  final index = ((degrees % 360) / 22.5).round() % labels.length;
  return '${labels[index]} / ${degrees.round()}°';
}

String _visibilityValue(double meters) =>
    '${(meters / 1000).toStringAsFixed(meters >= 10000 ? 0 : 1)} km';

String _visibilityCategoryJapanese(double meters) => switch (meters) {
  >= 20000 => '非常に良好',
  >= 10000 => '良好',
  >= 4000 => '普通',
  _ => '低い',
};

String _uvCategoryJapanese(double value) => switch (value) {
  <= 2 => '低い',
  <= 5 => '中程度',
  <= 7 => '高い',
  <= 10 => '非常に高い',
  _ => '極端に高い',
};

/// Short, deterministic UI classifications. These describe only the displayed
/// numeric reading; they do not introduce a new weather interpretation.
String _cloudCoverCategoryJapanese(int value) => switch (value) {
  <= 25 => '少ない',
  <= 50 => 'やや少ない',
  <= 75 => '多い',
  _ => '非常に多い',
};

String _pressureCategoryJapanese(double value) => switch (value) {
  < 1005 => '低め',
  > 1020 => '高め',
  _ => '標準',
};

class _OpenMeteoAttribution extends StatelessWidget {
  const _OpenMeteoAttribution();

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: openWeatherProviderSite,
    style: TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
    ),
    child: const Text('Weather data: Open-Meteo'),
  ).actionableFeedback();
}

class _TimelineEntry extends StatefulWidget {
  const _TimelineEntry({
    required this.record,
    required this.overdue,
    required this.onTap,
    required this.onMove,
    required this.markerKey,
    required this.descriptionKey,
    required this.onToggle,
  });
  final ScheduleRecord record;
  final bool overdue;
  final VoidCallback onTap;
  final ValueChanged<int> onMove;
  final Key markerKey;
  final Key descriptionKey;
  final VoidCallback onToggle;
  @override
  State<_TimelineEntry> createState() => _TimelineEntryState();
}

class _TimelineEntryState extends State<_TimelineEntry> {
  Offset? _origin;
  int _previewMinutes = 0;
  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final timed = record.startTime != null && !record.allDay;
    final colorScheme = Theme.of(context).colorScheme;
    final completedColor = colorScheme.onSurface.withValues(alpha: .52);
    final textColor = record.completed
        ? completedColor
        : widget.overdue
        ? colorScheme.error
        : null;
    final decoration = record.completed ? TextDecoration.lineThrough : null;
    return GestureDetector(
      onTap: widget.onTap,
      onLongPressStart: timed
          ? (event) => setState(() => _origin = event.globalPosition)
          : null,
      onLongPressMoveUpdate: timed
          ? (event) {
              final origin = _origin;
              if (origin == null) return;
              setState(
                () => _previewMinutes =
                    ((event.globalPosition.dy - origin.dy) / 12).round() * 15,
              );
            }
          : null,
      onLongPressEnd: timed
          ? (_) {
              final shift = _previewMinutes;
              setState(() {
                _origin = null;
                _previewMinutes = 0;
              });
              if (shift != 0) widget.onMove(shift);
            }
          : null,
      child: Semantics(
        label:
            '${record.kind.name} ${record.title} ${record.startTime ?? 'untimed'}',
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width:
                    calendarTimelineRailColumnWidth +
                    calendarTimelineContentGap,
                child: GestureDetector(
                  key: ValueKey('calendar-timeline-marker-toggle-${record.id}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onToggle,
                  child: Row(
                    children: [
                      KeyedSubtree(
                        key: widget.markerKey,
                        child: SizedBox(
                          key: ValueKey(
                            'calendar-timeline-anchor-${record.id}',
                          ),
                          width: calendarTimelineMarkerDiameter,
                          height: calendarTimelineMarkerDiameter,
                          child: CustomPaint(
                            painter: _TimelineMarkerPainter(
                              color: colorScheme.primary.withValues(
                                alpha: holographicTimelineNodeOpacity,
                              ),
                              completed: record.completed,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: calendarTimelineContentGap),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  key: ValueKey('calendar-timeline-content-${record.id}'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record.title,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: textColor,
                          decoration: decoration,
                        ),
                      ),
                      KeyedSubtree(
                        key: widget.descriptionKey,
                        child: Text(
                          key: ValueKey(
                            'calendar-timeline-description-${record.id}',
                          ),
                          _timelineDescription(record),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: record.completed
                                    ? completedColor
                                    : widget.overdue
                                    ? colorScheme.error
                                    : colorScheme.primary.withValues(
                                        alpha: .72,
                                      ),
                                decoration: decoration,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ).actionableFeedback();
  }

  String _timelineDescription(ScheduleRecord record) {
    final overduePrefix = widget.overdue ? '超過  ${record.localDate}  ' : '';
    final type = record.kind == ScheduleEntryKind.reminder
        ? 'リマインダー'
        : _scheduleTypeLabel(record.type);
    final hasTimeRange =
        record.kind != ScheduleEntryKind.reminder &&
        !record.allDay &&
        record.startTime != null &&
        record.endTime != null;
    final range = record.kind == ScheduleEntryKind.reminder
        ? (record.startTime == null ? '' : '  ${record.startTime}')
        : hasTimeRange
        ? '  ${record.startTime}–${_displayEndTime(record)}'
        : '';
    final preview = _previewMinutes == 0
        ? ''
        : '  → ${_previewMinutes > 0 ? '+' : ''}${_previewMinutes}m';
    return '$overduePrefix$type$range$preview';
  }
}

const calendarMonthGridDateTopAnchor = 4.0;
const calendarMonthGridMetadataHeight = 16.0;
const calendarMonthGridMetadataBottomInset = 5.0;
const calendarMonthGridWeekendColorOpacity = .60;
const calendarMonthGridWeekRowBandOpacity = .020;
const calendarMonthGridSelectedFillOpacity = .18;
const calendarMonthGridUsesSelectedOutline = false;
const calendarMonthGridUsesTodayOutline = false;
const calendarMonthGridUsesVerticalColumnBands = false;
const calendarMonthGridUsesHorizontalWeekSeparators = false;
const calendarMonthGridUsesOverallHudSurface = true;
const calendarMonthGridUsesLocalMonthControlFrame = false;
const calendarMonthGridTelemetryDividerOpacity = .24;
const calendarTimelineUsesIndividualEntryCards = false;
const calendarTimelineUsesHorizontalAnchorConnector = false;
const calendarTimelineMarkerDiameter = 16.0;
const calendarTimelineMarkerStrokeWidth = 1.5;
const calendarTimelineScheduleAnchorSize = calendarTimelineMarkerDiameter;
const calendarTimelineRailColumnWidth = calendarTimelineMarkerDiameter;
// Keeps enough paint extent for a measured, text-relative tail without
// turning the remaining Stack height into a visually long connector.
const calendarTimelineTailAreaHeight = 28.0;

/// Measured coordinates are in the selected-day Stack. The tail is bounded by
/// content, never by arbitrary unused Stack height.
double calendarTimelineTailEnd({
  required Size size,
  required Rect marker,
  Rect? description,
}) => math.min(
  size.height - 4,
  math.max(marker.bottom + 8, (description?.bottom ?? marker.bottom) + 20),
);

class _TimelineMarkerPainter extends CustomPainter {
  const _TimelineMarkerPainter({required this.color, required this.completed});

  final Color color;
  final bool completed;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (size.shortestSide - calendarTimelineMarkerStrokeWidth) / 2;
    final center = size.center(Offset.zero);
    final paint = Paint()..color = color;
    if (completed) {
      canvas.drawCircle(center, radius, paint);
      final check = Paint()
        ..color = const Color(0xffe4faff)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(
        Path()
          ..moveTo(center.dx - radius * .46, center.dy)
          ..lineTo(center.dx - radius * .12, center.dy + radius * .33)
          ..lineTo(center.dx + radius * .52, center.dy - radius * .35),
        check,
      );
    } else {
      canvas.drawCircle(
        center,
        radius,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = calendarTimelineMarkerStrokeWidth,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TimelineMarkerPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.completed != completed;
}

/// The selected-day list owns one rail, so variable-height rows cannot leave
/// connector gaps between their measured marker bounds.
class _DailyTimelineRailPainter extends CustomPainter {
  const _DailyTimelineRailPainter({
    required this.color,
    required this.markerBounds,
    required this.descriptionBounds,
  });
  final Color color;
  final List<Rect> markerBounds;
  final List<Rect> descriptionBounds;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: holographicTimelineRailOpacity)
      ..strokeWidth = holographicTimelineRailWidth
      ..strokeCap = StrokeCap.butt;
    for (var index = 0; index < markerBounds.length - 1; index++) {
      final upper = markerBounds[index];
      final lower = markerBounds[index + 1];
      canvas.drawLine(
        Offset(upper.center.dx, upper.bottom),
        Offset(lower.center.dx, lower.top),
        paint,
      );
    }
    if (markerBounds.isNotEmpty) {
      final last = markerBounds.last;
      final endY = calendarTimelineTailEnd(
        size: size,
        marker: last,
        description: descriptionBounds.length == markerBounds.length
            ? descriptionBounds.last
            : null,
      );
      canvas.drawLine(
        Offset(last.center.dx, last.bottom),
        Offset(last.center.dx, endY),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DailyTimelineRailPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.markerBounds != markerBounds ||
      oldDelegate.descriptionBounds != descriptionBounds;
}

const calendarTimelineContentGap = 25.0;

class _CalendarTimelineAddControl extends StatelessWidget {
  const _CalendarTimelineAddControl({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final classicTerminal = BaseCampPresentation.isActive(context);
    return Semantics(
      button: true,
      label: '予定を追加',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(classicTerminal ? 4 : 8),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: classicTerminal ? scheme.surfaceContainer : null,
                    border: classicTerminal
                        ? Border.all(color: scheme.outline)
                        : null,
                    gradient: classicTerminal
                        ? null
                        : LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              scheme.primary.withValues(alpha: .12),
                              scheme.surfaceContainerHigh.withValues(
                                alpha: .14,
                              ),
                              scheme.primary.withValues(alpha: .10),
                            ],
                          ),
                  ),
                ),
              ),
              if (!classicTerminal &&
                  PresentationCapabilities.decorationsOf(context))
                const Positioned.fill(
                  child: HolographicScanlineOverlay(
                    key: ValueKey('calendar-timeline-add-scanlines'),
                    lineSpacing: 3,
                    opacity: .014,
                  ),
                ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const ValueKey('calendar-timeline-add-control'),
                  onTap: onPressed,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add, size: 18, color: scheme.primary),
                        const SizedBox(width: 6),
                        Text(
                          '予定を追加',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ),
                ).actionableFeedback(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CalendarFloatingSurface extends StatelessWidget {
  const _CalendarFloatingSurface({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final classicTerminal = BaseCampPresentation.isActive(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: classicTerminal ? scheme.surfaceContainer : null,
        gradient: classicTerminal
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  scheme.primary.withValues(alpha: .10),
                  scheme.surfaceContainerHigh.withValues(alpha: .18),
                  scheme.surface.withValues(alpha: .055),
                  scheme.surfaceContainerLow.withValues(alpha: .145),
                ],
              ),
        borderRadius: classicTerminal
            ? BorderRadius.circular(4)
            : const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(5),
                bottomLeft: Radius.circular(5),
                bottomRight: Radius.circular(16),
              ),
        border: classicTerminal ? Border.all(color: scheme.outline) : null,
        boxShadow: classicTerminal
            ? const <BoxShadow>[]
            : [
                BoxShadow(
                  color: scheme.primary.withValues(alpha: .10),
                  blurRadius: 34,
                  offset: const Offset(-5, -4),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: .46),
                  blurRadius: 36,
                  offset: const Offset(5, 16),
                ),
              ],
      ),
      foregroundDecoration: classicTerminal
          ? null
          : BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: const [0, .18, .76, 1],
                colors: [
                  scheme.primary.withValues(alpha: .055),
                  Colors.transparent,
                  Colors.transparent,
                  Colors.black.withValues(alpha: .045),
                ],
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(5),
                bottomLeft: Radius.circular(5),
                bottomRight: Radius.circular(16),
              ),
            ),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          if (!classicTerminal &&
              PresentationCapabilities.decorationsOf(context))
            const Positioned.fill(child: HolographicScanlineOverlay()),
          Padding(
            key: const ValueKey('calendar-floating-surface-content-padding'),
            padding: padding,
            child: child,
          ),
        ],
      ),
    );
  }
}

bool calendarMonthGridWeekRowIsSubtle(int row) => row.isEven;

Color calendarMonthGridWeekRowBandColor(ColorScheme colorScheme) => colorScheme
    .onSurface
    .withValues(alpha: calendarMonthGridWeekRowBandOpacity);

Color calendarMonthGridSelectedFillColor(ColorScheme colorScheme) =>
    colorScheme.primary.withValues(alpha: calendarMonthGridSelectedFillOpacity);

Color calendarMonthGridTelemetryDividerColor(ColorScheme colorScheme) =>
    colorScheme.primary.withValues(
      alpha: calendarMonthGridTelemetryDividerOpacity,
    );

double calendarMonthGridMainAxisExtent(double cellWidth) =>
    math.max(50, cellWidth);

Color? calendarMonthGridWeekdayColor(int column) {
  if (column == 0) {
    return AppColors.danger.withValues(
      alpha: calendarMonthGridWeekendColorOpacity,
    );
  }
  if (column == 6) {
    return AppColors.primary.withValues(
      alpha: calendarMonthGridWeekendColorOpacity,
    );
  }
  return null;
}

Color? calendarMonthGridDateColor({
  required DateTime date,
  required JapaneseHolidayMatch holidayMatch,
}) {
  if (holidayMatch == JapaneseHolidayMatch.holiday ||
      date.weekday == DateTime.sunday) {
    return AppColors.danger.withValues(
      alpha: calendarMonthGridWeekendColorOpacity,
    );
  }
  if (date.weekday == DateTime.saturday) {
    return AppColors.primary.withValues(
      alpha: calendarMonthGridWeekendColorOpacity,
    );
  }
  return null;
}

class _MonthGrid extends StatefulWidget {
  const _MonthGrid({
    required this.month,
    required this.selected,
    required this.byDate,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
    required this.onSelect,
  });
  final DateTime month;
  final DateTime selected;
  final Map<String, List<ScheduleRecord>> byDate;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;
  final ValueChanged<DateTime> onSelect;

  @override
  State<_MonthGrid> createState() => _MonthGridState();
}

class _MonthGridState extends State<_MonthGrid> {
  late Future<JapaneseHolidayDataStatus> _holidayFuture;
  final _holidayService = JapaneseHolidayReferenceService.instance;

  @override
  void initState() {
    super.initState();
    _holidayFuture = _holidayService.load();
    JapaneseHolidayReferenceService.cacheRevision.addListener(_refreshHolidays);
  }

  @override
  void dispose() {
    JapaneseHolidayReferenceService.cacheRevision.removeListener(
      _refreshHolidays,
    );
    super.dispose();
  }

  void _refreshHolidays() {
    if (!mounted) return;
    setState(() => _holidayFuture = _holidayService.load());
  }

  @override
  Widget build(BuildContext context) {
    final first = DateTime(widget.month.year, widget.month.month);
    final days = DateTime(widget.month.year, widget.month.month + 1, 0).day;
    final offset = first.weekday % 7;
    final colorScheme = Theme.of(context).colorScheme;
    return GestureDetector(
      // feedback-guard: drag-only; calendar cells own their discrete taps.
      onHorizontalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) > 180) {
          widget.onPrevious();
        }
        if ((details.primaryVelocity ?? 0) < -180) {
          widget.onNext();
        }
      },
      child: _CalendarFloatingSurface(
        key: const ValueKey('calendar-month-grid-hud'),
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                ActionableFeedbackButton(
                  enabled: true,
                  role: ActionableFeedbackRole.silent,
                  child: IconButton(
                    onPressed: widget.onPrevious,
                    icon: const Icon(Icons.chevron_left),
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${widget.month.year}',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: colorScheme.onSurface.withValues(
                                alpha: .68,
                              ),
                              letterSpacing: 1.4,
                            ),
                      ),
                      Text(
                        _monthName(widget.month.month),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.8,
                        ),
                      ),
                    ],
                  ),
                ),
                ActionableFeedbackButton(
                  enabled: true,
                  role: ActionableFeedbackRole.silent,
                  child: IconButton(
                    onPressed: widget.onNext,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: ActionableFeedbackButton(
                enabled: true,
                role: ActionableFeedbackRole.silent,
                child: TextButton(
                  style: TextButton.styleFrom(
                    shape: const BeveledRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                    foregroundColor: colorScheme.primary,
                  ),
                  onPressed: widget.onToday,
                  child: const Text('今日'),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'SCHEDULE │ REMINDER',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  letterSpacing: 1.1,
                  color: colorScheme.primary.withValues(alpha: .8),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              key: const ValueKey('calendar-month-grid-telemetry-divider'),
              height: 1,
              color: calendarMonthGridTelemetryDividerColor(colorScheme),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final entry in const [
                  ('SUN', 0),
                  ('MON', 1),
                  ('TUE', 2),
                  ('WED', 3),
                  ('THU', 4),
                  ('FRI', 5),
                  ('SAT', 6),
                ])
                  Expanded(
                    child: Text(
                      entry.$1,
                      key: ValueKey('calendar-weekday-header-${entry.$1}'),
                      textAlign: TextAlign.center,
                      style: calendarMonthGridWeekdayColor(entry.$2) == null
                          ? null
                          : Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: calendarMonthGridWeekdayColor(entry.$2),
                              fontWeight: FontWeight.w700,
                            ),
                    ),
                  ),
              ],
            ),
            FutureBuilder<JapaneseHolidayDataStatus>(
              future: _holidayFuture,
              builder: (context, holidaySnapshot) {
                final holidayData = holidaySnapshot.data?.snapshot;
                final totalCells = ((offset + days + 6) ~/ 7) * 7;
                return LayoutBuilder(
                  builder: (context, constraints) => GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: totalCells,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      mainAxisExtent: calendarMonthGridMainAxisExtent(
                        constraints.maxWidth / 7,
                      ),
                    ),
                    itemBuilder: (context, index) {
                      final hasDate = index >= offset && index < offset + days;
                      final weekRowBand =
                          calendarMonthGridWeekRowIsSubtle(index ~/ 7)
                          ? calendarMonthGridWeekRowBandColor(
                              Theme.of(context).colorScheme,
                            )
                          : Colors.transparent;
                      if (!hasDate) {
                        return Container(color: weekRowBand);
                      }
                      final date = DateTime(
                        widget.month.year,
                        widget.month.month,
                        index - offset + 1,
                      );
                      final schedules = widget.byDate[_key(date)] ?? const [];
                      final scheduleCount = schedules
                          .where(
                            (value) => value.kind == ScheduleEntryKind.schedule,
                          )
                          .length;
                      final reminderCount = schedules
                          .where(
                            (value) => value.kind == ScheduleEntryKind.reminder,
                          )
                          .length;
                      final isToday = _sameDay(date, DateTime.now());
                      final isSelected = _sameDay(date, widget.selected);
                      final holidayMatch =
                          holidayData?.classify(_key(date)) ??
                          _holidayService.classifyCached(_key(date));
                      final dateColor = calendarMonthGridDateColor(
                        date: date,
                        holidayMatch: holidayMatch,
                      );
                      return Container(
                        decoration: BoxDecoration(color: weekRowBand),
                        child: InkWell(
                          onTap: () => widget.onSelect(date),
                          child: Container(
                            key: ValueKey('calendar-day-${_key(date)}'),
                            margin: const EdgeInsets.all(2),
                            decoration: isSelected
                                ? ShapeDecoration(
                                    color: calendarMonthGridSelectedFillColor(
                                      Theme.of(context).colorScheme,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: const BorderRadius.all(
                                        Radius.circular(5),
                                      ),
                                    ),
                                  )
                                : null,
                            child: Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: calendarMonthGridDateTopAnchor,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '${date.day}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              color: dateColor,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      if (isToday)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 1,
                                          ),
                                          child: Icon(
                                            Icons.circle,
                                            key: ValueKey(
                                              'calendar-day-today-dot-${_key(date)}',
                                            ),
                                            size: 4,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.secondary,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const Spacer(),
                                SizedBox(
                                  height: calendarMonthGridMetadataHeight,
                                  child: schedules.isEmpty
                                      ? null
                                      : Center(
                                          child: Text(
                                            '${scheduleCount == 0 ? '–' : scheduleCount}│${reminderCount == 0 ? '–' : reminderCount}',
                                            style: Theme.of(
                                              context,
                                            ).textTheme.labelSmall,
                                          ),
                                        ),
                                ),
                                const SizedBox(
                                  height: calendarMonthGridMetadataBottomInset,
                                ),
                              ],
                            ),
                          ),
                        ).actionableFeedback(role: ActionableFeedbackRole.silent),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

String _monthName(int month) => const [
  'JANUARY',
  'FEBRUARY',
  'MARCH',
  'APRIL',
  'MAY',
  'JUNE',
  'JULY',
  'AUGUST',
  'SEPTEMBER',
  'OCTOBER',
  'NOVEMBER',
  'DECEMBER',
][month - 1];

class _ScheduleEditor extends StatefulWidget {
  const _ScheduleEditor({
    this.record,
    this.recurrenceSource,
    required this.initialDate,
    this.ambientContext,
    this.onDelete,
  });
  final ScheduleRecord? record;
  final ScheduleRecord? recurrenceSource;
  final DateTime initialDate;
  final CalendarAmbientContext? ambientContext;
  final Future<bool> Function(ScheduleRecord record)? onDelete;
  @override
  State<_ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<_ScheduleEditor> {
  final ScheduleEntryKind _kind = ScheduleEntryKind.schedule;
  late ScheduleType _type = widget.record?.type ?? ScheduleType.personal;
  late bool _allDay = widget.record?.allDay ?? false;
  ScheduleRecord? get _recurrenceSource =>
      widget.recurrenceSource ?? widget.record;

  late ReminderRecurrence _recurrence =
      _recurrenceSource?.recurrence ?? ReminderRecurrence.none;
  DateTime? _recurrenceEnd;
  late final Set<int> _recurrenceWeekdays = {
    ...?_recurrenceSource?.recurrenceWeekdays,
  };
  late final Set<int> _recurrenceMonthDays = {
    ...?_recurrenceSource?.recurrenceMonthDays,
  };
  late bool _recurrenceMonthEnd =
      _recurrenceSource?.recurrenceMonthEnd ?? false;
  late int? _recurrenceMonthWeek = _recurrenceSource?.recurrenceMonthWeek;
  late final Set<int> _recurrenceMonthWeeks = {
    ...?_recurrenceSource?.recurrenceMonthWeeks,
    if ((_recurrenceSource?.recurrenceMonthWeeks.isEmpty ?? true) &&
        _recurrenceSource?.recurrenceMonthWeek != null)
      _recurrenceSource!.recurrenceMonthWeek!,
  };
  late NotificationConfiguration _notification = NotificationConfiguration(
    offsetsMinutes: widget.record?.notificationOffsetsMinutes ?? const [],
    timeZone:
        widget.record?.notificationTimeZone ??
        NotificationProfileController.instance.timeZone,
  );
  late DateTime _date =
      DateTime.tryParse(widget.record?.localDate ?? '') ?? widget.initialDate;
  late DateTime? _endDate = DateTime.tryParse(widget.record?.endDate ?? '');
  late final _title = TextEditingController(text: widget.record?.title ?? '');
  late final _start = TextEditingController(
    text: widget.record?.startTime ?? '',
  );
  late final _end = TextEditingController(text: widget.record?.endTime ?? '');
  late final _break = TextEditingController(
    text:
        widget.record?.breakDuration ??
        (widget.record == null &&
                _kind == ScheduleEntryKind.schedule &&
                _type == ScheduleType.work
            ? '01:00'
            : ''),
  );
  late final _memo = TextEditingController(text: widget.record?.memo ?? '');
  String? _error;
  @override
  void initState() {
    super.initState();
    _recurrenceEnd = DateTime.tryParse(_recurrenceSource?.recurrenceEnd ?? '');
    if (widget.record == null) {
      final now = DateTime.now();
      final nextHour = DateTime(now.year, now.month, now.day, now.hour + 1);
      _start.text = clockFromTimeOfDay(
        TimeOfDay(hour: nextHour.hour, minute: 0),
      );
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _start.dispose();
    _end.dispose();
    _break.dispose();
    _memo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isStatusAmbient =
        widget.ambientContext == CalendarAmbientContext.status;
    final baseCamp = BaseCampPresentation.isActive(context);
    final transparentStatusAppBar = isStatusAmbient && !baseCamp;
    final topInset = MediaQuery.paddingOf(context).top + kToolbarHeight;
    return BaseCampRetroTerminalScreen(
      screenKey: 'calendar-schedule-editor',
      child: Scaffold(
        extendBodyBehindAppBar: isStatusAmbient,
        appBar: operationAppBar(
          context,
          backgroundColor: transparentStatusAppBar ? Colors.transparent : null,
          surfaceTintColor: transparentStatusAppBar ? Colors.transparent : null,
          shadowColor: transparentStatusAppBar ? Colors.transparent : null,
          scrolledUnderElevation: transparentStatusAppBar ? 0 : null,
          forceMaterialTransparency: transparentStatusAppBar,
          leading: const ActionableBackButton(),
          title: Text(widget.record == null ? '予定を追加' : '予定を編集'),
          centerTitle: true,
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ElevatedButton(
                onPressed: _save,
                style: TextButton.styleFrom(
                  minimumSize: const Size(76, 44),
                  shape: baseCamp
                      ? RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        )
                      : const StadiumBorder(),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  backgroundColor: baseCamp
                      ? Theme.of(context).colorScheme.surfaceContainer
                      : Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: .08),
                ),
                child: const Text('保存'),
              ).actionableFeedback(),
            ),
          ],
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Schedule editors share the calendar's CIRCUIT field even when
            // opened through STATUS. Their Glass route treatment remains below.
            if (!BaseCampPresentation.isActive(context) &&
                PresentationCapabilities.decorationsOf(context))
              const HolographicAmbientBackground(),
            SafeArea(
              top: !isStatusAmbient,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  MediaQuery.sizeOf(context).width <= 320 ? 12 : 16,
                  16 + (isStatusAmbient ? topInset : 0),
                  MediaQuery.sizeOf(context).width <= 320 ? 12 : 16,
                  MediaQuery.paddingOf(context).bottom + 24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    EditorFormCard(
                      key: const ValueKey('schedule-editor-title-card'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'タイトル',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _title,
                            maxLines: 1,
                            onChanged: (_) => setState(() => _error = null),
                            decoration: InputDecoration(
                              hintText: '予定のタイトル',
                              suffixIcon: _title.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'タイトルをクリア',
                                      icon: const Icon(Icons.close, size: 20),
                                      onPressed: () => setState(_title.clear),
                                    ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ).inputFeedback(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    EditorFormCard(
                      key: const ValueKey('schedule-editor-category-card'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'カテゴリ',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: _pickType,
                            child: SizedBox(
                              height: 52,
                              child: Row(
                                children: [
                                  Icon(_typeIcon(_type)),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(_scheduleTypeLabel(_type)),
                                  ),
                                  const Icon(Icons.chevron_right),
                                ],
                              ),
                            ),
                          ).inputFeedback(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    EditorFormCard(
                      key: const ValueKey('schedule-editor-all-day-card'),
                      child: Row(
                        children: [
                          Icon(
                            Icons.wb_sunny_outlined,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('終日'),
                                SizedBox(height: 2),
                                Text('開始・終了時刻を指定せず、終日予定として登録します'),
                              ],
                            ),
                          ),
                          Switch(
                            value: _allDay,
                            onChanged: (value) =>
                                setState(() => _allDay = value),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SharedDateTimeEditor(
                      date: _date,
                      allDay: _allDay,
                      startTime: _start.text.isEmpty
                          ? null
                          : timeOfDayFromClock(_start.text),
                      endTime: _end.text.isEmpty
                          ? null
                          : timeOfDayFromClock(_end.text),
                      onDateChanged: (value) => setState(() => _date = value),
                      onAllDayChanged: (value) =>
                          setState(() => _allDay = value),
                      onStartTimeChanged: (value) => setState(
                        () => _start.text = value == null
                            ? ''
                            : clockFromTimeOfDay(value),
                      ),
                      onEndTimeChanged: (value) => setState(
                        () => _end.text = value == null
                            ? ''
                            : clockFromTimeOfDay(value),
                      ),
                      endDate: _effectiveEndDate,
                      onEndDateChanged: (value) =>
                          setState(() => _endDate = value),
                      showAllDayToggle: false,
                      showOverdueNote: true,
                    ),
                    const SizedBox(height: 12),
                    if (_type == ScheduleType.work && !_allDay) ...[
                      EditorFormCard(
                        child: _DurationControl(
                          label: '休憩',
                          controller: _break,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    EditorFormCard(
                      child: SharedNotificationEditor(
                        value: _notification,
                        calendarStyle: true,
                        onChanged: (value) =>
                            setState(() => _notification = value),
                      ),
                    ),
                    const SizedBox(height: 12),
                    EditorFormCard(
                      child: SharedRecurrenceEditor(
                        startDate: _date,
                        value: _recurrenceValue,
                        onChanged: _applyRecurrence,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_error != null)
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    EditorFormCard(
                      key: const ValueKey('schedule-editor-memo-card'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.note_alt_outlined),
                              SizedBox(width: 8),
                              Text('メモ'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _memo,
                            minLines: 3,
                            maxLines: null,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                            ),
                          ).inputFeedback(),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              '${_memo.text.length} / 500',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.record != null && widget.onDelete != null) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const ValueKey('schedule-editor-delete-button'),
                        onPressed: _delete,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('この予定を削除'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          foregroundColor: Theme.of(context).colorScheme.error,
                          side: BorderSide(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ).actionableFeedback(),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  DateTime get _effectiveEndDate {
    final start = _start.text.trim().isEmpty
        ? null
        : timeOfDayFromClock(_start.text);
    final end = _end.text.trim().isEmpty ? null : timeOfDayFromClock(_end.text);
    if (_endDate != null) return _endDate!;
    if (start != null &&
        end != null &&
        (end.hour < start.hour ||
            (end.hour == start.hour && end.minute <= start.minute))) {
      return _date.add(const Duration(days: 1));
    }
    return _date;
  }

  SharedRecurrenceValue get _recurrenceValue => SharedRecurrenceValue(
    recurrence: _recurrence,
    end: _recurrenceEnd,
    weekdays: _recurrenceWeekdays,
    monthDays: _recurrenceMonthDays,
    monthEnd: _recurrenceMonthEnd,
    monthWeek: _recurrenceMonthWeek,
    monthWeeks: _recurrenceMonthWeeks,
  );

  void _applyRecurrence(SharedRecurrenceValue value) => setState(() {
    _recurrence = value.recurrence;
    _recurrenceEnd = value.end;
    _recurrenceWeekdays
      ..clear()
      ..addAll(value.weekdays);
    _recurrenceMonthDays
      ..clear()
      ..addAll(value.monthDays);
    _recurrenceMonthEnd = value.monthEnd;
    _recurrenceMonthWeek = value.monthWeek;
    _recurrenceMonthWeeks
      ..clear()
      ..addAll(value.monthWeeks);
  });

  Future<void> _pickType() async {
    final next = await showModalBottomSheet<ScheduleType>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final type in ScheduleType.values)
              ListTile(
                leading: Icon(_typeIcon(type)),
                title: Text(_scheduleTypeLabel(type)),
                selected: type == _type,
                onTap: () => Navigator.pop(context, type),
              ).inputFeedback(),
          ],
        ),
      ),
    );
    if (next != null && mounted) setState(() => _type = next);
  }

  IconData _typeIcon(ScheduleType type) => switch (type) {
    ScheduleType.work => Icons.business_center_outlined,
    ScheduleType.personal => Icons.person_outline,
    ScheduleType.appointment => Icons.handshake_outlined,
    ScheduleType.training => Icons.fitness_center_outlined,
    ScheduleType.other => Icons.bookmark_outline,
  };

  Future<void> _delete() async {
    final record = widget.record;
    final onDelete = widget.onDelete;
    if (record == null || onDelete == null) return;
    if (await onDelete(record) && mounted) Navigator.of(context).pop();
  }

  void _save() {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'タイトルを入力してください。');
      return;
    }
    if (_recurrenceEnd != null &&
        DateUtils.dateOnly(_recurrenceEnd!).isBefore(_date)) {
      setState(() => _error = '終了日は開始日以降にしてください。');
      return;
    }
    if (_recurrence == ReminderRecurrence.customWeekdays &&
        _recurrenceWeekdays.isEmpty) {
      setState(() => _error = '曜日を1つ以上選択してください。');
      return;
    }
    if (_recurrence == ReminderRecurrence.customMonthDays &&
        _recurrenceMonthDays.isEmpty &&
        !_recurrenceMonthEnd) {
      setState(() => _error = '日付を1つ以上選択してください。');
      return;
    }
    final inferredEndDate = _effectiveEndDate;
    if (inferredEndDate.isBefore(DateUtils.dateOnly(_date))) {
      setState(() => _error = '終了日は開始日以降にしてください。');
      return;
    }
    Navigator.pop(
      context,
      ScheduleRecord(
        id:
            widget.record?.id ??
            'schedule_${DateTime.now().microsecondsSinceEpoch}',
        localDate: _key(_date),
        type: _type,
        title: _title.text,
        kind: _kind,
        allDay: _allDay,
        startTime: _allDay || _start.text.trim().isEmpty
            ? null
            : _start.text.trim(),
        endTime:
            _kind == ScheduleEntryKind.schedule &&
                !_allDay &&
                _end.text.trim().isNotEmpty
            ? _end.text.trim()
            : null,
        endDate:
            _allDay ||
                _end.text.trim().isEmpty ||
                DateUtils.isSameDay(inferredEndDate, _date)
            ? null
            : _key(inferredEndDate),
        breakDuration:
            _kind == ScheduleEntryKind.schedule &&
                _type == ScheduleType.work &&
                !_allDay &&
                _break.text.trim().isNotEmpty
            ? _break.text.trim()
            : null,
        memo: _memo.text.trim().isEmpty ? null : _memo.text.trim(),
        completed: widget.record?.completed ?? false,
        recurrence: _recurrence,
        recurrenceEnd: _recurrenceEnd == null ? null : _key(_recurrenceEnd!),
        recurrenceWeekdays: _recurrence == ReminderRecurrence.customWeekdays
            ? (_recurrenceWeekdays.toList()..sort())
            : const [],
        recurrenceMonthDays:
            _recurrence == ReminderRecurrence.monthly ||
                _recurrence == ReminderRecurrence.customMonthDays
            ? (_recurrenceMonthDays.isEmpty
                    ? [_date.day]
                    : _recurrenceMonthDays.toList()
                ..sort())
            : const [],
        recurrenceMonthEnd:
            _recurrence == ReminderRecurrence.customMonthDays &&
            _recurrenceMonthEnd,
        recurrenceMonthWeek: _recurrence == ReminderRecurrence.monthlyWeekday
            ? (_recurrenceMonthWeek ?? ((_date.day - 1) ~/ 7) + 1)
            : null,
        recurrenceMonthWeeks: _recurrence == ReminderRecurrence.monthlyWeekday
            ? (_recurrenceMonthWeeks.isEmpty
                  ? [((_date.day - 1) ~/ 7) + 1]
                  : (_recurrenceMonthWeeks.toList()..sort()))
            : const [],
        notificationOffsetsMinutes: _notification.offsetsMinutes,
        notificationTimeZone: _notification.timeZone,
        seriesId: widget.record?.seriesId,
        occurrenceDate: widget.record?.occurrenceDate,
        createdAt: widget.record?.createdAt ?? DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }
}

class _ClockDial extends StatefulWidget {
  const _ClockDial({required this.initial});
  final String initial;
  @override
  State<_ClockDial> createState() => _ClockDialState();
}

class _ClockDialState extends State<_ClockDial> {
  late int _hour = (int.tryParse(widget.initial.split(':').first) ?? 0).clamp(
    0,
    23,
  );
  late int _minute = widget.initial.contains(':')
      ? (int.tryParse(widget.initial.split(':').last) ?? 0).clamp(0, 59)
      : 0;
  bool _minutes = false;
  ClockDialHourRing? _dragHourRing;
  int? _hourBeforeDrag;
  int? _minuteBeforeDrag;
  bool _hourGestureHasSelection = false;
  double? _dragHandAngle;

  void _selectHour(Offset position, Size size) {
    final offset = position - size.center(Offset.zero);
    final selection = clockDialHourSelectionForOffset(
      offset: offset,
      dialRadius: size.shortestSide / 2,
      previousRing: _dragHourRing ?? clockDialHourRingForHour(_hour),
    );
    if (selection == null) return;
    setState(() {
      _hour = selection.hour;
      _dragHourRing = selection.ring;
      _hourGestureHasSelection = true;
      _dragHandAngle = clockDialHandAngleForOffset(
        offset: offset,
        dialRadius: size.shortestSide / 2,
      );
    });
  }

  void _selectMinute(Offset position, Size size) {
    final offset = position - size.center(Offset.zero);
    final minute = clockDialMinuteForOffset(
      offset: offset,
      dialRadius: size.shortestSide / 2,
    );
    if (minute == null) return;
    setState(() {
      _minute = minute;
      _dragHandAngle = clockDialHandAngleForOffset(
        offset: offset,
        dialRadius: size.shortestSide / 2,
      );
    });
  }

  void _completeHourSelection() {
    if (!_hourGestureHasSelection) {
      _hourBeforeDrag = null;
      return;
    }
    setState(() {
      _dragHourRing = null;
      _hourBeforeDrag = null;
      _hourGestureHasSelection = false;
      _dragHandAngle = null;
      _minutes = true;
    });
  }

  void _beginHourGesture() {
    _hourBeforeDrag = _hour;
    _hourGestureHasSelection = false;
    _dragHandAngle = null;
  }

  void _beginMinuteGesture() {
    _minuteBeforeDrag = _minute;
    _dragHandAngle = null;
  }

  void _completeMinuteGesture() => setState(() {
    _dragHandAngle = null;
    _minuteBeforeDrag = null;
  });

  void _cancelHourGesture() {
    final original = _hourBeforeDrag;
    if (original == null) return;
    setState(() {
      _hour = original;
      _dragHourRing = null;
      _hourBeforeDrag = null;
      _hourGestureHasSelection = false;
      _dragHandAngle = null;
    });
  }

  void _cancelMinuteGesture() {
    final original = _minuteBeforeDrag;
    if (original == null) return;
    setState(() {
      _minute = original;
      _minuteBeforeDrag = null;
      _dragHandAngle = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                scheme.surfaceContainerHigh.withValues(alpha: .94),
                scheme.surface.withValues(alpha: .91),
                scheme.surfaceContainerLow.withValues(alpha: .95),
              ],
            ),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(22),
              topRight: Radius.circular(10),
              bottomLeft: Radius.circular(10),
              bottomRight: Radius.circular(22),
            ),
            border: Border.all(color: scheme.primary.withValues(alpha: .42)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .32),
                blurRadius: 24,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                top: 9,
                left: 22,
                right: 22,
                child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        scheme.primary.withValues(alpha: .68),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ClockTelemetry(
                      hour: _hour,
                      minute: _minute,
                      minutes: _minutes,
                    ),
                    const SizedBox(height: 8),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        // A modal selector receives less vertical room than the
                        // full-screen editor behind it. Keep the complete
                        // instrument, including its action rail, visible on
                        // compact phone viewports rather than clipping the
                        // lower circumference and controls.
                        final maximumDialSize = constraints.maxWidth <= 320
                            ? 200.0
                            : constraints.maxWidth <= 400
                            ? 220.0
                            : 310.0;
                        final dialSize = math.min(
                          maximumDialSize,
                          constraints.maxWidth,
                        );
                        return SizedBox(
                          width: dialSize,
                          height: dialSize,
                          child: _DirectClockFace(
                            minutes: _minutes,
                            hour: _hour,
                            minute: _minute,
                            hourRing:
                                _dragHourRing ??
                                clockDialHourRingForHour(_hour),
                            dragHandAngle: _dragHandAngle,
                            onHourGestureStarted: _beginHourGesture,
                            onHourChanged: _selectHour,
                            onHourCompleted: _completeHourSelection,
                            onHourCancelled: _cancelHourGesture,
                            onMinuteGestureStarted: _beginMinuteGesture,
                            onMinuteChanged: _selectMinute,
                            onMinuteCompleted: _completeMinuteGesture,
                            onMinuteCancelled: _cancelMinuteGesture,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        _ClockInstrumentAction(
                          label: 'CANCEL',
                          icon: Icons.close,
                          onTap: () => Navigator.pop(context),
                          role: ActionableFeedbackRole.exit,
                        ),
                        const Spacer(),
                        _ClockInstrumentAction(
                          label: 'HOUR',
                          icon: Icons.access_time_outlined,
                          active: !_minutes,
                          onTap: () => setState(() => _minutes = false),
                          role: ActionableFeedbackRole.silent,
                        ),
                        const SizedBox(width: 8),
                        _ClockInstrumentAction(
                          label: 'DONE',
                          icon: Icons.check,
                          active: true,
                          onTap: () => Navigator.pop(
                            context,
                            '${_hour.toString().padLeft(2, '0')}:${_minute.toString().padLeft(2, '0')}',
                          ),
                        ),
                      ],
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
}

class _ClockTelemetry extends StatelessWidget {
  const _ClockTelemetry({
    required this.hour,
    required this.minute,
    required this.minutes,
  });

  final int hour;
  final int minute;
  final bool minutes;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = Theme.of(context).textTheme.headlineMedium;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            border: Border.symmetric(
              horizontal: BorderSide(
                color: scheme.primary.withValues(alpha: .28),
              ),
            ),
            gradient: LinearGradient(
              colors: [
                Colors.transparent,
                scheme.primary.withValues(alpha: .07),
                Colors.transparent,
              ],
            ),
          ),
          child: RichText(
            text: TextSpan(
              style: base?.copyWith(letterSpacing: 1.2),
              children: [
                TextSpan(
                  text: hour.toString().padLeft(2, '0'),
                  style: TextStyle(
                    color: !minutes
                        ? scheme.primary
                        : scheme.onSurface.withValues(alpha: .54),
                  ),
                ),
                TextSpan(
                  text: ' : ',
                  style: TextStyle(
                    color: scheme.primary.withValues(alpha: .58),
                  ),
                ),
                TextSpan(
                  text: minute.toString().padLeft(2, '0'),
                  style: TextStyle(
                    color: minutes
                        ? scheme.primary
                        : scheme.onSurface.withValues(alpha: .54),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          minutes ? 'INSTRUMENT / SET MINUTE' : 'INSTRUMENT / SET HOUR',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            letterSpacing: 1.25,
            color: scheme.primary.withValues(alpha: .82),
          ),
        ),
      ],
    );
  }
}

class _ClockInstrumentAction extends StatelessWidget {
  const _ClockInstrumentAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.active = false,
    this.role = ActionableFeedbackRole.command,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  final ActionableFeedbackRole role;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            constraints: const BoxConstraints(minWidth: 70, minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: scheme.primary.withValues(alpha: active ? .68 : .28),
                ),
                bottom: BorderSide(
                  color: scheme.primary.withValues(alpha: active ? .46 : .18),
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: active
                      ? scheme.primary
                      : scheme.onSurface.withValues(alpha: .66),
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    letterSpacing: 1.0,
                    color: active
                        ? scheme.primary
                        : scheme.onSurface.withValues(alpha: .78),
                  ),
                ),
              ],
            ),
          ),
        ).actionableFeedback(role: role),
      ),
    );
  }
}

class _DirectClockFace extends StatelessWidget {
  const _DirectClockFace({
    required this.minutes,
    required this.hour,
    required this.minute,
    required this.hourRing,
    required this.dragHandAngle,
    required this.onHourGestureStarted,
    required this.onHourChanged,
    required this.onHourCompleted,
    required this.onHourCancelled,
    required this.onMinuteGestureStarted,
    required this.onMinuteChanged,
    required this.onMinuteCompleted,
    required this.onMinuteCancelled,
  });

  final bool minutes;
  final int hour;
  final int minute;
  final ClockDialHourRing hourRing;
  final double? dragHandAngle;
  final VoidCallback onHourGestureStarted;
  final void Function(Offset position, Size size) onHourChanged;
  final VoidCallback onHourCompleted;
  final VoidCallback onHourCancelled;
  final VoidCallback onMinuteGestureStarted;
  final void Function(Offset position, Size size) onMinuteChanged;
  final VoidCallback onMinuteCompleted;
  final VoidCallback onMinuteCancelled;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = Size.square(constraints.biggest.shortestSide);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          if (minutes) {
            onMinuteChanged(details.localPosition, size);
            onMinuteCompleted();
          } else {
            onHourChanged(details.localPosition, size);
            onHourCompleted();
          }
        },
        onPanStart: (details) {
          if (minutes) {
            onMinuteGestureStarted();
            onMinuteChanged(details.localPosition, size);
          } else {
            onHourGestureStarted();
            onHourChanged(details.localPosition, size);
          }
        },
        onPanUpdate: (details) {
          if (minutes) {
            onMinuteChanged(details.localPosition, size);
          } else {
            onHourChanged(details.localPosition, size);
          }
        },
        onPanEnd: (_) {
          if (minutes) {
            onMinuteCompleted();
          } else {
            onHourCompleted();
          }
        },
        onPanCancel: () {
          if (minutes) {
            onMinuteCancelled();
          } else {
            onHourCancelled();
          }
        },
        child: CustomPaint(
          size: size,
          painter: _DirectClockFacePainter(
            minutes: minutes,
            hour: hour,
            minute: minute,
            hourRing: hourRing,
            dragHandAngle: dragHandAngle,
            color: Theme.of(context).colorScheme.primary,
          ),
          child: IgnorePointer(
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (minutes)
                  for (var direction = 0; direction < 12; direction++)
                    _DialNumber(
                      value: direction * 5,
                      direction: direction,
                      radiusFactor: .67,
                      selected: minute == direction * 5,
                    )
                else ...[
                  for (var direction = 0; direction < 12; direction++)
                    _DialNumber(
                      value: direction == 0 ? 0 : direction + 12,
                      direction: direction,
                      radiusFactor: .70,
                      secondary: true,
                      selected:
                          hourRing == ClockDialHourRing.outer &&
                          hour == (direction == 0 ? 0 : direction + 12),
                    ),
                  for (var direction = 0; direction < 12; direction++)
                    _DialNumber(
                      value: direction == 0 ? 12 : direction,
                      direction: direction,
                      radiusFactor: .47,
                      selected:
                          hourRing == ClockDialHourRing.inner &&
                          hour == (direction == 0 ? 12 : direction),
                    ),
                ],
              ],
            ),
          ),
        ),
      ).actionableFeedback();
    },
  );
}

class _DialNumber extends StatelessWidget {
  const _DialNumber({
    required this.value,
    required this.direction,
    required this.radiusFactor,
    required this.selected,
    this.secondary = false,
  });

  final int value;
  final int direction;
  final double radiusFactor;
  final bool selected;
  final bool secondary;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final radius = constraints.biggest.shortestSide / 2 * radiusFactor;
      final angle = direction / 12 * math.pi * 2 - math.pi / 2;
      final color = Theme.of(context).colorScheme.primary;
      return Transform.translate(
        offset: Offset(radius * math.cos(angle), radius * math.sin(angle)),
        child: SizedBox(
          width: 30,
          height: 30,
          child: Center(
            child: Text(
              value.toString().padLeft(2, '0'),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: selected
                    ? color
                    : Theme.of(context).colorScheme.onSurface.withValues(
                        alpha: secondary ? .50 : .84,
                      ),
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                shadows: selected
                    ? [
                        Shadow(
                          color: color.withValues(alpha: .52),
                          blurRadius: 6,
                        ),
                      ]
                    : null,
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _DirectClockFacePainter extends CustomPainter {
  const _DirectClockFacePainter({
    required this.minutes,
    required this.hour,
    required this.minute,
    required this.hourRing,
    required this.dragHandAngle,
    required this.color,
  });

  final bool minutes;
  final int hour;
  final int minute;
  final ClockDialHourRing hourRing;
  final double? dragHandAngle;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final dialRadius = size.shortestSide / 2;
    final outerRadius = dialRadius * .90;
    final outerNumeralRadius = dialRadius * .70;
    final innerNumeralRadius = dialRadius * .47;
    final selectedDirection = minutes
        ? minute / 5
        : (hour == 0 || hour == 12 ? 0 : hour % 12);
    final selectedAngle = selectedDirection / 12 * math.pi * 2 - math.pi / 2;
    final angle = dragHandAngle ?? selectedAngle;
    final handRadius = minutes
        ? dialRadius * .68
        : (hourRing == ClockDialHourRing.outer
              ? dialRadius * .54
              : dialRadius * .39);
    final endpoint =
        center +
        Offset(handRadius * math.cos(angle), handRadius * math.sin(angle));
    final faceFill = Paint()
      ..color = color.withValues(alpha: .025)
      ..style = PaintingStyle.fill;
    final trace = Paint()
      ..color = color.withValues(alpha: .32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, outerRadius, faceFill);
    canvas.drawCircle(center, outerRadius, trace);
    if (!minutes) {
      _paintHourTicks(canvas, center, dialRadius);
    } else {
      _paintMinuteTicks(canvas, center, dialRadius);
    }
    final hand = Paint()
      ..color = color.withValues(alpha: .92)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = minutes ? 2.0 : 3.5;
    canvas.drawLine(center, endpoint, hand);
    _paintHandTip(canvas, endpoint, angle, minutes);
    _paintPivot(canvas, center);
    final focusRadius = minutes
        ? dialRadius * .67
        : (hourRing == ClockDialHourRing.outer
              ? outerNumeralRadius
              : innerNumeralRadius);
    _paintSelectedArc(canvas, center, focusRadius, selectedAngle);
  }

  void _paintHandTip(
    Canvas canvas,
    Offset endpoint,
    double angle,
    bool minutes,
  ) {
    final direction = Offset(math.cos(angle), math.sin(angle));
    final normal = Offset(-direction.dy, direction.dx);
    final tip = endpoint + direction * (minutes ? 5.5 : 4.5);
    final base = endpoint - direction * (minutes ? 3.0 : 3.5);
    final width = minutes ? 2.5 : 4.0;
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo((base + normal * width).dx, (base + normal * width).dy)
      ..lineTo((base - normal * width).dx, (base - normal * width).dy)
      ..close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: .94));
  }

  void _paintHourTicks(Canvas canvas, Offset center, double radius) {
    for (var direction = 0; direction < 12; direction++) {
      final angle = direction / 12 * math.pi * 2 - math.pi / 2;
      final major = direction % 3 == 0;
      final outer = radius * .90;
      final inner = radius * (major ? .81 : .84);
      final paint = Paint()
        ..color = color.withValues(alpha: major ? .72 : .38)
        ..strokeWidth = major ? 1.8 : 1.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        center + Offset(inner * math.cos(angle), inner * math.sin(angle)),
        center + Offset(outer * math.cos(angle), outer * math.sin(angle)),
        paint,
      );
    }
  }

  void _paintMinuteTicks(Canvas canvas, Offset center, double radius) {
    for (var index = 0; index < 60; index++) {
      final angle = index / 60 * math.pi * 2 - math.pi / 2;
      final major = index % 5 == 0;
      final outer = radius * .90;
      final inner = radius * (major ? .80 : .86);
      final paint = Paint()
        ..color = color.withValues(alpha: major ? .62 : .18)
        ..strokeWidth = major ? 1.3 : .6
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        center + Offset(inner * math.cos(angle), inner * math.sin(angle)),
        center + Offset(outer * math.cos(angle), outer * math.sin(angle)),
        paint,
      );
    }
  }

  void _paintPivot(Canvas canvas, Offset center) {
    canvas.drawCircle(
      center,
      7,
      Paint()
        ..color = color.withValues(alpha: .18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
    canvas.drawCircle(center, 4, Paint()..color = color.withValues(alpha: .34));
    canvas.drawCircle(center, 2, Paint()..color = color.withValues(alpha: .96));
  }

  void _paintSelectedArc(
    Canvas canvas,
    Offset center,
    double radius,
    double angle,
  ) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
      rect,
      angle - .12,
      .24,
      false,
      Paint()
        ..color = color.withValues(alpha: .70)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _DirectClockFacePainter old) =>
      old.minutes != minutes ||
      old.hour != hour ||
      old.minute != minute ||
      old.hourRing != hourRing ||
      old.dragHandAngle != dragHandAngle ||
      old.color != color;
}

class _DurationControl extends StatefulWidget {
  const _DurationControl({required this.label, required this.controller});
  final String label;
  final TextEditingController controller;
  @override
  State<_DurationControl> createState() => _DurationControlState();
}

class _DurationControlState extends State<_DurationControl> {
  void _step(int delta) {
    final value = (_parseClock(widget.controller.text) ?? 60) + delta;
    widget.controller.text = _formatClock(value.clamp(0, 720));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(widget.label, style: Theme.of(context).textTheme.labelSmall),
      InputFeedbackRegion(
        child: Row(
          children: [
            IconButton(
              onPressed: () => _step(-15),
              icon: const Icon(Icons.remove),
            ).actionableFeedback(),
            Expanded(
              child: Text(
                widget.controller.text.isEmpty
                    ? '01:00'
                    : widget.controller.text,
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              onPressed: () => _step(15),
              icon: const Icon(Icons.add),
            ).actionableFeedback(),
          ],
        ),
      ),
      const Divider(height: 1),
    ],
  );
}

int? _parseClock(String value) {
  final parts = value.split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null || hour < 0 || minute < 0 || minute > 59) {
    return null;
  }
  return hour * 60 + minute;
}

String _formatClock(int total) =>
    '${(total ~/ 60).toString().padLeft(2, '0')}:${(total % 60).toString().padLeft(2, '0')}';

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);
String _key(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _weekdayJapanese(int weekday) =>
    const ['月', '火', '水', '木', '金', '土', '日'][weekday - 1];

String _shortTime(String value) {
  final separator = value.indexOf('T');
  return separator == -1
      ? value
      : value.substring(separator + 1, separator + 6);
}

String _hourJapanese(String value) {
  final parsed = DateTime.tryParse(value);
  return parsed == null ? _shortTime(value) : '${parsed.hour}時';
}

String _weatherConditionJapanese(int code) =>
    switch (weatherConditionForCode(code)) {
      WeatherCondition.clear || WeatherCondition.mainlyClear => '晴れ',
      WeatherCondition.partlyCloudy => '晴れ時々曇り',
      WeatherCondition.cloudy => '曇り',
      WeatherCondition.fog => '霧',
      WeatherCondition.drizzle => '霧雨',
      WeatherCondition.rain || WeatherCondition.showers => '雨',
      WeatherCondition.snow => '雪',
      WeatherCondition.thunder => '雷雨',
      WeatherCondition.unknown => '不明',
    };

IconData _weatherIcon(int code) => switch (weatherConditionForCode(code)) {
  WeatherCondition.clear ||
  WeatherCondition.mainlyClear => Icons.wb_sunny_outlined,
  WeatherCondition.partlyCloudy ||
  WeatherCondition.cloudy => Icons.cloud_outlined,
  WeatherCondition.fog => Icons.foggy,
  WeatherCondition.drizzle ||
  WeatherCondition.rain ||
  WeatherCondition.showers => Icons.umbrella_outlined,
  WeatherCondition.snow => Icons.ac_unit,
  WeatherCondition.thunder => Icons.thunderstorm_outlined,
  WeatherCondition.unknown => Icons.help_outline,
};

String _displayFetchedAt(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
