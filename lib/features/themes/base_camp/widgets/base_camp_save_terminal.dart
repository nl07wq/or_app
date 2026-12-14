import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../base_camp_presentation.dart';
import '../base_camp_retro_theme.dart';
import 'base_camp_crt.dart';
import '../../../../core/services/device_settings_controller.dart';

enum BaseCampSaveModule {
  status('WRITING STATUS', 'STATUS.DAT'),
  activity('WRITING ACTIVITY', 'ACTIVITY.LOG'),
  food('WRITING FOOD LOG', 'FOOD.LOG'),
  training('RECORDING SESSION', 'TRAINING.LOG');

  const BaseCampSaveModule(this.writing, this.file);
  final String writing;
  final String file;
}

enum BaseCampSavePhase { writing, verifying, complete, error, restoring }

/// The call sites keep ownership of their save Future and navigation. Each
/// ticket may update only its own route's latest operation.
class BaseCampSaveOperation {
  BaseCampSaveOperation._(this._signal, this.route);
  static final _navigators = Expando<Map<BaseCampSaveModule, _SaveSignal>>();

  final _SaveSignal _signal;
  final ModalRoute<dynamic> route;
  BaseCampSavePhase phase = BaseCampSavePhase.writing;
  Timer? _hold;
  bool _popped = false;

  static _SaveSignal _for(BuildContext context, BaseCampSaveModule module) {
    final navigator = Navigator.of(context);
    final modules = _navigators[navigator] ??= {};
    return modules.putIfAbsent(module, _SaveSignal.new);
  }

  static BaseCampSaveOperation? begin(
    BuildContext context,
    BaseCampSaveModule module,
  ) {
    if (!BaseCampPresentation.isActive(context)) return null;
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) return null;
    final signal = _for(context, module);
    signal.value?._hold?.cancel();
    final operation = BaseCampSaveOperation._(signal, route);
    signal.value = operation;
    if (!identical(signal.watchedRoute, route)) {
      signal.watchedRoute = route;
      unawaited(
        route.popped.then((_) {
          if (identical(signal.watchedRoute, route)) signal.watchedRoute = null;
          final current = signal.value;
          if (current != null &&
              identical(current.route, route) &&
              current.phase != BaseCampSavePhase.complete &&
              current.phase != BaseCampSavePhase.restoring) {
            current._hold?.cancel();
            signal.value = null;
          } else if (current != null && identical(current.route, route)) {
            current._popped = true;
            signal.changed();
          }
        }),
      );
    }
    return operation;
  }

  void verifying() => _set(BaseCampSavePhase.verifying);
  void complete() =>
      _set(BaseCampSavePhase.complete, const Duration(milliseconds: 650));
  void fail() =>
      _set(BaseCampSavePhase.error, const Duration(milliseconds: 1000));

  void _set(BaseCampSavePhase next, [Duration? hold]) {
    if (!identical(_signal.value, this)) return;
    if (!route.isActive) {
      _signal.value = null;
      return;
    }
    _hold?.cancel();
    phase = next;
    _signal.changed();
    if (hold == null) return;
    _hold = Timer(hold, () {
      if (!identical(_signal.value, this)) return;
      if (next == BaseCampSavePhase.error) {
        _signal.value = null;
      } else {
        phase = BaseCampSavePhase.restoring;
        _signal.changed();
        _hold = Timer(const Duration(milliseconds: 100), () {
          if (identical(_signal.value, this)) _signal.value = null;
        });
      }
    });
  }
}

class _SaveSignal extends ValueNotifier<BaseCampSaveOperation?> {
  _SaveSignal() : super(null);
  ModalRoute<dynamic>? watchedRoute;
  void changed() => notifyListeners();
}

Widget baseCampSaveTitle(
  BuildContext context,
  BaseCampSaveModule module,
  Widget title,
) => BaseCampPresentation.isActive(context)
    ? BaseCampSaveTerminal(module: module, title: title)
    : title;

class BaseCampSaveTerminal extends StatefulWidget {
  const BaseCampSaveTerminal({
    super.key,
    required this.module,
    required this.title,
    this.idleOnly = false,
  });

  final BaseCampSaveModule module;
  final Widget title;
  // Training's centered flexible-space title shares the route with the owner
  // in AppBar.title, so it must never create a second portal.
  final bool idleOnly;

  @override
  State<BaseCampSaveTerminal> createState() => _BaseCampSaveTerminalState();
}

class _BaseCampSaveTerminalState extends State<BaseCampSaveTerminal> {
  final _portal = OverlayPortalController();
  _SaveSignal? _signal;
  ModalRoute<dynamic>? _route;
  Animation<double>? _animation;
  bool _baseCamp = false;
  bool _queued = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ModalRoute.isCurrentOf(context);
    _baseCamp = BaseCampPresentation.isActive(context);
    _route = ModalRoute.of(context);
    // Secondary animation notifies the surviving route when the covering
    // route finishes its outgoing transition.
    final animation = _route?.secondaryAnimation;
    if (!identical(_animation, animation)) {
      _animation?.removeStatusListener(_statusChanged);
      _animation = animation;
      _animation?.addStatusListener(_statusChanged);
    }
    _bind();
  }

  @override
  void didUpdateWidget(BaseCampSaveTerminal oldWidget) {
    super.didUpdateWidget(oldWidget);
    _bind();
  }

  void _bind() {
    final signal = widget.idleOnly
        ? null
        : BaseCampSaveOperation._for(context, widget.module);
    if (!identical(_signal, signal)) {
      _signal = signal;
    }
    _updatePortal();
  }

  void _statusChanged(AnimationStatus _) {
    if (mounted) setState(() {});
  }

  bool _shouldShow(BaseCampSaveOperation? operation) {
    if (!_baseCamp ||
        _route?.isCurrent != true ||
        _route?.animation?.status == AnimationStatus.reverse ||
        operation == null ||
        operation.phase == BaseCampSavePhase.restoring) {
      return false;
    }
    return identical(operation.route, _route) ||
        ((operation._popped ||
                !operation.route.isActive ||
                operation.route.animation?.status == AnimationStatus.reverse) &&
            operation.phase == BaseCampSavePhase.complete);
  }

  void _updatePortal() {
    // Navigation and operation notifications can arrive during build.
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted) return;
      final visible = _signal != null;
      if (visible == _portal.isShowing) return;
      if (visible) {
        _portal.show();
      } else {
        _portal.hide();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _animation?.removeStatusListener(_statusChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final signal = _signal;
    if (signal == null) return widget.title;
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (context) => ValueListenableBuilder(
        valueListenable: signal,
        builder: (context, operation, _) {
          if (!_shouldShow(operation)) return const SizedBox.shrink();
          const margin = 12.0;
          final safe = MediaQuery.viewPaddingOf(context);
          final obscured = MediaQuery.viewInsetsOf(context);
          // Keep the display centered even when the viewport has asymmetric
          // side insets. The keyboard already covers the bottom safe inset.
          final horizontal =
              margin +
              math.max(
                math.max(safe.left, safe.right),
                math.max(obscured.left, obscured.right),
              );
          return IgnorePointer(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                horizontal,
                math.max(safe.top, obscured.top),
                horizontal,
                math.max(safe.bottom, obscured.bottom) + margin,
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ValueListenableBuilder(
                  valueListenable: DeviceSettingsController.instance,
                  builder: (context, settings, _) => _SavePhaseDisplay(
                    key: ValueKey((operation, operation!.phase)),
                    module: widget.module,
                    phase: operation.phase,
                    negative: settings.baseCampLcdNegative,
                  ),
                ),
              ),
            ),
          );
        },
      ),
      child: widget.title,
    );
  }
}

class _SavePhaseDisplay extends StatefulWidget {
  const _SavePhaseDisplay({
    super.key,
    required this.module,
    required this.phase,
    required this.negative,
  });
  final BaseCampSaveModule module;
  final BaseCampSavePhase phase;
  final bool negative;

  @override
  State<_SavePhaseDisplay> createState() => _SavePhaseDisplayState();
}

class _SavePhaseDisplayState extends State<_SavePhaseDisplay>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  final _elapsed = ValueNotifier(0);
  int _offset = 0;
  bool _reduced = false;
  bool _foreground = true;
  bool _tickerEnabled = true;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker((duration) {
      final time = _offset + duration.inMilliseconds;
      _elapsed.value = time < 100 ? time : time ~/ 10 * 10;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.of(context).accessibleNavigation;
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
    final animated = switch (widget.phase) {
      BaseCampSavePhase.writing || BaseCampSavePhase.verifying => true,

      _ => false,
    };
    if (!_reduced && _foreground && _tickerEnabled && animated) {
      if (!_ticker.isActive) {
        _offset = _elapsed.value;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = BaseCampSavePainter.label(widget.module, widget.phase);
    return Semantics(
      liveRegion: true,
      label: label,
      child: SizedBox(
        height: 96,
        width: 328,
        key: const ValueKey('base-camp-save-overlay'),
        child: RepaintBoundary(
          child: CustomPaint(
            painter: BaseCampSavePainter(
              widget.module,
              widget.phase,
              _elapsed,
              reducedMotion: _reduced,
              negative: widget.negative,
            ),
          ),
        ),
      ),
    );
  }
}

class BaseCampSavePainter extends CustomPainter {
  BaseCampSavePainter(
    this.module,
    this.phase,
    this.elapsed, {
    this.reducedMotion = false,
    this.negative = false,
  }) : super(repaint: elapsed);

  final BaseCampSaveModule module;
  final BaseCampSavePhase phase;
  final ValueListenable<int> elapsed;
  final bool reducedMotion, negative;

  static final _floppy = Path()
    ..moveTo(6, 4)
    ..lineTo(35, 4)
    ..lineTo(42, 11)
    ..lineTo(42, 47)
    ..lineTo(6, 47)
    ..close()
    ..moveTo(12, 4)
    ..lineTo(12, 21)
    ..lineTo(35, 21)
    ..lineTo(35, 4)
    ..moveTo(27, 7)
    ..lineTo(27, 17)
    ..moveTo(12, 47)
    ..lineTo(12, 29)
    ..lineTo(36, 29)
    ..lineTo(36, 47)
    ..moveTo(16, 35)
    ..lineTo(32, 35)
    ..moveTo(16, 40)
    ..lineTo(32, 40);
  static final _text = <(String, double, Color), TextPainter>{};

  static String label(BaseCampSaveModule module, BaseCampSavePhase phase) =>
      switch (phase) {
        BaseCampSavePhase.writing => module.writing,
        BaseCampSavePhase.verifying => 'VERIFYING DATA',
        BaseCampSavePhase.complete => 'WRITE COMPLETE',
        BaseCampSavePhase.error => 'WRITE ERROR',
        BaseCampSavePhase.restoring => '',
      };

  static void _line(
    Canvas canvas,
    String value,
    double size,
    double x,
    double baseline,
    Color ink, {
    bool right = false,
  }) {
    final text = _text.putIfAbsent(
      (value, size, ink),
      () => TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(
            fontFamily: baseCampPixelFontFamily,
            color: ink,
            fontSize: size,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(),
    );
    text.paint(
      canvas,
      Offset(
        right ? x - text.width : x,
        baseline -
            text.computeDistanceToActualBaseline(TextBaseline.alphabetic),
      ),
    );
  }

  static Rect _block(int j) => Rect.fromLTWH(102.0 + 10 * j, 51, 7, 9);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const design = Size(328, 96);
    const housingBounds = Rect.fromLTWH(3, 4, 322, 84);
    final scale = math.min(
      size.width / design.width,
      size.height / design.height,
    );
    final time = elapsed.value;
    final busy =
        phase == BaseCampSavePhase.writing ||
        phase == BaseCampSavePhase.verifying;
    final complete = phase == BaseCampSavePhase.complete;
    final failed = phase == BaseCampSavePhase.error;
    final ink = negative ? BaseCampCrt.phosphor : const Color(0xff34452d);
    final screen = negative ? BaseCampCrt.background : const Color(0xffa4b58c);
    final pending = negative ? BaseCampCrt.highlight : const Color(0xff466a34);
    final inert = negative ? BaseCampCrt.inactive : const Color(0xff7c9068);
    final accent = failed
        ? (negative ? BaseCampCrt.error : const Color(0xff752e1e))
        : pending;
    canvas.save();
    canvas.translate(
      (size.width - design.width * scale) / 2,
      // Anchor the painted border, including the outer half of its stroke.
      size.height - (housingBounds.bottom + 1) * scale,
    );
    canvas.scale(scale);
    final body = RRect.fromRectAndRadius(
      housingBounds,
      const Radius.circular(11),
    );
    canvas.drawShadow(Path()..addRRect(body), Colors.black, 5, false);
    canvas.drawRRect(body, Paint()..color = const Color(0xff292f20));
    canvas.drawRRect(
      body,
      Paint()
        ..color = const Color(0xff858d68)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    for (final point in const [
      Offset(12, 13),
      Offset(316, 13),
      Offset(12, 79),
      Offset(316, 79),
    ]) {
      canvas.drawCircle(point, 1.6, Paint()..color = const Color(0xff9ba482));
    }

    const bay = Rect.fromLTWH(16, 18, 65, 55);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bay, const Radius.circular(5)),
      Paint()..color = const Color(0xff111a11),
    );
    canvas.drawRect(
      const Rect.fromLTWH(57, 25, 12, 41),
      Paint()..color = const Color(0xff36442a),
    );
    final slide = reducedMotion || !busy || phase == BaseCampSavePhase.verifying
        ? 0.0
        : 9 * (1 - (time / 190).clamp(0.0, 1.0));
    canvas.save();
    canvas.clipRect(bay);
    canvas.translate(31 - slide, 26);
    canvas.scale(.82);
    canvas.drawPath(
      _floppy,
      Paint()
        ..color = failed ? BaseCampCrt.error : BaseCampCrt.phosphor
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..isAntiAlias = false,
    );
    canvas.restore();
    canvas.drawRect(
      const Rect.fromLTWH(70, 64, 4, 4),
      Paint()
        ..color = failed
            ? BaseCampCrt.error
            : complete || busy && (reducedMotion || time ~/ 90 % 2 == 0)
            ? BaseCampCrt.highlight
            : BaseCampCrt.inactive,
    );

    const surface = Rect.fromLTWH(95, 19, 214, 54);
    final bezel = RRect.fromRectAndRadius(
      surface.inflate(4),
      const Radius.circular(6),
    );
    canvas.drawRRect(bezel, Paint()..color = const Color(0xff0e160c));
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(surface, const Radius.circular(3)),
    );
    canvas.drawRect(surface, Paint()..color = screen);
    final position = reducedMotion ? 0 : time ~/ 50 % 20;
    for (var j = 0; j < 20; j++) {
      final color = failed
          ? accent
          : complete
          ? ink
          : switch ((position - j + 20) % 20) {
              0 => accent,
              1 => ink,
              2 => Color.lerp(inert, ink, .55)!,
              3 => Color.lerp(inert, ink, .20)!,
              _ => inert,
            };
      canvas.drawRect(_block(j), Paint()..color = color);
    }
    if (busy && !reducedMotion) {
      final x = surface.left + time % 650 / 650 * surface.width;
      canvas.drawRect(
        Rect.fromLTWH(x, surface.top, 2, surface.height),
        Paint()..color = accent.withValues(alpha: .18),
      );
    }
    final title = phase == BaseCampSavePhase.writing
        ? 'SAVING DATA'
        : label(module, phase);
    _line(canvas, title, 11, 103, 38, failed ? accent : ink);
    _line(canvas, module.file, 8, 103, 68, ink);
    final result = complete
        ? 'OK'
        : failed
        ? 'ERR'
        : phase == BaseCampSavePhase.verifying
        ? 'CHECK'
        : 'WRITE';
    _line(canvas, result, 8, 301, 68, failed ? accent : ink, right: true);
    canvas.translate(surface.left, surface.top);
    BaseCampCrt.scanlines(canvas, surface.size);
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(BaseCampSavePainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.module != module ||
      oldDelegate.elapsed != elapsed ||
      oldDelegate.reducedMotion != reducedMotion ||
      oldDelegate.negative != negative;
}
