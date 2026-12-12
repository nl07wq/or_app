/// A clock time with an optional civil-day offset. Time-of-day fields can
/// disallow offsets while work-end fields retain their extended HH:mm format.
class OperationCivilTime {
  const OperationCivilTime({required this.hour, required this.minute})
    : assert(hour >= 0),
      assert(minute >= 0 && minute < 60);

  /// Extended hour used by the existing string persistence contract.
  final int hour;
  final int minute;

  int get hourOfDay => hour % 24;
  int get dayOffset => hour ~/ 24;
  int get minutesFromBaseDate => hour * 60 + minute;
  int get dialPosition => hourOfDay % 12;
  bool get isPm => hourOfDay >= 12;

  String get clockString => formatClock(hour, minute);

  static String formatClock(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  static OperationCivilTime? tryParse(String value, {int maxHour = 23}) {
    final match = RegExp(r'^([0-9]+):([0-9]{1,2})$').firstMatch(value.trim());
    if (match == null) return null;
    final hour = int.tryParse(match[1]!);
    final minute = int.parse(match[2]!);
    if (hour == null || hour > maxHour || minute >= 60) return null;
    return OperationCivilTime(hour: hour, minute: minute);
  }

  static int hourForDialPosition(int position, {required bool pm}) {
    assert(position >= 0 && position < 12);
    return position + (pm ? 12 : 0);
  }

  static DateTime addCalendarDays(DateTime date, int offset) =>
      DateTime(date.year, date.month, date.day + offset);

  static int calendarDaysBetween(DateTime start, DateTime end) => DateTime.utc(
    end.year,
    end.month,
    end.day,
  ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;

  static bool infersNextDay(OperationCivilTime start, OperationCivilTime end) =>
      end.dayOffset == 0 && end.minutesFromBaseDate < start.minutesFromBaseDate;
}
