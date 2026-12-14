import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'base_camp_console.dart';

enum DataLinkLamp { off, working, success, error }

class BaseCampDataLink extends StatefulWidget {
  const BaseCampDataLink({
    super.key,
    required this.lamps,
    required this.status,
    required this.direction,
  });

  final List<DataLinkLamp> lamps;
  final String status;

  /// Positive for export, negative for import, zero while idle.
  final int direction;

  @override
  State<BaseCampDataLink> createState() => _BaseCampDataLinkState();
}

class _BaseCampDataLinkState extends State<BaseCampDataLink>
    with AutomaticKeepAliveClientMixin {
  bool _visible = false;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return BaseCampVisibleReveal(
      selected: true,
      onVisibilityChanged: (value) => setState(() => _visible = value),
      builder: (entry) => _DataLinkFace(
        lamps: widget.lamps,
        status: widget.status,
        direction: _visible ? widget.direction : 0,
        entry: entry,
      ),
    );
  }
}

class _DataLinkFace extends StatefulWidget {
  const _DataLinkFace({
    required this.lamps,
    required this.status,
    required this.direction,
    required this.entry,
  });

  final List<DataLinkLamp> lamps;
  final String status;
  final int direction;
  final Animation<double> entry;

  @override
  State<_DataLinkFace> createState() => _DataLinkFaceState();
}

class _DataLinkFaceState extends State<_DataLinkFace>
    with SingleTickerProviderStateMixin {
  late final _working = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  void _sync() {
    final animate =
        widget.direction != 0 &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        !consoleReducedMotion(context);
    if (animate && !_working.isAnimating) {
      _working.repeat();
    } else if (!animate && _working.isAnimating) {
      _working.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_DataLinkFace oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _working.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('base-camp-data-transfer-unit'),
    decoration: consoleInstrument(),
    padding: const EdgeInsets.all(8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'DATA TRANSFER UNIT',
          style: consoleLabel(11, const Color(0xffcfdab5)),
        ),
        const SizedBox(height: 5),
        Container(
          decoration: consoleRecess,
          padding: const EdgeInsets.all(5),
          child: Column(
            children: [
              Row(
                children: [
                  _terminal('OR-APP'),
                  Expanded(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: const Size.fromHeight(29),
                        painter: _Packet(
                          _working,
                          widget.direction,
                          consoleReducedMotion(context),
                        ),
                      ),
                    ),
                  ),
                  _terminal('CHATGPT'),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                widget.status,
                textAlign: TextAlign.center,
                style: consoleLabel(8),
              ),
            ],
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            for (final (index, label) in const [
              'SOURCE',
              'COPY',
              'INPUT',
              'VERIFY',
              'SAVE',
            ].indexed)
              Expanded(
                child: Semantics(
                  label: '$label: ${widget.lamps[index].name.toUpperCase()}',
                  excludeSemantics: true,
                  child: Column(
                    children: [
                      TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: _color(widget.lamps[index])),
                        duration:
                            widget.lamps[index] == DataLinkLamp.success &&
                                !consoleReducedMotion(context)
                            ? const Duration(milliseconds: 200)
                            : Duration.zero,
                        builder: (context, value, _) => RepaintBoundary(
                          child: CustomPaint(
                            size: const Size(32, 32),
                            painter: _Lamp(
                              widget.entry,
                              _working,
                              index,
                              value!,
                              widget.lamps[index],
                              consoleReducedMotion(context),
                            ),
                          ),
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: consoleLabel(8, const Color(0xffb5c39b)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _terminal(String name) => Container(
    width: 57,
    height: 32,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      border: Border.all(color: consoleGreen),
      borderRadius: BorderRadius.circular(2),
    ),
    child: Text(name, style: consoleLabel(7)),
  );
}

Color _color(DataLinkLamp lamp) => switch (lamp) {
  DataLinkLamp.off => const Color(0xff35452d),
  DataLinkLamp.working => consoleAmber,
  DataLinkLamp.success => const Color(0xff8edb58),
  DataLinkLamp.error => consoleError,
};

class _Lamp extends CustomPainter {
  _Lamp(
    this.entry,
    this.working,
    this.index,
    this.color,
    this.state,
    this.reduced,
  ) : super(
        repaint: state == DataLinkLamp.working
            ? Listenable.merge([entry, working])
            : entry,
      );

  final Animation<double> entry, working;
  final int index;
  final Color color;
  final DataLinkLamp state;
  final bool reduced;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final reveal = ((400 * entry.value - 60 * index) / 160).clamp(0.0, 1.0);
    final pulse = state == DataLinkLamp.working && !reduced
        ? .55 + .45 * math.sin(8 * math.pi * working.value)
        : 1.0;
    final socket = Paint()
      ..color = const Color(0xff10170f).withValues(alpha: reveal);
    canvas.drawCircle(center, 9, socket);
    canvas.drawCircle(
      center,
      9,
      Paint()
        ..color = const Color(0xff89947a).withValues(alpha: reveal)
        ..style = PaintingStyle.stroke,
    );
    if (state != DataLinkLamp.off && reveal > 0) {
      canvas.drawCircle(
        center,
        16,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: reveal * pulse * .44),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: 16)),
      );
    }
    canvas.drawCircle(
      center,
      5.8,
      Paint()
        ..color = Color.lerp(
          _color(DataLinkLamp.off),
          color,
          pulse,
        )!.withValues(alpha: reveal),
    );
  }

  @override
  bool shouldRepaint(_Lamp oldDelegate) =>
      color != oldDelegate.color ||
      state != oldDelegate.state ||
      reduced != oldDelegate.reduced;
}

class _Packet extends CustomPainter {
  _Packet(this.clock, this.direction, this.reduced) : super(repaint: clock);

  final Animation<double> clock;
  final int direction;
  final bool reduced;

  @override
  void paint(Canvas canvas, Size size) {
    final pitch = size.width / 8;
    final step = (clock.value * 30).floor();
    final line = Paint()..color = consoleDivider;
    canvas.drawLine(Offset(3, 20), Offset(size.width - 3, 20), line);
    for (var i = 0; i < 8; i++) {
      final track = direction < 0 ? 7 - i : i;
      final active = direction != 0 && !reduced && (step - track) % 10 < 3;
      canvas.drawRect(
        Rect.fromLTWH(i * pitch + 2, 8, math.max(0, pitch - 4), 5),
        Paint()..color = active ? consoleGreen : const Color(0xff193a20),
      );
    }
    if (direction != 0) {
      final x = size.width / 2;
      final sign = direction.toDouble();
      canvas.drawPath(
        Path()
          ..moveTo(x + 4 * sign, 20)
          ..lineTo(x - 3 * sign, 16)
          ..lineTo(x - 3 * sign, 24)
          ..close(),
        Paint()..color = consoleGreen,
      );
    }
  }

  @override
  bool shouldRepaint(_Packet oldDelegate) =>
      direction != oldDelegate.direction || reduced != oldDelegate.reduced;
}
