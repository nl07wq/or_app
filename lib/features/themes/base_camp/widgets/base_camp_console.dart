import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../../core/services/device_settings_controller.dart';
import 'base_camp_crt.dart';
import '../../../../core/theme/command_console_typography.dart';

const consoleGreen = Color(0xff80ef70);
const consolePeak = Color(0xffb6ffa1);
const consoleMuted = Color(0xff648963);
const consolePanel = Color(0xff07150b);
const consoleDivider = Color(0xff357230);
const consoleAmber = Color(0xffd4b65d);
const consoleError = Color(0xffff554d);

TextStyle consoleLabel(double size, [Color color = consoleGreen]) => TextStyle(
  fontFamily: 'PressStart2P',
  fontFamilyFallback: const ['MPlus1Code'],
  fontSize: size,
  height: 1.4,
  color: color,
);

const consoleBody = TextStyle(
  fontFamily: 'MPlus1Code',
  fontWeight: FontWeight.w700,
  fontVariations: [FontVariation('wght', 700)],
  height: 1.5,
  color: consolePeak,
);

bool consoleReducedMotion(BuildContext context) => DeviceSettingsController
    .instance
    .value
    .resolvesReducedMotion(MediaQuery.disableAnimationsOf(context));

/// Leaves scrolling to the supplied workspace. Scanlines are behind
/// the instrument and control widgets, inside the bezel.
class BaseCampConsole extends StatelessWidget {
  const BaseCampConsole({
    super.key,
    required this.title,
    required this.child,
    this.instrument,
    this.themeOverride,
  });

  final String title;
  final Widget child;
  final Widget? instrument;
  final ThemeData Function(ThemeData)? themeOverride;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme.copyWith(
      primary: consoleGreen,
      onPrimary: const Color(0xff102211),
      secondary: consoleAmber,
      onSecondary: const Color(0xff102211),
      surface: consolePanel,
      surfaceContainer: consolePanel,
      surfaceContainerHigh: consolePanel,
      surfaceContainerHighest: consolePanel,
      onSurface: consolePeak,
      onSurfaceVariant: const Color(0xffa2c5a0),
      outline: consoleDivider,
      outlineVariant: const Color(0xff244b28),
      error: consoleError,
    );
    final commandConsole = CommandConsoleTypographyScope.active(context);
    final crtTheme = theme.copyWith(
      colorScheme: colors,
      cardColor: consolePanel,
      textTheme: theme.textTheme.apply(
        fontFamily: commandConsole
            ? CommandConsoleTypography.family
            : 'MPlus1Code',
        fontFamilyFallback: commandConsole
            ? CommandConsoleTypography.fallback
            : null,
        bodyColor: consolePeak,
        displayColor: consoleGreen,
      ),
    );
    return Theme(
      data: themeOverride?.call(crtTheme) ?? crtTheme,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.fromLTRB(10, 5, 10, 3),
        decoration: BoxDecoration(
          color: const Color(0xff6c8059),
          border: Border.all(color: const Color(0xff303e2a), width: 2),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 25,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: const Color(0xff283623),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                'OR-APP // $title',
                style: commandConsole
                    ? CommandConsoleTypography.label(9, const Color(0xffcfdab5))
                    : consoleLabel(9, const Color(0xffcfdab5)),
              ),
            ),
            const SizedBox(height: 5),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xff34432a), width: 3),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: RadialGradient(
                        colors: [Color(0xff163d1c), Color(0xff020c04)],
                        radius: 1,
                      ),
                    ),
                    child: CustomPaint(
                      painter: const BaseCampCrtScanlines(),
                      child: Material(
                        type: MaterialType.transparency,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ?instrument,
                            Expanded(child: child),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
              child: Text(
                '● PWR',
                style: commandConsole
                    ? CommandConsoleTypography.label(8, const Color(0xff212f1b))
                    : consoleLabel(8, const Color(0xff212f1b)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

BoxDecoration consoleInstrument({double radius = 5}) => BoxDecoration(
  gradient: const LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0, .20, 1],
    colors: [Color(0xff626d57), Color(0xff354031), Color(0xff10170f)],
  ),
  border: Border.all(color: const Color(0xff89947a)),
  borderRadius: BorderRadius.circular(radius),
  boxShadow: const [BoxShadow(color: Colors.black54, offset: Offset(0, 3))],
);

const consoleRecess = BoxDecoration(
  color: Color(0xff030c06),
  border: Border.fromBorderSide(BorderSide(color: Color(0xff657251))),
  borderRadius: BorderRadius.all(Radius.circular(3)),
);

/// Starts at half visibility, then pauses only if the region leaves the
/// viewport. Completed reveals no longer listen to scrolling.
class BaseCampVisibleReveal extends StatefulWidget {
  const BaseCampVisibleReveal({
    super.key,
    required this.selected,
    required this.builder,
    this.onVisibilityChanged,
  });

  final bool selected;
  final Widget Function(Animation<double>) builder;
  final ValueChanged<bool>? onVisibilityChanged;

  @override
  State<BaseCampVisibleReveal> createState() => BaseCampVisibleRevealState();
}

class BaseCampVisibleRevealState extends State<BaseCampVisibleReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  )..addStatusListener(_onStatus);
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onStateChange: (state) {
      if (state == AppLifecycleState.hidden ||
          state == AppLifecycleState.paused ||
          state == AppLifecycleState.detached) {
        _entry.stop();
        _reportVisibility(false);
      } else {
        _scheduleCheck();
      }
    },
  );
  List<Listenable> _visibilityChanges = const [];
  bool _listening = false;
  bool _scheduled = false;
  bool _started = false;
  bool _routeCurrent = true;
  bool _tickerEnabled = true;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    // Install the observer even if the widget first lays out offscreen.
    _lifecycle;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    MediaQuery.sizeOf(context);
    _listen(false);
    _visibilityChanges = [
      for (final axis in Axis.values)
        if (Scrollable.maybeOf(context, axis: axis) case final scrollable?)
          scrollable.position,
      ?ModalRoute.of(context)?.animation,
    ];
    _listen();
    _scheduleCheck();
  }

  @override
  void didUpdateWidget(BaseCampVisibleReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleCheck();
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed &&
        widget.onVisibilityChanged == null) {
      _listen(false);
    }
  }

  void _listen([bool enabled = true]) {
    if (enabled == _listening ||
        enabled && _entry.isCompleted && widget.onVisibilityChanged == null) {
      return;
    }
    _listening = enabled;
    for (final source in _visibilityChanges) {
      if (enabled) {
        source.addListener(_scheduleCheck);
      } else {
        source.removeListener(_scheduleCheck);
      }
    }
  }

  void _scheduleCheck() {
    if (_scheduled ||
        _entry.isCompleted && widget.onVisibilityChanged == null) {
      return;
    }
    _scheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _checkVisibility();
    });
    binding.ensureVisualUpdate();
  }

  void _checkVisibility() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (!widget.selected ||
        !_routeCurrent ||
        !_tickerEnabled ||
        lifecycle == AppLifecycleState.hidden ||
        lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.detached) {
      _entry.stop();
      _reportVisibility(false);
      return;
    }
    final reduced = DeviceSettingsController.instance.value
        .resolvesReducedMotion(MediaQuery.disableAnimationsOf(context));
    if (reduced) {
      _entry.value = 1;
      if (widget.onVisibilityChanged == null) return;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    var visible = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    var available = Size(
      math.min(visible.width, screen.width),
      math.min(visible.height, screen.height),
    );
    visible = visible.intersect(screen);
    // The CRT clips vertically, and the outer PageView clips horizontally
    // while switching tabs. Measure both in the same coordinate space.
    for (
      RenderObject? ancestor = box.parent;
      ancestor != null;
      ancestor = ancestor.parent
    ) {
      if (ancestor is! RenderAbstractViewport) continue;
      final bounds = MatrixUtils.transformRect(
        ancestor.getTransformTo(null),
        ancestor.paintBounds,
      );
      available = Size(
        math.min(available.width, bounds.width),
        math.min(available.height, bounds.height),
      );
      visible = visible.intersect(bounds);
    }
    if (visible.isEmpty) {
      _reportVisibility(false);
      _entry.stop();
    } else {
      _reportVisibility(true);
      if (!_entry.isCompleted &&
          !_entry.isAnimating &&
          (_started ||
              visible.width * visible.height >=
                  available.width * available.height * .5)) {
        _started = true;
        _entry.forward();
      }
    }
  }

  void _reportVisibility(bool visible) {
    if (_visible == visible) return;
    _visible = visible;
    widget.onVisibilityChanged?.call(visible);
  }

  @override
  void dispose() {
    _listen(false);
    _lifecycle.dispose();
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_entry);
}
