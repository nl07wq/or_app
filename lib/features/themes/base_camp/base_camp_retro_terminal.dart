import 'package:flutter/material.dart';

import '../../../core/services/device_settings_controller.dart';
import '../../../core/widgets/operation_card.dart';
import 'base_camp_dashboard_page.dart' show BaseCampLcdGrainPainter;
import 'base_camp_presentation.dart';

/// Dashboard-synchronised LCD colours for BASE CAMP field-terminal pages.
@immutable
class BaseCampTerminalPalette {
  const BaseCampTerminalPalette({required this.negative});

  final bool negative;

  static const Color housing = Color(0xff1a2016);
  static const Color housingEdge = Color(0xff77745b);
  static const Color housingShadow = Color(0xff0b0f09);
  static const Color housingForeground = Color(0xffaeb894);

  Color get background =>
      negative ? const Color(0xff273326) : const Color(0xffaeb894);
  Color get field =>
      negative ? const Color(0xff485c3f) : const Color(0xff788a66);
  Color get primaryText =>
      negative ? const Color(0xffaeb894) : const Color(0xff273326);
  Color get auxiliaryText =>
      negative ? const Color(0xff788a66) : const Color(0xff485c3f);
}

class BaseCampTerminalPaletteScope extends InheritedWidget {
  const BaseCampTerminalPaletteScope({
    super.key,
    required this.palette,
    required super.child,
  });

  final BaseCampTerminalPalette palette;

  static BaseCampTerminalPalette of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<BaseCampTerminalPaletteScope>()!
      .palette;

  static BaseCampTerminalPalette? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<BaseCampTerminalPaletteScope>()
      ?.palette;

  @override
  bool updateShouldNotify(BaseCampTerminalPaletteScope oldWidget) =>
      oldWidget.palette.negative != palette.negative;
}

/// Presentation-only wrapper used by approved BASE CAMP routes and their
/// descendants.
/// STANDARD receives the original child without a Theme or layout mutation.
class BaseCampRetroTerminalScreen extends StatelessWidget {
  const BaseCampRetroTerminalScreen({
    super.key,
    required this.child,
    this.screenKey,
  });

  final Widget child;
  final String? screenKey;

  @override
  Widget build(BuildContext context) {
    if (!BaseCampPresentation.isActive(context)) return child;
    if (BaseCampTerminalPaletteScope.maybeOf(context) != null) return child;
    return ValueListenableBuilder<DeviceSettings>(
      valueListenable: DeviceSettingsController.instance,
      builder: (context, settings, _) {
        final palette = BaseCampTerminalPalette(
          negative: settings.baseCampLcdNegative,
        );
        return BaseCampTerminalPaletteScope(
          palette: palette,
          child: BaseCampRetroTerminalPanel(
            key: ValueKey<String>(
              'base-camp-retro-terminal-${screenKey ?? 'screen'}',
            ),
            palette: palette,
            child: Theme(
              data: _terminalTheme(Theme.of(context), palette),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// The shared olive housing. Its foreground decoration never receives input.
class BaseCampRetroTerminalPanel extends StatelessWidget {
  const BaseCampRetroTerminalPanel({
    super.key,
    required this.palette,
    required this.child,
  });

  final BaseCampTerminalPalette palette;
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    key: const ValueKey('base-camp-terminal-housing'),
    color: BaseCampTerminalPalette.housing,
    child: Stack(
      fit: StackFit.expand,
      children: <Widget>[
        child,
        IgnorePointer(
          child: CustomPaint(
            key: const ValueKey('base-camp-terminal-frame-decoration'),
            painter: const _BaseCampTerminalFramePainter(),
          ),
        ),
      ],
    ),
  );
}

/// A bounded 4px LCD display embedded inside the physical housing.
///
/// This widget deliberately owns the grid. The route-level terminal panel is
/// only the device housing and must never paint an LCD across the whole page.
class BaseCampLcdSurface extends StatelessWidget {
  const BaseCampLcdSurface({
    super.key,
    required this.palette,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.displayBuilder,
  });

  final BaseCampTerminalPalette palette;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Widget Function(Widget content)? displayBuilder;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey('base-camp-terminal-lcd-surface'),
    decoration: BoxDecoration(
      color: BaseCampTerminalPalette.housingShadow,
      border: Border.all(color: BaseCampTerminalPalette.housingEdge),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child:
            displayBuilder?.call(Padding(padding: padding, child: child)) ??
            Stack(
              fit: StackFit.passthrough,
              children: <Widget>[
                Positioned.fill(child: ColoredBox(color: palette.background)),
                Padding(padding: padding, child: child),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      key: const ValueKey('base-camp-terminal-lcd-grid'),
                      painter: BaseCampLcdGrainPainter(
                        negative: palette.negative,
                        alpha: .08,
                      ),
                    ),
                  ),
                ),
              ],
            ),
      ),
    ),
  );
}

/// Applies a bounded display only when the current route is inside the shared
/// BASE CAMP terminal scope. STANDARD keeps the original widget unchanged.
class BaseCampTerminalDisplay extends StatelessWidget {
  const BaseCampTerminalDisplay({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.margin = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final palette = BaseCampTerminalPaletteScope.maybeOf(context);
    if (palette == null) return child;
    return Padding(
      padding: margin,
      child: BaseCampLcdSurface(
        palette: palette,
        padding: padding,
        child: child,
      ),
    );
  }
}

/// Bright instrument LCD used by COMMAND CENTER readouts.
///
/// Unlike the legacy terminal display this follows the approved instrument
/// palette exactly. The grid is owned by, and clipped to, the aperture so it
/// can never bleed into the surrounding chassis or physical controls.
class BaseCampInstrumentLcd extends StatelessWidget {
  const BaseCampInstrumentLcd({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(10),
    this.bright = true,
    this.preserveGeometry = false,
    this.applyForeground = true,
  });

  static const Color lightSurface = Color(0xffb9c8a0);
  static const Color lightInk = Color(0xff263c29);
  static const Color lightSecondaryInk = Color(0xff526c4b);
  static const Color lightRecess = Color(0xff4d6148);
  static const Color lightOuterBorder = Color(0xff263a29);

  static Color foregroundFor(BuildContext context, {bool bright = true}) {
    final palette = BaseCampTerminalPaletteScope.of(context);
    if (palette.negative) return BaseCampTerminalPalette.housingForeground;
    return bright ? lightInk : const Color(0xfff0f4df);
  }

  static Color secondaryFor(BuildContext context, {bool bright = true}) {
    final palette = BaseCampTerminalPaletteScope.of(context);
    if (palette.negative) return palette.primaryText;
    return bright ? lightSecondaryInk : const Color(0xffd6dfc3);
  }

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool bright;
  final bool preserveGeometry;
  final bool applyForeground;

  @override
  Widget build(BuildContext context) {
    final palette = BaseCampTerminalPaletteScope.maybeOf(context);
    if (palette == null) return child;
    final surface = palette.negative
        ? (bright ? palette.background : BaseCampTerminalPalette.housing)
        : (bright ? lightSurface : const Color(0xff526c4b));
    final ink = foregroundFor(context, bright: bright);
    final secondaryInk = secondaryFor(context, bright: bright);
    final recess = palette.negative ? palette.auxiliaryText : lightRecess;
    final outer = palette.negative
        ? BaseCampTerminalPalette.housingShadow
        : lightOuterBorder;
    final content = Padding(
      padding: padding,
      child: applyForeground
          ? IconTheme.merge(
              data: IconThemeData(color: ink),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: ink),
                child: child,
              ),
            )
          : child,
    );
    if (preserveGeometry) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: surface,
            border: Border.all(color: outer),
            borderRadius: BorderRadius.circular(4),
          ),
          child: CustomPaint(
            foregroundPainter: BaseCampInstrumentGridPainter(
              color: secondaryInk,
            ),
            child: content,
          ),
        ),
      );
    }
    final aperture = ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Stack(
        fit: StackFit.passthrough,
        children: <Widget>[
          Positioned.fill(child: ColoredBox(color: surface)),
          content,
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                key: const ValueKey('base-camp-instrument-lcd-grid'),
                painter: BaseCampInstrumentGridPainter(color: secondaryInk),
              ),
            ),
          ),
        ],
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: outer,
        border: Border.all(color: outer, width: 1.5),
        borderRadius: BorderRadius.circular(7),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: BaseCampTerminalPalette.housingShadow,
            blurRadius: 2,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: recess,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Padding(padding: const EdgeInsets.all(2), child: aperture),
        ),
      ),
    );
  }
}

class BaseCampInstrumentGridPainter extends CustomPainter {
  const BaseCampInstrumentGridPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: .08)
      ..strokeWidth = .7;
    for (double x = 4; x < size.width; x += 4) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 4; y < size.height; y += 4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant BaseCampInstrumentGridPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Shared section-header styling for terminal-specific modules.
class BaseCampTerminalSectionHeader extends StatelessWidget {
  const BaseCampTerminalSectionHeader({
    super.key,
    required this.child,
    this.indicator = true,
  });

  final Widget child;
  final bool indicator;

  @override
  Widget build(BuildContext context) {
    final palette = BaseCampTerminalPaletteScope.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.field,
        border: Border(bottom: BorderSide(color: palette.auxiliaryText)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: <Widget>[
            if (indicator) ...[
              const BaseCampTerminalIndicator(),
              const SizedBox(width: 7),
            ],
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// Reusable field boundary that preserves the wrapped control's geometry.
class BaseCampLcdField extends StatelessWidget {
  const BaseCampLcdField({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = BaseCampTerminalPaletteScope.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.field,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: palette.auxiliaryText),
      ),
      child: child,
    );
  }
}

/// Opaque physical key used by BASE CAMP feature controls.
///
/// Pointer highlight state is deliberately separate from [selected]. The
/// former is momentary and always clears on release/cancel; the latter is the
/// caller's persisted UI selection. The complete face, including its lower
/// edge, is painted with opaque colours so no parent glass surface can bleed
/// through it.
class BaseCampTerminalMechanicalKey extends StatefulWidget {
  const BaseCampTerminalMechanicalKey({
    super.key,
    required this.child,
    required this.onPressed,
    this.selected = false,
    this.width,
    this.height,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
  });

  final Widget child;
  final VoidCallback? onPressed;
  final bool selected;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;

  @override
  State<BaseCampTerminalMechanicalKey> createState() =>
      _BaseCampTerminalMechanicalKeyState();
}

class _BaseCampTerminalMechanicalKeyState
    extends State<BaseCampTerminalMechanicalKey> {
  bool _held = false;

  void _setHeld(bool value) {
    if (_held == value || !mounted) return;
    setState(() => _held = value);
  }

  @override
  Widget build(BuildContext context) {
    final palette = BaseCampTerminalPaletteScope.of(context);
    final enabled = widget.onPressed != null;
    final depressed = enabled && (_held || widget.selected);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final face = !enabled
        ? palette.auxiliaryText
        : widget.selected
        ? palette.primaryText
        : palette.field;
    final foreground = widget.selected
        ? palette.background
        : enabled
        ? palette.primaryText
        : palette.background;
    final topFace = Color.alphaBlend(
      Colors.white.withValues(alpha: depressed ? .02 : .10),
      face,
    );
    return Semantics(
      button: true,
      enabled: enabled,
      selected: widget.selected,
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: DecoratedBox(
          key: const ValueKey('base-camp-physical-key-frame'),
          decoration: BoxDecoration(
            color: BaseCampTerminalPalette.housingShadow,
            border: Border.all(color: BaseCampTerminalPalette.housingEdge),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(2, 2, 2, 4),
            child: AnimatedContainer(
              key: const ValueKey('base-camp-physical-key-face'),
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 100),
              curve: Curves.easeOut,
              transform: Matrix4.translationValues(0, depressed ? 2 : 0, 0),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[topFace, face],
                ),
                border: Border.all(
                  color: widget.selected
                      ? palette.background
                      : palette.auxiliaryText,
                ),
                borderRadius: BorderRadius.circular(2),
                boxShadow: depressed
                    ? <BoxShadow>[
                        BoxShadow(
                          color: BaseCampTerminalPalette.housingShadow
                              .withValues(alpha: .55),
                          blurRadius: 1,
                          spreadRadius: 1,
                          blurStyle: BlurStyle.inner,
                        ),
                      ]
                    : const <BoxShadow>[
                        BoxShadow(
                          color: BaseCampTerminalPalette.housingShadow,
                          offset: Offset(0, 2),
                        ),
                      ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.onPressed,
                  onHighlightChanged: enabled ? _setHeld : null,
                  child: Padding(
                    padding: widget.padding,
                    child: IconTheme.merge(
                      data: IconThemeData(color: foreground, size: 18),
                      child: DefaultTextStyle.merge(
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: foreground,
                          fontSize: 10,
                        ),
                        child: Center(child: widget.child),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opaque content surface for legacy feature widgets that previously painted
/// their own translucent/glass material. It changes presentation only; the
/// wrapped widget retains its layout, semantics and input behavior.
/// Small non-semantic field-terminal lamp.
class BaseCampTerminalIndicator extends StatelessWidget {
  const BaseCampTerminalIndicator({super.key, this.active = false});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = BaseCampTerminalPaletteScope.of(context);
    return ExcludeSemantics(
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? palette.primaryText : palette.auxiliaryText,
          border: Border.all(color: palette.primaryText, width: .7),
        ),
      ),
    );
  }
}

ThemeData _terminalTheme(ThemeData base, BaseCampTerminalPalette palette) {
  final extensions = base.extensions.values.toList(growable: true)
    ..removeWhere((extension) => extension is OperationSurfaceTheme)
    ..add(
      OperationSurfaceTheme(
        useClassicTerminal: true,
        buttonForegroundColor: palette.primaryText,
        buttonDisabledForegroundColor: palette.background.withValues(
          alpha: .65,
        ),
      ),
    );
  final scheme = base.colorScheme.copyWith(
    primary: palette.primaryText,
    onPrimary: palette.background,
    secondary: palette.auxiliaryText,
    onSecondary: palette.background,
    surface: palette.background,
    onSurface: palette.primaryText,
    surfaceContainerLowest: palette.background,
    surfaceContainerLow: palette.field,
    surfaceContainer: palette.field,
    surfaceContainerHigh: palette.field,
    surfaceContainerHighest: palette.field,
    outline: palette.auxiliaryText,
    outlineVariant: palette.auxiliaryText.withValues(alpha: .72),
  );
  final textTheme = base.textTheme.apply(
    bodyColor: palette.primaryText,
    displayColor: palette.primaryText,
  );
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: palette.background,
    cardColor: palette.field,
    dividerColor: palette.auxiliaryText,
    textTheme: textTheme,
    primaryTextTheme: base.primaryTextTheme.apply(
      bodyColor: palette.primaryText,
      displayColor: palette.primaryText,
    ),
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: BaseCampTerminalPalette.housing,
      foregroundColor: BaseCampTerminalPalette.housingForeground,
      surfaceTintColor: Colors.transparent,
      shadowColor: BaseCampTerminalPalette.housingShadow,
    ),
    cardTheme: base.cardTheme.copyWith(
      color: palette.field,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(7),
        side: BorderSide(color: palette.auxiliaryText),
      ),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      filled: true,
      fillColor: palette.field,
      labelStyle: TextStyle(color: palette.primaryText),
      hintStyle: TextStyle(color: palette.auxiliaryText),
      enabledBorder: _fieldBorder(palette.auxiliaryText),
      focusedBorder: _fieldBorder(palette.primaryText, width: 1.4),
      disabledBorder: _fieldBorder(
        palette.auxiliaryText.withValues(alpha: .55),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: (base.elevatedButtonTheme.style ?? const ButtonStyle()).copyWith(
        backgroundColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.disabled)) {
            return palette.auxiliaryText;
          }
          if (states.contains(WidgetState.pressed) ||
              states.contains(WidgetState.selected)) {
            return palette.primaryText;
          }
          return palette.field;
        }),
        foregroundColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.pressed) ||
              states.contains(WidgetState.selected)) {
            return palette.background;
          }
          return states.contains(WidgetState.disabled)
              ? palette.background.withValues(alpha: .65)
              : palette.primaryText;
        }),
        surfaceTintColor: const WidgetStatePropertyAll<Color>(
          Colors.transparent,
        ),
        side: WidgetStatePropertyAll<BorderSide>(
          BorderSide(color: palette.auxiliaryText),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: (base.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(
        backgroundColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.disabled)) {
            return palette.auxiliaryText;
          }
          if (states.contains(WidgetState.pressed) ||
              states.contains(WidgetState.selected)) {
            return palette.primaryText;
          }
          return palette.field;
        }),
        foregroundColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.pressed) ||
              states.contains(WidgetState.selected)) {
            return palette.background;
          }
          return states.contains(WidgetState.disabled)
              ? palette.background.withValues(alpha: .65)
              : palette.primaryText;
        }),
        side: WidgetStatePropertyAll<BorderSide>(
          BorderSide(color: palette.auxiliaryText),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: (base.textButtonTheme.style ?? const ButtonStyle()).copyWith(
        foregroundColor: WidgetStatePropertyAll<Color>(palette.primaryText),
        overlayColor: WidgetStatePropertyAll<Color>(
          palette.primaryText.withValues(alpha: .10),
        ),
      ),
    ),
    dialogTheme: base.dialogTheme.copyWith(
      backgroundColor: palette.background,
      surfaceTintColor: Colors.transparent,
      shadowColor: BaseCampTerminalPalette.housingShadow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(7),
        side: BorderSide(color: palette.auxiliaryText),
      ),
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: palette.background,
      modalBackgroundColor: palette.background,
      surfaceTintColor: Colors.transparent,
      shadowColor: BaseCampTerminalPalette.housingShadow,
    ),
    popupMenuTheme: base.popupMenuTheme.copyWith(
      color: palette.background,
      surfaceTintColor: Colors.transparent,
      textStyle: TextStyle(color: palette.primaryText),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(color: palette.auxiliaryText),
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      textStyle: TextStyle(color: palette.primaryText),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.field,
        enabledBorder: _fieldBorder(palette.auxiliaryText),
        focusedBorder: _fieldBorder(palette.primaryText, width: 1.4),
      ),
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll<Color>(palette.background),
        surfaceTintColor: const WidgetStatePropertyAll<Color>(
          Colors.transparent,
        ),
        side: WidgetStatePropertyAll<BorderSide>(
          BorderSide(color: palette.auxiliaryText),
        ),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll<Color>(palette.background),
        surfaceTintColor: const WidgetStatePropertyAll<Color>(
          Colors.transparent,
        ),
        side: WidgetStatePropertyAll<BorderSide>(
          BorderSide(color: palette.auxiliaryText),
        ),
      ),
    ),
    listTileTheme: base.listTileTheme.copyWith(
      textColor: palette.primaryText,
      iconColor: palette.primaryText,
      selectedColor: palette.background,
      selectedTileColor: palette.primaryText,
    ),
    dividerTheme: base.dividerTheme.copyWith(
      color: palette.auxiliaryText,
      space: 1,
      thickness: 1,
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.field,
      selectedColor: palette.primaryText,
      disabledColor: palette.auxiliaryText,
      labelStyle: TextStyle(color: palette.primaryText),
      secondaryLabelStyle: TextStyle(color: palette.background),
      side: BorderSide(color: palette.auxiliaryText),
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
    ),
    iconTheme: base.iconTheme.copyWith(color: palette.primaryText),
    sliderTheme: base.sliderTheme.copyWith(
      activeTrackColor: palette.primaryText,
      inactiveTrackColor: palette.auxiliaryText,
      thumbColor: palette.primaryText,
      overlayColor: palette.primaryText.withValues(alpha: .12),
    ),
    switchTheme: base.switchTheme.copyWith(
      thumbColor: WidgetStateProperty.resolveWith<Color>((states) {
        if (states.contains(WidgetState.selected)) return palette.background;
        return palette.auxiliaryText;
      }),
      trackColor: WidgetStateProperty.resolveWith<Color>((states) {
        if (states.contains(WidgetState.selected)) return palette.primaryText;
        return palette.field;
      }),
      trackOutlineColor: WidgetStatePropertyAll<Color>(palette.auxiliaryText),
    ),
    checkboxTheme: base.checkboxTheme.copyWith(
      fillColor: WidgetStateProperty.resolveWith<Color>((states) {
        if (states.contains(WidgetState.selected)) return palette.primaryText;
        return palette.field;
      }),
      checkColor: WidgetStatePropertyAll<Color>(palette.background),
      side: BorderSide(color: palette.auxiliaryText),
    ),
    radioTheme: base.radioTheme.copyWith(
      fillColor: WidgetStateProperty.resolveWith<Color>((states) {
        if (states.contains(WidgetState.selected)) return palette.primaryText;
        return palette.auxiliaryText;
      }),
    ),
    floatingActionButtonTheme: base.floatingActionButtonTheme.copyWith(
      backgroundColor: palette.field,
      foregroundColor: palette.primaryText,
      focusColor: palette.primaryText.withValues(alpha: .12),
      hoverColor: palette.primaryText.withValues(alpha: .08),
      splashColor: palette.primaryText.withValues(alpha: .12),
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(color: palette.auxiliaryText),
      ),
    ),
    datePickerTheme: base.datePickerTheme.copyWith(
      backgroundColor: palette.background,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: palette.field,
      headerForegroundColor: palette.primaryText,
      dayForegroundColor: WidgetStateProperty.resolveWith<Color>((states) {
        if (states.contains(WidgetState.selected)) return palette.background;
        return palette.primaryText;
      }),
      dayBackgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) return palette.primaryText;
        return null;
      }),
      todayForegroundColor: WidgetStatePropertyAll<Color>(palette.primaryText),
      todayBorder: BorderSide(color: palette.primaryText),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(color: palette.auxiliaryText),
      ),
    ),
    timePickerTheme: base.timePickerTheme.copyWith(
      backgroundColor: palette.background,
      dialBackgroundColor: palette.field,
      dialHandColor: palette.primaryText,
      dialTextColor: palette.primaryText,
      hourMinuteColor: palette.field,
      hourMinuteTextColor: palette.primaryText,
      entryModeIconColor: palette.primaryText,
      dayPeriodColor: palette.field,
      dayPeriodTextColor: palette.primaryText,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(color: palette.auxiliaryText),
      ),
    ),
    extensions: extensions,
  );
}

OutlineInputBorder _fieldBorder(Color color, {double width = 1}) =>
    OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(color: color, width: width),
    );

class _BaseCampTerminalFramePainter extends CustomPainter {
  const _BaseCampTerminalFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final outer = Paint()
      ..color = BaseCampTerminalPalette.housingEdge
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final inner = Paint()
      ..color = BaseCampTerminalPalette.housingShadow.withValues(alpha: .8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(2, 2, size.width - 4, size.height - 4),
        const Radius.circular(10),
      ),
      outer,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(5, 5, size.width - 10, size.height - 10),
        const Radius.circular(7),
      ),
      inner,
    );
    final screw = Paint()..color = BaseCampTerminalPalette.housingEdge;
    for (final point in <Offset>[
      const Offset(8, 8),
      Offset(size.width - 8, 8),
      Offset(8, size.height - 8),
      Offset(size.width - 8, size.height - 8),
    ]) {
      canvas.drawCircle(point, 1.7, screw);
    }
  }

  @override
  bool shouldRepaint(covariant _BaseCampTerminalFramePainter oldDelegate) =>
      false;
}
