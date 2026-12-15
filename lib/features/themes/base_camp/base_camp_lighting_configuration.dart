import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'base_camp_lighting_presets.dart';

const baseCampLightingAssetDirectory =
    'assets/images/themes/base_camp/lighting/';
const baseCampLightingArtwork = 'base_camp_map_v3.png';
const baseCampLightingTargets = [
  'terrain',
  'food',
  'training',
  'command-center',
  'status',
  'activity',
];

final _patchNames = (jsonDecode(baseCampLightingPresetJson) as List)
    .expand((area) => area['regions'] as List)
    .map((region) => region['patch'] as String)
    .toSet();

enum BaseCampLightingPreview { day, auto, night }

double baseCampLightingDayFactor(DateTime local) {
  final minute = local.hour * 60 + local.minute;
  // The existing MAP phase changes at 06:00 and 18:00. Center
  // the lighting crossfade on those boundaries, using the same local clock.
  final t = math
      .min((minute - 300) / 120, (1140 - minute) / 120)
      .clamp(0.0, 1.0)
      .toDouble();
  return t * t * (3 - 2 * t);
}

enum BaseCampLightShape { ellipse, polygon }

enum BaseCampLightMode { authored, correction, clone }

enum BaseCampLightRole { core, halo, spill }

class BaseCampLightRegion {
  BaseCampLightRegion(
    this.shape,
    Iterable<Offset> points, {
    this.patch,
    BaseCampLightRole? role,
    this.effects = const {},
    Rect? authoredBounds,
  }) : points = List.unmodifiable(points),
       role =
           role ??
           (shape == BaseCampLightShape.ellipse
               ? BaseCampLightRole.core
               : BaseCampLightRole.spill),
       authoredBounds = authoredBounds ?? _bounds(points);

  final BaseCampLightShape shape;
  final List<Offset> points;
  final String? patch;
  final Rect authoredBounds;
  final BaseCampLightRole role;
  final Map<String, Object> effects;
  Rect get bounds => _bounds(points);

  static Rect _bounds(Iterable<Offset> points) => Rect.fromLTRB(
    points.map((p) => p.dx).reduce(math.min),
    points.map((p) => p.dy).reduce(math.min),
    points.map((p) => p.dx).reduce(math.max),
    points.map((p) => p.dy).reduce(math.max),
  );

  Path path(Rect frame) {
    Offset map(Offset p) => Offset(
      frame.left + p.dx * frame.width,
      frame.top + p.dy * frame.height,
    );
    return shape == BaseCampLightShape.ellipse
        ? (Path()..addOval(
            Rect.fromPoints(map(bounds.topLeft), map(bounds.bottomRight)),
          ))
        : (Path()..addPolygon(points.map(map).toList(), true));
  }

  BaseCampLightRegion withPoints(
    Iterable<Offset> coordinates, {
    BaseCampLightShape? type,
  }) => BaseCampLightRegion(
    type ?? shape,
    coordinates,
    patch: patch,
    authoredBounds: authoredBounds,
    role: role,
    effects: effects,
  );

  BaseCampLightRegion withEffects(Map<String, Object> values) =>
      BaseCampLightRegion(
        shape,
        points,
        patch: patch,
        role: role,
        effects: Map.unmodifiable({...effects, ...values}),
        authoredBounds: authoredBounds,
      );

  Map<String, Object?> toJson() => {
    'shape': shape.name,
    'points': points.map((p) => [p.dx, p.dy]).toList(),
    if (role !=
        (shape == BaseCampLightShape.ellipse
            ? BaseCampLightRole.core
            : BaseCampLightRole.spill))
      'role': role.name,
    if (effects.isNotEmpty) 'effects': effects,
    if (patch != null) ...{
      'patch': patch,
      'authoredBounds': [
        authoredBounds.left,
        authoredBounds.top,
        authoredBounds.right,
        authoredBounds.bottom,
      ],
    },
  };

  static BaseCampLightRegion parse(Map raw) {
    final shape = BaseCampLightShape.values.byName(raw['shape'] as String);
    final points = (raw['points'] as List).map(_point).toList();
    final patch = raw['patch'] as String?;
    if (points.length > 40 ||
        (shape == BaseCampLightShape.ellipse
            ? points.length != 2
            : points.length < 3) ||
        points.toSet().length != points.length ||
        (patch != null && !_patchNames.contains(patch))) {
      throw const FormatException('Invalid light region');
    }
    final authored = raw['authoredBounds'] as List?;
    final region = BaseCampLightRegion(
      shape,
      points,
      patch: patch,
      role: raw['role'] == null
          ? null
          : BaseCampLightRole.values.byName(raw['role'] as String),
      effects: _parseEffects(raw['effects']),
      authoredBounds: authored == null
          ? null
          : Rect.fromPoints(
              _point(authored.sublist(0, 2)),
              _point(authored.sublist(2)),
            ),
    );
    if (region.bounds.width < .0005 ||
        region.bounds.height < .0005 ||
        region.authoredBounds.isEmpty) {
      throw const FormatException('Empty light region');
    }
    if (shape == BaseCampLightShape.polygon) {
      var area = 0.0;
      for (var i = 0; i < points.length; i++) {
        final a = points[i];
        final b = points[(i + 1) % points.length];
        area += a.dx * b.dy - b.dx * a.dy;
      }
      if (area.abs() < 1e-7) throw const FormatException('Invalid polygon');
    }
    return region;
  }
}

Map<String, Object> _parseEffects(Object? raw) {
  if (raw == null) return const {};
  final result = Map<String, Object>.from(raw as Map);
  const bounds = {
    'strength': (0, 100),
    'brightness': (-100, 100),
    'warmth': (-100, 100),
    'saturation': (0, 200),
    'feather': (0, 64),
    'replacement': (0, 100),
    'glow': (0, 100),
  };
  for (final MapEntry(:key, :value) in result.entries) {
    if (bounds[key] case (final min, final max)) {
      if (value is! int || value < min || value > max) {
        throw FormatException(key);
      }
    } else if (key == 'mode') {
      BaseCampLightMode.values.byName(value as String);
    } else if (key == 'sample') {
      result[key] = List<num>.unmodifiable(value as List);
      _point(value);
    } else if (key != 'enabled' || value is! bool) {
      throw FormatException(key);
    }
  }
  return Map.unmodifiable(result);
}

class BaseCampLightArea {
  BaseCampLightArea({
    required this.id,
    required this.name,
    required this.target,
    required Iterable<BaseCampLightRegion> regions,
    this.enabled = true,
    this.strength = 100,
    this.brightness = 0,
    this.warmth = 0,
    this.saturation = 100,
    this.feather = 5,
    this.replacement = 100,
    this.glow = 0,
    this.mode = BaseCampLightMode.authored,
    this.sample = const Offset(.5, .5),
  }) : regions = List.unmodifiable(regions);

  final String id, name, target;
  final List<BaseCampLightRegion> regions;
  final bool enabled;
  final int strength,
      brightness,
      warmth,
      saturation,
      feather,
      replacement,
      glow;
  final BaseCampLightMode mode;
  final Offset sample;

  BaseCampLightArea forRegion(BaseCampLightRegion region) {
    final e = region.effects;
    if (e.isEmpty) return this;
    return copyWith(
      enabled: e['enabled'] as bool?,
      strength: e['strength'] as int?,
      brightness: e['brightness'] as int?,
      warmth: e['warmth'] as int?,
      saturation: e['saturation'] as int?,
      feather: e['feather'] as int?,
      replacement: e['replacement'] as int?,
      glow: e['glow'] as int?,
      mode: e['mode'] == null
          ? null
          : BaseCampLightMode.values.byName(e['mode'] as String),
      sample: e['sample'] == null ? null : _point(e['sample']),
    );
  }

  BaseCampLightArea copyWith({
    String? id,
    String? name,
    String? target,
    Iterable<BaseCampLightRegion>? regions,
    bool? enabled,
    int? strength,
    int? brightness,
    int? warmth,
    int? saturation,
    int? feather,
    int? replacement,
    int? glow,
    BaseCampLightMode? mode,
    Offset? sample,
  }) => BaseCampLightArea(
    id: id ?? this.id,
    name: name ?? this.name,
    target: target ?? this.target,
    regions: regions ?? this.regions,
    enabled: enabled ?? this.enabled,
    strength: strength ?? this.strength,
    brightness: brightness ?? this.brightness,
    warmth: warmth ?? this.warmth,
    saturation: saturation ?? this.saturation,
    feather: feather ?? this.feather,
    replacement: replacement ?? this.replacement,
    glow: glow ?? this.glow,
    mode: mode ?? this.mode,
    sample: sample ?? this.sample,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'target': target,
    'enabled': enabled,
    'strength': strength,
    'brightness': brightness,
    'warmth': warmth,
    'saturation': saturation,
    'feather': feather,
    'replacement': replacement,
    'glow': glow,
    'mode': mode.name,
    'sample': [sample.dx, sample.dy],
    'regions': regions.map((r) => r.toJson()).toList(),
  };

  static BaseCampLightArea parse(Map raw, {bool preset = false}) {
    final id = raw['id'] as String;
    final name = raw['name'] as String;
    final target = raw['target'] as String;
    final regions = (raw['regions'] as List)
        .map((x) => BaseCampLightRegion.parse(x as Map))
        .toList();
    if (!RegExp(r'^[a-zA-Z0-9-]{1,48}$').hasMatch(id) ||
        name.trim().isEmpty ||
        name.length > 80 ||
        !baseCampLightingTargets.contains(target) ||
        regions.isEmpty ||
        regions.length > 8) {
      throw const FormatException('Invalid light area');
    }
    int setting(String key, int min, int max, int fallback) {
      if (preset && !raw.containsKey(key)) return fallback;
      final value = raw[key];
      if (value is! int || value < min || value > max) {
        throw FormatException(key);
      }
      return value;
    }

    return BaseCampLightArea(
      id: id,
      name: name,
      target: target,
      regions: regions,
      enabled: preset || raw['enabled'] as bool,
      strength: setting('strength', 0, 100, 100),
      brightness: setting('brightness', -100, 100, 0),
      warmth: setting('warmth', -100, 100, 0),
      saturation: setting('saturation', 0, 200, 100),
      feather: setting('feather', 0, 64, 5),
      replacement: setting('replacement', 0, 100, 100),
      glow: setting('glow', 0, 100, 0),
      mode: preset
          ? BaseCampLightMode.authored
          : BaseCampLightMode.values.byName(raw['mode'] as String),
      sample: preset ? const Offset(.5, .5) : _point(raw['sample']),
    );
  }
}

Offset _point(Object? value) {
  if (value is! List ||
      value.length != 2 ||
      value.any((n) => n is! num || !n.isFinite || n < 0 || n > 1)) {
    throw const FormatException('Invalid normalized point');
  }
  return Offset((value[0] as num).toDouble(), (value[1] as num).toDouble());
}

class BaseCampLightingConfiguration {
  BaseCampLightingConfiguration(Iterable<BaseCampLightArea> areas)
    : areas = List.unmodifiable(areas);
  final List<BaseCampLightArea> areas;

  static final defaults = BaseCampLightingConfiguration(
    (jsonDecode(baseCampLightingPresetJson) as List).map(
      (area) => BaseCampLightArea.parse(area as Map, preset: true),
    ),
  );
  static final _v1Defaults = {
    for (final area in jsonDecode(baseCampLightingV1PresetJson) as List)
      area['id'] as String: BaseCampLightArea.parse(area as Map, preset: true),
  };

  Map<String, Object> toJson() => {
    'version': 1,
    'presetRevision': 11,
    'artwork': baseCampLightingArtwork,
    'areas': areas.map((area) => area.toJson()).toList(),
  };

  static BaseCampLightingConfiguration? tryParse(Object? raw) {
    if (raw is! Map ||
        raw['version'] != 1 ||
        raw['artwork'] != baseCampLightingArtwork) {
      return null;
    }
    try {
      var areas = (raw['areas'] as List)
          .map((area) => BaseCampLightArea.parse(area as Map))
          .toList();
      if (areas.length > 96 ||
          areas.map((area) => area.id).toSet().length != areas.length) {
        return null;
      }
      if (raw['presetRevision'] == null) {
        final refined = {for (final area in defaults.areas) area.id: area};
        final ids = areas.map((area) => area.id).toSet();
        areas = [
          for (final area in areas)
            if (_v1Defaults[area.id] case final original?
                when jsonEncode(original.toJson()) == jsonEncode(area.toJson()))
              refined[area.id]!
            else
              area,
        ];
        for (final preset in defaults.areas.skip(18)) {
          if (areas.length == 96) break;
          var id = preset.id;
          for (var i = 1; ids.contains(id); i++) {
            id = '${preset.id}-preset-$i';
          }
          ids.add(id);
          areas.add(id == preset.id ? preset : preset.copyWith(id: id));
        }
      }
      return BaseCampLightingConfiguration(areas);
    } on Object {
      return null;
    }
  }
}
