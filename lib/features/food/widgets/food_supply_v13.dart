import 'package:flutter/material.dart';

import '../../../core/widgets/operation_card.dart';
import '../../../core/widgets/global_touch_ripple.dart';
import '../../themes/base_camp/base_camp_presentation.dart';
import '../food_nutrition_formatter.dart';
import '../models/food_catalog_models.dart';
import '../models/nutrition_models.dart';
import 'food_thumbnail.dart';

const supplyBackground = Color(0xffb7ab8d);
const supplyHeader = Color(0xff424b37);
const supplyPanel = Color(0xffe4dcc1);
const supplySecondary = Color(0xffded3b7);
const supplyInput = Color(0xfff0e8d1);
const supplyBorder = Color(0xff94876c);
const supplyInk = Color(0xff3e4834);
const supplyMuted = Color(0xff746b53);
const supplyActive = Color(0xff566348);
const supplyLight = Color(0xffe9e1c7);
const supplyPfc = [Color(0xff6c8054), Color(0xffb3985b), Color(0xff78918b)];

class FoodSupplyNutritionLine extends StatelessWidget {
  const FoodSupplyNutritionLine({super.key, required this.nutrition});

  final NutritionSnapshot nutrition;

  @override
  Widget build(BuildContext context) {
    final calories = nutrition.calories;
    final macros = [nutrition.protein, nutrition.fat, nutrition.carbohydrate];
    const colors = [
      supplyInk,
      Color(0xff596c45),
      Color(0xff80612e),
      Color(0xff456c6e),
    ];
    final labels = [
      calories == null
          ? '— kcal'
          : '${FoodNutritionFormatter.calories(calories)} kcal',
      for (var i = 0; i < macros.length; i++)
        '${'PFC'[i]} ${macros[i] == null ? '—' : '${FoodNutritionFormatter.macro(macros[i]!)} g'}',
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final half =
            constraints.maxWidth < MediaQuery.textScalerOf(context).scale(216);
        return Wrap(
          runSpacing: 2,
          children: [
            for (var i = 0; i < labels.length; i++)
              SizedBox(
                width: constraints.maxWidth / (half ? 2 : 4),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    color: colors[i],
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _FoodSupplyScope extends ThemeExtension<_FoodSupplyScope> {
  const _FoodSupplyScope();
  @override
  _FoodSupplyScope copyWith() => this;
  @override
  _FoodSupplyScope lerp(covariant _FoodSupplyScope? other, double t) => this;
}

bool isFoodSupply(BuildContext context) =>
    Theme.of(context).extension<_FoodSupplyScope>() != null;

class FoodSupplyField extends StatelessWidget {
  const FoodSupplyField({
    super.key,
    required this.label,
    required this.child,
    this.accent,
  });

  final String label;
  final Widget child;
  final Color? accent;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: 9,
          color: accent ?? supplyMuted,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 4),
      if (accent case final color?)
        Stack(
          children: [
            child,
            Positioned(
              left: 0,
              top: 3,
              bottom: 3,
              width: 3,
              child: IgnorePointer(child: ColoredBox(color: color)),
            ),
          ],
        )
      else
        child,
    ],
  );
}

class FoodSupplyNutrientGrid extends StatelessWidget {
  const FoodSupplyNutrientGrid({
    super.key,
    required this.basis,
    required this.fields,
  });
  final String basis;
  final List<Widget> fields;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        basis,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
          color: supplyMuted,
        ),
      ),
      const SizedBox(height: 5),
      LayoutBuilder(
        builder: (context, constraints) {
          final columns =
              constraints.maxWidth >=
                  MediaQuery.textScalerOf(context).scale(310)
              ? 4
              : 2;
          final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final field in fields) SizedBox(width: width, child: field),
            ],
          );
        },
      ),
    ],
  );
}

class FoodSupplyNutrientField extends StatelessWidget {
  const FoodSupplyNutrientField({
    super.key,
    required this.label,
    required this.unit,
    required this.color,
    required this.controller,
    required this.onChanged,
    this.focusNode,
  });
  final String label;
  final String unit;
  final Color color;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => FoodSupplyField(
    label: label,
    accent: color,
    child: Semantics(
      label: '$label ($unit)',
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          suffixText: unit,
          suffixStyle: const TextStyle(fontSize: 9, color: supplyMuted),
        ),
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        onChanged: onChanged,
      ).inputFeedback(),
    ),
  );
}

ThemeData foodSupplyTheme(ThemeData base) {
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(4)),
    side: BorderSide(color: supplyBorder),
  );
  const border = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(3)),
    borderSide: BorderSide(color: supplyBorder),
  );
  return ThemeData.light().copyWith(
    shadowColor: Colors.transparent,
    scaffoldBackgroundColor: supplyBackground,
    colorScheme: const ColorScheme.light(
      primary: supplyActive,
      onPrimary: supplyLight,
      secondary: supplyActive,
      onSecondary: supplyLight,
      secondaryContainer: supplyActive,
      onSecondaryContainer: supplyLight,
      surface: supplyPanel,
      onSurface: supplyInk,
      onSurfaceVariant: supplyMuted,
      outline: supplyBorder,
      surfaceContainer: supplySecondary,
      surfaceContainerHighest: Color(0xffcec5a8),
      error: Color(0xff934837),
    ),
    extensions: [
      ...base.extensions.values.where(
        (entry) => entry is! OperationSurfaceTheme,
      ),
      const _FoodSupplyScope(),
      const OperationSurfaceTheme(useClassicTerminal: true, buttonHeight: 44),
    ],
    textTheme: ThemeData.light().textTheme.apply(
      fontFamily: 'Arial',
      fontFamilyFallback: const [
        'Noto Sans JP',
        'Hiragino Sans',
        'Yu Gothic',
        'sans-serif',
      ],
      bodyColor: supplyInk,
      displayColor: supplyInk,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: supplyInput,
      constraints: BoxConstraints(minHeight: 44),
      labelStyle: TextStyle(color: supplyMuted, fontSize: 11),
      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(3)),
        borderSide: BorderSide(color: supplyActive, width: 2),
      ),
    ),
    cardTheme: const CardThemeData(
      color: supplyPanel,
      elevation: 0,
      shape: shape,
    ),
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? supplyActive
              : supplySecondary,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? supplyLight : supplyInk,
        ),
        shape: const WidgetStatePropertyAll(shape),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        minimumSize: const Size(0, 44),
        backgroundColor: supplyActive,
        foregroundColor: supplyLight,
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        backgroundColor: supplySecondary,
        foregroundColor: supplyInk,
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
    ),
  );
}

PreferredSizeWidget? foodSupplyAppBar(
  BuildContext context, {
  required String title,
  required String subtitle,
  Widget? leading,
  Widget Function(Widget)? titleWrapper,
}) {
  if (!BaseCampPresentation.isActive(context)) return null;
  final heading = Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: 2,
        ),
      ),
      Text(subtitle, style: const TextStyle(fontSize: 9, letterSpacing: 2)),
    ],
  );
  return AppBar(
    leading:
        leading ??
        (Navigator.canPop(context) ? const ActionableBackButton() : null),
    surfaceTintColor: Colors.transparent,
    backgroundColor: supplyHeader,
    foregroundColor: supplyLight,
    titleTextStyle: const TextStyle(fontFamily: 'Arial', color: supplyLight),
    centerTitle: true,
    elevation: 0,
    scrolledUnderElevation: 0,
    title: titleWrapper?.call(heading) ?? heading,
  );
}

class FoodSupplyThumbnail extends StatelessWidget {
  const FoodSupplyThumbnail({
    super.key,
    required this.visualKey,
    required this.width,
    required this.height,
  });

  final FoodVisualKey? visualKey;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: visualKey == null
        ? const CustomPaint(painter: _SupplyPackage())
        : FoodThumbnail(visualKey: visualKey, size: width),
  );
}

class _SupplyPackage extends CustomPainter {
  const _SupplyPackage();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(2)),
      paint..color = const Color(0xffb2a382),
    );
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    final scale = (size.width / 43).clamp(0.0, size.height / 49);
    canvas.scale(scale);
    final package = RRect.fromRectAndRadius(
      Rect.fromLTWH(-15.5, -19, 31, 38),
      const Radius.circular(1),
    );
    canvas.drawRRect(package, paint..color = const Color(0xffd8cba8));
    canvas.drawRRect(
      package,
      paint
        ..color = supplyBorder
        ..style = PaintingStyle.stroke,
    );
    canvas.drawLine(
      const Offset(-15, -12),
      const Offset(15, -12),
      paint..color = const Color(0xffb4a88b),
    );
    canvas.drawRect(
      const Rect.fromLTWH(-10.5, -6, 21, 13),
      paint
        ..color = supplyPanel
        ..style = PaintingStyle.fill,
    );
    final label = TextPainter(
      text: const TextSpan(
        text: 'FOOD',
        style: TextStyle(fontFamily: 'Arial', fontSize: 7, color: supplyMuted),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
    label.dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SupplyPackage oldDelegate) => false;
}

class FoodSupplyStrip extends StatelessWidget {
  const FoodSupplyStrip(this.label, {super.key, this.count});
  final String label;
  final int? count;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: supplyHeader,
      borderRadius: BorderRadius.circular(3),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: supplyLight,
              fontSize: 11,
              letterSpacing: 1.4,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (count != null)
          Text(
            '$count'.padLeft(2, '0'),
            style: const TextStyle(
              color: supplyLight,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    ),
  );
}
