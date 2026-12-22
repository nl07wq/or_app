import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/widgets/operation_card.dart';

/// Opt-in presentation for the entry form and its nested editors.
class TrainingEntryBoardScope extends InheritedWidget {
  const TrainingEntryBoardScope({
    super.key,
    required this.enabled,
    required super.child,
  });

  final bool enabled;

  static bool active(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<TrainingEntryBoardScope>()
          ?.enabled ??
      false;

  @override
  bool updateShouldNotify(TrainingEntryBoardScope oldWidget) =>
      enabled != oldWidget.enabled;
}

class TrainingEntryBoard extends StatelessWidget {
  const TrainingEntryBoard({
    super.key,
    required this.title,
    required this.child,
    this.cardKey,
  });

  final String title;
  final Widget child;
  final Key? cardKey;

  @override
  Widget build(BuildContext context) => TrainingEntryBoardScope.active(context)
      ? TrainingPlanChalkboard(key: cardKey, title: title, child: child)
      : OperationCard(key: cardKey, child: child);
}

ThemeData trainingEntryBoardTheme(ThemeData theme) {
  const field = Color(0xff1c2921);
  const border = Color(0xff83967a);
  OutlineInputBorder outline(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(5),
        borderSide: BorderSide(color: color, width: width),
      );
  return theme.copyWith(
    extensions: [
      ...theme.extensions.values.where((e) => e is! OperationSurfaceTheme),
      const OperationSurfaceTheme(useClassicTerminal: true, buttonHeight: 52),
    ],
    scaffoldBackgroundColor: TrainingPlanChalkboard.background,
    cardColor: TrainingPlanChalkboard.surface,
    colorScheme: const ColorScheme.dark(
      primary: Color(0xffc4d4ab),
      onPrimary: field,
      surface: TrainingPlanChalkboard.surface,
      onSurface: TrainingPlanChalkboard.chalk,
      onSurfaceVariant: Color(0xffb9c9ad),
      outline: border,
      outlineVariant: Color(0xff52664f),
      error: Color(0xffffb5a6),
    ),
    textTheme: theme.textTheme.apply(
      fontFamily: 'MPlus1Code',
      bodyColor: TrainingPlanChalkboard.chalk,
      displayColor: TrainingPlanChalkboard.chalk,
    ),
    inputDecorationTheme: InputDecorationTheme(
      constraints: const BoxConstraints(minHeight: 56),
      filled: true,
      fillColor: field,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      labelStyle: const TextStyle(color: Color(0xffc4d4ab), height: 1.4),
      floatingLabelStyle: const TextStyle(color: Color(0xffd9e8bf)),
      border: outline(border),
      enabledBorder: outline(border),
      focusedBorder: outline(const Color(0xffd9e8bf), 2),
      disabledBorder: outline(const Color(0xff526052)),
      errorBorder: outline(const Color(0xffffb5a6)),
      focusedErrorBorder: outline(const Color(0xffffb5a6), 2),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: TrainingPlanChalkboard.chalk,
        backgroundColor: field,
        side: const BorderSide(color: border),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      ),
    ),
  );
}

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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final headingLayout = TextPainter(
        text: TextSpan(text: title, style: heading),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: math.max(1, constraints.maxWidth - 54));
      final headingHeight = headingLayout.height + 4;
      headingLayout.dispose();
      final overlap = math.max(13.0, headingHeight / 2);
      return Padding(
        padding: EdgeInsets.only(top: overlap),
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
                  padding: EdgeInsets.fromLTRB(
                    12,
                    math.max(20.0, headingHeight - overlap + 6),
                    12,
                    12,
                  ),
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
    },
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
