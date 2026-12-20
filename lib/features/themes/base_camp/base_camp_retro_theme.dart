import 'package:flutter/material.dart';

const baseCampPixelFontFamily = 'PressStart2P';
const baseCampJapaneseFontFallback = 'DotGothic16';

/// Expanded console copy uses the readable face; display lettering is painted
/// explicitly by the instrument renderers.
class BaseCampExpandedConsoleTypographyScope extends StatelessWidget {
  const BaseCampExpandedConsoleTypographyScope({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: 'MPlus1Code'),
        primaryTextTheme: theme.primaryTextTheme.apply(
          fontFamily: 'MPlus1Code',
        ),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'MPlus1Code'),
        child: child,
      ),
    );
  }
}

/// Pixel typography is confined to the tactical console and its instruments.
class BaseCampConsolePixelScope extends StatelessWidget {
  const BaseCampConsolePixelScope({super.key, required this.child});

  final Widget child;

  static bool active(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ConsolePixelMarker>() != null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _ConsolePixelMarker(
      child: Theme(
        data: theme.copyWith(
          textTheme: theme.textTheme.apply(
            fontFamily: baseCampPixelFontFamily,
            fontFamilyFallback: const [baseCampJapaneseFontFallback],
          ),
          primaryTextTheme: theme.primaryTextTheme.apply(
            fontFamily: baseCampPixelFontFamily,
            fontFamilyFallback: const [baseCampJapaneseFontFallback],
          ),
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(
            fontFamily: baseCampPixelFontFamily,
            fontFamilyFallback: [baseCampJapaneseFontFallback],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _ConsolePixelMarker extends InheritedWidget {
  const _ConsolePixelMarker({required super.child});
  @override
  bool updateShouldNotify(_ConsolePixelMarker oldWidget) => false;
}

class BaseCampTypographyMarker
    extends ThemeExtension<BaseCampTypographyMarker> {
  const BaseCampTypographyMarker();
  @override
  BaseCampTypographyMarker copyWith() => this;
  @override
  BaseCampTypographyMarker lerp(
    covariant BaseCampTypographyMarker? other,
    double t,
  ) => this;
}

/// BASE CAMP-only typography. Colors and component geometry remain inherited
/// from the current application theme; only the type system changes.
abstract final class BaseCampRetroTheme {
  static bool isApplied(ThemeData theme) =>
      theme.extension<BaseCampTypographyMarker>() != null;

  static ThemeData apply(ThemeData base) {
    if (isApplied(base)) {
      return base;
    }
    return base.copyWith(
      textTheme: _textTheme(base.textTheme),
      primaryTextTheme: _textTheme(base.primaryTextTheme),
      extensions: [...base.extensions.values, const BaseCampTypographyMarker()],
    );
  }

  /// Explicit Japanese control style for compact widgets whose intrinsic
  /// measurement must not begin with a platform fallback face.
  static TextStyle japaneseControl(TextStyle? source) =>
      (source ?? const TextStyle()).copyWith(
        fontFamily: 'IBMPlexMono',
        fontFamilyFallback: const <String>['MPlus1Code'],
        fontWeight: FontWeight.w700,
        height: 1.2,
      );

  static TextTheme _textTheme(TextTheme source) => TextTheme(
    displayLarge: _pixel(source.displayLarge, size: 24, height: 1.35),
    displayMedium: _pixel(source.displayMedium, size: 22, height: 1.35),
    displaySmall: _pixel(source.displaySmall, size: 20, height: 1.35),
    headlineLarge: _pixel(source.headlineLarge, size: 20, height: 1.35),
    headlineMedium: _pixel(source.headlineMedium, size: 18, height: 1.35),
    headlineSmall: _pixel(source.headlineSmall, size: 16, height: 1.4),
    titleLarge: _pixel(source.titleLarge, size: 16, height: 1.4),
    titleMedium: _pixel(source.titleMedium, size: 12, height: 1.45),
    titleSmall: _pixel(source.titleSmall, size: 10, height: 1.45),
    bodyLarge: _pixel(source.bodyLarge, size: 12, height: 1.55),
    bodyMedium: _pixel(source.bodyMedium, size: 10, height: 1.55),
    // Small copy uses the same bundled Latin and Japanese font hierarchy.
    bodySmall: _small(source.bodySmall, size: 10, height: 1.5),
    labelLarge: _pixel(source.labelLarge, size: 10, height: 1.45),
    labelMedium: _pixel(source.labelMedium, size: 8, height: 1.5),
    labelSmall: _small(source.labelSmall, size: 9, height: 1.45),
  );

  static TextStyle? _pixel(
    TextStyle? source, {
    required double size,
    required double height,
  }) => source?.copyWith(
    fontFamily: 'IBMPlexMono',
    fontFamilyFallback: const <String>['MPlus1Code'],
    fontSize: size,
    fontWeight: FontWeight.w700,
    height: height,
    letterSpacing: 0,
  );

  static TextStyle? _small(
    TextStyle? source, {
    required double size,
    required double height,
  }) => source?.copyWith(
    fontFamily: 'IBMPlexMono',
    fontFamilyFallback: const <String>['MPlus1Code'],
    fontSize: size,
    fontWeight: FontWeight.w700,
    height: height,
  );
}
