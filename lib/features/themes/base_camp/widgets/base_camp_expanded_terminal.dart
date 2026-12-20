import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../base_camp_retro_theme.dart';

class BaseCampExpandedViewport extends StatelessWidget {
  const BaseCampExpandedViewport({
    super.key,
    required this.scrollKey,
    required this.builder,
  });

  final Key scrollKey;
  final Widget Function(double scale) builder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final width = math.min(bounds.maxWidth, 540.0);
      return Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          key: scrollKey,
          child: SizedBox(width: width, child: builder(width / 360)),
        ),
      );
    },
  );
}

/// Page titles and large instrument displays retain the printed pixel face.
/// Other instrument text uses the readable console face.
const consolePixelPageTitles = {
  'OPERATION PROGRESS',
  'STATUS DATA',
  'SUSTAINMENT',
  'COMMAND / SCHEDULE',
};

String consoleInstrumentFont(String text, {bool display = false}) =>
    display || consolePixelPageTitles.contains(text)
    ? baseCampPixelFontFamily
    : 'MPlus1Code';

void consoleInstrumentText(
  Canvas canvas,
  String text,
  double x,
  double baseline,
  double size,
  Color color, {
  TextAlign align = TextAlign.left,
  double? fit,
  double verticalScale = 1,
  bool display = false,
}) => instrumentText(
  canvas,
  text,
  x,
  baseline,
  size,
  color,
  align: align,
  fit: fit,
  verticalScale: verticalScale,
  fontFamily: consoleInstrumentFont(text, display: display),
);

class BaseCampTerminalShrink extends StatelessWidget {
  const BaseCampTerminalShrink({
    super.key,
    required this.scale,
    required this.tooltip,
    required this.label,
    required this.onPressed,
  });

  final double scale;
  final String tooltip, label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Positioned(
    right: 37.5 * scale - 22,
    top: (88.5 - 47) * scale - 22,
    width: 44,
    height: 44,
    child: IconButton(
      key: ValueKey(label),
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      icon: Icon(
        Icons.close_fullscreen,
        size: 19 * scale,
        color: const Color(0xffe3e0c8),
      ),
    ),
  );
}

class BaseCampInstrumentPalette {
  const BaseCampInstrumentPalette(
    this.background,
    this.ink,
    this.muted,
    this.inactive,
    this.border,
  );

  final Color background, ink, muted, inactive, border;

  static const light = BaseCampInstrumentPalette(
    Color(0xffbcc9a5),
    Color(0xff34452d),
    Color(0xff647653),
    Color(0xffa0b18f),
    Color(0xff879a77),
  );
  static const dark = BaseCampInstrumentPalette(
    Color(0xff101a0e),
    Color(0xffb6d578),
    Color(0xff849b70),
    Color(0xff263923),
    Color(0xff526647),
  );
}

RRect instrumentRounded(Rect rect, double radius) =>
    RRect.fromRectAndRadius(rect, Radius.circular(radius));

Paint instrumentStroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width;

void instrumentBox(
  Canvas canvas,
  Rect rect,
  double radius,
  Color fill,
  Color line,
  double width,
) {
  final shape = instrumentRounded(rect, radius);
  canvas.drawRRect(shape, Paint()..color = fill);
  canvas.drawRRect(shape, instrumentStroke(line, width));
}

void instrumentText(
  Canvas canvas,
  String text,
  double x,
  double baseline,
  double size,
  Color color, {
  TextAlign align = TextAlign.left,
  double? fit,
  double verticalScale = 1,
  String fontFamily = 'IBMPlexMono',
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamily == baseCampPixelFontFamily
            ? const [baseCampJapaneseFontFallback]
            : const ['MPlus1Code'],
        fontSize: size,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final scale = fit == null || painter.width <= fit ? 1.0 : fit / painter.width;
  final offset = switch (align) {
    TextAlign.right => painter.width,
    TextAlign.center => painter.width / 2,
    _ => 0.0,
  };
  canvas.save();
  canvas.translate(x - offset * scale, baseline);
  canvas.scale(scale, verticalScale);
  painter.paint(
    canvas,
    Offset(
      0,
      -painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
    ),
  );
  canvas.restore();
  painter.dispose();
}

final _lcdGrids = <Size, Path>{};

void paintInstrumentLcd(
  Canvas canvas,
  Rect rect,
  BaseCampInstrumentPalette palette, {
  required Color border,
  required double strokeWidth,
  double radius = 2,
  Rect? gridInset,
  double gridOpacity = .13,
  double gridStrokeWidth = .35,
}) {
  final shape = instrumentRounded(rect, radius);
  final gridBounds = gridInset ?? rect;
  canvas.drawRRect(shape, Paint()..color = palette.background);
  if (_lcdGrids.length >= 64 && !_lcdGrids.containsKey(gridBounds.size)) {
    _lcdGrids.remove(_lcdGrids.keys.first);
  }
  final path = _lcdGrids.putIfAbsent(gridBounds.size, () {
    final path = Path();
    for (var x = 4.0; x < gridBounds.width; x += 4) {
      path
        ..moveTo(x, 0)
        ..lineTo(x, gridBounds.height);
    }
    for (var y = 4.0; y < gridBounds.height; y += 4) {
      path
        ..moveTo(0, y)
        ..lineTo(gridBounds.width, y);
    }
    return path;
  });
  canvas.save();
  canvas.clipRRect(shape);
  canvas.clipRect(gridBounds);
  canvas.translate(gridBounds.left, gridBounds.top);
  canvas.drawPath(
    path,
    instrumentStroke(
      palette.ink.withValues(alpha: gridOpacity),
      gridStrokeWidth,
    ),
  );
  canvas.restore();
  canvas.drawRRect(shape, instrumentStroke(border, strokeWidth));
}

class BaseCampInstrumentPilotLamp extends StatelessWidget {
  const BaseCampInstrumentPilotLamp({
    super.key,
    required this.active,
    required this.partial,
  });
  final bool active;
  final bool partial;

  @override
  Widget build(BuildContext context) => Container(
    width: 12,
    height: 12,
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(
      color: const Color(0xff485c3f),
      shape: BoxShape.circle,
      border: Border.all(color: const Color(0xff8d9d79), width: .8),
      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 1)],
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: active
            ? const Color(0xffa7d84c)
            : partial
            ? const Color(0xff8d9d79)
            : const Color(0xff273326),
        shape: BoxShape.circle,
      ),
    ),
  );
}

const instrumentDigitSegments = [
  Rect.fromLTWH(3, 0, 18, 4),
  Rect.fromLTWH(20, 3, 4, 17),
  Rect.fromLTWH(20, 23, 4, 17),
  Rect.fromLTWH(3, 40, 18, 4),
  Rect.fromLTWH(0, 23, 4, 17),
  Rect.fromLTWH(0, 3, 4, 17),
  Rect.fromLTWH(3, 20, 18, 4),
];

const _masks = [
  'abcdef',
  'bc',
  'abdeg',
  'abcdg',
  'bcfg',
  'acdfg',
  'acdefg',
  'abc',
  'abcdefg',
  'abcdfg',
];

final _instrumentDigitShapes = <double, List<RRect>>{};

void paintInstrumentDigit(
  Canvas canvas,
  int digit,
  Paint on,
  Paint off, {
  double radius = .65,
}) {
  final segments = _instrumentDigitShapes.putIfAbsent(
    radius,
    () => [
      for (final rect in instrumentDigitSegments)
        instrumentRounded(rect, radius),
    ],
  );
  final mask = _masks[digit];
  for (var i = 0; i < segments.length; i++) {
    canvas.drawRRect(segments[i], mask.contains('abcdefg'[i]) ? on : off);
  }
}
