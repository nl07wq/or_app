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

/// A folded paper action used on the clipboard.
class ActivityPaperNote extends StatefulWidget {
  const ActivityPaperNote({
    super.key,
    required this.label,
    required this.caption,
    required this.color,
    required this.onPressed,
    this.description,
    this.external = false,
  });

  final String label;
  final String caption;
  final String? description;
  final bool external;
  final Color color;
  final VoidCallback? onPressed;

  @override
  State<ActivityPaperNote> createState() => _ActivityPaperNoteState();
}

class _ActivityPaperNoteState extends State<ActivityPaperNote> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final pressed = enabled && _pressed;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      transform: Matrix4.translationValues(0, pressed ? 2 : 0, 0),
      constraints: const BoxConstraints(minHeight: 44, minWidth: 100),
      decoration: BoxDecoration(
        color: enabled ? widget.color : widget.color.withValues(alpha: .65),
        borderRadius: BorderRadius.circular(3),
        boxShadow: [
          if (!pressed)
            const BoxShadow(
              color: Color(0x440e170e),
              offset: Offset(0, 2),
              blurRadius: 3,
            ),
        ],
      ),
      child: CustomPaint(
        foregroundPainter: const _NoteFoldPainter(),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(3),
            onHighlightChanged: (value) {
              if (mounted) setState(() => _pressed = value);
            },
            onTap: widget.onPressed,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 3, 10, 4),
              child: Row(
                mainAxisSize: widget.external
                    ? MainAxisSize.min
                    : MainAxisSize.max,
                children: [
                  if (widget.external)
                    _NoteText(widget: widget)
                  else
                    Expanded(child: _NoteText(widget: widget)),
                  const SizedBox(width: 6),
                  ActivityNoteArrow(external: widget.external),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ActivityNoteArrow extends StatelessWidget {
  const ActivityNoteArrow({super.key, required this.external});
  final bool external;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size(19, 19),
      painter: _NoteArrowPainter(external),
    ),
  );
}

class _NoteArrowPainter extends CustomPainter {
  const _NoteArrowPainter(this.external);
  final bool external;
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = ActivityClipboard.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = external
        ? (Path()
            ..moveTo(5, 14)
            ..lineTo(14, 5)
            ..moveTo(7, 5)
            ..lineTo(14, 5)
            ..lineTo(14, 12))
        : (Path()
            ..moveTo(3, 9.5)
            ..lineTo(15, 9.5)
            ..moveTo(10, 4)
            ..lineTo(15, 9.5)
            ..lineTo(10, 15));
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _NoteArrowPainter oldDelegate) =>
      oldDelegate.external != external;
}

class _NoteText extends StatelessWidget {
  const _NoteText({required this.widget});
  final ActivityPaperNote widget;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        widget.caption,
        style: const TextStyle(
          color: ActivityClipboard.ink,
          fontSize: 10,
          height: 1.1,
        ),
      ),
      Text(
        widget.label,
        style: const TextStyle(
          color: ActivityClipboard.ink,
          fontSize: 16,
          height: 1.15,
          fontWeight: FontWeight.w700,
        ),
      ),
      if (widget.description != null)
        Text(
          widget.description!,
          style: const TextStyle(
            color: ActivityClipboard.ink,
            fontSize: 11,
            height: 1.2,
          ),
        ),
    ],
  );
}

class _NoteFoldPainter extends CustomPainter {
  const _NoteFoldPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final fold = Path()
      ..moveTo(size.width - 6, size.height)
      ..lineTo(size.width - 6, size.height - 6)
      ..lineTo(size.width, size.height - 6)
      ..close();
    canvas.drawPath(fold, Paint()..color = const Color(0x66715e3e));
  }

  @override
  bool shouldRepaint(covariant _NoteFoldPainter oldDelegate) => false;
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
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        paper.shift(const Offset(1, 2)),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0x550e170e),
    );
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
    final grain = Paint()..strokeWidth = .55;
    for (var i = 0; i < paper.width * paper.height / 55; i++) {
      final x = paper.left + random.nextDouble() * paper.width;
      final y = paper.top + random.nextDouble() * paper.height;
      grain.color = const Color(
        0xff75633e,
      ).withValues(alpha: .025 + random.nextDouble() * .055);
      if (random.nextBool()) {
        canvas.drawCircle(Offset(x, y), .35 + random.nextDouble() * .4, grain);
      } else {
        canvas.drawLine(
          Offset(x, y),
          Offset(x + 1 + random.nextDouble() * 2, y + random.nextDouble() - .5),
          grain,
        );
      }
    }
    canvas.restore();
    final fold = Path()
      ..moveTo(paper.right - 13, paper.top)
      ..lineTo(paper.right, paper.top + 15)
      ..lineTo(paper.right - 13, paper.top + 15)
      ..close();
    canvas.drawPath(fold, Paint()..color = const Color(0xffc2b691));
    final clip = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, 12),
        width: 104,
        height: 25,
      ),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      clip.shift(const Offset(0, 3)),
      Paint()
        ..color = const Color(0x77070b08)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    final metal = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xffe1e1d5),
          Color(0xffaab2a6),
          Color(0xff7d897e),
          Color(0xff303c35),
        ],
      ).createShader(clip.outerRect);
    canvas.drawRRect(clip, metal);
    canvas.drawRRect(
      clip,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xff363e38),
    );
    final clipRect = clip.outerRect;
    final highlight = Paint()
      ..color = const Color(0xffe1e1d5)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(clipRect.left + 4, clipRect.top + 2),
      Offset(clipRect.right - 5, clipRect.top + 2),
      highlight,
    );
    canvas.drawLine(
      Offset(clipRect.left + 2, clipRect.top + 5),
      Offset(clipRect.left + 2, clipRect.bottom - 5),
      highlight,
    );
    canvas.drawLine(
      Offset(clipRect.right - 2, clipRect.top + 5),
      Offset(clipRect.right - 2, clipRect.bottom - 4),
      Paint()
        ..color = const Color(0xff465349)
        ..strokeWidth = 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          clipRect.left + 3,
          clipRect.bottom - 4,
          clipRect.right - 3,
          clipRect.bottom - 1,
        ),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xff303c35),
    );
    final recess = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, 12),
        width: 42,
        height: 10,
      ),
      const Radius.circular(3),
    );
    canvas.drawRRect(recess, Paint()..color = const Color(0xff3e4a40));
    canvas.drawRRect(
      recess,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = const Color(0xffaab2a6),
    );
    canvas.drawLine(
      Offset(size.width / 2 - 15, 14),
      Offset(size.width / 2 + 15, 14),
      Paint()
        ..color = const Color(0xff7d897e)
        ..strokeWidth = .8,
    );
    canvas.drawLine(
      Offset(size.width / 2 - 17, 8),
      Offset(size.width / 2 + 17, 8),
      highlight,
    );
    for (final dx in [-42.0, 42.0]) {
      final center = Offset(size.width / 2 + dx, 12);
      canvas.drawCircle(center, 3.2, highlight);
      canvas.drawCircle(center, 2.2, Paint()..color = const Color(0xff363e38));
      canvas.drawLine(
        center - const Offset(1.4, 0),
        center + const Offset(1.4, 0),
        highlight,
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
