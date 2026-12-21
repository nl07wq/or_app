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

  static const muted = Color(0xffb9bea9);
  static const accent = Color(0xffd6ad60);
  static const labels = [
    'TRAINING ENTRY', 'PLAN', 'RECORD', 'ANALYSIS REPORT',
    'TRAINING EDIT', 'SYNC TRAINING',
  ];

  Widget caption(String text, {double size = 9, Color color = muted}) => Text(
    text,
    style: TextStyle(color: color, fontSize: size,
      fontWeight: FontWeight.w600, letterSpacing: 1),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _divider('BASE CAMP / FACILITY 03', 'OPERATION REBOOT'),
      const SizedBox(height: 6),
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
            child: Stack(fit: StackFit.expand, children: [
              widget.facilityImage,
              const DecoratedBox(decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.center,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xeb15211b)]),
              )),
              Positioned(left: 12, bottom: 20, child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: const Color(0xdb17241d),
                  border: Border.all(color: const Color(0xffc1a568), width: .7),
                  borderRadius: BorderRadius.circular(2)),
                child: caption('TRAINING FACILITY', color: const Color(0xffe8d49c)),
              )),
              Positioned(right: 12, bottom: 5,
                child: caption('READY / 01', size: 8)),
              Positioned.fill(child: IgnorePointer(
                child: CustomPaint(painter: _FacilityCorners()))),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 14),
      _divider('SELECT OPERATION', '01 — 06'),
      const SizedBox(height: 8),
      _button(0, '01 / PRIMARY ACTION', '記録を開始・再開', primary: true),
      const SizedBox(height: 14),
      _divider('MODULES', 'PLAN / LOG / REVIEW'),
      const SizedBox(height: 8),
      for (var row = 0; row < 2; row++) ...[
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _button(row * 2 + 1,
              row == 0 ? '02 / PREPARE' : '04 / INSIGHT',
              row == 0 ? 'OPEN PLANNING' : 'VIEW REPORT')),
            const SizedBox(width: 10),
            Expanded(child: _button(row * 2 + 2,
              row == 0 ? '03 / HISTORY' : '05 / CONTROL',
              row == 0 ? 'VIEW HISTORY' : 'MANAGE DATA')),
          ])),
        const SizedBox(height: 10),
      ],
      _button(5, '06 / DATA EXCHANGE', '', sync: true),
    ],
  );

  Widget _divider(String left, String right) => Container(
    padding: const EdgeInsets.only(top: 8),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Color(0xff6b725f)))),
    child: Row(children: [
      Expanded(child: caption(left)), caption(right, size: 8),
    ]),
  );

  Widget _button(int index, String heading, String sub,
      {bool primary = false, bool sync = false}) {
    final radius = BorderRadius.circular(primary ? 12 : sync ? 7 : 9);
    final base = primary ? const Color(0xff4a503f)
        : sync ? const Color(0xff353c32) : const Color(0xff282f29);
    return AnimatedBuilder(
      animation: _light,
      builder: (context, _) {
        final lit = _active == index;
        final strength = lit ? _light.value : 0.0;
        final glow = primary ? const Color(0xffd8c588)
            : const Color(0xffa8d7b1);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _down(index),
          onTapUp: (_) => _up(index),
          onTapCancel: _cancel,
          child: Semantics(
            button: true,
            label: labels[index],
            onTap: () { _down(index); _up(index); },
            child: Container(
              key: ValueKey('training-facility-button-$index'),
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: lit && !_reduced ? [
                  BoxShadow(color: glow.withValues(alpha: .7 * strength),
                    blurRadius: 9, spreadRadius: 1),
                ] : null,
              ),
              child: Material(
                color: lit && _reduced
                    ? Color.lerp(base, glow, .22)! : base,
                shape: RoundedRectangleBorder(
                  borderRadius: radius,
                  side: BorderSide(
                    color: lit ? Color.lerp(
                      primary ? const Color(0xff867e62)
                          : const Color(0xff777e69), glow,
                      .85 * strength)!
                      : primary ? const Color(0xff867e62)
                          : const Color(0xff777e69),
                    width: lit ? 1.2 + 1.2 * strength : 1.2,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: primary ? 126 : sync ? 44 : 99),
                  child: Padding(
                    padding: EdgeInsets.all(primary ? 14 : sync ? 8 : 12),
                    child: Row(children: [
                      if (primary) Container(width: 3, height: 90,
                        color: lit ? Color.lerp(accent, glow, strength) : accent),
                      if (primary) const SizedBox(width: 12),
                      Expanded(child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!primary && !sync) ...[
                            Container(width: 36, height: 2, color: accent),
                            const SizedBox(height: 5),
                          ],
                          caption(heading, size: 8,
                            color: primary ? const Color(0xffe5d4a8) : muted),
                          const SizedBox(height: 5),
                          Text(labels[index], style: TextStyle(
                            color: const Color(0xffe9e6d9),
                            fontSize: primary ? 26 : sync ? 13 : 17,
                            fontWeight: FontWeight.w800)),
                          if (sub.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            caption(sub, size: primary ? 11 : 8),
                          ],
                        ])),
                      if (primary || sync)
                        const Icon(Icons.arrow_forward, color: accent, size: 20),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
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
