import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A field clipboard with a padded paper surface. Decoration never handles input.
class ActivityClipboard extends StatelessWidget {
  const ActivityClipboard({
    super.key,
    required this.child,
    this.leadingSpace = 0,
    this.trailingSpace = 0,
    this.topPadding = 32,
  });
  final Widget child;
  final double leadingSpace;
  final double trailingSpace;
  final double topPadding;

  static const ink = Color(0xff25392e);
  static const green = Color(0xff314d39);

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _ClipboardPainter(),
    child: Padding(
      padding: EdgeInsets.fromLTRB(27, topPadding, 27, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (leadingSpace > 0) SizedBox(height: leadingSpace),
          DefaultTextStyle.merge(
            style: const TextStyle(color: ink),
            child: child,
          ),
          if (trailingSpace > 0) SizedBox(height: trailingSpace),
        ],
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
    this.completed = false,
  });

  final String label;
  final String caption;
  final String? description;
  final bool external;
  final bool completed;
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
    final noteColor = widget.completed
        ? widget.color
        : enabled
        ? widget.color
        : widget.color.withValues(alpha: .65);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, pressed ? 2 : 0, 0),
      constraints: BoxConstraints(minHeight: widget.external ? 62 : 80),
      decoration: BoxDecoration(
        color: noteColor,
        borderRadius: BorderRadius.circular(3),
        boxShadow: [
          if (!pressed)
            const BoxShadow(
              color: Color(0x550e170e),
              offset: Offset(1, 5),
              blurRadius: 6,
            ),
        ],
      ),
      child: CustomPaint(
        foregroundPainter: _NoteFoldPainter(noteColor),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(3),
            onHighlightChanged: (value) {
              if (mounted) setState(() => _pressed = value);
            },
            onTap: widget.onPressed,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
              child: Row(
                mainAxisSize: MainAxisSize.max,
                children: [
                  Expanded(child: _NoteText(widget: widget)),
                  if (!widget.external && widget.completed) ...[
                    const SizedBox(width: 6),
                    const ActivityNoteCheck(),
                  ] else if (!widget.external) ...[
                    const SizedBox(width: 6),
                    const ActivityNoteArrow(external: false),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ActivityNoteCheck extends StatelessWidget {
  const ActivityNoteCheck({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: const Size(19, 19), painter: _NoteCheckPainter()),
  );
}

class _NoteCheckPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(3, size.height * .53)
        ..lineTo(size.width * .42, size.height - 4)
        ..lineTo(size.width - 3, 4),
      Paint()
        ..color = ActivityClipboard.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _NoteCheckPainter oldDelegate) => false;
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
            ..moveTo(7, 4)
            ..lineTo(12, 9.5)
            ..lineTo(7, 15));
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
          fontSize: 9,
          height: 1.1,
        ),
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              widget.label,
              style: TextStyle(
                color: ActivityClipboard.ink,
                fontFamily: 'MPlus1Code',
                fontSize: widget.external ? 15 : 18,
                height: 1.15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (widget.external) ...[
            const SizedBox(width: 5),
            const ActivityNoteArrow(external: true),
          ],
        ],
      ),
      if (widget.description != null)
        Text(
          widget.description!,
          style: const TextStyle(
            color: ActivityClipboard.ink,
            fontSize: 9,
            height: 1.2,
          ),
        ),
    ],
  );
}

class _NoteFoldPainter extends CustomPainter {
  const _NoteFoldPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(23);
    final grain = Paint()..color = const Color(0x1475633e);
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3)),
    );
    for (var i = 0; i < size.width * size.height / 70; i++) {
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        ),
        .3 + random.nextDouble() * .35,
        grain,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(.6),
        const Radius.circular(3),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xff879378)
        ..strokeWidth = 1,
    );
    final fold = Path()
      ..moveTo(size.width - 12, size.height)
      ..lineTo(size.width - 12, size.height - 12)
      ..lineTo(size.width, size.height - 12)
      ..close();
    canvas.drawPath(fold, Paint()..color = const Color(0x66715e3e));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _NoteFoldPainter oldDelegate) =>
      color != oldDelegate.color;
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
    final boardPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xff423122), Color(0xff765a3c), Color(0xff493525)],
      ).createShader(bounds);
    canvas.drawRRect(board, boardPaint);
    final random = math.Random(41);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7;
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
    final paperPaint = Paint()
      ..style = PaintingStyle.fill
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xffe9dfc1), Color(0xffdfd3b0), Color(0xffd0c3a0)],
      ).createShader(paper);
    canvas.drawRRect(
      RRect.fromRectAndRadius(paper, const Radius.circular(3)),
      paperPaint,
    );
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
        width: 112,
        height: 29,
      ),
      const Radius.circular(5),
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
          Color(0xff566359),
          Color(0xff303c35),
        ],
        stops: [0, .13, .49, .78, 1],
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
    canvas.drawRRect(
      recess.inflate(1.8),
      Paint()..color = const Color(0xff303c35),
    );
    canvas.drawRRect(
      recess.inflate(1),
      Paint()..color = const Color(0xffaab2a6),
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
    for (final dx in [-44.0, 44.0]) {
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
