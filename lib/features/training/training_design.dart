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
