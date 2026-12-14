import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../base_camp_presentation.dart';
import '../base_camp_retro_theme.dart';
import 'base_camp_crt.dart';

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

class BaseCampSaveTerminal extends StatelessWidget {
  const BaseCampSaveTerminal({
    super.key,
    required this.module,
    required this.title,
    this.idleOnly = false,
  });
  final BaseCampSaveModule module;
  final Widget title;
  final bool idleOnly;

  @override
  Widget build(BuildContext context) {
    final current = ModalRoute.isCurrentOf(context) == true;
    final route = ModalRoute.of(context);
    Widget terminal(BuildContext context) => ValueListenableBuilder(
      valueListenable: BaseCampSaveOperation._for(context, module),
      builder: (context, operation, _) {
        if (!current ||
            route?.animation?.status == AnimationStatus.reverse ||
            operation == null ||
            (!identical(operation.route, route) &&
                (operation.route.isActive ||
                    (operation.phase != BaseCampSavePhase.complete &&
                        operation.phase != BaseCampSavePhase.restoring)))) {
          return title;
        }
        if (idleOnly && operation.phase != BaseCampSavePhase.restoring) {
          return const SizedBox.shrink();
        }
        return _SavePhaseDisplay(
          key: ValueKey((operation, operation.phase)),
          module: module,
          phase: operation.phase,
          title: title,
        );
      },
    );

    if (route?.animation case final Animation<double> animation
        when animation.isAnimating) {
      return AnimatedBuilder(
        animation: animation,
        builder: (context, _) => terminal(context),
      );
    }
    return terminal(context);
  }
}

class _SavePhaseDisplay extends StatefulWidget {
  const _SavePhaseDisplay({
    super.key,
    required this.module,
    required this.phase,
    required this.title,
  });
  final BaseCampSaveModule module;
  final BaseCampSavePhase phase;
  final Widget title;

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
      if (widget.phase == BaseCampSavePhase.restoring && time >= 100) {
        _ticker.stop();
      }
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
      BaseCampSavePhase.restoring => _elapsed.value < 100,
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
    if (widget.phase == BaseCampSavePhase.restoring) {
      if (_reduced) return widget.title;
      return ValueListenableBuilder(
        valueListenable: _elapsed,
        child: widget.title,
        builder: (_, elapsed, child) =>
            ClipRect(clipper: _TitleReveal(elapsed), child: child),
      );
    }
    final label = BaseCampSavePainter.label(widget.module, widget.phase);
    return Semantics(
      liveRegion: true,
      label: label,
      child: SizedBox(
        height: 52,
        width: double.infinity,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: BaseCampSavePainter(
              widget.module,
              widget.phase,
              _elapsed,
              reducedMotion: _reduced,
            ),
          ),
        ),
      ),
    );
  }
}

class _TitleReveal extends CustomClipper<Rect> {
  const _TitleReveal(this.elapsed);
  final int elapsed;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(
    0,
    0,
    size.width,
    size.height * (elapsed / 100).clamp(0, 1),
  );

  @override
  bool shouldReclip(_TitleReveal oldClipper) => elapsed != oldClipper.elapsed;
}

class BaseCampSavePainter extends CustomPainter {
  BaseCampSavePainter(
    this.module,
    this.phase,
    this.elapsed, {
    this.reducedMotion = false,
  }) : super(repaint: elapsed);

  final BaseCampSaveModule module;
  final BaseCampSavePhase phase;
  final ValueListenable<int> elapsed;
  final bool reducedMotion;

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
  static final _text = <(String, double), TextPainter>{};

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
    double baseline, {
    bool right = false,
  }) {
    final text = _text.putIfAbsent(
      (value, size),
      () => TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(
            fontFamily: baseCampPixelFontFamily,
            color: BaseCampCrt.phosphor,
            fontSize: size,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: 257),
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

  static Rect _block(int j) => Rect.fromLTWH(52.0 + 13 * j, 19, 10, 10);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const design = Size(320, 52);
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
    const ink = BaseCampCrt.phosphor;
    final reveal = phase == BaseCampSavePhase.writing && !reducedMotion
        ? (time / 100).clamp(0.0, 1.0)
        : 1.0;
    canvas.save();
    canvas.translate(
      (size.width - 320 * scale) / 2,
      (size.height - 52 * scale) / 2,
    );
    canvas.scale(scale);
    canvas.clipRect(Rect.fromLTWH(0, 0, 320, 52 * reveal));
    canvas.drawRect(
      Offset.zero & design,
      Paint()..color = BaseCampCrt.background,
    );
    canvas.drawPath(
      _floppy,
      Paint()
        ..color = ink
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..isAntiAlias = false,
    );
    canvas.drawRect(
      const Rect.fromLTWH(37, 41, 3, 3),
      Paint()
        ..color = complete || busy && (reducedMotion || time ~/ 90 % 2 == 0)
            ? BaseCampCrt.highlight
            : BaseCampCrt.inactive,
    );
    final position = reducedMotion ? 0 : time ~/ 50 % 20;
    for (var j = 0; j < 20; j++) {
      final color = complete
          ? ink
          : failed
          ? BaseCampCrt.error
          : switch ((position - j + 20) % 20) {
              0 => BaseCampCrt.highlight,
              1 => ink,
              2 => ink.withValues(alpha: .55),
              3 => ink.withValues(alpha: .20),
              _ => BaseCampCrt.inactive,
            };
      canvas.drawRect(_block(j), Paint()..color = color);
    }
    if (busy && !reducedMotion) {
      BaseCampCrt.trail(canvas, time, (past) => _block(past ~/ 50 % 20));
      BaseCampCrt.pixel(canvas, _block(position), core: BaseCampCrt.highlight);
    }
    _line(canvas, label(module, phase), 10, 52, 13);
    _line(canvas, module.file, 8, 52, 43);
    _line(
      canvas,
      complete
          ? 'OK'
          : failed
          ? 'ERR'
          : phase == BaseCampSavePhase.verifying
          ? 'CHECK'
          : '',
      8,
      309,
      43,
      right: true,
    );
    BaseCampCrt.scanlines(canvas, design);
    canvas.restore();
  }

  @override
  bool shouldRepaint(BaseCampSavePainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.module != module ||
      oldDelegate.elapsed != elapsed ||
      oldDelegate.reducedMotion != reducedMotion;
}
