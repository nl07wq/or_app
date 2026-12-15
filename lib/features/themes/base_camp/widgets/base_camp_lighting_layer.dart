import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../base_camp_lighting_configuration.dart';

// Separate repaint region. Static mask geometry and feather pictures are
// reused until an editor edit invalidates that specific subregion.
class BaseCampLightingLayer extends StatefulWidget {
  const BaseCampLightingLayer({
    super.key,
    required this.source,
    required this.configuration,
    required this.target,
    required this.preview,
    this.expectedSize,
    this.clock,
  });

  final ImageProvider source;
  final BaseCampLightingConfiguration? configuration;
  final String target;
  final BaseCampLightingPreview preview;
  final Size? expectedSize;
  final DateTime Function()? clock;

  @override
  State<BaseCampLightingLayer> createState() => _BaseCampLightingLayerState();
}

class _BaseCampLightingLayerState extends State<BaseCampLightingLayer>
    with WidgetsBindingObserver {
  final _images = <String, ui.Image>{};
  final _listeners = <String, (ImageStream, ImageStreamListener)>{};
  final _masks = <BaseCampLightRegion, (int, ui.Image)>{};
  Timer? _minute;
  List<BaseCampLightArea>? _renderedAreas;
  late double _day;
  int _generation = 0;

  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _day = baseCampLightingDayFactor(_now);
    _schedule();
  }

  void _schedule() {
    _minute?.cancel();
    if (!_foreground || widget.preview != BaseCampLightingPreview.auto) return;
    final now = _now;
    _minute = Timer(
      Duration(milliseconds: 60000 - now.second * 1000 - now.millisecond),
      _clockChanged,
    );
  }

  void _clockChanged() {
    final day = baseCampLightingDayFactor(_now);
    if (day != _day && mounted) {
      setState(() => _day = day);
      _queueImages();
    }
    _schedule();
  }

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _clockChanged();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _queueImages();
  }

  @override
  void didUpdateWidget(BaseCampLightingLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source ||
        oldWidget.target != widget.target) {
      _unlisten('source');
    }
    if (oldWidget.preview != widget.preview) {
      _day = baseCampLightingDayFactor(_now);
      _schedule();
      _queueImages();
    }
    if (oldWidget.source != widget.source ||
        oldWidget.target != widget.target ||
        oldWidget.configuration != widget.configuration) {
      final areas = _areas.toList();
      if (oldWidget.source == widget.source &&
          oldWidget.target == widget.target &&
          listEquals(_renderedAreas, areas)) {
        return;
      }
      _renderedAreas = areas;
      final active = _areas.expand((area) => area.regions).toSet();
      for (final region in _masks.keys.toList()) {
        if (!active.contains(region)) _masks.remove(region)?.$2.dispose();
      }
      _queueImages();
    }
  }

  Iterable<BaseCampLightArea> get _areas =>
      (widget.configuration?.areas ?? const <BaseCampLightArea>[]).where(
        (area) => area.target == widget.target && area.enabled,
      );

  void _queueImages() {
    final generation = ++_generation;
    // Keep correction acquisition off the original MAP first-frame path.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _generation) return;
      final areas = _areas.toList();
      _renderedAreas = areas;
      if (areas.isEmpty) {
        for (final id in _listeners.keys.toList()) {
          _unlisten(id);
        }
        return;
      }
      if (widget.preview == BaseCampLightingPreview.night ||
          (widget.preview == BaseCampLightingPreview.auto && _day == 0)) {
        return;
      }
      if (widget.expectedSize == null ||
          areas.any(
            (a) => a.regions.any(
              (r) => a.forRegion(r).mode != BaseCampLightMode.authored,
            ),
          )) {
        _listen('source', widget.source);
      }
      final patches = <String>{
        for (final area in areas)
          for (final region in area.regions)
            if (area.forRegion(region).mode == BaseCampLightMode.authored &&
                area.forRegion(region).enabled)
              ?region.patch,
      };
      for (final id in _listeners.keys.toList()) {
        if (id != 'source' && !patches.contains(id)) _unlisten(id);
      }
      for (final patch in patches) {
        _listen(patch, AssetImage('$baseCampLightingAssetDirectory$patch'));
      }
    });
  }

  void _listen(String key, ImageProvider provider) {
    if (_listeners.containsKey(key)) return;
    final stream = provider.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener(
      (info, _) {
        if (!mounted) {
          info.dispose();
          return;
        }
        setState(() {
          _images.remove(key)?.dispose();
          _images[key] = info.image;
        });
      },
      onError: (Object error, StackTrace? trace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: trace,
            library: 'BASE CAMP lighting',
            context: ErrorDescription('loading $key'),
          ),
        );
      },
    );
    _listeners[key] = (stream, listener);
    stream.addListener(listener);
  }

  void _unlisten(String key) {
    final entry = _listeners.remove(key);
    if (entry != null) entry.$1.removeListener(entry.$2);
    _images.remove(key)?.dispose();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _minute?.cancel();
    for (final key in _listeners.keys.toList()) {
      _unlisten(key);
    }
    for (final mask in _masks.values) {
      mask.$2.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final day = switch (widget.preview) {
      BaseCampLightingPreview.day => 1.0,
      BaseCampLightingPreview.auto => _day,
      BaseCampLightingPreview.night => 0.0,
    };
    final source = _images['source'];
    final size =
        widget.expectedSize ??
        (source == null
            ? null
            : Size(source.width.toDouble(), source.height.toDouble()));
    final areas = _areas
        .where(
          (a) => a.regions.any((region) {
            final e = a.forRegion(region);
            return e.enabled &&
                (day * e.strength > 0 || (1 - day) * e.glow > 0);
          }),
        )
        .toList();
    if (size == null || areas.isEmpty) return const SizedBox.expand();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          key: ValueKey('base-camp-lighting-${widget.target}'),
          painter: _LightPainter(size, day, areas, Map.of(_images), _masks),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _LightPainter extends CustomPainter {
  _LightPainter(this.sourceSize, this.day, this.areas, this.images, this.masks);
  final Size sourceSize;
  final double day;
  final List<BaseCampLightArea> areas;
  final Map<String, ui.Image> images;
  final Map<BaseCampLightRegion, (int, ui.Image)> masks;
  static const _reference = 1254.0;

  ui.Image _mask(BaseCampLightRegion region, int feather) {
    final cached = masks[region];
    if (cached != null && cached.$1 == feather) return cached.$2;
    cached?.$2.dispose();
    final recording = ui.PictureRecorder();
    final canvas = Canvas(recording);
    final bounds = region.bounds;
    final width = (bounds.width * _reference).ceil().clamp(1, 1254);
    final height = (bounds.height * _reference).ceil().clamp(1, 1254);
    canvas.translate(
      -bounds.left * width / bounds.width,
      -bounds.top * height / bounds.height,
    );
    final shape = region.path(
      Rect.fromLTWH(0, 0, width / bounds.width, height / bounds.height),
    );
    final paint = Paint()..color = Colors.white;
    if (feather > 0) {
      paint.maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, feather / 2);
    }
    if (region.role == BaseCampLightRole.halo &&
        region.shape == BaseCampLightShape.ellipse) {
      canvas.save();
      canvas.scale(width / 2, height / 2);
      canvas.translate(
        1 + bounds.left * 2 / bounds.width,
        1 + bounds.top * 2 / bounds.height,
      );
      const samples = 24;
      // Keep the prescribed default curve. Feather edits can then widen
      // or narrow the feather from that setting for this subregion alone.
      final inner = (.45 - (feather - 5) / 125).clamp(0.0, .95);
      final stops = [
        0.0,
        for (var i = 0; i <= samples; i++)
          if (i > 0 || inner > 0) inner + (1 - inner) * i / samples,
      ];
      final colors = [
        Colors.white,
        for (var i = 0; i <= samples; i++)
          if (i > 0 || inner > 0)
            Colors.white.withValues(
              alpha: 1 - (i / samples) * (i / samples) * (3 - 2 * i / samples),
            ),
      ];
      canvas.drawCircle(
        Offset.zero,
        1,
        Paint()..shader = ui.Gradient.radial(Offset.zero, 1, colors, stops),
      );
      canvas.restore();
    } else {
      canvas.drawPath(shape, paint);
    }
    final picture = recording.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    masks[region] = (feather, image);
    return image;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final extent = applyBoxFit(BoxFit.contain, sourceSize, size).destination;
    final frame = Alignment.center.inscribe(extent, Offset.zero & size);
    canvas.save();
    canvas.clipRect(frame);
    canvas.translate(frame.left, frame.top);
    for (final group in areas) {
      for (final region in group.regions) {
        final area = group.forRegion(region);
        if (!area.enabled) continue;
        final opacity = day * area.strength / 100;
        final bounds = region.bounds;
        final destination = Rect.fromLTRB(
          bounds.left * frame.width,
          bounds.top * frame.height,
          bounds.right * frame.width,
          bounds.bottom * frame.height,
        );
        final source = images['source'];
        final patch = area.mode == BaseCampLightMode.authored
            ? images[region.patch]
            : null;
        final texture = patch ?? source;
        if (opacity > 0 &&
            texture != null &&
            (area.mode != BaseCampLightMode.authored || patch != null)) {
          final srcBounds = area.mode == BaseCampLightMode.clone
              ? _sampleBounds(bounds, area.sample)
              : bounds;
          final from = patch == null
              ? Rect.fromLTRB(
                  srcBounds.left * texture.width,
                  srcBounds.top * texture.height,
                  srcBounds.right * texture.width,
                  srcBounds.bottom * texture.height,
                )
              : Rect.fromLTWH(
                  0,
                  0,
                  texture.width.toDouble(),
                  texture.height.toDouble(),
                );
          final alpha = area.mode == BaseCampLightMode.correction
              ? opacity
              : opacity * area.replacement / 100;
          if (alpha > 0) {
            // The picture is local to this mask. It never allocates a
            // full MAP intermediate and applies an identical alpha to sprite
            // and terrain corrections.
            canvas.saveLayer(
              destination,
              Paint()..color = Colors.white.withValues(alpha: alpha),
            );
            canvas.drawImageRect(
              texture,
              from,
              destination,
              Paint()
                ..filterQuality = FilterQuality.medium
                ..colorFilter = _adjust(area),
            );
            final mask = _mask(region, area.feather);
            canvas.drawImageRect(
              mask,
              Rect.fromLTWH(
                0,
                0,
                mask.width.toDouble(),
                mask.height.toDouble(),
              ),
              destination,
              Paint()
                ..blendMode = BlendMode.dstIn
                ..filterQuality = FilterQuality.medium,
            );
            canvas.restore();
          }
        }
        final glow = (1 - day) * area.glow / 100;
        if (glow > 0) {
          canvas.save();
          canvas.clipPath(region.path(Offset.zero & frame.size));
          canvas.drawRect(
            destination,
            Paint()
              ..shader = RadialGradient(
                colors: [
                  const Color(0xffffc06a).withValues(alpha: glow * .48),
                  Colors.transparent,
                ],
              ).createShader(destination),
          );
          canvas.restore();
        }
      }
    }
    canvas.restore();
  }

  static Rect _sampleBounds(Rect target, Offset sample) => Rect.fromLTWH(
    (sample.dx - target.width / 2).clamp(0.0, math.max(0, 1 - target.width)),
    (sample.dy - target.height / 2).clamp(0.0, math.max(0, 1 - target.height)),
    target.width,
    target.height,
  );

  static ColorFilter? _adjust(BaseCampLightArea area) {
    if (area.brightness == 0 && area.warmth == 0 && area.saturation == 100) {
      return null;
    }
    final s = area.saturation / 100;
    final l = 1 + area.brightness / 100;
    final t = area.warmth * .68;
    final r = (1 - s) * .2126 * l;
    final g = (1 - s) * .7152 * l;
    final b = (1 - s) * .0722 * l;
    return ColorFilter.matrix([
      r + s * l,
      g,
      b,
      0,
      t,
      r,
      g + s * l,
      b,
      0,
      0,
      r,
      g,
      b + s * l,
      0,
      -t,
      0,
      0,
      0,
      1,
      0,
    ]);
  }

  @override
  bool shouldRepaint(_LightPainter old) =>
      old.sourceSize != sourceSize ||
      old.day != day ||
      !listEquals(old.areas, areas) ||
      !mapEquals(old.images, images);
}
