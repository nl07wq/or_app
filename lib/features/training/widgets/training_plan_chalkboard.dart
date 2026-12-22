import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Framed writing surface used only by the Training Plan presentation.
class TrainingPlanChalkboard extends StatelessWidget {
  const TrainingPlanChalkboard({
    super.key,
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  static const background = Color(0xff161c18);
  static const surface = Color(0xff27352b);
  static const chalk = Color(0xffe3e5d1);
  static const wood = Color(0xff6c5840);

  static TextStyle get heading => const TextStyle(
    fontFamily: 'Caveat',
    fontFamilyFallback: ['KleeOne', 'MPlus1Code'],
    color: chalk,
    fontSize: 25,
    fontWeight: FontWeight.w600,
    height: 1.25,
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 13),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: wood,
            border: Border.all(color: const Color(0xffad9a76)),
            borderRadius: BorderRadius.circular(5),
          ),
          child: CustomPaint(
            painter: const _ChalkDust(),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xffad9a76)),
                borderRadius: BorderRadius.circular(2),
              ),
              foregroundDecoration: null,
              child: child,
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 16,
          right: 16,
          child: Align(
            alignment: Alignment.centerLeft,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: wood,
                border: Border.all(color: const Color(0xffad9a76)),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 1,
                ),
                child: Text(title, style: heading),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _ChalkDust extends CustomPainter {
  const _ChalkDust();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = TrainingPlanChalkboard.surface,
    );
    final random = math.Random(73);
    final paint = Paint()..color = const Color(0x12e3e5d1);
    for (var i = 0; i < size.width * size.height / 110; i++) {
      final p = Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      );
      canvas.drawCircle(p, .45, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ChalkDust oldDelegate) => false;
}
