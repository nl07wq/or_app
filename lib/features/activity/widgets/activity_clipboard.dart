import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A field clipboard with a padded paper surface. Decoration never handles input.
class ActivityClipboard extends StatelessWidget {
  const ActivityClipboard({super.key, required this.child, this.minHeight = 0});
  final Widget child;
  final double minHeight;

  static const ink = Color(0xff25392e);
  static const green = Color(0xff314d39);

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _ClipboardPainter(),
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 32, 28, 20),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: ink),
          child: child,
        ),
      ),
    ),
  );
}

class _ClipboardPainter extends CustomPainter {
  const _ClipboardPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        bounds.shift(const Offset(0, 5)),
        const Radius.circular(11),
      ),
      Paint()..color = const Color(0x8a070b08),
    );
    final board = RRect.fromRectAndRadius(bounds, const Radius.circular(10));
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [
          Color(0xff4b3926),
          Color(0xff6b5234),
          Color(0xff755a37),
          Color(0xff60482e),
          Color(0xff3e3022),
        ],
      ).createShader(bounds);
    canvas.drawRRect(board, paint);
    paint.shader = null;
    canvas.save();
    canvas.clipRRect(board);
    final random = math.Random(41);
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7;
    for (double y = 3; y < size.height; y += 19) {
      for (double x = -35; x < size.width; x += 140) {
        paint.color = const Color(0xffbd9c5c).withValues(alpha: .16);
        canvas.drawPath(
          Path()
            ..moveTo(x, y)
            ..cubicTo(x + 36, y - 5, x + 90, y + 6, x + 140, y),
          paint,
        );
      }
    }
    canvas.restore();
    paint
      ..color = const Color(0xffa78a56)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRRect(board.deflate(1.5), paint);
    paint
      ..color = const Color(0xff78613e)
      ..strokeWidth = 1;
    canvas.drawRRect(board.deflate(5), paint);
    paint.color = const Color(0x7ac19e64);
    canvas.drawLine(const Offset(12, 4), Offset(size.width - 12, 4), paint);
    canvas.drawLine(
      Offset(12, size.height - 4),
      Offset(size.width - 12, size.height - 4),
      paint,
    );
    paint.style = PaintingStyle.fill;
    final paper = Rect.fromLTRB(11, 12, size.width - 11, size.height - 12);
    for (final (offset, color) in [
      (const Offset(7, 5), const Color(0xffa79a77)),
      (const Offset(4, 3), const Color(0xffc2b691)),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(paper.shift(offset), const Radius.circular(3)),
        Paint()..color = color,
      );
    }
    paint.shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xffe7dfc2), Color(0xffe1d8b9), Color(0xffd6caa8)],
    ).createShader(paper);
    canvas.drawRRect(
      RRect.fromRectAndRadius(paper, const Radius.circular(3)),
      paint,
    );
    paint.shader = null;
    canvas.save();
    canvas.clipRect(paper);
    paint.color = const Color(0xff75633e).withValues(alpha: .08);
    for (var i = 0; i < size.height * 1.5; i++) {
      final x = paper.left + random.nextDouble() * paper.width;
      final y = paper.top + random.nextDouble() * paper.height;
      canvas.drawLine(Offset(x, y), Offset(x + 2, y + .4), paint);
    }
    canvas.restore();
    final fold = Path()
      ..moveTo(paper.right - 13, paper.top)
      ..lineTo(paper.right, paper.top + 15)
      ..lineTo(paper.right - 13, paper.top + 15)
      ..close();
    canvas.drawPath(fold, Paint()..color = const Color(0xffc2b691));
    for (final point in [
      const Offset(6, 7),
      Offset(size.width - 6, 7),
      Offset(6, size.height - 7),
      Offset(size.width - 6, size.height - 7),
    ]) {
      canvas.drawCircle(point, 3.4, Paint()..color = const Color(0xffbd9c5c));
      canvas.drawCircle(point, 2.4, Paint()..color = const Color(0xff35291d));
      canvas.drawLine(
        point - const Offset(1.6, 0),
        point + const Offset(1.6, 0),
        Paint()
          ..color = const Color(0xffa78a56)
          ..strokeWidth = .8,
      );
    }
    final clip = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, 12),
        width: 104,
        height: 25,
      ),
      const Radius.circular(4),
    );
    paint.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xffbcc2b6),
        Color(0xff888f84),
        Color(0xff656e65),
        Color(0xff363e38),
      ],
    ).createShader(clip.outerRect);
    canvas.drawRRect(clip, paint);
    paint.shader = null;
    canvas.drawRRect(
      clip,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xff363e38),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width / 2, 12),
          width: 48,
          height: 10,
        ),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xff656e65),
    );
    for (final dx in [-42.0, 42.0]) {
      canvas.drawCircle(
        Offset(size.width / 2 + dx, 12),
        2.5,
        Paint()..color = const Color(0xff363e38),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ClipboardPainter oldDelegate) => false;
}

class ActivityDigestiveValues extends StatelessWidget {
  const ActivityDigestiveValues({
    super.key,
    required this.amount,
    required this.shape,
    required this.relief,
  });
  final String amount, shape, relief;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (index, pair) in [
        ('AMOUNT', amount),
        ('SHAPE', shape),
        ('RELIEF', relief),
      ].indexed) ...[
        if (index > 0) const SizedBox(width: 4),
        Expanded(
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xffe1dfc5),
              border: Border.all(color: const Color(0xff879378)),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  pair.$1,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 10,
                    color: ActivityClipboard.ink,
                  ),
                ),
                Text(
                  pair.$2,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: ActivityClipboard.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );
}
