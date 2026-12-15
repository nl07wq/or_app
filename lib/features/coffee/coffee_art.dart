import 'dart:math' as math;
import 'package:flutter/material.dart';

class CoffeeArt extends CustomPainter {
  const CoffeeArt({this.bag});
  final Color? bag;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48, size.height / (bag == null ? 48 : 64));
    if (bag == null) {
      _bean(canvas, const Offset(24, 24), 1);
    } else {
      final silhouette = Path()
        ..moveTo(10, 3)
        ..lineTo(38, 3)
        ..lineTo(38, 15)
        ..lineTo(43, 58)
        ..quadraticBezierTo(43, 62, 38, 62)
        ..lineTo(10, 62)
        ..quadraticBezierTo(5, 62, 5, 58)
        ..lineTo(10, 15)
        ..close();
      canvas.save();
      canvas.clipPath(silhouette);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 48, 64),
        Paint()..color = const Color(0xffb59a75),
      );
      canvas.drawRect(
        const Rect.fromLTWH(0, 29, 48, 35),
        Paint()..color = bag!,
      );
      canvas.drawLine(
        const Offset(8, 10),
        const Offset(40, 10),
        Paint()..color = const Color(0xff7a6148),
      );
      for (final x in [10.0, 38.0]) {
        canvas.drawLine(
          Offset(x, 15),
          Offset(x + (x < 24 ? 2 : -2), 59),
          Paint()..color = const Color(0x55705039),
        );
      }
      _bean(canvas, const Offset(24, 44), .48);
      canvas.restore();
      canvas.drawPath(
        silhouette,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.25
          ..color = const Color(0xff60432f),
      );
    }
    canvas.restore();
  }

  void _bean(Canvas canvas, Offset center, double scale) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-25 * math.pi / 180);
    canvas.scale(scale);
    canvas.drawOval(
      const Rect.fromLTWH(-15, -21, 30, 42),
      Paint()..color = const Color(0xffd3af85),
    );
    canvas.drawPath(
      Path()
        ..moveTo(1, -18)
        ..cubicTo(-12, -7, 10, 2, -1, 18),
      Paint()
        ..color = const Color(0xff583b2a)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(CoffeeArt oldDelegate) => oldDelegate.bag != bag;
}
