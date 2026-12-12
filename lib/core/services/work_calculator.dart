import '../models/operation_civil_time.dart';

class WorkCalculator {
  const WorkCalculator._();

  static double calculate({
    required String start,
    required String end,
    required String workBreak,
  }) {
    final startClock = parseWorkStart(start);
    final endClock = parseWorkEnd(end);
    final breakDuration = parseBreak(workBreak);
    if (startClock == null || endClock == null || breakDuration == null) {
      return 0;
    }
    final day = OperationCivilTime.infersNextDay(startClock, endClock)
        ? 1440
        : 0;
    final minutes =
        endClock.minutesFromBaseDate +
        day -
        startClock.minutesFromBaseDate -
        breakDuration.inMinutes;
    return minutes < 0 ? 0 : minutes / 60;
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
