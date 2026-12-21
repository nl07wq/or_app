import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../weather/weather_models.dart';
import 'monthly_command_day.dart';

ThemeData monthlyWeatherTheme(ThemeData base) => base.copyWith(
  colorScheme: base.colorScheme.copyWith(
    primary: const Color(0xff587761),
    onPrimary: const Color(0xfff0f3e7),
    surface: const Color(0xffd8dfcb),
    surfaceContainer: const Color(0xfff0f3e7),
    surfaceContainerHighest: const Color(0xfff0f3e7),
    onSurface: const Color(0xff344a3a),
    onSurfaceVariant: const Color(0xff526b59),
    secondary: const Color(0xff526b59),
    outline: const Color(0xffa9b99e),
    error: MonthlyCommandDay.sunday,
  ),
  textTheme: monthlyCommandInkTextTheme(base.textTheme),
);

/// The same normalized artwork is used in all forecast sizes.
class WeatherConditionGlyph extends StatelessWidget {
  const WeatherConditionGlyph({super.key, required this.code, this.size = 28});
  final int code;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size * 75 / 90,
    child: CustomPaint(
      painter: _WeatherGlyphPainter(weatherConditionForCode(code)),
    ),
  );
}

class _WeatherGlyphPainter extends CustomPainter {
  const _WeatherGlyphPainter(this.condition);
  final WeatherCondition condition;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 90, size.height / 75);
    final p = Paint()
      ..color = const Color(0xff526f60)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final clear =
        condition == WeatherCondition.clear ||
        condition == WeatherCondition.mainlyClear;
    if (clear || condition == WeatherCondition.partlyCloudy) {
      final center = clear ? const Offset(45, 37) : const Offset(56, 22);
      final r = clear ? 16.0 : 9.0;
      canvas.drawCircle(center, r, p);
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        final d = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(center + d * (r + 4), center + d * (r + 9), p);
      }
    }
    if (!clear && condition != WeatherCondition.unknown) {
      final cloud = Path()
        ..moveTo(19, 44)
        ..cubicTo(8, 44, 8, 31, 19, 28)
        ..cubicTo(20, 12, 42, 9, 49, 26)
        ..cubicTo(63, 21, 73, 44, 57, 44)
        ..close();
      canvas.drawPath(cloud, p);
      if ([
        WeatherCondition.drizzle,
        WeatherCondition.rain,
        WeatherCondition.showers,
        WeatherCondition.thunder,
      ].contains(condition)) {
        for (final x in [26.0, 43.0, 60.0]) {
          canvas.drawLine(Offset(x, 53), Offset(x - 4, 63), p);
        }
      } else if (condition == WeatherCondition.snow) {
        for (final x in [26.0, 43.0, 60.0]) {
          canvas.drawLine(Offset(x - 3, 57), Offset(x + 3, 63), p);
          canvas.drawLine(Offset(x - 3, 63), Offset(x + 3, 57), p);
        }
      } else if (condition == WeatherCondition.fog) {
        canvas.drawLine(const Offset(19, 53), const Offset(62, 53), p);
        canvas.drawLine(const Offset(25, 60), const Offset(56, 60), p);
      }
      if (condition == WeatherCondition.thunder) {
        canvas.drawPath(
          Path()
            ..moveTo(47, 39)
            ..lineTo(38, 53)
            ..lineTo(47, 53)
            ..lineTo(40, 68),
          p,
        );
      }
    } else if (!clear) {
      canvas.drawCircle(const Offset(45, 37), 15, p);
      canvas.drawLine(const Offset(45, 34), const Offset(45, 43), p);
    }
  }

  @override
  bool shouldRepaint(_WeatherGlyphPainter oldDelegate) =>
      condition != oldDelegate.condition;
}
