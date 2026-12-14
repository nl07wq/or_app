import '../models/morning_data.dart';
import '../models/operation_civil_time.dart';

class WorkCalculator {
  const WorkCalculator._();

  static double calculate({
    required String start,
    required String end,
    required String workBreak,
  }) {
    final duration = workDuration(start: start, end: end, workBreak: workBreak);
    return duration == null ? 0 : duration.netMinutes / 60;
  }

  /// The stored workHours value is already net of breaks. Do not deduct again.
  static double? canonicalNetHours(MorningData status) {
    if (!status.workType.isWorking) return 0;
    final hours = status.workHours;
    if (!hours.isFinite || hours < 0) return null;
    if (hours == 0 &&
        workDuration(
              start: status.workStart,
              end: status.workEnd,
              workBreak: status.workBreak,
            ) ==
            null) {
      return null;
    }
    return hours;
  }

  static ({int grossMinutes, int breakMinutes, int netMinutes})? workDuration({
    required String start,
    required String end,
    required String workBreak,
  }) {
    final startClock = parseWorkStart(start);
    final endClock = parseWorkEnd(end);
    final breakDuration = parseBreak(workBreak);
    if (startClock == null || endClock == null || breakDuration == null) {
      return null;
    }
    final day = OperationCivilTime.infersNextDay(startClock, endClock)
        ? 1440
        : 0;
    final gross =
        endClock.minutesFromBaseDate + day - startClock.minutesFromBaseDate;
    final net = gross - breakDuration.inMinutes;
    return (
      grossMinutes: gross,
      breakMinutes: breakDuration.inMinutes,
      netMinutes: net < 0 ? 0 : net,
    );
  }

  static OperationCivilTime? parseWorkStart(String value) {
    final clock = OperationCivilTime.tryParse(value, maxHour: 24);
    return clock?.hour == 24 && clock?.minute != 0 ? null : clock;
  }

  static OperationCivilTime? parseWorkEnd(String value) =>
      OperationCivilTime.tryParse(value, maxHour: 99);

  static Duration? parseBreak(String value) {
    final elapsed = parseWorkStart(value);
    return elapsed == null
        ? null
        : Duration(minutes: elapsed.minutesFromBaseDate);
  }

  static bool isValidClockTime(String value) => parseWorkStart(value) != null;

  static String format(double hours) {
    final totalMinutes = (hours * 60).round();

    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;

    return "${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}";
  }
}
