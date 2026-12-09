import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../themes/base_camp/base_camp_retro_terminal.dart';

enum SleepScoreGaugeDesign {
  a('SEGMENT BAR', 65),
  c('DIGITAL LEVEL METER', 85),
  e('ANALOG DIAL', 145),
  f('TACTICAL GRID', 76);

  const SleepScoreGaugeDesign(this.label, this.height);

  final String label;
  final double height;
}

class SleepScoreGauge extends StatelessWidget {
  const SleepScoreGauge({
    super.key,
    required this.design,
    required this.score,
    this.palette,
  });

  final SleepScoreGaugeDesign design;
  final int score;
  final BaseCampTerminalPalette? palette;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 320 / design.height,
      child: CustomPaint(
        painter: _SleepScorePainter(
          design,
          score,
          palette,
          Theme.of(context).textTheme.labelSmall,
        ),
      ),
    );
  }
}

class _SleepScorePainter extends CustomPainter {
  const _SleepScorePainter(this.design, this.score, this.palette, this.labels);

  final SleepScoreGaugeDesign design;
  final int score;
  final BaseCampTerminalPalette? palette;
  final TextStyle? labels;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final scale = size.width / 320;
    canvas.scale(scale);
    final paint = Paint();
    switch (design) {
      case SleepScoreGaugeDesign.a:
        for (var i = 0; i < 25; i++) {
          final x = 10 + i * 12.2;
          final segment = RRect.fromLTRBR(
            x,
            10,
            x + 9,
            40,
            const Radius.circular(1),
          );
          canvas.drawRRect(
            segment,
            paint..color = palette?.field ?? const Color(0xff29323c),
          );
          final fraction = ((score - i * 4) / 4).clamp(0.0, 1.0);
          if (fraction == 0) continue;
          canvas.save();
          canvas.clipRect(Rect.fromLTRB(x, 10, x + 9 * fraction, 40));
          canvas.drawRRect(
            segment,
            paint..color = palette?.primaryText ?? const Color(0xff91bcdf),
          );
          canvas.restore();
        }
        for (final value in [0, 25, 50, 75, 100]) {
          _label(canvas, value, Offset(10 + 300 * value / 100, 53));
        }
      case SleepScoreGaugeDesign.c:
        for (var i = 0; i < 40; i++) {
          final x = 10 + i * 7.5;
          final bar = RRect.fromLTRBR(
            x,
            42 - i * .85,
            x + 5,
            57,
            const Radius.circular(1),
          );
          paint.color = (i + .5) * 2.5 <= score
              ? palette?.primaryText ?? const Color(0xff96c1e6)
              : palette?.field ?? const Color(0xff29343e);
          canvas.drawRRect(bar, paint);
        }
        canvas.drawLine(
          const Offset(10, 64),
          const Offset(310, 64),
          paint..color = palette?.auxiliaryText ?? const Color(0xff536778),
        );
        _label(canvas, 0, const Offset(10, 75));
        _label(canvas, 100, const Offset(310, 75));
      case SleepScoreGaugeDesign.e:
        _dial(canvas, paint);
      case SleepScoreGaugeDesign.f:
        for (var i = 0; i < 100; i++) {
          final x = 10 + (i % 25) * 12.1;
          final y = 53 - (i ~/ 25) * 15.0;
          final cell = RRect.fromLTRBR(
            x,
            y,
            x + 9.5,
            y + 11.5,
            const Radius.circular(.6),
          );
          final active = i < score;
          paint
            ..style = PaintingStyle.fill
            ..color = active
                ? palette?.primaryText ?? const Color(0xff8cb8dd)
                : palette?.field ?? const Color(0xff25313c);
          canvas.drawRRect(cell, paint);
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = .5
            ..color = active
                ? palette?.primaryText ?? const Color(0xffa4c9e6)
                : palette?.auxiliaryText ?? const Color(0xff344552);
          canvas.drawRRect(cell, paint);
        }
    }
    canvas.restore();
  }

  void _dial(Canvas canvas, Paint paint) {
    const center = Offset(160, 125);
    final arc = Rect.fromCircle(center: center, radius: 98);
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..color = palette?.field ?? const Color(0xff26333e);
    canvas.drawArc(arc, math.pi, math.pi, false, paint);
    final theta = math.pi * score / 100;
    if (score > 0) {
      canvas.drawArc(
        arc,
        math.pi,
        theta,
        false,
        paint..color = palette?.primaryText ?? const Color(0xff8cb7dc),
      );
    }

    Offset point(double radius, double angle) =>
        center - Offset(radius * math.cos(angle), radius * math.sin(angle));

    paint.color = palette?.auxiliaryText ?? const Color(0xff9bbad6);
    for (var i = 0; i <= 20; i++) {
      final angle = math.pi * i / 20;
      final major = i.isEven;
      canvas.drawLine(
        point(major ? 70 : 76, angle),
        point(82, angle),
        paint..strokeWidth = major ? 1.5 : 1,
      );
    }
    for (final value in [0, 25, 50, 75, 100]) {
      _label(canvas, value, point(59, math.pi * value / 100));
    }
    canvas.drawLine(
      center,
      point(84, theta),
      paint
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..color = palette?.primaryText ?? const Color(0xffd4e9ff),
    );
    canvas.drawCircle(
      center,
      6,
      paint
        ..style = PaintingStyle.fill
        ..color = palette?.auxiliaryText ?? const Color(0xff9bbad6),
    );
  }

  void _label(Canvas canvas, int value, Offset center) {
    final paragraph = TextPainter(
      text: TextSpan(
        text: '$value',
        style: (labels ?? const TextStyle()).copyWith(
          color: palette?.primaryText ?? const Color(0xffa4c9e6),
          fontSize: 10,
          letterSpacing: 0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final left = (center.dx - paragraph.width / 2).clamp(
      0.0,
      320 - paragraph.width,
    );
    paragraph.paint(canvas, Offset(left, center.dy - paragraph.height / 2));
    paragraph.dispose();
  }

  @override
  bool shouldRepaint(covariant _SleepScorePainter oldDelegate) =>
      design != oldDelegate.design ||
      score != oldDelegate.score ||
      palette?.negative != oldDelegate.palette?.negative ||
      labels != oldDelegate.labels;
}
