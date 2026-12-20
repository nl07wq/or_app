/// Japanese public holidays. Equinox dates beyond published years use the
/// astronomical approximation; the Cabinet Office snapshot takes precedence.
class FoodJapaneseHolidays {
  static int _nthMonday(int year, int month, int n) =>
      1 +
      (DateTime(year, month).weekday == 1
          ? 0
          : 8 - DateTime(year, month).weekday) +
      (n - 1) * 7;

  static int _equinox(int year, bool spring) {
    final base = spring ? 20.8431 : 23.2488;
    return (base + .242194 * (year - 1980) - ((year - 1980) / 4).floor())
        .floor();
  }

  static final Map<int, Set<DateTime>> _cache = {};
  static Set<DateTime> _year(int y) => _cache.putIfAbsent(y, () {
    final national = <DateTime>{};
    void add(int m, int d) => national.add(DateTime(y, m, d));
    if (y >= 1949) {
      add(1, 1);
      add(1, y >= 2000 ? _nthMonday(y, 1, 2) : 15);
      add(3, _equinox(y, true));
      if (y <= 1988) add(4, 29);
      if (y >= 1989 && y <= 2018) add(12, 23);
      if (y >= 2020) add(2, 23);
      if (y >= 1967) add(2, 11);
      add(4, 29);
      add(5, 3);
      if (y >= 2007) add(5, 4);
      add(5, 5);
      if (y >= 1996) {
        if (y == 2020) {
          add(7, 23);
        } else if (y == 2021) {
          add(7, 22);
        } else {
          add(7, y >= 2003 ? _nthMonday(y, 7, 3) : 20);
        }
      }
      if (y >= 2016) {
        add(
          8,
          y == 2020
              ? 10
              : y == 2021
              ? 8
              : 11,
        );
      }
      if (y >= 1966) add(9, y >= 2003 ? _nthMonday(y, 9, 3) : 15);
      add(9, _equinox(y, false));
      if (y >= 1966) {
        add(
          y == 2020 || y == 2021 ? 7 : 10,
          y == 2020
              ? 24
              : y == 2021
              ? 23
              : y >= 2000
              ? _nthMonday(y, 10, 2)
              : 10,
        );
      }
      add(11, 3);
      add(11, 23);
      for (final (year, month, day) in <(int, int, int)>[
        (1959, 4, 10),
        (1989, 2, 24),
        (1990, 11, 12),
        (1993, 6, 9),
        (2019, 5, 1),
        (2019, 10, 22),
      ]) {
        if (year == y) add(month, day);
      }
    } else if (y == 1948) {
      add(9, _equinox(y, false));
      add(11, 3);
      add(11, 23);
    }
    final holidays = {...national};
    if (y >= 1986) {
      for (
        var d = DateTime(y, 1, 2);
        d.year == y;
        d = DateTime(y, d.month, d.day + 1)
      ) {
        if (national.contains(DateTime(y, d.month, d.day - 1)) &&
            national.contains(DateTime(y, d.month, d.day + 1)) &&
            (y >= 2007 || d.weekday != DateTime.sunday)) {
          holidays.add(d);
        }
      }
    }
    if (y >= 1973) {
      final ordered = national.toList()..sort();
      for (final d in ordered.where(
        (d) =>
            d.weekday == DateTime.sunday && !d.isBefore(DateTime(1973, 4, 12)),
      )) {
        var next = DateTime(y, d.month, d.day + 1);
        if (y >= 2007) {
          while (national.contains(next)) {
            next = DateTime(y, next.month, next.day + 1);
          }
        }
        if (!national.contains(next)) holidays.add(next);
      }
    }
    return holidays;
  });

  static bool isHoliday(DateTime date) =>
      _year(date.year).contains(DateTime(date.year, date.month, date.day));
}
