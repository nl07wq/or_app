import 'package:flutter/material.dart';

/// Local typography for the BASE CAMP Command Center terminal.
abstract final class CommandConsoleTypography {
  static const family = 'IBMPlexMono';
  static const fallback = <String>['MPlus1Code'];

  static TextStyle label(double size, Color color) => TextStyle(
    fontFamily: family,
    fontFamilyFallback: fallback,
    fontSize: size,
    fontWeight: FontWeight.w600,
    height: 1.4,
    color: color,
  );

  static const TextStyle body = TextStyle(
    fontFamily: family,
    fontFamilyFallback: fallback,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  static TextTheme apply(TextTheme source) {
    final mono = source.apply(fontFamily: family, fontFamilyFallback: fallback);
    return mono.copyWith(
      displayLarge: mono.displayLarge?.copyWith(fontWeight: FontWeight.w700),
      displayMedium: mono.displayMedium?.copyWith(fontWeight: FontWeight.w700),
      displaySmall: mono.displaySmall?.copyWith(fontWeight: FontWeight.w700),
      headlineLarge: mono.headlineLarge?.copyWith(fontWeight: FontWeight.w700),
      headlineMedium: mono.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      headlineSmall: mono.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: mono.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: mono.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      titleSmall: mono.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: mono.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      labelMedium: mono.labelMedium?.copyWith(fontWeight: FontWeight.w500),
      labelSmall: mono.labelSmall?.copyWith(fontWeight: FontWeight.w500),
      bodyLarge: mono.bodyLarge?.copyWith(fontWeight: FontWeight.w400),
      bodyMedium: mono.bodyMedium?.copyWith(fontWeight: FontWeight.w400),
      bodySmall: mono.bodySmall?.copyWith(fontWeight: FontWeight.w400),
    );
  }
}

class CommandConsoleTypographyScope extends StatelessWidget {
  const CommandConsoleTypographyScope({super.key, required this.child});

  final Widget child;

  static bool active(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CommandConsoleScope>() !=
      null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _CommandConsoleScope(
      child: Theme(
        data: theme.copyWith(
          textTheme: CommandConsoleTypography.apply(theme.textTheme),
          primaryTextTheme: CommandConsoleTypography.apply(
            theme.primaryTextTheme,
          ),
        ),
        child: child,
      ),
    );
  }
}

class _CommandConsoleScope extends InheritedWidget {
  const _CommandConsoleScope({required super.child});

  @override
  bool updateShouldNotify(_CommandConsoleScope oldWidget) => false;
}
