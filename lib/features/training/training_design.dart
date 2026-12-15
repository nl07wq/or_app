import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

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

/// Approved TRAINING menu source with real semantic controls layered over the
/// static SVG. The supplied SVG remains the visual authority.
class TrainingSvgMenu extends StatelessWidget {
  const TrainingSvgMenu({
    super.key,
    required this.onDisplayTap,
    required this.onAction,
    required this.showFacilityImage,
    required this.facilityImage,
  });

  final VoidCallback onDisplayTap;
  final List<VoidCallback> onAction;
  final bool showFacilityImage;
  final Widget facilityImage;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final scale = width / 320;
      final height = 440 * scale;
      return SizedBox(
        width: width,
        height: height,
        child: Stack(
          children: [
            Positioned.fill(
              child: SvgPicture.asset(
                'assets/design_reference/food_training_v1_1/training_base_menu.svg',
                fit: BoxFit.fill,
              ),
            ),
            Positioned(
              left: 18 * scale,
              top: 60 * scale,
              width: 284 * scale,
              height: 108 * scale,
              child: Semantics(
                button: true,
                label: 'TRAINING facility presentation toggle',
                child: GestureDetector(
                  onTap: onDisplayTap,
                  child: AnimatedOpacity(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    opacity: showFacilityImage ? 1 : 0,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4 * scale),
                      child: facilityImage,
                    ),
                  ),
                ),
              ),
            ),
            for (var i = 0; i < 6; i++)
              Positioned(
                left: 18 * scale,
                top:
                    (182 + i * 40) * scale -
                    ((44 - 34 * scale).clamp(0, 44).toDouble() / 2),
                width: 284 * scale,
                height: (34 * scale).clamp(44, double.infinity).toDouble(),
                child: Semantics(
                  button: true,
                  label: _labels[i],
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: onAction[i],
                      splashColor: Colors.white10,
                      highlightColor: Colors.white.withValues(alpha: .04),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );

  static const _labels = <String>[
    'TRAINING ENTRY',
    'PLAN',
    'RECORD',
    'ANALYSIS REPORT',
    'TRAINING EDIT',
    'SYNC TRAINING',
  ];
}

class _TrainingSvgPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 526;
    canvas.save();
    canvas.scale(scale);
    final p = Paint()..isAntiAlias = true;

    p.color = const Color(0xff242622);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 526, 742),
        const Radius.circular(24),
      ),
      p,
    );
    p
      ..color = const Color(0xff77786e)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(15, 15, 495, 711),
        const Radius.circular(16),
      ),
      p,
    );

    _drawText(
      canvas,
      'TRAINING',
      const Offset(263, 68),
      36,
      const Color(0xffe0ded4),
      weight: FontWeight.w700,
      align: TextAlign.center,
      letterSpacing: 1,
    );

    p
      ..style = PaintingStyle.fill
      ..color = const Color(0xff131613);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(37, 99, 452, 192),
        const Radius.circular(10),
      ),
      p,
    );
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = const Color(0xff65685e);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(37, 99, 452, 192),
        const Radius.circular(10),
      ),
      p,
    );
    p
      ..style = PaintingStyle.fill
      ..color = const Color(0xff333630);
    canvas.drawCircle(const Offset(263, 189), 74, p);
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = const Color(0xff838779);
    canvas.drawCircle(const Offset(263, 189), 74, p);
    p
      ..style = PaintingStyle.fill
      ..color = const Color(0xff242622);
    canvas.drawCircle(const Offset(263, 189), 56, p);
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..color = const Color(0xff51544a);
    canvas.drawCircle(const Offset(263, 189), 56, p);
    p
      ..style = PaintingStyle.fill
      ..color = const Color(0xff131613);
    canvas.drawCircle(const Offset(263, 189), 16, p);
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = const Color(0xff838779);
    canvas.drawCircle(const Offset(263, 189), 16, p);
    _drawText(
      canvas,
      '20 KG',
      const Offset(263, 164),
      21,
      const Color(0xffc7c8be),
      align: TextAlign.center,
    );

    p
      ..style = PaintingStyle.fill
      ..color = const Color(0xffbca16b);
    for (var i = 0; i < 12; i++) {
      final x = 47 + 37 * i;
      final path = Path()
        ..moveTo(x.toDouble(), 281)
        ..lineTo(x + 12, 265)
        ..lineTo(x + 28, 265)
        ..lineTo(x + 16, 281)
        ..close();
      canvas.drawPath(path, p);
    }

    const titles = [
      'TRAINING ENTRY',
      'PLAN',
      'RECORD',
      'ANALYSIS REPORT',
      'TRAINING EDIT',
      'SYNC TRAINING',
    ];
    for (var i = 0; i < titles.length; i++) {
      final y = 312 + i * 65.0;
      p
        ..color = i == 0 ? const Color(0xff504939) : const Color(0xff333630)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(37, y, 452, 56),
          const Radius.circular(6),
        ),
        p,
      );
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = i == 0 ? const Color(0xffbca16b) : const Color(0xff65685e);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(37, y, 452, 56),
          const Radius.circular(6),
        ),
        p,
      );
      p
        ..style = PaintingStyle.fill
        ..color = i == 0 ? const Color(0xffe6b76a) : const Color(0xff838779);
      canvas.drawRect(Rect.fromLTWH(55, y + 15, 10, 25), p);
      _drawText(
        canvas,
        titles[i],
        Offset(87, y + 37),
        24,
        const Color(0xffe0ded4),
        weight: FontWeight.w700,
        letterSpacing: .6,
      );
    }
    canvas.restore();
  }

  void _drawText(
    Canvas canvas,
    String value,
    Offset centerOrBaseline,
    double fontSize,
    Color color, {
    FontWeight weight = FontWeight.normal,
    TextAlign align = TextAlign.left,
    double letterSpacing = 0,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: weight,
          letterSpacing: letterSpacing,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: align,
    )..layout();
    final offset = align == TextAlign.center
        ? Offset(
            centerOrBaseline.dx - tp.width / 2,
            centerOrBaseline.dy - tp.height,
          )
        : Offset(centerOrBaseline.dx, centerOrBaseline.dy - tp.height);
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _TrainingSvgPainter oldDelegate) => false;
}
