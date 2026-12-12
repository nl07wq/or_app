import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/services/work_calculator.dart';

void main() {
  test('canonical and extended intervals deduct the break once', () {
    for (final (start, end, expected) in [
      ('18:00', '24:00', 6.0),
      ('18:00', '24:15', 6.25),
      ('22:00', '02:00', 4.0),
      ('22:00', '26:00', 4.0),
      ('08:00', '12:00', 4.0),
      ('12:00', '18:00', 6.0),
      ('12:00', '12:00', 0.0),
      ('22:00', '36:00', 14.0),
    ]) {
      expect(
        WorkCalculator.calculate(start: start, end: end, workBreak: '00:00'),
        expected,
      );
    }
    expect(
      WorkCalculator.calculate(
        start: '22:00',
        end: '26:00',
        workBreak: '00:30',
      ),
      3.5,
    );
  });

  group('WorkCalculator civil-day boundaries', () {
    test('preserves noon, end-of-day, and overnight work intervals', () {
      expect(
        WorkCalculator.calculate(
          start: '12:00',
          end: '18:00',
          workBreak: '00:00',
        ),
        6,
      );
      expect(
        WorkCalculator.calculate(
          start: '18:00',
          end: '24:00',
          workBreak: '00:00',
        ),
        6,
      );
      expect(
        WorkCalculator.calculate(
          start: '22:00',
          end: '02:00',
          workBreak: '00:00',
        ),
        4,
      );
      expect(
        WorkCalculator.calculate(
          start: '00:00',
          end: '08:00',
          workBreak: '00:00',
        ),
        8,
      );
    });

    test('accepts only the exact 24:00 end-of-day boundary', () {
      expect(WorkCalculator.isValidClockTime('24:00'), isTrue);
      expect(WorkCalculator.isValidClockTime('24:01'), isFalse);
      expect(WorkCalculator.isValidClockTime('12:00'), isTrue);
      expect(WorkCalculator.isValidClockTime('00:00'), isTrue);
    });
  });
}
