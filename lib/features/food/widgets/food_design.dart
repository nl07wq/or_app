import 'package:flutter/material.dart';

const foodFieldBackground = Color(0xffa99b7d);
const foodFieldHeader = Color(0xff424a37);
const foodFieldPanel = Color(0xffe5dbc2);
const foodFieldCard = Color(0xffe4d9be);
const foodFieldPrimary = Color(0xff414735);
const foodFieldSecondary = Color(0xff73674f);
const foodFieldBorder = Color(0xff938467);
const foodFieldButton = Color(0xff626b50);
const foodPantryBackground = Color(0xfff5f2ea);
const foodPantryCard = Colors.white;
const foodPantryPanel = Color(0xffdfe6d8);
const foodPantryPrimary = Color(0xff344d3d);
const foodPantrySecondary = Color(0xff637365);
const foodPantryBorder = Color(0xffc8d1c3);
const foodPantryAction = Color(0xff56755d);

ThemeData foodFieldTheme(ThemeData base) => base.copyWith(
  scaffoldBackgroundColor: foodFieldBackground,
  colorScheme: base.colorScheme.copyWith(
    primary: foodFieldButton,
    surface: foodFieldPanel,
    onSurface: foodFieldPrimary,
    outline: foodFieldBorder,
  ),
  cardColor: foodFieldCard,
  inputDecorationTheme: base.inputDecorationTheme.copyWith(
    filled: true,
    fillColor: foodFieldPanel,
    labelStyle: const TextStyle(color: foodFieldSecondary),
    floatingLabelStyle: const TextStyle(color: foodFieldPrimary),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(5),
      borderSide: const BorderSide(color: foodFieldBorder),
    ),
  ),
  textTheme: base.textTheme.apply(
    bodyColor: foodFieldPrimary,
    displayColor: foodFieldPrimary,
  ),
);

ThemeData foodPantryTheme(ThemeData base) => base.copyWith(
  scaffoldBackgroundColor: foodPantryBackground,
  colorScheme: base.colorScheme.copyWith(
    primary: foodPantryAction,
    surface: foodPantryCard,
    onSurface: foodPantryPrimary,
    outline: foodPantryBorder,
  ),
  cardColor: foodPantryCard,
  inputDecorationTheme: base.inputDecorationTheme.copyWith(
    filled: true,
    fillColor: foodPantryPanel,
    labelStyle: const TextStyle(color: foodPantrySecondary),
    floatingLabelStyle: const TextStyle(color: foodPantryPrimary),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: foodPantryBorder),
    ),
  ),
  textTheme: base.textTheme.apply(
    bodyColor: foodPantryPrimary,
    displayColor: foodPantryPrimary,
  ),
);

class FoodFacilityIllustration extends StatelessWidget {
  const FoodFacilityIllustration({super.key});

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _FoodFacilityPainter(),
    child: const AspectRatio(aspectRatio: 336 / 151, child: SizedBox.expand()),
  );
}

class _FoodFacilityPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 336;
    canvas.save();
    canvas.scale(scale, scale);
    final p = Paint()..style = PaintingStyle.fill;
    p.color = const Color(0xff514e3c);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 336, 151), p);
    p.color = const Color(0xff8c7c5c);
    final tent = Path()
      ..moveTo(5, 45)
      ..lineTo(168, 6)
      ..lineTo(331, 45)
      ..lineTo(331, 138)
      ..lineTo(5, 138)
      ..close();
    canvas.drawPath(tent, p);
    p.color = const Color(0xff6b6048);
    canvas.drawRect(const Rect.fromLTWH(5, 106, 326, 32), p);
    p
      ..color = const Color(0xffb6a382)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawLine(const Offset(5, 45), const Offset(331, 45), p);
    canvas.drawLine(const Offset(168, 6), const Offset(168, 138), p);
    for (final x in <double>[40, 95, 241, 296]) {
      canvas.drawLine(Offset(x, 47), Offset(x, 137), p);
    }
    p.style = PaintingStyle.fill;
    for (final x in <double>[18, 72, 218, 272]) {
      canvas.drawRect(Rect.fromLTWH(x, 63, 45, 5), p);
      canvas.drawRect(Rect.fromLTWH(x, 82, 45, 5), p);
      canvas.drawRect(Rect.fromLTWH(x, 101, 45, 5), p);
      p.color = const Color(0xffb79a70);
      canvas.drawRect(Rect.fromLTWH(x + 5, 55, 9, 8), p);
      canvas.drawRect(Rect.fromLTWH(x + 22, 73, 14, 9), p);
      p.color = const Color(0xffb6a382);
    }
    p.color = const Color(0xffc7ae7f);
    canvas.drawCircle(const Offset(168, 35), 8, p);
    canvas.drawRect(const Rect.fromLTWH(164, 38, 8, 18), p);
    p.color = const Color(0xff514e3c);
    final counter = Path()
      ..moveTo(112, 110)
      ..lineTo(224, 110)
      ..lineTo(238, 138)
      ..lineTo(98, 138)
      ..close();
    canvas.drawPath(counter, p);
    p.color = const Color(0xffa68a62);
    for (final x in <double>[124, 158, 192]) {
      canvas.drawRect(Rect.fromLTWH(x, 118, 24, 18), p);
    }
    p.color = const Color(0xffe5dbc2);
    _text(canvas, 'MESS HALL / SUPPLY DEPOT', const Offset(116, 146));
    canvas.restore();
  }

  void _text(Canvas canvas, String text, Offset offset) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontSize: 6,
          color: Color(0xffe5dbc2),
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _FoodFacilityPainter oldDelegate) => false;
}

class FoodMenuCard extends StatelessWidget {
  const FoodMenuCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.child,
    this.classic = false,
  });
  final String title;
  final String description;
  final IconData icon;
  final Widget child;
  final bool classic;

  @override
  Widget build(BuildContext context) {
    final primary = classic ? foodPantryPrimary : const Color(0xff414735);
    final secondary = classic ? foodPantrySecondary : foodFieldSecondary;
    final border = classic ? foodPantryBorder : foodFieldBorder;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: classic ? foodPantryCard : foodFieldCard,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(classic ? 10 : 5),
      ),
      child: Row(
        children: [
          Icon(icon, color: classic ? foodPantryAction : foodFieldButton),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: primary, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: TextStyle(color: secondary, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 124, child: child),
        ],
      ),
    );
  }
}
