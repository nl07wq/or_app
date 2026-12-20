import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/food/services/food_japanese_holidays.dart';

void main() {
  test(
    'Japanese holidays include moving, substitute and citizens holidays',
    () {
      for (final date in [
        DateTime(2026, 1, 12),
        DateTime(2026, 5, 6),
        DateTime(2026, 9, 22),
        DateTime(2027, 3, 22),
        DateTime(2020, 7, 23),
        DateTime(2021, 8, 9),
        DateTime(2019, 4, 30),
        DateTime(2019, 5, 2),
      ]) {
        expect(FoodJapaneseHolidays.isHoliday(date), isTrue, reason: '$date');
      }
      expect(FoodJapaneseHolidays.isHoliday(DateTime(2026, 9, 19)), isFalse);
      expect(FoodJapaneseHolidays.isHoliday(DateTime(2027, 7, 20)), isFalse);
    },
  );
}
