import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/services/device_settings_controller.dart';
import '../../../../core/widgets/global_touch_ripple.dart';
import '../../../food/data/water_quick_presets.dart';
import '../base_camp_retro_theme.dart';
import 'base_camp_expanded_terminal.dart';

const _label = Color(0xffb5c39b);
const _green = Color(0xffb6d578);
const _waterLight = Color(0xff90c8b8);
const _font = TextStyle(fontFamily: baseCampPixelFontFamily, color: _label);

class BaseCampHydrationUnit extends StatelessWidget {
  const BaseCampHydrationUnit({
    super.key,
    required this.water,
    required this.target,
    required this.controller,
    required this.saving,
    required this.validationMessage,
    required this.onPreset,
    required this.onSave,
    required this.onChanged,
    required this.onCancel,
  });

  final double? water, target;
  final TextEditingController controller;
  final bool saving;
  final String? validationMessage;
  final ValueChanged<int> onPreset;
  final VoidCallback onSave, onCancel;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 334),
            child: _HydrationHousing(unit: this),
          ),
        ),
      ),
    ),
  );
}

class _HydrationHousing extends StatelessWidget {
  const _HydrationHousing({required this.unit});

  final BaseCampHydrationUnit unit;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: DeviceSettingsController.instance,
    builder: (context, settings, _) {
      final palette = settings.baseCampLcdNegative
          ? BaseCampInstrumentPalette.dark
          : BaseCampInstrumentPalette.light;
      final radius = BorderRadius.circular(9);
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: const Color(0xff858d68), width: 2),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, .20, 1],
            colors: [Color(0xff49543e), Color(0xff292f20), Color(0xff1b2117)],
          ),
        ),
        child: CustomPaint(
          painter: const _HousingDetails(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(17, 9, 17, 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'HYDRATION UNIT',
                        style: _font.copyWith(
                          fontSize: 15,
                          color: const Color(0xffe3e0c8),
                        ),
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.only(right: 5),
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _green,
                        border: Border.all(color: const Color(0xff687d51)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Semantics(
                  label:
                      'CURRENT WATER ${_ml(unit.water)}, TARGET ${_ml(unit.target)}',
                  child: AspectRatio(
                    aspectRatio: 300 / 144,
                    child: RepaintBoundary(
                      child: _WaterDisplay(
                        water: unit.water,
                        target: unit.target,
                        palette: palette,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text('VOLUME INPUT / ml', style: _font.copyWith(fontSize: 9)),
                const SizedBox(height: 7),
                for (var row = 0; row < 2; row++) ...[
                  if (row > 0) const SizedBox(height: 4),
                  Row(
                    children: [
                      for (final amount
                          in WaterQuickPresets.valuesMl
                              .skip(row * 3)
                              .take(3)) ...[
                        if (amount != WaterQuickPresets.valuesMl[row * 3])
                          const SizedBox(width: 6),
                        Expanded(
                          child: _key(
                            '+$amount',
                            unit.saving ? null : () => unit.onPreset(amount),
                          ).actionableFeedback(enabled: !unit.saving),
                        ),
                      ],
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                Text('MANUAL INPUT', style: _font.copyWith(fontSize: 9)),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Expanded(
                      flex: 132,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: CustomPaint(
                          painter: _InputLcd(palette),
                          child: TextField(
                            controller: unit.controller,
                            enabled: !unit.saving,
                            keyboardType: TextInputType.number,
                            onChanged: unit.onChanged,
                            cursorColor: palette.ink,
                            style: _font.copyWith(
                              color: palette.ink,
                              fontSize: 12,
                            ),
                            decoration: InputDecoration(
                              hintText: '--- ml',
                              hintStyle: _font.copyWith(
                                color: palette.muted,
                                fontSize: 10,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              disabledBorder: InputBorder.none,
                              focusedBorder: const OutlineInputBorder(
                                borderSide: BorderSide(color: _green),
                              ),
                              fillColor: Colors.transparent,
                              filled: false,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 11,
                              ),
                            ),
                          ).inputFeedback(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 158,
                      child: ActionableFeedbackRegion(
                        enabled: !unit.saving,
                        deferResolution: true,
                        child: _key(
                          'SAVE WATER',
                          unit.saving ? null : unit.onSave,
                          save: true,
                        ),
                      ),
                    ),
                  ],
                ),
                if (unit.validationMessage case final message?)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      message,
                      style: BaseCampRetroTheme.japaneseControl(
                        const TextStyle(color: Color(0xffe6ae83), fontSize: 12),
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                const Divider(height: 1, color: Color(0xff657251)),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    foregroundColor: _label,
                  ),
                  onPressed: unit.saving ? null : unit.onCancel,
                  child: Text('CANCEL', style: _font.copyWith(fontSize: 11)),
                ).actionableFeedback(role: ActionableFeedbackRole.silent),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _key(
    String label,
    VoidCallback? action, {
    bool save = false,
  }) => SizedBox(
    height: 44,
    child: Material(
      type: MaterialType.transparency,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.zero,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          overlayColor: _green,
        ),
        onPressed: action,
        child: Ink(
          height: 39,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: save ? const Color(0xff30482d) : null,
            gradient: save
                ? null
                : const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xff53634a), Color(0xff303e29)],
                  ),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: save ? const Color(0xff91af72) : const Color(0xff869676),
              width: save ? 1.5 : 1.3,
            ),
            boxShadow: const [
              BoxShadow(color: Color(0xff0c120a), offset: Offset(0, 3)),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (!save)
                const Positioned(
                  left: 2,
                  right: 2,
                  bottom: 4,
                  child: Divider(height: 1, color: Color(0x66839776)),
                ),
              Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: _font.copyWith(
                      fontSize: save ? 13 : 16,
                      color: action == null
                          ? const Color(0xff9ca88b)
                          : save
                          ? _green
                          : const Color(0xffd2ddbb),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _HousingDetails extends CustomPainter {
  const _HousingDetails();

  @override
  void paint(Canvas canvas, Size size) {
    final pin = Paint()..color = const Color(0xff9ca88b);
    for (final x in [9.0, size.width - 9]) {
      for (final y in [9.0, size.height - 9]) {
        canvas.drawCircle(Offset(x, y), 2.4, pin);
      }
    }
  }

  @override
  bool shouldRepaint(_HousingDetails oldDelegate) => false;
}

class _InputLcd extends CustomPainter {
  const _InputLcd(this.palette);

  final BaseCampInstrumentPalette palette;

  @override
  void paint(Canvas canvas, Size size) => paintInstrumentLcd(
    canvas,
    Offset.zero & size,
    palette,
    border: const Color(0xff10170d),
    strokeWidth: 2,
    radius: 3,
    gridOpacity: .15,
    gridStrokeWidth: .4,
  );

  @override
  bool shouldRepaint(_InputLcd oldDelegate) => oldDelegate.palette != palette;
}

String _ml(double? value) =>
    value == null ? '-- ml' : '${value.toStringAsFixed(0)} ml';

class _WaterDisplay extends StatefulWidget {
  const _WaterDisplay({
    required this.water,
    required this.target,
    required this.palette,
  });

  final double? water, target;
  final BaseCampInstrumentPalette palette;

  @override
  State<_WaterDisplay> createState() => _WaterDisplayState();
}

class _WaterDisplayState extends State<_WaterDisplay>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );
  double _from = 0;
  double? _to;
  bool _reducedMotion = false;

  double? get _value =>
      _to == null ? null : _from + (_to! - _from) * _clock.value;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion != _reducedMotion) {
      _reducedMotion = reducedMotion;
      if (reducedMotion) _clock.value = 1;
    }
    if (_to != widget.water) _retarget();
  }

  @override
  void didUpdateWidget(_WaterDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.water != widget.water) _retarget();
  }

  void _retarget() {
    _from = _value ?? 0;
    _to = widget.water;
    if (_reducedMotion || _to == null) {
      _clock.value = 1;
    } else {
      _clock.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _WaterPainter(
      palette: widget.palette,
      target: widget.target,
      end: _to,
      value: () => _value,
      clock: _clock,
    ),
  );
}

class _WaterPainter extends CustomPainter {
  _WaterPainter({
    required this.palette,
    required this.target,
    required this.end,
    required this.value,
    required Listenable clock,
  }) : super(repaint: clock);

  final BaseCampInstrumentPalette palette;
  final double? target, end;
  final double? Function() value;

  static final _segments = [
    for (var i = 0; i < 20; i++) Rect.fromLTWH(23, 18 + (19 - i) * 5.4, 28, 4),
  ];

  static final _glow = Paint()
    ..shader = RadialGradient(
      colors: [
        _waterLight.withValues(alpha: .20),
        _waterLight.withValues(alpha: 0),
      ],
    ).createShader(const Rect.fromLTRB(-1, -1, 1, 1));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 300);
    instrumentBox(
      canvas,
      const Rect.fromLTWH(0, 0, 300, 144),
      5,
      const Color(0xff10170d),
      const Color(0xff657251),
      1.5,
    );
    canvas.save();
    canvas.clipRRect(instrumentRounded(const Rect.fromLTWH(0, 0, 300, 144), 5));
    canvas.translate(40, 70);
    canvas.scale(40, 66);
    canvas.drawCircle(Offset.zero, 1, _glow);
    canvas.restore();
    instrumentBox(
      canvas,
      const Rect.fromLTWH(18, 13, 38, 116),
      3,
      const Color(0xff08120e),
      const Color(0xff648679),
      1.5,
    );

    final amount = value();
    final goal = target;
    final validTarget = goal != null && goal.isFinite && goal > 0 ? goal : null;
    final ratio = amount == null || validTarget == null
        ? null
        : amount / validTarget;
    final scale = validTarget == null
        ? 1
        : math.max(1, ((end ?? 0) / validTarget).ceil());
    final fill = ((ratio ?? 0) / scale).clamp(0.0, 1.0);
    for (var i = 0; i < _segments.length; i++) {
      final segment = _segments[i];
      canvas.drawRect(segment, Paint()..color = const Color(0xff28413a));
      final visible = (fill * _segments.length - i).clamp(0.0, 1.0);
      if (visible > 0) {
        canvas.drawRect(
          Rect.fromLTRB(
            segment.left,
            segment.bottom - segment.height * visible,
            segment.right,
            segment.bottom,
          ),
          Paint()..color = _waterLight,
        );
      }
    }
    double axisY(double fraction) => 125.3 - (20 * 5.4) * fraction;
    for (var i = 0; i <= 4; i++) {
      final y = axisY(i / 4);
      canvas.drawLine(
        Offset(57, y),
        Offset(61, y),
        instrumentStroke(_label, .7),
      );
      instrumentText(
        canvas,
        '${i * 25 * scale}%',
        64,
        y + 2.5,
        6,
        _label,
        fit: 31,
      );
    }
    if (scale > 1) {
      const marker = Color(0xffd4b65d);
      final y = axisY(1 / scale);
      canvas.drawLine(
        Offset(20, y),
        Offset(54, y),
        instrumentStroke(marker, 1.4),
      );
      canvas.drawPath(
        Path()
          ..moveTo(55, y)
          ..lineTo(60, y - 2.5)
          ..lineTo(60, y + 2.5)
          ..close(),
        Paint()..color = marker,
      );
    }

    const muted = Color(0xff9ca88b);
    instrumentText(canvas, 'CURRENT WATER', 104, 20, 9, muted);
    paintInstrumentLcd(
      canvas,
      const Rect.fromLTWH(99, 28, 187, 50),
      palette,
      border: const Color(0xff34452d),
      strokeWidth: 2,
      radius: 3,
      gridOpacity: .15,
      gridStrokeWidth: .4,
    );
    _digits(canvas, amount, palette);
    instrumentText(canvas, 'TARGET', 104, 96, 9, muted);
    instrumentText(
      canvas,
      _ml(validTarget),
      285,
      96,
      13,
      _green,
      align: TextAlign.right,
      fit: 101,
    );
    instrumentText(canvas, 'REMAINING', 104, 116, 9, muted);
    instrumentText(
      canvas,
      _ml(
        end == null || validTarget == null
            ? null
            : math.max(0.0, validTarget - end!),
      ),
      285,
      116,
      13,
      _waterLight,
      align: TextAlign.right,
      fit: 95,
    );
    instrumentText(
      canvas,
      ratio == null ? '--%' : '${(100 * ratio).toStringAsFixed(1)}%',
      285,
      135,
      10,
      _waterLight,
      align: TextAlign.right,
      fit: 150,
    );
    canvas.restore();
  }

  void _digits(
    Canvas canvas,
    double? amount,
    BaseCampInstrumentPalette palette,
  ) {
    instrumentText(
      canvas,
      'ml',
      276,
      62,
      11,
      palette.ink,
      align: TextAlign.right,
    );
    if (amount == null) {
      instrumentText(
        canvas,
        '---',
        247,
        62,
        22,
        palette.ink,
        align: TextAlign.right,
      );
      return;
    }
    final digits = amount.round().toString();
    final width = (digits.length - 1) * 29 + 24;
    final scale = math.min(28 / 44, 132 / (width + 5));
    canvas.save();
    canvas.translate(246 - width * scale, 53 - 22 * scale);
    canvas.scale(scale);
    canvas.transform(Matrix4.skewX(-.105).storage);
    final on = Paint()..color = palette.ink;
    final off = Paint()..color = palette.inactive;
    for (final digit in digits.codeUnits) {
      paintInstrumentDigit(canvas, digit - 48, on, off);
      canvas.translate(29, 0);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WaterPainter oldDelegate) =>
      oldDelegate.target != target ||
      oldDelegate.end != end ||
      oldDelegate.palette != palette;
}
