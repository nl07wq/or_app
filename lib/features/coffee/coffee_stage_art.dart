import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'coffee_model.dart';

/// Bounded, stage-aware brewing illustration.  The authoritative clock and
/// recipe remain in CoffeeController; this painter only renders guidance.
class CoffeeStageArt extends StatefulWidget {
  const CoffeeStageArt({
    super.key,
    required this.brew,
    required this.elapsedMs,
    required this.paused,
    this.active = true,
    this.reducedMotion = false,
    this.equipmentOnly = false,
  });
  final CoffeeBrew brew;
  final int elapsedMs;
  final bool paused;
  final bool active;
  final bool reducedMotion;
  final bool equipmentOnly;

  @override
  State<CoffeeStageArt> createState() => _CoffeeStageArtState();
}

class _CoffeeStageArtState extends State<CoffeeStageArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 9600),
  );

  @override
  void initState() {
    super.initState();
    if (!widget.reducedMotion && !widget.paused && widget.active) {
      _motion.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant CoffeeStageArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reducedMotion || widget.paused || !widget.active) {
      _motion.stop();
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _motion,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) => SizedBox(
          height: widget.equipmentOnly
              ? 86
              : math.min(290.0, constraints.maxWidth),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _CoffeeStagePainter(
                  brew: widget.brew,
                  elapsedMs: widget.elapsedMs,
                  motionMs: (_motion.value * 9600).round(),
                  reducedMotion: widget.reducedMotion,
                  equipmentOnly: widget.equipmentOnly,
                ),
              ),
              if (!widget.equipmentOnly)
                _dialLabels(
                  widget.brew,
                  widget.elapsedMs,
                  constraints.maxWidth,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

String _stageDisplayName(CoffeeBrew brew, String name) {
  if (!const {
    'example-hot',
    'example-ice',
    'example-hot-v11',
    'example-ice-v11',
  }.contains(brew.recipe.id)) {
    return name;
  }
  return switch (name) {
    'BLOOM' => '蒸らし',
    'FIRST POUR' => '第1投',
    'SECOND POUR' => '第2投',
    'FINAL POUR' => '最終投',
    'DRAW DOWN' => '落ち切り',
    'WAIT · DRAW DOWN' => '落ち切り待機',
    'TARGET REACHED' => '目標到達',
    _ => name,
  };
}

Widget _dialLabels(CoffeeBrew brew, int elapsedMs, double width) {
  final scale = math.min(width / 290, 1.0);
  final seconds = elapsedMs / 1000;
  final stage = brew.stage(seconds.floor());
  return Center(
    child: SizedBox(
      width: 205 * scale,
      height: 180 * scale,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 195 * scale,
              child: Text(
                '${_stageDisplayName(brew, stage.name)} · ${stage.index} / ${brew.recipe.stages.length + 1}',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16 * scale,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xfff2dfc5),
                ),
              ),
            ),
            Text(
              coffeeTime(math.max(0, (stage.end - seconds).ceil())),
              style: TextStyle(
                fontFamily: 'IBMPlexMono',
                fontFamilyFallback: const ['MPlus1Code'],
                fontSize: 64 * scale,
                height: 1,
                fontWeight: FontWeight.bold,
                color: const Color(0xffffd49b),
              ),
            ),
            Text(
              'ステージ残り時間',
              style: TextStyle(
                fontSize: 11 * scale,
                color: const Color(0xffc5a586),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '${coffeeTime(seconds.floor())} / ${coffeeTime(brew.recipe.finish)}',
              style: TextStyle(
                fontFamily: 'IBMPlexMono',
                fontFamilyFallback: const ['MPlus1Code'],
                fontSize: 16 * scale,
                color: const Color(0xffc5a586),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CoffeeStagePainter extends CustomPainter {
  _CoffeeStagePainter({
    required this.brew,
    required this.elapsedMs,
    required this.motionMs,
    required this.reducedMotion,
    required this.equipmentOnly,
  });
  final CoffeeBrew brew;
  final int elapsedMs;
  final int motionMs;
  final bool reducedMotion;
  final bool equipmentOnly;

  static const _bg = Color(0xff211713);
  static const _dial = Color(0xff160f0b);
  static const _gold = Color(0xffffd49b);
  static const _inactive = Color(0xff503727);
  static const _primary = Color(0xfff2dfc5);
  static const _secondary = Color(0xffc5a586);

  @override
  void paint(Canvas canvas, Size size) {
    if (equipmentOnly) {
      final seconds = elapsedMs / 1000;
      final stage = brew.stage(seconds.floor());
      canvas.save();
      canvas.clipRect(Offset.zero & size);
      final scale = math.min(size.width / 174, size.height / 180);
      canvas.translate((size.width - 174 * scale) / 2, 0);
      canvas.scale(scale);
      canvas.translate(-96, -36);
      _equipment(canvas, stage, seconds);
      canvas.restore();
      return;
    }
    final scale = math.min(size.width / 290, size.height / 290);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate((size.width - 290 * scale) / 2, 0);
    canvas.scale(scale);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 290, 290), Paint()..color = _bg);
    final seconds = elapsedMs / 1000;
    final stage = brew.stage(seconds.floor());
    final duration = math.max(1, stage.end - stage.start);
    final stageElapsed = (seconds - stage.start).clamp(0, duration);
    final progress = stageElapsed / duration;
    final warning = (stage.end - seconds).clamp(0, 3);
    final pulse = reducedMotion || warning <= 0
        ? 1.0
        : .65 + .35 * math.cos(2 * math.pi * ((3 - warning) / 1));
    _dialPaint(canvas, progress, pulse, stage, seconds);
    canvas.restore();
  }

  void _dialPaint(
    Canvas canvas,
    double progress,
    double pulse,
    ({String name, int start, int end, int index, int add, int scale}) stage,
    double seconds,
  ) {
    const center = Offset(145, 145);
    canvas.drawCircle(center, 137, Paint()..color = _dial);
    canvas.drawCircle(
      center,
      137,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..color = const Color(0xffa58060),
    );
    for (var i = 0; i < 60; i++) {
      final angle = -math.pi / 2 + i * 2 * math.pi / 60;
      final major = i % 5 == 0;
      final inner = major ? 120.0 : 126.0;
      final active = i / 60 <= progress;
      final paint = Paint()
        ..color = active ? _gold.withValues(alpha: pulse) : _inactive
        ..strokeWidth = major ? 2.5 : 1.3
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        center + Offset(math.cos(angle), math.sin(angle)) * inner,
        center + Offset(math.cos(angle), math.sin(angle)) * 130,
        paint,
      );
    }
    canvas.drawCircle(
      center,
      115,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _inactive,
    );
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xffd7b28d).withValues(alpha: pulse);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 115),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      arc,
    );
  }

  void _equipment(
    Canvas canvas,
    ({String name, int start, int end, int index, int add, int scale}) stage,
    double seconds,
  ) {
    final bloom = stage.add > 0 && stage.index == 1;
    final pouring = stage.add > 0;
    final bloomWaiting = bloom && seconds - stage.start >= 10;
    final draw = !pouring;
    final origin = const Offset(110, 57);
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    if (pouring && !bloomWaiting && !draw) {
      canvas.save();
      canvas.translate(37, 35);
      canvas.rotate(-16 * math.pi / 180);
      canvas.translate(-37, -35);
      final metal = const Color(0xffdec5a4);
      void stroke(Path path, Color color, double width) {
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }

      stroke(
        Path()
          ..moveTo(12, 15)
          ..quadraticBezierTo(-9, 15, -8, 36)
          ..quadraticBezierTo(-6, 50, 12, 45),
        _secondary,
        4,
      );
      final body = Path()
        ..moveTo(12, 13)
        ..lineTo(54, 13)
        ..lineTo(59, 46)
        ..quadraticBezierTo(35, 57, 9, 46)
        ..close();
      canvas.drawPath(body, Paint()..color = const Color(0xffa58060));
      stroke(body, metal, 1.5);
      stroke(
        Path()
          ..moveTo(10, 13)
          ..lineTo(55, 13)
          ..moveTo(22, 9)
          ..lineTo(43, 9)
          ..moveTo(32, 9)
          ..lineTo(32, 5),
        metal,
        2.5,
      );
      final spout = Path()
        ..moveTo(54, 39)
        ..cubicTo(79, 47, 73, 4, 97, 12);
      stroke(spout, const Color(0xffa58060), 7);
      stroke(spout, metal, 1.5);
      canvas.restore();
      final stream = Paint()
        ..color = const Color(0xffd7b28d).withValues(alpha: .4)
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final path = Path()
        ..moveTo(89, 7)
        ..quadraticBezierTo(104, 23, 103, 47);
      canvas.drawPath(path, stream);
      final metric = path.computeMetrics().first;
      for (
        double start = -(motionMs * .036) % 9 - 9;
        start < metric.length;
        start += 9
      ) {
        if (start + 5 <= 0) continue;
        canvas.drawPath(
          metric.extractPath(
            math.max(0, start),
            math.min(metric.length, start + 5),
          ),
          Paint()
            ..color = metal
            ..strokeWidth = 2.5
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round,
        );
      }
    }
    if (bloomWaiting) {
      for (var i = 0; i < 3; i++) {
        final q = ((motionMs + i * 800) % 2400) / 2400;
        final p = Path()
          ..moveTo(83 + i * 20, i == 1 ? 35 : 39)
          ..quadraticBezierTo(
            70 + i * 20,
            i == 1 ? 25 : 29,
            83 + i * 20,
            i == 1 ? 16 : 20,
          )
          ..quadraticBezierTo(
            96 + i * 20,
            i == 1 ? 7 : 11,
            83 + i * 20,
            i == 1 ? -3 : 1,
          );
        canvas.save();
        canvas.translate(3 * math.sin(2 * math.pi * q), 5 - 22 * q);
        canvas.drawPath(
          p,
          Paint()
            ..color = _primary.withValues(alpha: .65 * math.sin(math.pi * q))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round,
        );
        canvas.restore();
      }
    }
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(103, 52), width: 66, height: 16),
      Paint()..color = const Color(0xffdec5a4),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(103, 52), width: 54, height: 10),
      Paint()..color = const Color(0xff694937),
    );
    if (bloomWaiting) {
      for (final bubble in const [
        Offset(87, 51),
        Offset(100, 49),
        Offset(116, 53),
      ]) {
        canvas.drawCircle(
          bubble,
          bubble.dx == 100 ? 2.5 : 2,
          Paint()
            ..color = const Color(
              0xffd7b28d,
            ).withValues(alpha: .4 + .5 * math.sin(motionMs / 350).abs()),
        );
      }
    }
    final dripper = Path()
      ..moveTo(70, 53)
      ..lineTo(93, 82)
      ..lineTo(113, 82)
      ..lineTo(136, 53)
      ..close();
    canvas.drawPath(dripper, Paint()..color = const Color(0xffa58060));
    canvas.drawPath(
      dripper,
      Paint()
        ..color = const Color(0xffdec5a4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    for (final line in const [
      [79.0, 58.0, 95.0, 79.0],
      [94.0, 58.0, 100.0, 79.0],
      [109.0, 58.0, 105.0, 79.0],
      [124.0, 58.0, 110.0, 79.0],
    ]) {
      canvas.drawLine(
        Offset(line[0], line[1]),
        Offset(line[2], line[3]),
        Paint()
          ..color = const Color(0xff694937)
          ..strokeWidth = 1.4,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(77, 82, 52, 4),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xffdec5a4),
    );
    final surface =
        (137 -
                32 *
                    math.pow(
                      (seconds / math.max(1, brew.recipe.finish)).clamp(0, 1),
                      .9,
                    ))
            .toDouble();
    final server = Path()
      ..moveTo(80, 87)
      ..lineTo(127, 87)
      ..lineTo(125, 98)
      ..quadraticBezierTo(140, 116, 137, 131)
      ..quadraticBezierTo(103, 143, 69, 131)
      ..quadraticBezierTo(66, 116, 81, 98)
      ..lineTo(72, 88)
      ..close();
    canvas.drawPath(
      Path()
        ..moveTo(127, 96)
        ..cubicTo(155, 89, 155, 124, 135, 128),
      Paint()
        ..color = const Color(0xffa58060)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      server,
      Paint()..color = const Color(0xffdec5a4).withValues(alpha: .07),
    );
    canvas.drawPath(
      server,
      Paint()
        ..color = const Color(0xffdec5a4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    canvas.drawLine(
      const Offset(80, 88),
      const Offset(127, 88),
      Paint()
        ..color = _primary
        ..strokeWidth = 2,
    );
    canvas.save();
    canvas.clipPath(server);
    canvas.drawRect(
      Rect.fromLTWH(65, surface, 76, 145 - surface),
      Paint()..color = const Color(0xff69402a),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(103, surface), width: 72, height: 6),
      Paint()..color = const Color(0xffb98a58).withValues(alpha: .8),
    );
    if (draw && seconds > 3 && !reducedMotion) {
      final q = (motionMs % 850) / 850;
      canvas.save();
      canvas.translate(0, q * math.max(0, surface - 98));
      canvas.drawPath(
        Path()
          ..moveTo(103, 89)
          ..quadraticBezierTo(98, 97, 103, 99)
          ..quadraticBezierTo(108, 97, 103, 89)
          ..close(),
        Paint()
          ..color = const Color(
            0xffb98a58,
          ).withValues(alpha: math.sin(math.pi * q)),
      );
      canvas.restore();
    }
    canvas.restore();
    canvas.drawPath(
      Path()
        ..moveTo(77, 107)
        ..quadraticBezierTo(72, 117, 76, 125),
      Paint()
        ..color = _primary.withValues(alpha: .6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    for (final mark in const [
      Offset(123, 106),
      Offset(126, 113),
      Offset(127, 120),
    ]) {
      canvas.drawLine(
        mark,
        mark + const Offset(5, 0),
        Paint()..color = const Color(0xffdec5a4).withValues(alpha: .6),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CoffeeStagePainter oldDelegate) =>
      oldDelegate.elapsedMs != elapsedMs ||
      oldDelegate.motionMs != motionMs ||
      oldDelegate.equipmentOnly != equipmentOnly ||
      oldDelegate.reducedMotion != reducedMotion;
}
