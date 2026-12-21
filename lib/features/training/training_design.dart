import 'dart:async';

import 'package:flutter/material.dart';

const trainingIndustrialBackground = Color(0xff222420);
const trainingIndustrialHousing = Color(0xff353831);
const trainingIndustrialHeader = Color(0xff484b42);
const trainingIndustrialDisplay = Color(0xff141814);
const trainingIndustrialBorder = Color(0xff65685e);
const trainingIndustrialText = Color(0xffeee9da);
const trainingIndustrialMuted = Color(0xffbfc2b6);
const trainingAmber = Color(0xffe3b96f);
const trainingClassicBackground = Color(0xffeef0f2);
const trainingClassicCard = Colors.white;
const trainingClassicInput = Color(0xffeef0f3);
const trainingClassicText = Color(0xff202832);
const trainingClassicMuted = Color(0xff737e88);
const trainingClassicBlue = Color(0xff32658f);
const trainingClassicBlueSurface = Color(0xffdfe7ef);

class TrainingFacilityPlate extends StatelessWidget {
  const TrainingFacilityPlate({super.key});

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: trainingIndustrialHousing,
      border: Border.all(color: trainingIndustrialBorder, width: 1.2),
      borderRadius: BorderRadius.circular(5),
      boxShadow: const [
        BoxShadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 3)),
      ],
    ),
    child: CustomPaint(
      painter: _TrainingPlatePainter(),
      child: const AspectRatio(aspectRatio: 16 / 9, child: SizedBox.expand()),
    ),
  );
}

class _TrainingPlatePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..style = PaintingStyle.stroke;
    final left = 18.0;
    final right = size.width - 18;
    p
      ..color = trainingIndustrialHeader
      ..style = PaintingStyle.fill;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, 34), p);
    p
      ..color = trainingAmber
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(18, 39), Offset(size.width - 18, 39), p);
    p
      ..color = trainingIndustrialText
      ..strokeWidth = 1.8;
    final dumbbell = Path()
      ..moveTo(size.width / 2 - 28, 86)
      ..lineTo(size.width / 2 + 28, 86)
      ..moveTo(size.width / 2 - 24, 76)
      ..lineTo(size.width / 2 - 24, 96)
      ..moveTo(size.width / 2 - 18, 72)
      ..lineTo(size.width / 2 - 18, 100)
      ..moveTo(size.width / 2 + 18, 72)
      ..lineTo(size.width / 2 + 18, 100)
      ..moveTo(size.width / 2 + 24, 76)
      ..lineTo(size.width / 2 + 24, 96);
    canvas.drawPath(dumbbell, p);
    p
      ..style = PaintingStyle.fill
      ..color = trainingIndustrialText;
    _text(canvas, 'TRAINING', Offset(left, 22), 14, p.color);
    _text(
      canvas,
      'INDUSTRIAL TRAINING UNIT',
      Offset(left, 126),
      9,
      trainingIndustrialMuted,
    );
    _text(canvas, 'FIELD / 01', Offset(right - 55, 22), 8, trainingAmber);
    for (final point in [
      Offset(10, 10),
      Offset(size.width - 10, 10),
      Offset(10, size.height - 10),
      Offset(size.width - 10, size.height - 10),
    ]) {
      canvas.drawCircle(point, 2.5, p);
    }
  }

  void _text(
    Canvas canvas,
    String value,
    Offset offset,
    double size,
    Color color,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w700,
          letterSpacing: size > 10 ? 1.2 : .6,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _TrainingPlatePainter oldDelegate) => false;
}

class TrainingIndustrialMenu extends StatelessWidget {
  const TrainingIndustrialMenu({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: trainingIndustrialHousing,
      border: Border.all(color: trainingIndustrialBorder),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1)
              const Divider(color: trainingIndustrialBorder, height: 13),
          ],
        ],
      ),
    ),
  );
}

class TrainingIndustrialAction extends StatelessWidget {
  const TrainingIndustrialAction({
    super.key,
    required this.title,
    required this.description,
    required this.child,
  });
  final String title;
  final String description;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 64),
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: trainingIndustrialText,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: const TextStyle(
                  color: trainingIndustrialMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(width: 142, child: child),
      ],
    ),
  );
}

class TrainingClassicMenuCard extends StatelessWidget {
  const TrainingClassicMenuCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.child,
  });
  final String title;
  final String description;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: trainingClassicCard,
      border: Border.all(color: const Color(0xffc8d1d9)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(icon, color: trainingClassicBlue, size: 24),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: trainingClassicText,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: const TextStyle(
                  color: trainingClassicMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(width: 120, child: child),
      ],
    ),
  );
}

/// Responsive BASE CAMP facility entrance.
class TrainingFacilityMenu extends StatefulWidget {
  const TrainingFacilityMenu({
    super.key,
    required this.facilityImage,
    required this.onAction,
  });
  final Widget facilityImage;
  final List<VoidCallback> onAction;
  @override
  State<TrainingFacilityMenu> createState() => _TrainingFacilityMenuState();
}

class _TrainingFacilityMenuState extends State<TrainingFacilityMenu>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _light;
  int? _active;
  int? _pending;
  bool _navigating = false;
  bool _reduced = false;
  Timer? _clearTimer;
  static final List<Path> _paths = [
    Path()..addOval(const Rect.fromLTWH(116, 116, 158, 158)),
    _sector(
      const Offset(135.67, 131.37),
      const Offset(94.06, 86.76),
      const Offset(295.94, 86.76),
      const Offset(254.33, 131.37),
    ),
    _sector(
      const Offset(258.63, 135.67),
      const Offset(303.24, 94.06),
      const Offset(303.24, 295.94),
      const Offset(258.63, 254.33),
    ),
    _sector(
      const Offset(254.33, 258.63),
      const Offset(295.94, 303.24),
      const Offset(94.06, 303.24),
      const Offset(135.67, 258.63),
    ),
    _sector(
      const Offset(131.37, 254.33),
      const Offset(86.76, 295.94),
      const Offset(86.76, 94.06),
      const Offset(131.37, 135.67),
    ),
  ];
  static Path _sector(
    Offset start,
    Offset outerStart,
    Offset outerEnd,
    Offset innerEnd,
  ) => Path()
    ..moveTo(start.dx, start.dy)
    ..lineTo(outerStart.dx, outerStart.dy)
    ..arcToPoint(outerEnd, radius: const Radius.circular(148), clockwise: true)
    ..lineTo(innerEnd.dx, innerEnd.dy)
    ..arcToPoint(start, radius: const Radius.circular(87), clockwise: false)
    ..close();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _light = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      reverseDuration: const Duration(milliseconds: 180),
    )..addStatusListener(_status);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
  }

  void _status(AnimationStatus status) {
    if (status == AnimationStatus.completed && _pending != null) _navigate();
    if (status == AnimationStatus.dismissed && mounted) {
      setState(() => _active = null);
    }
  }

  void _navigate() {
    final index = _pending;
    if (index == null || _navigating || !mounted) return;
    _pending = null;
    _navigating = true;
    if (_reduced) {
      _light.reset();
      setState(() => _active = null);
    } else {
      _light.reverse();
    }
    widget.onAction[index]();
    _clearTimer?.cancel();
    _clearTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _light.reset();
      setState(() {
        _active = null;
        _navigating = false;
      });
    });
  }

  void _down(int index) {
    if (_navigating ||
        _pending != null ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    _clearTimer?.cancel();
    _light.reset();
    setState(() => _active = index);
    if (_reduced) {
      _light.value = 1;
    } else {
      _light.forward();
    }
  }

  void _up(int index) {
    if (_active != index || _navigating) return;
    _pending = index;
    if (_reduced || _light.isCompleted) _navigate();
  }

  void _cancel() {
    if (_pending != null) return;
    if (_reduced || _light.value == 0) {
      _light.reset();
      setState(() => _active = null);
    } else {
      _light.reverse();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _pending = null;
      _light.reset();
      if (mounted) setState(() => _active = null);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clearTimer?.cancel();
    _light.dispose();
    super.dispose();
  }

  static Rect _scaledRect(Rect r, double scale) => Rect.fromLTRB(
    r.left * scale,
    r.top * scale,
    r.right * scale,
    r.bottom * scale,
  );
  static const labels = [
    'ENTRY',
    'PLAN',
    'RECORD',
    'ANALYSIS',
    'EDIT',
    'SYNC TRAINING',
  ];
  static const colors = [
    Color(0xffd8c588),
    Color(0xffd8c588),
    Color(0xffa8d7b1),
    Color(0xffd8c588),
    Color(0xffa8d7b1),
  ];
  static const fills = [
    Color(0xffb29a69),
    Color(0xff263d31),
    Color(0xff344b3e),
    Color(0xff263d31),
    Color(0xff344b3e),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xff353c32),
          border: Border.all(color: const Color(0xff8b8973), width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: AspectRatio(
            aspectRatio: 348 / 193,
            child: Stack(
              fit: StackFit.expand,
              children: [
                widget.facilityImage,
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.center,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xeb15211b)],
                    ),
                  ),
                ),
                const Positioned(
                  left: 12,
                  bottom: 20,
                  child: Text(
                    'TRAINING FACILITY',
                    style: TextStyle(color: Color(0xffe8d49c), fontSize: 10),
                  ),
                ),
                const Positioned(
                  right: 12,
                  bottom: 5,
                  child: Text(
                    'READY / 01',
                    style: TextStyle(color: Color(0xffb9bea9), fontSize: 8),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _FacilityCorners()),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scale = constraints.maxWidth / 390;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (event) {
                final point = event.localPosition / scale;
                for (var i = 0; i < _paths.length; i++) {
                  if (_paths[i].contains(point)) {
                    _down(i);
                    return;
                  }
                }
              },
              onTapUp: (event) {
                final point = event.localPosition / scale;
                final index = _active;
                if (index != null && _paths[index].contains(point)) {
                  _up(index);
                } else {
                  _cancel();
                }
              },
              onTapCancel: _cancel,
              child: AnimatedBuilder(
                animation: _light,
                builder: (context, _) => CustomPaint(
                  key: const ValueKey('training-radial-paint'),
                  painter: _RadialPainter(
                    _paths,
                    colors,
                    fills,
                    labels,
                    _active,
                    _light.value,
                    _reduced,
                  ),
                  child: Stack(
                    children: [
                      for (var i = 0; i < 5; i++)
                        Positioned.fromRect(
                          rect: _scaledRect(_paths[i].getBounds(), scale),
                          child: Semantics(
                            label: labels[i],
                            button: true,
                            onTap: () {
                              _down(i);
                              _up(i);
                            },
                            child: const SizedBox.expand(),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 8),
      AnimatedBuilder(
        animation: _light,
        builder: (context, _) => GestureDetector(
          onTapDown: (_) => _down(5),
          onTapUp: (_) => _up(5),
          onTapCancel: _cancel,
          child: Semantics(
            button: true,
            label: labels[5],
            onTap: () {
              _down(5);
              _up(5);
            },
            child: Container(
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xff344b3e),
                border: Border.all(
                  color: _active == 5
                      ? Color.lerp(
                          const Color(0xffa8d7b1),
                          Colors.white,
                          _light.value * .4,
                        )!
                      : const Color(0xffa8d7b1),
                ),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_active == 5)
                    Positioned(
                      left: 8,
                      top: 5,
                      bottom: 5,
                      child: Container(
                        width: 3,
                        decoration: BoxDecoration(
                          color: const Color(
                            0xffa8d7b1,
                          ).withValues(alpha: _light.value),
                          boxShadow: _reduced
                              ? null
                              : [
                                  BoxShadow(
                                    color: const Color(
                                      0xffa8d7b1,
                                    ).withValues(alpha: _light.value * .7),
                                    blurRadius: 8,
                                  ),
                                ],
                        ),
                      ),
                    ),
                  Center(
                    child: Text(
                      labels[5],
                      style: const TextStyle(
                        color: Color(0xffe9e6d9),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _RadialPainter extends CustomPainter {
  const _RadialPainter(
    this.paths,
    this.colors,
    this.fills,
    this.labels,
    this.active,
    this.light,
    this.reduced,
  );
  final List<Path> paths;
  final List<Color> colors, fills;
  final List<String> labels;
  final int? active;
  final double light;
  final bool reduced;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 390, size.height / 390);
    for (var i = 0; i < paths.length; i++) {
      final color = colors[i];
      canvas.drawPath(paths[i], Paint()..color = fills[i]);
      if (active == i && !reduced) {
        canvas.drawPath(
          paths[i],
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = 7
            ..color = color.withValues(alpha: .72 * light)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );
      }
      canvas.drawPath(
        paths[i],
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = i == 0 ? 2 : 1.35
          ..color = active == i
              ? Color.lerp(color, Colors.white, .35 * light)!
              : color,
      );
    }
    const centers = [
      Offset(195, 195),
      Offset(195, 76),
      Offset(315, 195),
      Offset(195, 312),
      Offset(75, 195),
    ];
    for (var i = 0; i < centers.length; i++) {
      final text = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(
            fontFamily: 'IBMPlexMono',
            fontSize: i == 0 ? 16 : 14,
            fontWeight: FontWeight.w700,
            color: i == 0 ? const Color(0xff263d31) : const Color(0xffeee9da),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 115);
      text.paint(canvas, centers[i] - Offset(text.width / 2, text.height / 2));
      text.dispose();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RadialPainter oldDelegate) =>
      active != oldDelegate.active ||
      light != oldDelegate.light ||
      reduced != oldDelegate.reduced;
}

class _FacilityCorners extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xffd5bb7a)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final (x, y, dx, dy) in [
      (7.0, 7.0, 1.0, 1.0),
      (size.width - 7, 7.0, -1.0, 1.0),
      (7.0, size.height - 7, 1.0, -1.0),
      (size.width - 7, size.height - 7, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y + dy * 12)
          ..lineTo(x, y)
          ..lineTo(x + dx * 12, y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FacilityCorners oldDelegate) => false;
}
