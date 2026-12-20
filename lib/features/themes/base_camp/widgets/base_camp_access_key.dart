import 'package:flutter/material.dart';

import '../../../../core/theme/command_console_typography.dart';
import '../base_camp_retro_theme.dart';

/// A physical access key with a stationary Material hit and focus region.
class BaseCampAccessKey extends StatefulWidget {
  const BaseCampAccessKey({
    super.key,
    required this.label,
    required this.onPressed,
    this.width = double.infinity,
    this.selected,
    this.visualHeight = 41,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final double width;
  final bool? selected;
  final IconData? icon;
  final double visualHeight;

  @override
  State<BaseCampAccessKey> createState() => _BaseCampAccessKeyState();
}

class _BaseCampAccessKeyState extends State<BaseCampAccessKey> {
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: widget.onPressed,
    statesController: _states,
    style: TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(0, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      foregroundColor: const Color(0xffb6d578),
      overlayColor: Colors.transparent,
      alignment: Alignment.topCenter,
      shape: const RoundedRectangleBorder(),
    ),
    child: SizedBox(
      width: widget.width,
      height: 44,
      child: ColoredBox(
        color: Colors.transparent,
        child: Align(
          alignment: Alignment.topCenter,
          child: ValueListenableBuilder(
            valueListenable: _states,
            builder: (context, states, _) {
              final pressed = states.contains(WidgetState.pressed);
              final focused = states.contains(WidgetState.focused);
              final disabled = states.contains(WidgetState.disabled);
              final light = disabled
                  ? const Color(0xff9eac8e)
                  : const Color(0xffb6d578);
              return AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 100),
                transform: Matrix4.translationValues(0, pressed ? 2 : 0, 0),
                width: double.infinity,
                height: widget.visualHeight,
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 7),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      widget.selected == true
                          ? const Color(0xff40583a)
                          : const Color(0xff35452d),
                      widget.selected == true
                          ? const Color(0xff30482d)
                          : const Color(0xff1b2717),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(
                    color: focused ? light : const Color(0xff758d60),
                    width: 1.3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xff080d08),
                      offset: Offset(0, pressed ? 1 : 3),
                    ),
                  ],
                ),
                foregroundDecoration: _Backlight(
                  pressed ? .24 : .08,
                  intensity: disabled || widget.selected == false ? .34 : 1,
                ),
                child: Center(
                  widthFactor: 1,
                  child: widget.icon != null
                      ? Semantics(
                          label: widget.label,
                          child: Icon(widget.icon, color: light, size: 19),
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.label,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily:
                                  BaseCampConsolePixelScope.active(context)
                                  ? baseCampPixelFontFamily
                                  : CommandConsoleTypography.family,
                              fontFamilyFallback:
                                  BaseCampConsolePixelScope.active(context)
                                  ? const [baseCampJapaneseFontFallback]
                                  : CommandConsoleTypography.fallback,
                              fontWeight:
                                  CommandConsoleTypographyScope.active(context)
                                  ? FontWeight.w600
                                  : null,
                              fontSize: 12,
                              color: light,
                              height: 1,
                            ),
                          ),
                        ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _Backlight extends Decoration {
  const _Backlight(this.opacity, {required this.intensity});

  final double opacity;
  final double intensity;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _BacklightPainter(opacity, intensity);
}

class _BacklightPainter extends BoxPainter {
  _BacklightPainter(this.opacity, this.intensity);

  final double opacity;
  final double intensity;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size!;
    final from = offset + Offset(10, size.height - 6);
    final to = offset + Offset(size.width - 10, size.height - 6);
    if (to.dx <= from.dx) return;
    const light = Color(0xffb6d578);
    canvas.drawLine(
      from,
      to,
      Paint()
        ..color = light.withValues(alpha: opacity * intensity)
        ..strokeWidth = 5,
    );
    canvas.drawLine(
      from,
      to,
      Paint()
        ..color = light.withValues(alpha: intensity)
        ..strokeWidth = 1.2,
    );
  }
}
