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

class HandDripStationArt extends CustomPainter {
  const HandDripStationArt();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 340, size.height / 166);
    canvas.save();
    canvas.translate(
      (size.width - 340 * scale) / 2,
      (size.height - 166 * scale) / 2,
    );
    canvas.scale(scale);
    final frame = _rounded(1, 1, 338, 164, 9);
    canvas.drawRRect(
      frame,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff473226), Color(0xff2b1d16)],
        ).createShader(frame.outerRect),
    );
    canvas.drawRRect(frame, _stroke(0xff987352));
    for (final y in [29.0, 138.0]) {
      canvas.drawLine(Offset(13, y), Offset(327, y), _stroke(0xff75553d));
    }
    _caption(canvas, 'HAND DRIP STATION', 20, 10, 0xffc7a580);
    _caption(canvas, 'COFFEE BREWING EQUIPMENT', 158, 7.5, 0xffb79876);
    canvas.drawRRect(_rounded(14, 137, 312, 11, 2), _ink(0xff946b48));
    canvas.drawLine(
      const Offset(14, 137),
      const Offset(326, 137),
      _stroke(0xffc39c72, 2),
    );

    canvas.drawOval(
      Rect.fromCenter(center: Offset(51, 136), width: 64, height: 8),
      _ink(0xff1a110d),
    );
    final bag = Path()
      ..moveTo(32, 43)
      ..lineTo(69, 43)
      ..lineTo(67, 60)
      ..lineTo(77, 133)
      ..quadraticBezierTo(50, 139, 24, 133)
      ..lineTo(34, 60)
      ..close();
    canvas.drawPath(bag, _ink(0xffb59a75));
    canvas.drawPath(
      Path()
        ..moveTo(30, 76)
        ..lineTo(71, 76)
        ..lineTo(77, 133)
        ..quadraticBezierTo(50, 139, 24, 133)
        ..close(),
      _ink(0xff795039),
    );
    canvas.drawPath(bag, _stroke(0xff9c7a56));
    canvas.drawLine(
      const Offset(32, 50),
      const Offset(69, 50),
      _stroke(0xff846c50),
    );
    _tiltedBean(
      canvas,
      const Offset(50, 102),
      10,
      15,
      0xffd3af85,
      0xff583b2a,
      2,
      Path()
        ..moveTo(-6, -13)
        ..quadraticBezierTo(-9, -3, 1, 2)
        ..quadraticBezierTo(11, 7, 5, 14),
    );

    canvas.drawPath(
      Path()
        ..moveTo(89, 98)
        ..quadraticBezierTo(75, 92, 77, 72)
        ..lineTo(65, 63),
      _stroke(0xffae8b65, 6),
    );
    canvas.drawPath(
      Path()
        ..moveTo(139, 80)
        ..quadraticBezierTo(160, 73, 159, 94)
        ..quadraticBezierTo(159, 111, 145, 112),
      _stroke(0xff826247, 7),
    );
    final kettle = Path()
      ..moveTo(105, 67)
      ..quadraticBezierTo(92, 69, 89, 92)
      ..lineTo(84, 120)
      ..quadraticBezierTo(84, 130, 98, 132)
      ..lineTo(132, 132)
      ..quadraticBezierTo(146, 130, 146, 117)
      ..lineTo(140, 81)
      ..quadraticBezierTo(137, 67, 125, 67)
      ..close();
    _metal(canvas, kettle);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(116, 67), width: 38, height: 10),
      _ink(0xffb99b78),
    );
    canvas.drawRRect(_rounded(110, 56, 12, 8, 3), _ink(0xff58402d));

    canvas.drawPath(
      Path()
        ..moveTo(166, 36)
        ..lineTo(232, 36)
        ..lineTo(216, 77)
        ..lineTo(182, 77)
        ..close(),
      _ink(0xffa67b53),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(199, 36), width: 66, height: 14),
      _ink(0xff39251a),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(199, 36), width: 54, height: 8),
      _ink(0xffc4a37d),
    );
    for (var i = 0; i < 5; i++) {
      canvas.drawLine(
        Offset(172 + 13.0 * i, 43),
        Offset(185 + 7.0 * i, 75),
        _stroke(0xff775035),
      );
    }
    canvas.drawRRect(_rounded(175, 77, 48, 5, 2), _ink(0xffbe9b75));
    final server = Path()
      ..moveTo(184, 82)
      ..lineTo(169, 119)
      ..quadraticBezierTo(169, 130, 183, 131)
      ..lineTo(216, 131)
      ..quadraticBezierTo(230, 130, 230, 119)
      ..lineTo(215, 82)
      ..close();
    canvas.drawPath(server, _ink(0x29c2b29a));
    canvas.drawPath(
      Path()
        ..moveTo(174, 110)
        ..quadraticBezierTo(199, 105, 225, 110)
        ..lineTo(230, 119)
        ..quadraticBezierTo(230, 130, 216, 131)
        ..lineTo(183, 131)
        ..quadraticBezierTo(169, 130, 169, 119)
        ..close(),
      _ink(0xff704329),
    );
    canvas.drawPath(server, _stroke(0xffae8b65));
    canvas.drawPath(
      Path()
        ..moveTo(223, 91)
        ..quadraticBezierTo(245, 87, 245, 105)
        ..quadraticBezierTo(244, 120, 230, 117),
      _stroke(0xffae8b65, 4),
    );
    for (final (x, y) in [(178.0, 99.0), (175.0, 108.0), (172.0, 118.0)]) {
      canvas.drawLine(Offset(x, y), Offset(x + 7, y), _stroke(0xffc2a584));
    }
    canvas.drawRRect(_rounded(163, 131, 73, 9, 2), _ink(0xff655345));
    canvas.drawRRect(_rounded(185, 133, 29, 5, 1), _ink(0xffd9bf98));

    _metal(
      canvas,
      Path()
        ..moveTo(270, 73)
        ..lineTo(301, 73)
        ..lineTo(297, 135)
        ..lineTo(274, 135)
        ..close(),
    );
    canvas.drawRRect(_rounded(267, 68, 37, 8, 3), _ink(0xffba9873));
    canvas.drawPath(
      Path()
        ..moveTo(285, 68)
        ..lineTo(285, 53)
        ..lineTo(314, 53),
      _stroke(0xffae8b65, 3),
    );
    canvas.drawRRect(_rounded(310, 48, 9, 10, 4), _ink(0xff79553c));
    canvas.drawRRect(_rounded(272, 82, 27, 7, 1), _ink(0xff50392a));
    canvas.restore();
  }

  @override
  bool shouldRepaint(HandDripStationArt oldDelegate) => false;
}

class CoffeeShelfBagArt extends CustomPainter {
  const CoffeeShelfBagArt(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 78, size.height / 125);
    canvas.save();
    canvas.translate(
      (size.width - 78 * scale) / 2,
      (size.height - 125 * scale) / 2,
    );
    canvas.scale(scale);
    final bag = Path()
      ..moveTo(14, 15)
      ..lineTo(64, 15)
      ..lineTo(62, 29)
      ..lineTo(73, 119)
      ..quadraticBezierTo(39, 125, 5, 119)
      ..lineTo(16, 29)
      ..close();
    canvas.drawPath(bag, _ink(0xffb59a75));
    canvas.drawPath(
      Path()
        ..moveTo(12, 53)
        ..lineTo(66, 53)
        ..lineTo(73, 119)
        ..quadraticBezierTo(39, 125, 5, 119)
        ..close(),
      Paint()..color = color,
    );
    canvas.drawPath(bag, _stroke(0xff8c7053));
    canvas.drawLine(
      const Offset(15, 24),
      const Offset(63, 24),
      _stroke(0xff8c7053),
    );
    _tiltedBean(
      canvas,
      const Offset(39, 85),
      12,
      18,
      0xffd5b18a,
      0xff64432d,
      2.5,
      Path()
        ..moveTo(-6, -15)
        ..quadraticBezierTo(-10, -5, 1, 1)
        ..quadraticBezierTo(12, 7, 6, 16),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(CoffeeShelfBagArt oldDelegate) =>
      oldDelegate.color != color;
}

class CoffeeStationDialArt extends CustomPainter {
  const CoffeeStationDialArt();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    const center = Offset(50, 50);
    canvas.drawCircle(center, 46, _ink(0xff6e4a33));
    canvas.drawCircle(center, 46, _stroke(0xffa58060, 1.5));
    canvas.drawCircle(center, 40, _ink(0xff160f0b));
    canvas.drawCircle(center, 40, _stroke(0xff37251b, 2));
    for (var i = 0; i < 48; i++) {
      final angle = i * math.pi / 24;
      final ray = Offset(math.cos(angle), math.sin(angle));
      final major = i % 4 == 0;
      canvas.drawLine(
        center + ray * (major ? 32 : 35),
        center + ray * 38,
        _stroke(major ? 0xffb9946c : 0xff6f523a),
      );
    }
    canvas.drawCircle(center, 29, _stroke(0xffc8a071, 2.5));
    canvas.restore();
  }

  @override
  bool shouldRepaint(CoffeeStationDialArt oldDelegate) => false;
}

Paint _ink(int color) => Paint()..color = Color(color);
Paint _stroke(int color, [double width = 1]) => Paint()
  ..color = Color(color)
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round;
RRect _rounded(double x, double y, double w, double h, double r) =>
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

void _metal(Canvas canvas, Path path) {
  canvas.drawPath(
    path,
    Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xff725d49), Color(0xffc2a481), Color(0xff70523c)],
      ).createShader(path.getBounds()),
  );
  canvas.drawPath(path, _stroke(0xffae8b65, 1.3));
}

void _tiltedBean(
  Canvas canvas,
  Offset center,
  double rx,
  double ry,
  int color,
  int ink,
  double width,
  Path crease,
) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.rotate(-25 * math.pi / 180);
  canvas.drawOval(
    Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2),
    _ink(color),
  );
  canvas.drawPath(crease, _stroke(ink, width));
  canvas.restore();
}

void _caption(
  Canvas canvas,
  String value,
  double baseline,
  double size,
  int color,
) {
  final painter = TextPainter(
    text: TextSpan(
      text: value,
      style: TextStyle(
        fontFamily: 'IBMPlexMono',
        fontFamilyFallback: const ['MPlus1Code'],
        fontSize: size,
        letterSpacing: 2,
        color: Color(color),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(
    canvas,
    Offset(
      170 - painter.width / 2,
      baseline -
          painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
    ),
  );
  painter.dispose();
}
