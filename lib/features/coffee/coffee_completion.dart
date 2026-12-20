import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'coffee_model.dart';

const _gold = Color(0xffffd49b);
const _cream = Color(0xfff2dfc5);
const _border = Color(0xffa58060);

/// The live instrument and the terminal presentation share the same face.
class CoffeeAnalogDial extends StatelessWidget {
  const CoffeeAnalogDial({
    super.key,
    required this.seconds,
    required this.progress,
    required this.label,
  });
  final int seconds;
  final double progress;
  final String label;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 360 / 280,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(child: CustomPaint(painter: _DialPainter(progress))),
        Align(
          alignment: const Alignment(0, .27),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                coffeeTime(seconds),
                style: const TextStyle(
                  color: _gold,
                  fontFamily: 'IBMPlexMono',
                  fontFamilyFallback: ['MPlus1Code'],
                  fontSize: 36,
                ),
              ),
              Text(
                label,
                style: const TextStyle(color: Color(0xffc5a586), fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _DialPainter extends CustomPainter {
  const _DialPainter(this.progress);
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 360;
    canvas.scale(scale);
    const center = Offset(180, 167);
    canvas.drawCircle(center, 101, Paint()..color = const Color(0xff130d09));
    canvas.drawCircle(
      center,
      101,
      Paint()
        ..color = _border
        ..strokeWidth = 8
        ..style = PaintingStyle.stroke,
    );
    for (var i = 0; i < 60; i++) {
      final angle = i * math.pi / 30 - math.pi / 2;
      final direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + direction * (i % 5 == 0 ? 82 : 87),
        center + direction * 94,
        Paint()
          ..color = i < progress * 60 ? _gold : const Color(0xff463125)
          ..strokeWidth = i % 5 == 0 ? 2 : 1,
      );
    }
    canvas.drawCircle(
      center,
      73,
      Paint()
        ..color = const Color(0xffe1b177)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_DialPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class CoffeeCompletion extends StatefulWidget {
  const CoffeeCompletion({
    super.key,
    required this.seconds,
    required this.onReview,
  });
  final int seconds;
  final VoidCallback onReview;
  @override
  State<CoffeeCompletion> createState() => _CoffeeCompletionState();
}

class _CoffeeCompletionState extends State<CoffeeCompletion>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  );
  late final AnimationController _ambient = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 9600),
  );
  bool _reduced = false;
  bool _visible = true;
  bool _tickerEnabled = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _visible =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _intro.addStatusListener((status) {
      if (status == AnimationStatus.completed) _sync();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _sync();
  }

  void _sync() {
    if (_reduced) {
      _ambient.stop();
      if (!_intro.isCompleted) _intro.value = 1;
    } else if (!_visible || !_tickerEnabled) {
      _intro.stop();
      _ambient.stop();
    } else if (_intro.isCompleted) {
      if (!_ambient.isAnimating) _ambient.repeat();
    } else if (!_intro.isAnimating) {
      _intro.forward();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _intro.dispose();
    _ambient.dispose();
    super.dispose();
  }

  static double linear(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);
  static double ease(double u) => 1 - (1 - u) * (1 - u) * (1 - u);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LayoutBuilder(
        builder: (context, constraints) {
          final scale = constraints.maxWidth / 360;
          final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
          return Container(
            decoration: BoxDecoration(
              color: const Color(0xff35251c),
              borderRadius: BorderRadius.circular(10),
            ),
            foregroundDecoration: BoxDecoration(
              border: Border.all(color: _border),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 250 * scale,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _CompletionArt(_intro, _ambient, _reduced),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 23 * scale,
                        left: 0,
                        right: 0,
                        child: AnimatedBuilder(
                          animation: _intro,
                          child: const Text(
                            'BREW COMPLETE',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xffd7b28d),
                              fontSize: 11,
                              letterSpacing: 3,
                            ),
                          ),
                          builder: (_, child) => Opacity(
                            opacity: linear(_intro.value * 1250, 400, 750),
                            child: child,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(
                          child: AnimatedBuilder(
                            animation: _intro,
                            child: CoffeeAnalogDial(
                              seconds: widget.seconds,
                              progress: 1,
                              label: '全工程終了',
                            ),
                            builder: (_, child) => Opacity(
                              opacity:
                                  1 - linear(_intro.value * 1250, 150, 600),
                              child: child,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedBuilder(
                  animation: _intro,
                  child: Column(
                    children: [
                      const Text(
                        '抽出完了',
                        style: TextStyle(
                          color: _gold,
                          fontWeight: FontWeight.bold,
                          fontSize: 22,
                        ),
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'お疲れ様でした。',
                        style: TextStyle(fontSize: 16, color: _cream),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '淹れたてのコーヒーをお楽しみください。',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xffc5a586),
                        ),
                      ),
                      SizedBox(height: 19 * scale),
                      const Text(
                        '抽出時間',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xffc5a586),
                        ),
                      ),
                      Text(
                        coffeeTime(widget.seconds),
                        style: const TextStyle(
                          color: _gold,
                          fontFamily: 'IBMPlexMono',
                          fontFamilyFallback: ['MPlus1Code'],
                          fontSize: 28,
                        ),
                      ),
                    ],
                  ),
                  builder: (_, child) {
                    final u = ease(linear(_intro.value * 1250, 850, 1250));
                    return Opacity(
                      opacity: u,
                      child: Transform.translate(
                        offset: Offset(0, 7 * (1 - u) * scale),
                        child: child,
                      ),
                    );
                  },
                ),
                SizedBox(height: 8 * scale * math.max(1, textScale)),
                const Text(
                  'OPERATION REBOOT / COFFEE LAB',
                  style: TextStyle(
                    color: _border,
                    fontSize: 8,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          );
        },
      ),
      const SizedBox(height: 12),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: TextButton(
          onPressed: widget.onReview,
          style: TextButton.styleFrom(
            backgroundColor: const Color(0xff956d4b),
            foregroundColor: _cream,
            minimumSize: const Size(44, 44),
            tapTargetSize: MaterialTapTargetSize.padded,
            visualDensity: VisualDensity.standard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(5),
              side: const BorderSide(color: Color(0xffc5a586)),
            ),
          ),
          child: const Text('抽出レビューへ'),
        ),
      ),
    ],
  );
}

class _CompletionArt extends CustomPainter {
  _CompletionArt(this.intro, this.ambient, this.reduced)
    : super(repaint: Listenable.merge([intro, ambient]));
  final Animation<double> intro, ambient;
  final bool reduced;
  static final _cup = Path()
    ..moveTo(120, 145)
    ..lineTo(240, 145)
    ..lineTo(231, 202)
    ..quadraticBezierTo(224, 222, 180, 222)
    ..quadraticBezierTo(136, 222, 129, 202)
    ..close();
  static final _handle = Path()
    ..moveTo(235, 154)
    ..cubicTo(283, 142, 285, 204, 234, 203);
  static final _steamPaths = List.generate(3, (i) {
    final x = 155.0 + 25 * i;
    final y = i == 1 ? 120.0 : 127.0;
    return Path()
      ..moveTo(x, y)
      ..cubicTo(x - 20, y - 18, x + 20, y - 31, x, y - 50);
  });
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 360;
    canvas.scale(s);
    final t = intro.value * 1250;
    final p = _CoffeeCompletionState.linear(t, 400, 750);
    final u = _CoffeeCompletionState.ease(
      _CoffeeCompletionState.linear(t, 500, 1000),
    );
    final glow = Rect.fromCircle(center: const Offset(180, 166), radius: 130);
    canvas.drawCircle(
      glow.center,
      130,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xffe1b177).withValues(alpha: .22 * p),
            const Color(0x00e1b177),
          ],
        ).createShader(glow),
    );
    canvas.save();
    canvas.translate(0, 12 * (1 - u));
    canvas.saveLayer(
      const Rect.fromLTWH(75, 35, 220, 220),
      Paint()..color = Colors.white.withValues(alpha: u),
    );
    Paint fill(int color) => Paint()..color = Color(color);
    Paint stroke(int color, double width) => fill(color)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    Rect ellipse(double x, double y, double rx, double ry) =>
        Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2);
    canvas.drawOval(ellipse(180, 237, 79, 10), fill(0x99160f0b));
    final saucer = ellipse(180, 226, 79, 13);
    canvas.drawOval(saucer, fill(0xffa58060));
    canvas.drawOval(saucer, stroke(0xffdec5a4, 2));
    canvas.drawPath(_handle, stroke(0xffdec5a4, 12));
    final cup = _cup;
    canvas.drawPath(
      cup,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment(-.4, 1),
          colors: [_cream, Color(0xffb9936d)],
        ).createShader(const Rect.fromLTWH(120, 145, 120, 77)),
    );
    canvas.drawPath(cup, stroke(0xffa58060, 2));
    final rim = ellipse(180, 145, 60, 13);
    canvas.drawOval(rim, fill(0xfff2dfc5));
    canvas.drawOval(rim, stroke(0xffa58060, 2));
    canvas.drawOval(ellipse(180, 145, 51, 9), fill(0xff51301c));
    final running = !reduced && intro.isCompleted;
    final ms = ambient.value * 9600;
    final q = (ms % 2400) / 2400;
    canvas.save();
    canvas.clipPath(Path()..addOval(ellipse(180, 145, 50, 9)));
    canvas.drawOval(
      ellipse(180, 145, running ? 8 + 40 * q : 32, 5),
      stroke(0xffbc8b58, 1)
        ..color = const Color(
          0xffbc8b58,
        ).withValues(alpha: running ? .7 * (1 - q) : .6),
    );
    canvas.restore();
    for (var i = 0; i < 3; i++) {
      final phase = ((ms + i * 1100) % 3200) / 3200;
      final direction = i == 1 ? -1 : 1;
      final peak = i == 1 ? .65 : .55;
      final dx = running
          ? direction * 8 * (phase <= .5 ? phase : 1 - phase)
          : 0.0;
      final dy = running
          ? (phase <= .5 ? 8 - 34 * phase : -9 - 26 * (phase - .5))
          : 0.0;
      final opacity = running
          ? peak * 2 * (phase <= .5 ? phase : 1 - phase)
          : peak;
      canvas.save();
      canvas.translate(dx, dy);
      canvas.drawPath(
        _steamPaths[i],
        stroke(0xfff2dfc5, 3)
          ..strokeCap = StrokeCap.round
          ..color = _cream.withValues(alpha: opacity),
      );
      canvas.restore();
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CompletionArt oldDelegate) =>
      oldDelegate.reduced != reduced;
}
