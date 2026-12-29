import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'package:or_app/core/services/system_diagnostics.dart';
import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/features/themes/base_camp/base_camp_asset_metrics.dart';
import 'package:or_app/features/themes/base_camp/base_camp_asset_store.dart';
import 'package:or_app/features/themes/base_camp/base_camp_facility_assets.dart';
import 'package:or_app/features/themes/base_camp/base_camp_map_configuration.dart';
import '../base_camp_lighting_configuration.dart';
import 'base_camp_lighting_layer.dart';
import 'package:or_app/features/themes/base_camp/base_camp_map_editor_page.dart';

import 'base_camp_water_surface_v3b.dart';
import 'base_camp_helicopter.dart';

/// The registered image remains the single visual source. Facility regions are
/// normalised against it so the image, feedback affordances, and hit testing
/// always receive the same [InteractiveViewer] transform.
/// V2.7's approved square BASE CAMP artwork.  Configuration remains in the
/// historic 1280×720 scene coordinate system, so saved editor settings are
/// never rewritten simply because the surrounding artwork became taller.
const baseCampMapAsset = 'assets/images/themes/base_camp/base_camp_map_v3.png';
const ImageProvider<Object> baseCampMapImageProvider = AssetImage(
  baseCampMapAsset,
);
const baseCampWalkerUpLeftAsset =
    'assets/images/themes/base_camp/base_camp_walker_up_left.gif';
const baseCampWalkerDownRightAsset =
    'assets/images/themes/base_camp/base_camp_walker_down_right.gif';

const baseCampObjectAssets = <String, String>{
  'status':
      'assets/images/themes/base_camp/objects/status_parabola_transparent_fixed.gif',
  'food': 'assets/images/themes/base_camp/objects/food.png',
  'training': 'assets/images/themes/base_camp/objects/training.gif',
  'activity': 'assets/images/themes/base_camp/objects/activity.gif',
  'command-center': 'assets/images/themes/base_camp/objects/command_center.png',
  'flag': 'assets/images/themes/base_camp/objects/flag.gif',
};

/// Fully composited RGBA frames extracted directly from the approved GIFs.
/// They avoid Flutter Web's inconsistent GIF disposal/transparent-palette
/// composition while preserving every source pixel and the 140ms cadence.
const baseCampWalkerDownRightFrames = <String>[
  'assets/images/themes/base_camp/base_camp_walker_down_right/frame_00.png',
  'assets/images/themes/base_camp/base_camp_walker_down_right/frame_01.png',
  'assets/images/themes/base_camp/base_camp_walker_down_right/frame_02.png',
  'assets/images/themes/base_camp/base_camp_walker_down_right/frame_03.png',
  'assets/images/themes/base_camp/base_camp_walker_down_right/frame_04.png',
  'assets/images/themes/base_camp/base_camp_walker_down_right/frame_05.png',
  'assets/images/themes/base_camp/base_camp_walker_down_right/frame_06.png',
];

const baseCampWalkerRearUpperRightAsset =
    'assets/images/themes/base_camp/base_camp_walker_rear_upper_right.gif';
const baseCampWalkerFrontAsset =
    'assets/images/themes/base_camp/base_camp_walker_front.gif';

/// The largest walker is about 55 logical pixels high at maximum map zoom on
/// a phone. A 256px decode retains headroom for high-density displays while
/// reducing the 25-frame decoded set from about 20 MB to under 4 MB.
const baseCampWalkerDecodeHeight = 256;

/// Signals that the map-critical walker warmup is complete. The soldier panel
/// uses this to keep its non-visible REGRIP decode out of the map's first-load
/// window without coupling either widget to dashboard business state.
final ValueNotifier<int> baseCampDeferredAssetWarmupEpoch = ValueNotifier(0);

const baseCampWalkerUpLeftFrames = <String>[
  'assets/images/themes/base_camp/base_camp_walker_up_left/frame_00.png',
  'assets/images/themes/base_camp/base_camp_walker_up_left/frame_01.png',
  'assets/images/themes/base_camp/base_camp_walker_up_left/frame_02.png',
  'assets/images/themes/base_camp/base_camp_walker_up_left/frame_03.png',
  'assets/images/themes/base_camp/base_camp_walker_up_left/frame_04.png',
  'assets/images/themes/base_camp/base_camp_walker_up_left/frame_05.png',
  'assets/images/themes/base_camp/base_camp_walker_up_left/frame_06.png',
  'assets/images/themes/base_camp/base_camp_walker_up_left/frame_07.png',
];

List<String> baseCampWalkerFrameAssets(String gifAsset) => switch (gifAsset) {
  baseCampWalkerDownRightAsset => baseCampWalkerDownRightFrames,
  baseCampWalkerUpLeftAsset => baseCampWalkerUpLeftFrames,
  baseCampWalkerRearUpperRightAsset => <String>[
    'assets/images/themes/base_camp/rear_upper_right/frame_00.png',
    'assets/images/themes/base_camp/rear_upper_right/frame_01.png',
    'assets/images/themes/base_camp/rear_upper_right/frame_02.png',
    'assets/images/themes/base_camp/rear_upper_right/frame_03.png',
    'assets/images/themes/base_camp/rear_upper_right/frame_04.png',
  ],
  baseCampWalkerFrontAsset => <String>[
    'assets/images/themes/base_camp/front/frame_00.png',
    'assets/images/themes/base_camp/front/frame_01.png',
    'assets/images/themes/base_camp/front/frame_02.png',
    'assets/images/themes/base_camp/front/frame_03.png',
    'assets/images/themes/base_camp/front/frame_04.png',
  ],
  _ => throw ArgumentError.value(gifAsset, 'gifAsset', 'Unknown walker asset'),
};

Duration baseCampWalkerFrameDuration(String asset) =>
    asset == baseCampWalkerRearUpperRightAsset ||
        asset == baseCampWalkerFrontAsset
    ? const Duration(milliseconds: 160)
    : const Duration(milliseconds: 140);

ImageProvider<Object> baseCampWalkerFrameProvider(String asset) =>
    ResizeImage.resizeIfNeeded(
      null,
      baseCampWalkerDecodeHeight,
      AssetImage(asset),
    );

List<String> get baseCampWalkerWarmupAssets {
  final groups = <List<String>>[
    baseCampWalkerDownRightFrames,
    baseCampWalkerUpLeftFrames,
    baseCampWalkerFrameAssets(baseCampWalkerRearUpperRightAsset),
    baseCampWalkerFrameAssets(baseCampWalkerFrontAsset),
  ];
  return <String>[
    for (final frames in groups) frames.first,
    for (final frames in groups)
      for (final frame in frames.skip(1)) frame,
  ];
}

/// The source dimensions of both the approved map and the white-line route
/// reference. Keeping route points in this coordinate system makes their
/// alignment independent of the dashboard's displayed size and map zoom.
const baseCampMapSourceSize = Size(1280, 720);

/// Pixel dimensions of the supplied V2.7 artwork.  This is deliberately
/// distinct from [baseCampMapSourceSize]: the latter is a durable editor/data
/// coordinate space and must remain stable for existing installations.
const baseCampMapArtworkSize = Size(1254, 1254);

/// A single translucent compositing layer keeps the night treatment cheap on
/// WebKit while preserving the original full-colour map underneath it.
const baseCampMapNightOverlayColor = Color(0x560A2230);

bool baseCampMapUsesNightFilter(DateTime localTime) =>
    localTime.hour >= 18 || localTime.hour < 6;

DateTime baseCampNextDayNightBoundary(DateTime localTime) {
  if (localTime.hour < 6) {
    return DateTime(localTime.year, localTime.month, localTime.day, 6);
  }
  if (localTime.hour < 18) {
    return DateTime(localTime.year, localTime.month, localTime.day, 18);
  }
  final tomorrow = localTime.add(const Duration(days: 1));
  return DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 6);
}

/// The legacy playable scene calibrated inside the new artwork.  Only this
/// affine display mapping changes; persisted routes, facilities, object
/// anchors and FX points all remain expressed in the original coordinate
/// system.  The square artwork itself is always contained, never cropped.
const baseCampLegacySceneInArtwork = Rect.fromLTWH(0, 0, 1254, 900);

/// Maps durable 1280×719 source coordinates to the actual painted image
/// rectangle. Both the normal dashboard (cover) and editor (contain) use the
/// same conversion so walker feet, route points and facility paths cannot
/// drift when a viewport crops, pans or changes aspect ratio.
@immutable
class BaseCampMapGeometry {
  const BaseCampMapGeometry._({
    required this.viewport,
    required this.imageRect,
  });

  factory BaseCampMapGeometry.cover(Size viewport) => BaseCampMapGeometry._(
    viewport: viewport,
    imageRect: _fittedRect(viewport, BoxFit.cover),
  );

  factory BaseCampMapGeometry.contain(Size viewport) => BaseCampMapGeometry._(
    viewport: viewport,
    imageRect: _fittedRect(viewport, BoxFit.contain),
  );

  final Size viewport;
  final Rect imageRect;

  /// Horizontal map-source scale used for raster object dimensions so their
  /// approved aspect ratio cannot be stretched by the taller background.
  double get scale =>
      imageRect.width /
      baseCampMapArtworkSize.width *
      baseCampLegacySceneInArtwork.width /
      baseCampMapSourceSize.width;

  double get _artworkScale => imageRect.width / baseCampMapArtworkSize.width;

  double get artworkScale => _artworkScale;

  Offset sourceToViewport(Offset point) => Offset(
    imageRect.left +
        (baseCampLegacySceneInArtwork.left +
                point.dx *
                    baseCampLegacySceneInArtwork.width /
                    baseCampMapSourceSize.width) *
            _artworkScale,
    imageRect.top +
        (baseCampLegacySceneInArtwork.top +
                point.dy *
                    baseCampLegacySceneInArtwork.height /
                    baseCampMapSourceSize.height) *
            _artworkScale,
  );

  Offset viewportToSource(Offset point) => Offset(
    (((point.dx - imageRect.left) / _artworkScale) -
            baseCampLegacySceneInArtwork.left) *
        baseCampMapSourceSize.width /
        baseCampLegacySceneInArtwork.width,
    (((point.dy - imageRect.top) / _artworkScale) -
            baseCampLegacySceneInArtwork.top) *
        baseCampMapSourceSize.height /
        baseCampLegacySceneInArtwork.height,
  );

  /// Converts a point in the square asset canvas to durable source space.
  Offset artworkToSource(Offset point) => viewportToSource(
    Offset(
      imageRect.left + point.dx * _artworkScale,
      imageRect.top + point.dy * _artworkScale,
    ),
  );

  /// Water calibration follows the actual square artwork rather than the
  /// legacy playable scene. This gives the editor access to every pixel of
  /// the new 1254×1254 map without moving any route or facility source data.
  Offset artworkToViewport(Offset point) => Offset(
    imageRect.left + point.dx * _artworkScale,
    imageRect.top + point.dy * _artworkScale,
  );

  Offset viewportToArtwork(Offset point) => Offset(
    (point.dx - imageRect.left) / _artworkScale,
    (point.dy - imageRect.top) / _artworkScale,
  );

  Offset normalizedToViewport(Offset point) => sourceToViewport(
    Offset(
      point.dx * baseCampMapSourceSize.width,
      point.dy * baseCampMapSourceSize.height,
    ),
  );

  static Rect _fittedRect(Size viewport, BoxFit fit) {
    final fitted = applyBoxFit(fit, baseCampMapArtworkSize, viewport);
    final size = fitted.destination;
    return Alignment.center.inscribe(size, Offset.zero & viewport);
  }
}

/// Tunable walking presentation values in map-source pixels/seconds.
abstract final class BaseCampWalkingSettings {
  static const spriteHeight = 66.0;
  static const routeBSpeed = 54.0;
  static const routeCSpeed = 50.0;
}

@immutable
class BaseCampWalkerRoute {
  const BaseCampWalkerRoute({
    required this.id,
    required this.sourcePoints,
    required this.speed,
    required this.pausePatternSeconds,
    this.initialPhaseSeconds = 0,
  });

  final String id;

  /// Centre-line coordinates digitised from the supplied 1280 x 719 route
  /// reference image. Route A is intentionally absent: its direction does
  /// not match either approved GIF direction.
  final List<Offset> sourcePoints;
  final double speed;

  /// Deterministic 2–4 second endpoint dwell times. Cycling the pattern keeps
  /// the routes replayable while avoiding a visually mechanical fixed pause.
  final List<double> pausePatternSeconds;
  final double initialPhaseSeconds;

  BaseCampWalkerRoute withSourcePoints(List<Offset> points) =>
      BaseCampWalkerRoute(
        id: id,
        sourcePoints: points,
        speed: speed,
        pausePatternSeconds: pausePatternSeconds,
        initialPhaseSeconds: initialPhaseSeconds,
      );

  List<Offset> get normalizedPoints => sourcePoints
      .map(
        (point) => Offset(
          point.dx / baseCampMapSourceSize.width,
          point.dy / baseCampMapSourceSize.height,
        ),
      )
      .toList(growable: false);
}

/// The visual reference is 1672 x 940. These are the independently digitised
/// centre-lines in the registered 1280 x 719 map coordinate system:
///
/// * A (reference only): (247,348) ... (514,229)
/// * B: (882,275) ... (1112,404)
/// * C: (616,474) ... (808,604)
///
/// Route A intentionally remains a reference-only route. Neither approved
/// walker sprite faces its requested direction, so no unapproved rotation or
/// additional walker is introduced for it. The reverse legs use the supplied
/// up/left frames without transforming either approved asset.
const baseCampWalkerRoutes = <BaseCampWalkerRoute>[
  BaseCampWalkerRoute(
    id: 'route-b',
    sourcePoints: <Offset>[
      Offset(882, 275),
      Offset(914, 295),
      Offset(957, 317),
      Offset(998, 337),
      Offset(1040, 361),
      Offset(1080, 386),
      Offset(1112, 404),
    ],
    speed: BaseCampWalkingSettings.routeBSpeed,
    pausePatternSeconds: <double>[3.2, 2.5, 3.8, 2.3],
    initialPhaseSeconds: 1.8,
  ),
  BaseCampWalkerRoute(
    id: 'route-c',
    sourcePoints: <Offset>[
      Offset(616, 474),
      Offset(650, 497),
      Offset(695, 521),
      Offset(739, 546),
      Offset(781, 573),
      Offset(808, 604),
    ],
    speed: BaseCampWalkingSettings.routeCSpeed,
    pausePatternSeconds: <double>[3.7, 2.8, 2.4, 3.3],
    initialPhaseSeconds: 7.1,
  ),
];

const baseCampRouteA = BaseCampWalkerRoute(
  id: 'route-a',
  sourcePoints: <Offset>[
    Offset(247, 348),
    Offset(316, 319),
    Offset(397, 289),
    Offset(462, 255),
    Offset(514, 229),
  ],
  speed: 50,
  pausePatternSeconds: <double>[3.1, 2.8, 3.4, 2.6],
  initialPhaseSeconds: 4.2,
);

@immutable
class BaseCampFacility {
  const BaseCampFacility({
    required this.id,
    required this.label,
    required this.center,
    required this.size,
    this.outlinePoints,
  });

  final String id;
  final String label;
  final Offset center;
  final Size size;

  /// Normalised, irregular closed perimeter around the actual building.
  /// It is the hit mask for opaque facility JPEGs, so a transparent or white
  /// pixel outside this contour never becomes a rectangular tap target.
  final List<Offset>? outlinePoints;

  List<Offset> outline() {
    final customOutline = outlinePoints;
    if (customOutline != null) return customOutline;
    final halfWidth = size.width / 2;
    final halfHeight = size.height / 2;
    return <Offset>[
      Offset(center.dx - halfWidth, center.dy - halfHeight),
      Offset(center.dx + halfWidth, center.dy - halfHeight),
      Offset(center.dx + halfWidth, center.dy + halfHeight),
      Offset(center.dx - halfWidth, center.dy + halfHeight),
    ];
  }
}

const baseCampFacilities = <BaseCampFacility>[
  BaseCampFacility(
    id: 'status',
    label: 'STATUS',
    center: Offset(.235, .355),
    size: Size(.24, .22),
    outlinePoints: <Offset>[
      Offset(.092, .350),
      Offset(.122, .294),
      Offset(.191, .265),
      Offset(.278, .271),
      Offset(.342, .310),
      Offset(.349, .374),
      Offset(.311, .432),
      Offset(.228, .449),
      Offset(.137, .429),
      Offset(.086, .391),
    ],
  ),
  BaseCampFacility(
    id: 'food',
    label: 'FOOD',
    center: Offset(.500, .270),
    size: Size(.25, .20),
    outlinePoints: <Offset>[
      Offset(.333, .278),
      Offset(.353, .208),
      Offset(.419, .164),
      Offset(.543, .154),
      Offset(.612, .192),
      Offset(.624, .268),
      Offset(.590, .339),
      Offset(.505, .363),
      Offset(.402, .346),
      Offset(.344, .318),
    ],
  ),
  BaseCampFacility(
    id: 'training',
    label: 'TRAINING',
    center: Offset(.785, .345),
    size: Size(.24, .24),
    outlinePoints: <Offset>[
      Offset(.649, .327),
      Offset(.684, .255),
      Offset(.754, .211),
      Offset(.865, .223),
      Offset(.911, .281),
      Offset(.904, .362),
      Offset(.861, .436),
      Offset(.765, .453),
      Offset(.687, .421),
      Offset(.651, .375),
    ],
  ),
  BaseCampFacility(
    id: 'activity',
    label: 'ACTIVITY',
    center: Offset(.285, .630),
    size: Size(.25, .22),
    outlinePoints: <Offset>[
      Offset(.115, .642),
      Offset(.144, .574),
      Offset(.218, .526),
      Offset(.340, .519),
      Offset(.410, .563),
      Offset(.426, .636),
      Offset(.392, .705),
      Offset(.307, .731),
      Offset(.194, .712),
      Offset(.132, .680),
    ],
  ),
  BaseCampFacility(
    id: 'command-center',
    label: 'COMMAND CENTER',
    center: Offset(.705, .640),
    size: Size(.28, .25),
    outlinePoints: <Offset>[
      Offset(.486, .632),
      Offset(.527, .563),
      Offset(.610, .522),
      Offset(.751, .526),
      Offset(.843, .580),
      Offset(.854, .657),
      Offset(.817, .734),
      Offset(.727, .769),
      Offset(.607, .757),
      Offset(.523, .708),
      Offset(.482, .665),
    ],
  ),
];

/// Applies a facility object's edit transform to its irregular source-map
/// perimeter. The transformed path is shared by selection glow and hit tests.
List<Offset> baseCampFacilityOutlineForConfiguration(
  BaseCampFacility facility,
  BaseCampMapConfiguration configuration,
) {
  final fallback = baseCampDefaultObjects.singleWhere(
    (object) => object.id == facility.id,
  );
  final object = configuration.objects[facility.id] ?? fallback;
  final center = fallback.position;
  final rotation = object.rotation - fallback.rotation;
  final cosine = math.cos(rotation);
  final sine = math.sin(rotation);
  return (configuration.facilityOutlines[facility.id] ?? facility.outline())
      .map((normalized) {
        final source = Offset(
          normalized.dx * baseCampMapSourceSize.width,
          normalized.dy * baseCampMapSourceSize.height,
        );
        final relative = (source - center) * (object.scale / fallback.scale);
        final rotated = Offset(
          relative.dx * cosine - relative.dy * sine,
          relative.dx * sine + relative.dy * cosine,
        );
        final transformed = object.position + rotated;
        return Offset(
          transformed.dx / baseCampMapSourceSize.width,
          transformed.dy / baseCampMapSourceSize.height,
        );
      })
      .toList(growable: false);
}

/// Returns whether a normalised source-map position is inside the curated
/// facility contour. This is the alpha-equivalent hit mask for the supplied
/// opaque JPEG facilities: their white/checkerboard pixels are image content,
/// not transparency, so the real building footprint is intentionally defined
/// by this path rather than by the image rectangle.
bool baseCampFacilityOutlineContains(
  List<Offset> normalizedOutline,
  Offset normalizedPosition,
) => (Path()..addPolygon(normalizedOutline, true)).contains(normalizedPosition);

/// The bundled FOOD and COMMAND CENTER filenames contain each other's
/// buildings. Resolve taps and selection from the visible artwork so restored
/// maps with either slot arrangement route to the building the user touched.
/// Imported artwork still uses its configured facility slot.
BaseCampFacility baseCampFacilityForObject(BaseCampMapObject object) {
  final id = switch (object.assetId) {
    'command-center' => 'food',
    'food' => 'command-center',
    _ => object.id,
  };
  return baseCampFacilities.firstWhere((facility) => facility.id == id);
}

String? baseCampFacilityObjectIdForSelection(
  String facilityId,
  BaseCampMapConfiguration configuration,
) {
  for (final object in configuration.objects.values) {
    if (object.visible &&
        baseCampFacilities.any((facility) => facility.id == object.id) &&
        baseCampFacilityForObject(object).id == facilityId) {
      return object.id;
    }
  }
  return null;
}

class BaseCampMap extends StatefulWidget {
  const BaseCampMap({
    super.key,
    required this.onFacilityPressed,
    this.onNavigationReady,
    this.now,
  });

  final VoidCallback? onNavigationReady;

  final ValueChanged<BaseCampFacility> onFacilityPressed;
  final DateTime Function()? now;

  @override
  State<BaseCampMap> createState() => _BaseCampMapState();
}

class _BaseCampMapState extends State<BaseCampMap>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final TransformationController _transform = TransformationController();
  bool _isNavigating = false;
  BaseCampFacility? _selectedFacility;
  late final AnimationController _selectionPulse;
  late final AnimationController _selectionVisibility;
  late final AnimationController _walkerTimeline;
  final Stopwatch _mapLoadWatch = Stopwatch();
  final BaseCampMapAssetResolver _assetResolver = BaseCampMapAssetResolver();
  final ValueNotifier<int> _waterFrameTick = ValueNotifier<int>(0);
  final ValueNotifier<bool> _helicopterInteractive = ValueNotifier<bool>(false);
  final Set<String> _resolvedFacilityObjects = <String>{};
  final Set<String> _displayedFacilityObjects = <String>{};
  bool _configurationReady = false;
  BaseCampLightingConfiguration? _defaultLighting;
  bool _dependenciesReady = false;
  bool _facilityBatchStarted = false;
  bool _facilityPreparationStartedBeforeMapDisplay = false;
  bool _facilityBatchPrepared = false;
  bool _facilityLayerRevealed = false;
  bool _mapPrecacheStarted = false;
  bool _mapDecodeReady = false;
  bool _mapDisplayQueued = false;
  bool _mapDisplayed = false;
  int _entryPreloadGeneration = 0;
  bool _facilityBatchRecorded = false;
  bool _dashboardInteractiveRecorded = false;
  bool _walkerWarmupStarted = false;
  bool _walkerFirstFramesReady = false;
  bool _walkerFramesReady = false;
  bool _nightFilterInitialized = false;
  bool _nightFilterActive = false;
  bool _waterFxInitStarted = false;
  bool _waterFxInitialized = false;
  bool _deferredAnimationWarmupStarted = false;
  bool _waterMotionAllowed = true;
  bool _waterMotionActive = false;
  bool _appResumed = true;
  bool? _lastReportedWaterActive;
  int _lastWaterFrameTick = -1;
  int _lastNightCheckSlot = -1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _applyNightFilter(reason: 'initial', forceRecord: true, notify: false);
    _selectionPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _selectionVisibility =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 150),
          reverseDuration: const Duration(milliseconds: 250),
        )..addStatusListener((status) {
          if (status == AnimationStatus.dismissed && mounted) {
            _selectionPulse
              ..stop()
              ..value = 0;
          }
        });
    _walkerTimeline =
        AnimationController(
            vsync: this,
            // The sampler is time based. A long controller avoids a visible reset
            // while keeping its ticker scoped to the dashboard's TickerMode.
            duration: const Duration(hours: 24),
          )
          ..addListener(_handleMapTimelineTick)
          ..repeat();
    unawaited(_loadConfiguration());
    baseCampMapConfigurationController.addListener(_configurationChanged);
  }

  Future<void> _loadConfiguration() async {
    await baseCampMapConfigurationController.load();
    if (!mounted) return;
    setState(() => _configurationReady = true);
    _startInitialFacilityBatchIfReady();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _dependenciesReady = true;
    final motionAllowed =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (_waterMotionAllowed != motionAllowed) {
      _waterMotionAllowed = motionAllowed;
      _recordWaterFxActive(reason: 'tickerMode');
    }
    if (!_mapPrecacheStarted) {
      _mapPrecacheStarted = true;
      unawaited(_precacheMapBackground());
    }
    _startInitialFacilityBatchIfReady();
  }

  Future<void> _precacheMapBackground() async {
    _mapLoadWatch
      ..reset()
      ..start();
    final diagnostics = SystemDiagnostics.instance;
    final cache = await baseCampImageCacheFields(
      baseCampMapImageProvider,
      context,
    );
    if (!mounted) return;
    diagnostics.record(
      'BASE_CAMP',
      'MAP_BACKGROUND_LOAD_START',
      fields: <String, Object?>{'asset': baseCampMapAsset, ...cache},
    );
    try {
      await baseCampPrecacheImage(baseCampMapImageProvider, context);
      if (!mounted) return;
      _mapDecodeReady = true;
      recordBaseCampAssetReady(baseCampMapAsset);
      diagnostics.record(
        'BASE_CAMP',
        'MAP_BACKGROUND_READY',
        fields: <String, Object?>{
          'asset': baseCampMapAsset,
          'durationMs': _mapLoadWatch.elapsedMilliseconds,
        },
      );
      // Compatibility for existing exported diagnostic readers. READY is the
      // decode boundary; DISPLAY_COMPLETE remains a separate frame event.
      diagnostics.record(
        'BASE_CAMP',
        'MAP_BACKGROUND_LOAD_COMPLETE',
        fields: <String, Object?>{
          'asset': baseCampMapAsset,
          'stage': 'decodeReady',
          'durationMs': _mapLoadWatch.elapsedMilliseconds,
        },
      );
    } catch (error, stackTrace) {
      diagnostics.record(
        'ASSET',
        'ASSET_LOAD_FAILED',
        fields: <String, Object?>{
          'asset': baseCampMapAsset,
          'stage': 'decodeReady',
          'errorType': error.runtimeType.toString(),
        },
      );
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'base_camp',
          context: ErrorDescription('while preloading Base Camp map'),
        ),
      );
    }
  }

  void _configurationChanged() {
    if (!mounted) return;
    setState(() {});
    _recordWaterFxActive(reason: 'configuration');
  }

  DateTime get _localNow => widget.now?.call() ?? DateTime.now();

  bool get _waterConfigured {
    final water = baseCampMapConfigurationController.value.waterFx['water'];
    return water != null && water.visible && water.effectiveAreas.isNotEmpty;
  }

  void _handleMapTimelineTick() {
    if (!_appResumed) return;
    final elapsedMilliseconds =
        (_walkerTimeline.value * Duration.millisecondsPerDay).floor();
    final nightCheckSlot = elapsedMilliseconds ~/ 30000;
    if (nightCheckSlot != _lastNightCheckSlot) {
      _lastNightCheckSlot = nightCheckSlot;
      _applyNightFilter(reason: 'visibleRecheck');
    }
    if (!_waterFxInitialized || !_waterMotionActive) {
      return;
    }
    final frameTick =
        elapsedMilliseconds ~/ baseCampWaterV3BFrameDuration.inMilliseconds;
    if (frameTick != _lastWaterFrameTick) {
      _lastWaterFrameTick = frameTick;
      _waterFrameTick.value = frameTick;
    }
  }

  void _applyNightFilter({
    required String reason,
    bool forceRecord = false,
    bool notify = true,
  }) {
    final now = _localNow;
    final active = baseCampMapUsesNightFilter(now);
    final changed = !_nightFilterInitialized || active != _nightFilterActive;
    _nightFilterInitialized = true;
    _nightFilterActive = active;
    if (changed && notify && mounted) setState(() {});
    if (!changed && !forceRecord) return;
    SystemDiagnostics.instance.record(
      'BASE_CAMP',
      'NIGHT_FILTER_STATE_APPLIED',
      fields: <String, Object?>{
        'state': active ? 'night' : 'day',
        'reason': reason,
        'localTimestamp': now.toIso8601String(),
        'nextBoundary': baseCampNextDayNightBoundary(now).toIso8601String(),
        'overlayArgb': active
            ? '0x${baseCampMapNightOverlayColor.toARGB32().toRadixString(16).padLeft(8, '0')}'
            : null,
      },
    );
  }

  Future<void> _initializeWaterFx() async {
    if (_waterFxInitStarted) return;
    _waterFxInitStarted = true;
    final diagnostics = SystemDiagnostics.instance;
    final watch = Stopwatch()..start();
    final water = baseCampMapConfigurationController.value.waterFx['water'];
    diagnostics.record(
      'BASE_CAMP',
      'WATER_FX_INIT_START',
      fields: <String, Object?>{
        'areaCount': water?.effectiveAreas.length ?? 0,
        'configuredVisible': water?.visible ?? false,
        'implementation': 'approvedV3BRoundingV2RgbaFrames',
        'frameCount': baseCampWaterV3BFrameCount,
        'frameDurationMs': baseCampWaterV3BFrameDuration.inMilliseconds,
      },
    );
    var cacheReuseCount = 0;
    var eventLoopYieldMs = 0;
    String? activeAsset;
    final frameTimings = <Map<String, Object?>>[];
    late BaseCampAssetAcquisitionResult acquisition;
    try {
      final acquisitionBatch = baseCampStartAssetAcquisition(
        baseCampWaterV3BFrameAssets,
      );
      for (var index = 0; index < baseCampWaterV3BFrameAssets.length; index++) {
        final asset = baseCampWaterV3BFrameAssets[index];
        activeAsset = asset;
        await acquisitionBatch.waitFor(asset);
        if (!mounted) return;
        final frameWatch = Stopwatch()..start();
        final provider = AssetImage(asset);
        final cache = await baseCampImageCacheFields(provider, context);
        if (!mounted) return;
        if (cache['cacheReused'] == true) cacheReuseCount++;
        await baseCampPrecacheImage(provider, context);
        if (!mounted) return;
        frameTimings.add(<String, Object?>{
          'index': index,
          'asset': asset,
          'durationMs': frameWatch.elapsedMilliseconds,
          ...cache,
        });
        // Yield to pending input/microtasks without tying preparation to the
        // next rendered frame. iOS can throttle frame delivery after an idle
        // reopen, which previously converted six pacing yields into seconds.
        if ((index + 1) % 4 == 0) {
          final yieldWatch = Stopwatch()..start();
          await Future<void>.value();
          eventLoopYieldMs += yieldWatch.elapsedMilliseconds;
          if (!mounted) return;
        }
      }
      acquisition = await acquisitionBatch.result;
    } catch (error) {
      diagnostics.record(
        'ASSET',
        'WATER_FX_FRAME_PRECACHE_FAILED',
        fields: <String, Object?>{
          'asset': activeAsset,
          'errorType': error.runtimeType.toString(),
          'error': error.toString(),
          'implementation': 'approvedV3BRoundingV2RgbaFrames',
        },
      );
      _waterFxInitStarted = false;
      return;
    }
    if (!mounted) return;
    setState(() => _waterFxInitialized = true);
    diagnostics.record(
      'BASE_CAMP',
      'WATER_FX_INIT_COMPLETE',
      fields: <String, Object?>{
        'areaCount': water?.effectiveAreas.length ?? 0,
        'exclusionCount':
            water?.effectiveAreas.fold<int>(
              0,
              (count, area) => count + area.exclusionMasks.length,
            ) ??
            0,
        'patternLayers': 1,
        'frameCount': baseCampWaterV3BFrameCount,
        'frameDurationMs': baseCampWaterV3BFrameDuration.inMilliseconds,
        'loopDurationMs': baseCampWaterV3BLoopDuration.inMilliseconds,
        'estimatedDecodedBytes':
            baseCampWaterV3BSourceSize.width.toInt() *
            baseCampWaterV3BSourceSize.height.toInt() *
            4 *
            baseCampWaterV3BFrameCount,
        'cacheReuseCount': cacheReuseCount,
        'acquisitionAssetCount': acquisition.assetCount,
        'acquisitionLoadedCount': acquisition.loadedCount,
        'acquisitionFailedCount': acquisition.failedCount,
        'acquisitionMs': acquisition.durationMs,
        'acquisitionMaxQueueWaitMs': acquisition.maxQueueWaitMs,
        'acquisitionMaxLoadMs': acquisition.maxLoadMs,
        'eventLoopYieldMs': eventLoopYieldMs,
        'schedulingStrategy':
            'pipelined_fair_acquisition_sequential_decode_yield_every_4',
        'frameTimings': frameTimings,
        'durationMs': watch.elapsedMilliseconds,
      },
    );
    _recordWaterFxActive(reason: 'initialized', force: true);
  }

  void _recordWaterFxActive({required String reason, bool force = false}) {
    if (!_waterFxInitialized) return;
    final active = _appResumed && _waterMotionAllowed && _waterConfigured;
    _waterMotionActive = active;
    if (!force && active == _lastReportedWaterActive) return;
    _lastReportedWaterActive = active;
    SystemDiagnostics.instance.record(
      'BASE_CAMP',
      'WATER_FX_ACTIVE_STATE',
      fields: <String, Object?>{
        'active': active,
        'reason': reason,
        'frameDurationMs': baseCampWaterV3BFrameDuration.inMilliseconds,
        'frameCount': baseCampWaterV3BFrameCount,
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed == resumed) {
      if (resumed) {
        _applyNightFilter(reason: 'resume', forceRecord: true);
      }
      return;
    }
    _appResumed = resumed;
    if (resumed) {
      _applyNightFilter(reason: 'resume', forceRecord: true);
    }
    _recordWaterFxActive(reason: 'lifecycle');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _selectionPulse.dispose();
    _selectionVisibility.dispose();
    _walkerTimeline.dispose();
    _waterFrameTick.dispose();
    _helicopterInteractive.dispose();
    baseCampMapConfigurationController.removeListener(_configurationChanged);
    _transform.dispose();
    super.dispose();
  }

  void _reset() {
    setState(() => _transform.value = Matrix4.identity());
  }

  void _recordMapDisplayed() {
    if (_mapDisplayQueued || _mapDisplayed) return;
    _mapDisplayQueued = true;
    _mapLoadWatch.stop();
    recordBaseCampAssetReady(baseCampMapAsset);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapDisplayed = true;
      SystemDiagnostics.instance.record(
        'BASE_CAMP',
        'MAP_DISPLAY_COMPLETE',
        fields: <String, Object?>{
          'asset': baseCampMapAsset,
          'decodeReadyBeforeDisplay': _mapDecodeReady,
          'durationMs': _mapLoadWatch.elapsedMilliseconds,
        },
      );
      setState(() {});
      _revealInitialFacilityLayerIfReady();
    });
  }

  void _startInitialFacilityBatchIfReady() {
    if (!mounted ||
        !_dependenciesReady ||
        !_configurationReady ||
        _facilityBatchStarted) {
      return;
    }
    _facilityBatchStarted = true;
    _facilityPreparationStartedBeforeMapDisplay = !_mapDisplayed;
    unawaited(_prepareInitialFacilityBatch());
  }

  List<BaseCampMapObject> _visibleFacilityObjects() =>
      baseCampMapConfigurationController.value.objects.values
          .where((object) => object.visible)
          .toList(growable: false)
        ..sort((a, b) => a.zIndex.compareTo(b.zIndex));

  String _facilityObjectIdentity(BaseCampMapObject object) =>
      '${object.id}|${object.assetId}';

  Future<void> _prepareInitialFacilityBatch() async {
    final diagnostics = SystemDiagnostics.instance;
    final prepared = <String>{};
    var readyCount = 0;
    var failedCount = 0;
    final watch = Stopwatch()..start();
    var eventLoopYieldMs = 0;
    final objectTimings = <Map<String, Object?>>[];
    diagnostics.record(
      'ASSET',
      'FACILITY_OBJECTS_ATOMIC_PREPARE_START',
      fields: <String, Object?>{
        'objectCount': _visibleFacilityObjects().length,
      },
    );

    final bundledAssets = _visibleFacilityObjects()
        .map((object) => baseCampObjectAssets[object.assetId])
        .whereType<String>();
    final acquisition = await baseCampAcquireAssetBytes(bundledAssets);
    if (!mounted) return;

    while (mounted) {
      final objects = _visibleFacilityObjects();
      for (final object in objects) {
        final identity = _facilityObjectIdentity(object);
        if (!prepared.add(identity)) continue;
        if (readyCount + failedCount > 0) {
          final yieldWatch = Stopwatch()..start();
          await Future<void>.value();
          eventLoopYieldMs += yieldWatch.elapsedMilliseconds;
          if (!mounted) return;
        }
        final bundledAsset = baseCampObjectAssets[object.assetId];
        final objectWatch = Stopwatch()..start();
        try {
          final acquisitionWatch = Stopwatch()..start();
          final storedAsset = bundledAsset == null
              ? await _assetResolver.read(object.assetId)
              : null;
          final acquisitionMs = acquisitionWatch.elapsedMilliseconds;
          if (bundledAsset == null && storedAsset == null) {
            throw StateError('missing stored asset');
          }
          final provider = bundledAsset != null
              ? AssetImage(bundledAsset) as ImageProvider<Object>
              : MemoryImage(storedAsset!.bytes);
          if (!mounted) return;
          final cache = await baseCampImageCacheFields(provider, context);
          if (!mounted) return;
          final decodeWatch = Stopwatch()..start();
          await baseCampPrecacheImage(provider, context);
          final decodeMs = decodeWatch.elapsedMilliseconds;
          if (!mounted) return;
          final maskWatch = Stopwatch()..start();
          await _assetResolver._alphaMask(object);
          final alphaMaskMs = maskWatch.elapsedMilliseconds;
          if (!mounted) return;
          readyCount++;
          final asset = bundledAsset ?? object.assetId;
          recordBaseCampAssetReady(asset);
          diagnostics.record(
            'ASSET',
            'FACILITY_OBJECT_PREPARE_READY',
            fields: <String, Object?>{
              'objectId': object.id,
              'assetId': object.assetId,
              'asset': asset,
              'acquisitionMs': acquisitionMs,
              'decodeMs': decodeMs,
              'alphaMaskMs': alphaMaskMs,
              'durationMs': objectWatch.elapsedMilliseconds,
              ...cache,
            },
          );
          objectTimings.add(<String, Object?>{
            'objectId': object.id,
            'assetId': object.assetId,
            'acquisitionMs': acquisitionMs,
            'decodeMs': decodeMs,
            'alphaMaskMs': alphaMaskMs,
            'durationMs': objectWatch.elapsedMilliseconds,
            ...cache,
          });
        } catch (error) {
          failedCount++;
          diagnostics.record(
            'ASSET',
            'FACILITY_OBJECT_PREPARE_FAILED',
            fields: <String, Object?>{
              'objectId': object.id,
              'assetId': object.assetId,
              'asset': bundledAsset ?? object.assetId,
              'errorType': error.runtimeType.toString(),
            },
          );
        }
      }
      if (!mounted) return;
      final current = _visibleFacilityObjects()
          .map(_facilityObjectIdentity)
          .toSet();
      if (current.every(prepared.contains)) break;
    }
    if (!mounted) return;
    diagnostics.record(
      'ASSET',
      'FACILITY_OBJECTS_ATOMIC_PREPARE_COMPLETE',
      fields: <String, Object?>{
        'objectCount': readyCount + failedCount,
        'readyCount': readyCount,
        'failedCount': failedCount,
        'startedBeforeMapDisplay': _facilityPreparationStartedBeforeMapDisplay,
        'eventLoopYieldMs': eventLoopYieldMs,
        'acquisitionAssetCount': acquisition.assetCount,
        'acquisitionLoadedCount': acquisition.loadedCount,
        'acquisitionFailedCount': acquisition.failedCount,
        'acquisitionMs': acquisition.durationMs,
        'acquisitionMaxQueueWaitMs': acquisition.maxQueueWaitMs,
        'acquisitionMaxLoadMs': acquisition.maxLoadMs,
        'schedulingStrategy': 'sequential_decode_event_loop_yield',
        'objectTimings': objectTimings,
        'durationMs': watch.elapsedMilliseconds,
      },
    );
    _facilityBatchPrepared = true;
    _revealInitialFacilityLayerIfReady();
  }

  void _revealInitialFacilityLayerIfReady() {
    if (!mounted ||
        !_mapDisplayed ||
        !_facilityBatchPrepared ||
        _facilityLayerRevealed) {
      return;
    }
    final visibleCount = _visibleFacilityObjects().length;
    setState(() => _facilityLayerRevealed = true);
    if (visibleCount == 0) {
      _recordDashboardInteractive(
        visibleFacilityCount: 0,
        displayedFacilityCount: 0,
      );
      unawaited(_warmDeferredMapAnimationAssets());
    }
  }

  void _recordFacilityObjectResolved(BaseCampMapObject object, bool displayed) {
    final identity = _facilityObjectIdentity(object);
    if (!_resolvedFacilityObjects.add(identity)) return;
    if (displayed) _displayedFacilityObjects.add(identity);
    final asset = baseCampObjectAssets[object.assetId] ?? object.assetId;
    SystemDiagnostics.instance.record(
      'ASSET',
      displayed
          ? 'FACILITY_OBJECT_DISPLAY_COMPLETE'
          : 'FACILITY_OBJECT_DISPLAY_FAILED',
      fields: <String, Object?>{
        'objectId': object.id,
        'assetId': object.assetId,
        'asset': asset,
      },
    );
    final visibleIdentities = baseCampMapConfigurationController
        .value
        .objects
        .values
        .where((object) => object.visible)
        .map(_facilityObjectIdentity)
        .toSet();
    if (_facilityBatchRecorded ||
        !_facilityLayerRevealed ||
        !visibleIdentities.every(_resolvedFacilityObjects.contains)) {
      return;
    }
    _facilityBatchRecorded = true;
    SystemDiagnostics.instance.record(
      'ASSET',
      'FACILITY_OBJECTS_DISPLAY_COMPLETE',
      fields: <String, Object?>{
        'objectCount': visibleIdentities.length,
        'displayedCount': visibleIdentities
            .where(_displayedFacilityObjects.contains)
            .length,
        'atomicReveal': true,
      },
    );
    _recordDashboardInteractive(
      visibleFacilityCount: visibleIdentities.length,
      displayedFacilityCount: visibleIdentities
          .where(_displayedFacilityObjects.contains)
          .length,
    );
    unawaited(_warmDeferredMapAnimationAssets());
  }

  void _recordDashboardInteractive({
    required int visibleFacilityCount,
    required int displayedFacilityCount,
  }) {
    if (_dashboardInteractiveRecorded) return;
    _dashboardInteractiveRecorded = true;
    SystemDiagnostics.instance.record(
      'BASE_CAMP',
      'DASHBOARD_INTERACTIVE',
      fields: <String, Object?>{
        'mapDisplayed': _mapDisplayed,
        'visibleFacilityCount': visibleFacilityCount,
        'displayedFacilityCount': displayedFacilityCount,
        'facilityTargetsReady': true,
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _helicopterInteractive.value = true;
      widget.onNavigationReady?.call();
      setState(() => _defaultLighting = BaseCampLightingConfiguration.defaults);
    });
  }

  Future<void> _warmWalkerFrames() async {
    if (_walkerWarmupStarted) return;
    _walkerWarmupStarted = true;
    final diagnostics = SystemDiagnostics.instance;
    final watch = Stopwatch()..start();
    diagnostics.record(
      'ASSET',
      'WALKER_STAGED_PRECACHE_START',
      fields: <String, Object?>{
        'frameCount': baseCampWalkerWarmupAssets.length,
        'decodeHeight': baseCampWalkerDecodeHeight,
      },
    );
    var loaded = 0;
    var cacheReuseCount = 0;
    var eventLoopYieldMs = 0;
    final frameTimings = <Map<String, Object?>>[];
    final assets = baseCampWalkerWarmupAssets;
    final acquisitionBatch = baseCampStartAssetAcquisition(assets);
    for (var index = 0; index < assets.length; index++) {
      final yieldWatch = Stopwatch()..start();
      await Future<void>.value();
      eventLoopYieldMs += yieldWatch.elapsedMilliseconds;
      if (!mounted) return;
      final asset = assets[index];
      await acquisitionBatch.waitFor(asset);
      if (!mounted) return;
      final frameWatch = Stopwatch()..start();
      try {
        final provider = baseCampWalkerFrameProvider(asset);
        final cache = await baseCampImageCacheFields(provider, context);
        if (!mounted) return;
        if (cache['cacheReused'] == true) cacheReuseCount++;
        await baseCampPrecacheImage(provider, context);
        loaded++;
        recordBaseCampAssetReady(asset);
        frameTimings.add(<String, Object?>{
          'index': index,
          'asset': asset,
          'durationMs': frameWatch.elapsedMilliseconds,
          ...cache,
        });
      } catch (error, stackTrace) {
        diagnostics.record(
          'ASSET',
          'ASSET_LOAD_FAILED',
          fields: <String, Object?>{
            'asset': asset,
            'errorType': error.runtimeType.toString(),
          },
        );
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'base_camp',
            context: ErrorDescription('while staging walker frame'),
          ),
        );
      }
      if (mounted && index == 3) {
        setState(() => _walkerFirstFramesReady = true);
      }
    }
    final acquisition = await acquisitionBatch.result;
    if (!mounted) return;
    setState(() {
      _walkerFirstFramesReady = true;
      _walkerFramesReady = true;
    });
    diagnostics.record(
      'ASSET',
      loaded == assets.length
          ? 'WALKER_STAGED_PRECACHE_COMPLETE'
          : 'WALKER_STAGED_PRECACHE_INCOMPLETE',
      fields: <String, Object?>{
        'loadedFrames': loaded,
        'frameCount': assets.length,
        'cacheReuseCount': cacheReuseCount,
        'acquisitionAssetCount': acquisition.assetCount,
        'acquisitionLoadedCount': acquisition.loadedCount,
        'acquisitionFailedCount': acquisition.failedCount,
        'acquisitionMs': acquisition.durationMs,
        'acquisitionMaxQueueWaitMs': acquisition.maxQueueWaitMs,
        'acquisitionMaxLoadMs': acquisition.maxLoadMs,
        'eventLoopYieldMs': eventLoopYieldMs,
        'schedulingStrategy': 'pipelined_fair_acquisition_sequential_decode',
        'frameTimings': frameTimings,
        'durationMs': watch.elapsedMilliseconds,
      },
    );
    diagnostics.record(
      'ASSET',
      'WALKER_FRAMES_READY',
      fields: <String, Object?>{
        'loadedFrames': loaded,
        'frameCount': assets.length,
        'allFramesReady': loaded == assets.length,
      },
    );
    baseCampDeferredAssetWarmupEpoch.value++;
  }

  Future<void> _warmDeferredMapAnimationAssets() async {
    if (_deferredAnimationWarmupStarted) return;
    _deferredAnimationWarmupStarted = true;
    final diagnostics = SystemDiagnostics.instance;
    final watch = Stopwatch()..start();
    diagnostics.record(
      'ASSET',
      'DEFERRED_MAP_ANIMATION_PREPARE_START',
      fields: const <String, Object?>{
        'maxConcurrentDecodeTasks': 2,
        'waterStartsBeforeWalker': true,
      },
    );

    // Each lane decodes sequentially, so at most two expensive image decodes
    // are in flight. WATER receives the first slot, then WALKER starts on the
    // next event-loop turn instead of blocking WATER behind all 25 frames.
    final waterPreparation = _initializeWaterFx();
    await Future<void>.value();
    if (!mounted) return;
    final walkerPreparation = _warmWalkerFrames();
    await Future.wait<void>(<Future<void>>[
      waterPreparation,
      walkerPreparation,
    ]);
    if (!mounted) return;
    diagnostics.record(
      'ASSET',
      'DEFERRED_MAP_ANIMATION_PREPARE_COMPLETE',
      fields: <String, Object?>{
        'maxConcurrentDecodeTasks': 2,
        'durationMs': watch.elapsedMilliseconds,
      },
    );
  }

  Future<void> _openEditor() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const BaseCampMapEditorPage()),
    );
  }

  void _openFacility(BaseCampFacility facility) {
    setState(() {
      _selectedFacility = facility;
    });
    if (!_selectionPulse.isAnimating) _selectionPulse.repeat();
    _selectionVisibility.forward();
    final generation = ++_entryPreloadGeneration;
    unawaited(_preloadFacilityEntry(facility, generation));
  }

  Future<void> _preloadFacilityEntry(
    BaseCampFacility facility,
    int generation,
  ) async {
    final asset = baseCampFacilityEntryAssetForId(facility.id);
    if (asset == null || !mounted) return;
    final cacheWidth = baseCampFacilityEntryCacheWidth(MediaQuery.of(context));
    final provider = baseCampFacilityEntryImageProvider(
      asset: asset,
      cacheWidth: cacheWidth,
    );
    final watch = Stopwatch()..start();
    final cache = await baseCampImageCacheFields(provider, context);
    if (!mounted) return;
    SystemDiagnostics.instance.record(
      'ASSET',
      'ENTRY_PRELOAD_START',
      fields: <String, Object?>{
        'facilityId': facility.id,
        'asset': asset,
        'cacheWidth': cacheWidth,
        'selectionGeneration': generation,
        ...cache,
      },
    );
    try {
      await baseCampPrecacheImage(provider, context);
      if (!mounted) return;
      SystemDiagnostics.instance.record(
        'ASSET',
        'ENTRY_PRELOAD_COMPLETE',
        fields: <String, Object?>{
          'facilityId': facility.id,
          'asset': asset,
          'cacheWidth': cacheWidth,
          'durationMs': watch.elapsedMilliseconds,
          'superseded': generation != _entryPreloadGeneration,
        },
      );
    } catch (error) {
      if (!mounted) return;
      SystemDiagnostics.instance.record(
        'ASSET',
        'ENTRY_PRELOAD_FAILED',
        fields: <String, Object?>{
          'facilityId': facility.id,
          'asset': asset,
          'cacheWidth': cacheWidth,
          'durationMs': watch.elapsedMilliseconds,
          'errorType': error.runtimeType.toString(),
          'superseded': generation != _entryPreloadGeneration,
        },
      );
    }
  }

  void _clearSelection() {
    if (_isNavigating) return;
    setState(() => _selectedFacility = null);
    _selectionPulse
      ..stop()
      ..value = 0;
    _selectionVisibility
      ..stop()
      ..value = 0;
  }

  void _confirmSelection() {
    final facility = _selectedFacility;
    if (facility == null || _isNavigating) return;
    setState(() => _isNavigating = true);
    widget.onFacilityPressed(facility);
    if (mounted) {
      _selectionPulse
        ..stop()
        ..value = 0;
      setState(() {
        _selectedFacility = null;
        _selectionVisibility.value = 0;
        _isNavigating = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final selectedFacility = _selectedFacility;
    final glowingFacility = selectedFacility;
    final configuration = baseCampMapConfigurationController.value;
    return RepaintBoundary(
      child: AspectRatio(
        // The approved V2.7 asset is square.  Keeping its native ratio and
        // using contain below prevents destructive crop on every device.
        aspectRatio:
            baseCampMapArtworkSize.width / baseCampMapArtworkSize.height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            fit: StackFit.expand,
            children: [
              InteractiveViewer(
                key: const ValueKey('base-camp-map'),
                transformationController: _transform,
                minScale: 1,
                maxScale: 2.4,
                boundaryMargin: EdgeInsets.zero,
                constrained: true,
                panEnabled: true,
                scaleEnabled: true,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final size = constraints.biggest;
                    final geometry = BaseCampMapGeometry.contain(size);
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        Image(
                          image: baseCampMapImageProvider,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                          frameBuilder: (context, child, frame, synchronous) {
                            if (frame != null || synchronous) {
                              _recordMapDisplayed();
                            }
                            return child;
                          },
                          errorBuilder: (context, error, stackTrace) {
                            SystemDiagnostics.instance.record(
                              'ASSET',
                              'ASSET_LOAD_FAILED',
                              fields: <String, Object?>{
                                'asset': baseCampMapAsset,
                                'errorType': error.runtimeType.toString(),
                              },
                            );
                            return const SizedBox.expand();
                          },
                        ),
                        if ((_defaultLighting == null
                                ? null
                                : configuration.lighting ?? _defaultLighting)
                            case final lighting?)
                          BaseCampLightingLayer(
                            configuration: lighting,
                            source: baseCampMapImageProvider,
                            target: 'terrain',
                            preview: BaseCampLightingPreview.auto,
                            expectedSize: baseCampMapArtworkSize,
                            clock: widget.now,
                          ),
                        if (_waterFxInitialized && _waterConfigured)
                          IgnorePointer(
                            key: const ValueKey('base-camp-water-fx'),
                            child: RepaintBoundary(
                              child: BaseCampWaterSurfaceV3BLayer(
                                water: configuration.waterFx['water']!,
                                imageRect: geometry.imageRect,
                                artworkSize: baseCampMapArtworkSize,
                                frameTick: _waterFrameTick,
                              ),
                            ),
                          ),
                        IgnorePointer(
                          child: RepaintBoundary(
                            child: AnimatedBuilder(
                              animation: _walkerTimeline,
                              builder: (context, _) => BaseCampFoodSmokeLayer(
                                configuration: configuration,
                                geometry: geometry,
                                elapsed: reducedMotion
                                    ? const Duration(seconds: 2)
                                    : Duration(
                                        microseconds:
                                            (_walkerTimeline.value *
                                                    Duration.microsecondsPerDay)
                                                .round(),
                                      ),
                              ),
                            ),
                          ),
                        ),
                        if (_facilityLayerRevealed)
                          IgnorePointer(
                            child: RepaintBoundary(
                              key: const ValueKey(
                                'base-camp-facility-object-layer',
                              ),
                              child: AnimatedBuilder(
                                animation: Listenable.merge(<Listenable>[
                                  _selectionPulse,
                                  _selectionVisibility,
                                ]),
                                builder: (context, _) {
                                  final pulse = reducedMotion
                                      ? 1.0
                                      : .84 +
                                            .16 *
                                                ((1 +
                                                        math.sin(
                                                          _selectionPulse
                                                                  .value *
                                                              math.pi *
                                                              2,
                                                        )) /
                                                    2);
                                  return BaseCampObjectLayer(
                                    configuration: configuration,
                                    lighting: _defaultLighting == null
                                        ? null
                                        : configuration.lighting ??
                                              _defaultLighting,
                                    lightingClock: widget.now,
                                    geometry: geometry,
                                    assetResolver: _assetResolver,
                                    onObjectResolved:
                                        _recordFacilityObjectResolved,
                                    highlightedObjectId: glowingFacility == null
                                        ? null
                                        : baseCampFacilityObjectIdForSelection(
                                            glowingFacility.id,
                                            configuration,
                                          ),
                                    highlightOpacity:
                                        _selectionVisibility.value * pulse,
                                  );
                                },
                              ),
                            ),
                          ),
                        if (reducedMotion || _walkerFirstFramesReady)
                          IgnorePointer(
                            child: RepaintBoundary(
                              child: AnimatedBuilder(
                                animation: _walkerTimeline,
                                builder: (context, _) =>
                                    BaseCampWalkerPreviewLayer(
                                      key: const ValueKey('base-camp-walkers'),
                                      elapsed: reducedMotion
                                          ? Duration.zero
                                          : Duration(
                                              microseconds:
                                                  (_walkerTimeline.value *
                                                          Duration
                                                              .microsecondsPerDay)
                                                      .round(),
                                            ),
                                      reducedMotion:
                                          reducedMotion || !_walkerFramesReady,
                                      configuration: configuration,
                                      geometry: geometry,
                                    ),
                              ),
                            ),
                          ),
                        // Plates remain input-transparent; the bounded plate
                        // targets and alpha facility targets live in the
                        // separate transformed input stack below.
                        IgnorePointer(
                          child: BaseCampFacilityLabelLayer(
                            configuration: configuration,
                            geometry: geometry,
                            highlightedId: selectedFacility?.id,
                          ),
                        ),
                        // The aircraft remains inside the established MAP
                        // transform but paints above every facility plate.
                        BaseCampHelicopterFlybyLayer(
                          key: const ValueKey(
                            'base-camp-helicopter-flyby-layer',
                          ),
                          dashboardInteractive: _helicopterInteractive,
                          assembly: configuration.helicopterAssembly,
                        ),
                        if (_nightFilterActive)
                          const IgnorePointer(
                            key: ValueKey('base-camp-night-filter'),
                            child: ColoredBox(
                              color: baseCampMapNightOverlayColor,
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              // InteractiveViewer owns pan/pinch gestures.  Place alpha hit
              // surfaces above it and mirror its matrix so facility taps stay
              // aligned without competing with its full-screen recognizer.
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _transform,
                  builder: (context, _) => LayoutBuilder(
                    builder: (context, constraints) {
                      final geometry = BaseCampMapGeometry.contain(
                        constraints.biggest,
                      );
                      return Transform(
                        alignment: Alignment.topLeft,
                        transform: _transform.value,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            for (final facility in baseCampFacilities)
                              if (configuration.objects[facility.id]
                                  case final object? when object.visible)
                                _BaseCampAlphaFacilityTarget(
                                  facility: baseCampFacilityForObject(object),
                                  object: object,
                                  geometry: geometry,
                                  configuration: configuration,
                                  assetResolver: _assetResolver,
                                  enabled: _facilityLayerRevealed,
                                  onPressed: () => _openFacility(
                                    baseCampFacilityForObject(object),
                                  ),
                                ),
                            for (final facility in baseCampFacilities)
                              if (configuration.labels[facility.id]
                                  case final label? when label.visible)
                                for (final rect in baseCampLabelTapRects(
                                  label,
                                  geometry,
                                  configuration.objects.values
                                      .map(
                                        (object) => baseCampObjectViewportRect(
                                          object,
                                          geometry,
                                        ),
                                      )
                                      .toList(growable: false),
                                ))
                                  _BaseCampFacilityLabelTarget(
                                    facility: facility,
                                    rect: rect,
                                    onPressed: () => _openFacility(facility),
                                  ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: Tooltip(
                  message: 'Reset map framing',
                  child: GestureDetector(
                    onLongPress: _openEditor,
                    child: IconButton.filledTonal(
                      key: const ValueKey('base-camp-reset'),
                      onPressed: _reset,
                      icon: const Icon(Icons.refresh),
                    ).actionableFeedback(role: ActionableFeedbackRole.cursor),
                  ),
                ),
              ),
              if (selectedFacility != null)
                _FacilityConfirmation(
                  facility: selectedFacility,
                  onNo: _clearSelection,
                  onYes: _confirmSelection,
                  enabled: !_isNavigating,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FacilityConfirmation extends StatelessWidget {
  const _FacilityConfirmation({
    required this.facility,
    required this.onNo,
    required this.onYes,
    required this.enabled,
  });
  final BaseCampFacility facility;
  final VoidCallback onNo;
  final VoidCallback onYes;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 12,
    right: 12,
    bottom: 10,
    child: SafeArea(
      top: false,
      child: Semantics(
        container: true,
        label: 'Facility navigation confirmation',
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xE9142026),
                    border: Border.all(
                      color: const Color(0xFF68E8F2).withValues(alpha: .65),
                    ),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x5540C9DC),
                        blurRadius: 12,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: IgnorePointer(
                      child: DefaultTextStyle(
                        style: Theme.of(context).textTheme.labelSmall!.copyWith(
                          color: const Color(0xFFDDFBFF),
                          height: 1.25,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('BASE CAMP / FACILITY SELECT'),
                            const SizedBox(height: 2),
                            Text(
                              facility.label,
                              style: Theme.of(context).textTheme.titleSmall!
                                  .copyWith(
                                    color: const Color(0xFF68E8F2),
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const Text('この施設へ移動しますか？'),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _ConfirmationButton(
                    key: const ValueKey('base-camp-confirm-no'),
                    label: 'NO',
                    onPressed: enabled ? onNo : null,
                  ),
                  const SizedBox(width: 6),
                  _ConfirmationButton(
                    key: const ValueKey('base-camp-confirm-yes'),
                    label: 'YES',
                    highlighted: true,
                    onPressed: enabled ? onYes : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ConfirmationButton extends StatelessWidget {
  const _ConfirmationButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.highlighted = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 48,
    height: 44,
    child: OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: highlighted
            ? const Color(0xFF03161A)
            : const Color(0xFFB9F7FF),
        backgroundColor: highlighted
            ? const Color(0xFF68E8F2)
            : const Color(0x182E9DAC),
        side: const BorderSide(color: Color(0xFF68E8F2)),
        padding: EdgeInsets.zero,
        textStyle: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800),
      ),
      child: Text(label),
    ).actionableFeedback(role: ActionableFeedbackRole.cursor),
  );
}

@immutable
class BaseCampWalkerPose {
  const BaseCampWalkerPose({
    required this.sourcePosition,
    required this.direction,
    required this.isWalking,
  });

  final Offset sourcePosition;
  final Offset direction;
  final bool isWalking;

  bool get usesDownRightAsset => direction.dx >= 0 && direction.dy >= 0;
}

/// Time-based route sampler. It is independent of render frame rate and keeps
/// a walker exactly on its digitised source-image polyline in either direction.
BaseCampWalkerPose baseCampWalkerPose(String id, Duration elapsed) {
  final route = baseCampWalkerRoutes.singleWhere((route) => route.id == id);
  return baseCampWalkerPoseForRoute(route, elapsed);
}

BaseCampWalkerPose baseCampWalkerPoseForRoute(
  BaseCampWalkerRoute route,
  Duration elapsed,
) {
  final metrics = _BaseCampRouteMetrics(route);
  final seconds = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
  final local = (seconds + route.initialPhaseSeconds) % metrics.cycleSeconds;
  return metrics.poseAtElapsed(local);
}

/// Exposed for deterministic route-cycle verification without inspecting a
/// rendered frame. The duration includes the deterministic randomised pattern
/// of endpoint waits.
Duration baseCampWalkerCycleDuration(String id) {
  final route = baseCampWalkerRoutes.singleWhere((route) => route.id == id);
  return Duration(
    microseconds:
        (_BaseCampRouteMetrics(route).cycleSeconds *
                Duration.microsecondsPerSecond)
            .round(),
  );
}

class _BaseCampRouteMetrics {
  _BaseCampRouteMetrics(this.route)
    : segments = List<_BaseCampRouteSegment>.generate(
        route.sourcePoints.length - 1,
        (index) => _BaseCampRouteSegment(
          route.sourcePoints[index],
          route.sourcePoints[index + 1],
        ),
      ) {
    length = segments.fold<double>(0, (sum, segment) => sum + segment.length);
  }

  final BaseCampWalkerRoute route;
  final List<_BaseCampRouteSegment> segments;
  late final double length;

  double get travelSeconds => length / route.speed;
  double get cycleSeconds =>
      travelSeconds * route.pausePatternSeconds.length +
      route.pausePatternSeconds.fold<double>(0, (sum, pause) => sum + pause);

  double distanceAtTime(double seconds) => (seconds / travelSeconds) * length;

  BaseCampWalkerPose poseAtElapsed(double elapsedSeconds) {
    var remaining = elapsedSeconds;
    for (var leg = 0; leg < route.pausePatternSeconds.length; leg++) {
      final forward = leg.isEven;
      if (remaining < travelSeconds) {
        final distance = distanceAtTime(remaining);
        return poseAtDistance(
          forward ? distance : length - distance,
          isWalking: true,
          forward: forward,
        );
      }
      remaining -= travelSeconds;
      if (remaining < route.pausePatternSeconds[leg]) {
        return poseAtDistance(
          forward ? length : 0,
          isWalking: false,
          forward: forward,
        );
      }
      remaining -= route.pausePatternSeconds[leg];
    }
    return poseAtDistance(0, isWalking: false, forward: false);
  }

  BaseCampWalkerPose poseAtDistance(
    double distance, {
    required bool isWalking,
    required bool forward,
  }) {
    var remaining = distance.clamp(0, length).toDouble();
    for (final segment in segments) {
      if (remaining <= segment.length) {
        return BaseCampWalkerPose(
          sourcePosition: Offset.lerp(
            segment.start,
            segment.end,
            segment.length == 0 ? 0 : remaining / segment.length,
          )!,
          direction: forward ? segment.delta : -segment.delta,
          isWalking: isWalking,
        );
      }
      remaining -= segment.length;
    }
    final segment = segments.last;
    return BaseCampWalkerPose(
      sourcePosition: segment.end,
      direction: forward ? segment.delta : -segment.delta,
      isWalking: isWalking,
    );
  }
}

class _BaseCampRouteSegment {
  const _BaseCampRouteSegment(this.start, this.end);

  final Offset start;
  final Offset end;

  Offset get delta => end - start;
  double get length => delta.distance;
}

const baseCampObjectNominalSize = Size(250, 180);

Rect baseCampObjectViewportRect(
  BaseCampMapObject object,
  BaseCampMapGeometry geometry,
) {
  final position = geometry.sourceToViewport(object.position);
  final width = baseCampObjectNominalSize.width * geometry.scale * object.scale;
  final height =
      baseCampObjectNominalSize.height * geometry.scale * object.scale;
  return Rect.fromLTWH(
    position.dx - width * object.anchor.dx,
    position.dy - height * object.anchor.dy,
    width,
    height,
  );
}

/// Converts a normalized local object coordinate into the durable map-source
/// coordinate system, applying its anchor, scale and rotation exactly once.
Offset baseCampObjectLocalToSource(BaseCampMapObject object, Offset local) {
  final relative = Offset(
    (local.dx - object.anchor.dx) *
        baseCampObjectNominalSize.width *
        object.scale,
    (local.dy - object.anchor.dy) *
        baseCampObjectNominalSize.height *
        object.scale,
  );
  final cosine = math.cos(object.rotation);
  final sine = math.sin(object.rotation);
  return object.position +
      Offset(
        relative.dx * cosine - relative.dy * sine,
        relative.dx * sine + relative.dy * cosine,
      );
}

/// Inverse of [baseCampObjectLocalToSource], used by the editor to keep the
/// smoke point stored in FOOD-local coordinates while dragging in map space.
Offset baseCampSourceToObjectLocal(BaseCampMapObject object, Offset source) {
  final relative = source - object.position;
  final cosine = math.cos(object.rotation);
  final sine = math.sin(object.rotation);
  final unrotated = Offset(
    relative.dx * cosine + relative.dy * sine,
    -relative.dx * sine + relative.dy * cosine,
  );
  return Offset(
    unrotated.dx / (baseCampObjectNominalSize.width * object.scale) +
        object.anchor.dx,
    unrotated.dy / (baseCampObjectNominalSize.height * object.scale) +
        object.anchor.dy,
  );
}

/// A bounded, deterministic smoke layer. Particles live in map-source space,
/// so map zoom/pan and FOOD object transforms never detach the chimney trail.
class BaseCampFoodSmokeLayer extends StatelessWidget {
  const BaseCampFoodSmokeLayer({
    super.key,
    required this.configuration,
    required this.geometry,
    required this.elapsed,
  });

  final BaseCampMapConfiguration configuration;
  final BaseCampMapGeometry geometry;
  final Duration elapsed;

  @override
  Widget build(BuildContext context) => CustomPaint(
    key: const ValueKey('base-camp-food-smoke'),
    painter: _BaseCampFoodSmokePainter(
      food: configuration.objects['food']!,
      localOrigin: configuration.foodSmokeOrigin,
      effect: configuration.smokeFx,
      geometry: geometry,
      elapsed: elapsed,
    ),
    child: const SizedBox.expand(),
  );
}

class _BaseCampFoodSmokePainter extends CustomPainter {
  const _BaseCampFoodSmokePainter({
    required this.food,
    required this.localOrigin,
    required this.effect,
    required this.geometry,
    required this.elapsed,
  });

  final BaseCampMapObject food;
  final Offset localOrigin;
  final BaseCampSmokeFx effect;
  final BaseCampMapGeometry geometry;
  final Duration elapsed;

  @override
  void paint(Canvas canvas, Size size) {
    if (!effect.visible) return;
    final origin = baseCampObjectLocalToSource(food, localOrigin);
    final seconds = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final rate = 3 * effect.density;
    final newestGeneration = (seconds * rate).floor();
    for (var ageIndex = 0; ageIndex < 18; ageIndex++) {
      final generation = newestGeneration - ageIndex;
      final bornAt = generation / rate;
      final age = seconds - bornAt;
      final life = (2.8 + (generation.abs() % 5) * .3) * effect.lifetime;
      if (age < 0 || age > life) continue;
      final progress = age / life;
      final seed = math.sin(generation * 12.9898) * 43758.5453;
      final unit = seed - seed.floor();
      final swirl =
          math.sin(progress * math.pi * 2 + generation) * 7 * effect.turbulence;
      final drift =
          ((unit * 24 - 12) * effect.spread + swirl * effect.drift) *
          Curves.easeOut.transform(progress);
      final rise =
          (45 + ((unit * 30).round())) *
          effect.riseHeight *
          Curves.easeOut.transform(progress);
      final sourcePosition = origin + Offset(drift, -rise);
      final position = geometry.sourceToViewport(sourcePosition);
      final radius =
          (2 + (generation.abs() % 3)) *
          effect.particleSize *
          (1 + progress * effect.expansion) *
          geometry.scale;
      final alpha =
          (.24 *
                  effect.opacity *
                  (age / .35).clamp(0, 1) *
                  (1 - Curves.easeIn.transform(progress)))
              .clamp(0, .75)
              .toDouble();
      if (alpha <= 0) continue;
      canvas.drawCircle(
        position,
        radius * (1.45 + effect.softness * .35),
        Paint()
          ..color = const Color(0xFFD7D9D6).withValues(alpha: alpha * .42)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            radius * (.9 + effect.softness),
          ),
      );
      canvas.drawCircle(
        position,
        radius,
        Paint()..color = const Color(0xFFD7D9D6).withValues(alpha: alpha),
      );
      canvas.drawCircle(
        position + Offset(radius * .16, -radius * .12),
        radius * .52,
        Paint()
          ..color = const Color(
            0xFF9CA09B,
          ).withValues(alpha: alpha * .38 * effect.contrast),
      );
    }
  }

  @override
  bool shouldRepaint(_BaseCampFoodSmokePainter oldDelegate) =>
      oldDelegate.food != food ||
      oldDelegate.localOrigin != localOrigin ||
      oldDelegate.effect != effect ||
      oldDelegate.geometry != geometry ||
      oldDelegate.elapsed != elapsed;
}

/// Renders facility art in the same source space as the map. The object
/// records contain only asset references; imported binary records remain out
/// of exported JSON and can be resolved by the persistence layer.
class BaseCampObjectLayer extends StatelessWidget {
  const BaseCampObjectLayer({
    super.key,
    required this.configuration,
    required this.geometry,
    this.assetResolver,
    this.onObjectResolved,
    this.highlightedObjectId,
    this.highlightOpacity = 0,
    this.lighting,
    this.lightingPreview = BaseCampLightingPreview.auto,
    this.lightingClock,
  });

  final BaseCampMapConfiguration configuration;
  final BaseCampMapGeometry geometry;
  final BaseCampMapAssetResolver? assetResolver;
  final void Function(BaseCampMapObject object, bool displayed)?
  onObjectResolved;
  final String? highlightedObjectId;
  final double highlightOpacity;
  final BaseCampLightingConfiguration? lighting;
  final BaseCampLightingPreview lightingPreview;
  final DateTime Function()? lightingClock;

  @override
  Widget build(BuildContext context) {
    final objects =
        configuration.objects.values.where((item) => item.visible).toList()
          ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final object in objects)
          _BaseCampMapObjectPositioned(
            object: object,
            geometry: geometry,
            assetResolver: assetResolver,
            lighting: lighting,
            lightingPreview: lightingPreview,
            lightingClock: lightingClock,
            onResolved: onObjectResolved == null
                ? null
                : (displayed) => onObjectResolved!(object, displayed),
            highlightOpacity: object.id == highlightedObjectId
                ? highlightOpacity
                : 0,
          ),
      ],
    );
  }
}

/// Source-space facility plates remain interactive while their connector and
/// target marker travel with the map's image transform.
class BaseCampFacilityLabelLayer extends StatelessWidget {
  const BaseCampFacilityLabelLayer({
    super.key,
    required this.configuration,
    required this.geometry,
    this.highlightedId,
  });
  final BaseCampMapConfiguration configuration;
  final BaseCampMapGeometry geometry;
  final String? highlightedId;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _BaseCampFacilityLabelPainter(
      configuration,
      geometry,
      highlightedId,
    ),
  );
}

Rect baseCampFacilityLabelRect(
  BaseCampFacilityLabel label,
  BaseCampMapGeometry geometry,
) {
  final point = geometry.sourceToViewport(label.position);
  final width = 138 * label.scale * geometry.scale;
  final height = 37 * label.scale * geometry.scale;
  return Rect.fromCenter(center: point, width: width, height: height);
}

/// Returns bounded, plate-only input rectangles. Facility object layout boxes
/// are subtracted first so transparent facility margins remain transparent to
/// interaction and alpha hit testing stays the source of truth.
List<Rect> baseCampLabelTapRects(
  BaseCampFacilityLabel label,
  BaseCampMapGeometry geometry,
  List<Rect> objectRects,
) {
  // Facility alpha targets are painted above this bounded target and win any
  // overlap. Keeping this list API allows a future rotated-object clip while
  // retaining the shared plate geometry today.
  return <Rect>[baseCampFacilityLabelRect(label, geometry)];
}

class _BaseCampFacilityLabelTarget extends StatelessWidget {
  const _BaseCampFacilityLabelTarget({
    required this.facility,
    required this.rect,
    required this.onPressed,
  });
  final BaseCampFacility facility;
  final Rect rect;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Positioned(
    left: rect.left,
    top: rect.top,
    width: rect.width,
    height: rect.height,
    child: Semantics(
      button: true,
      label: '${facility.label} label',
      child: GestureDetector(
        key: ValueKey('base-camp-label-target-${facility.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _BaseCampFacilityLabelPainter extends CustomPainter {
  const _BaseCampFacilityLabelPainter(
    this.configuration,
    this.geometry,
    this.highlightedId,
  );
  final BaseCampMapConfiguration configuration;
  final BaseCampMapGeometry geometry;
  final String? highlightedId;
  @override
  void paint(Canvas canvas, Size size) {
    for (final facility in baseCampFacilities) {
      final label = configuration.labels[facility.id];
      if (label == null || !label.visible) continue;
      final start = geometry.sourceToViewport(label.connectorStart);
      final end = geometry.sourceToViewport(label.connectorEnd);
      final elbow = Offset.lerp(start, Offset(end.dx, start.dy), label.elbow)!;
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..lineTo(elbow.dx, elbow.dy)
        ..lineTo(end.dx, end.dy);
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFFE5DFCF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(.7, geometry.scale),
      );
      canvas.drawCircle(
        end,
        math.max(2, geometry.scale * 3),
        Paint()..color = const Color(0xFFE5DFCF),
      );
      final rect = baseCampFacilityLabelRect(label, geometry);
      final radius = Radius.circular(rect.height / 2);
      if (highlightedId == facility.id) {
        for (final (width, blur, alpha) in <(double, double, double)>[
          (5, 9, .65),
          (3, 3, .9),
          (1.5, 0, 1),
        ]) {
          final paint = Paint()
            ..color = const Color(0xff68edff).withValues(alpha: alpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = width * math.max(.7, geometry.scale);
          if (blur > 0) {
            paint.maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              blur * math.max(.5, geometry.scale),
            );
          }
          canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), paint);
        }
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, radius),
        Paint()..color = const Color(0xFF343622),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, radius),
        Paint()
          ..color = const Color(0xFFA9A083)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(.7, geometry.scale),
      );
      final dividerX = rect.left + rect.width * .16;
      canvas.drawLine(
        Offset(dividerX, rect.top + rect.height * .18),
        Offset(dividerX, rect.bottom - rect.height * .18),
        Paint()
          ..color = const Color(0xFFA9A083)
          ..strokeWidth = math.max(.7, geometry.scale),
      );
      _paintLabelIcon(
        canvas,
        _facilityIcon(facility.id),
        Rect.fromLTWH(rect.left, rect.top, rect.width * .16, rect.height),
        rect.height * .42,
      );
      _paintLabelText(
        canvas,
        facility.label,
        Rect.fromLTWH(dividerX, rect.top, rect.right - dividerX, rect.height),
        rect.height * .36,
      );
    }
  }

  @override
  bool shouldRepaint(_BaseCampFacilityLabelPainter old) =>
      old.configuration != configuration ||
      old.geometry != geometry ||
      old.highlightedId != highlightedId;
}

IconData _facilityIcon(String id) => switch (id) {
  'status' => Icons.monitor_heart,
  'food' => Icons.restaurant,
  'training' => Icons.fitness_center,
  'activity' => Icons.directions_walk,
  _ => Icons.flag,
};

void _paintLabelIcon(Canvas canvas, IconData icon, Rect rect, double fontSize) {
  final painter = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        color: const Color(0xFFF0E8D4),
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
        fontSize: fontSize,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(
    canvas,
    Offset(
      rect.center.dx - painter.width / 2,
      rect.center.dy - painter.height / 2,
    ),
  );
}

void _paintLabelText(Canvas canvas, String text, Rect rect, double fontSize) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: const Color(0xFFF0E8D4),
        fontFamily: 'IBMPlexMono',
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
      ),
    ),
    maxLines: 1,
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.center,
  )..layout(maxWidth: rect.width);
  painter.paint(
    canvas,
    Offset(
      rect.center.dx - painter.width / 2,
      rect.center.dy - painter.height / 2,
    ),
  );
}

/// Shares one IndexedDB read between an imported object's visual and alpha
/// hit mask. Asset IDs are immutable for an import; a replacement receives a
/// new ID, so old bytes cannot survive an editor update under the same key.
class BaseCampMapAssetResolver {
  BaseCampMapAssetResolver({
    Future<BaseCampStoredAsset?> Function(String assetId)? reader,
  }) : _reader = reader ?? BaseCampAssetStore().read;

  final Future<BaseCampStoredAsset?> Function(String assetId) _reader;
  final Map<String, Future<BaseCampStoredAsset?>> _reads =
      <String, Future<BaseCampStoredAsset?>>{};
  final Map<String, Future<_BaseCampAlphaMaskSequence?>> _alphaMasks =
      <String, Future<_BaseCampAlphaMaskSequence?>>{};
  Future<void> _alphaDecodeTail = Future<void>.value();

  Future<BaseCampStoredAsset?> read(String assetId) =>
      _reads.putIfAbsent(assetId, () => _reader(assetId));

  Future<_BaseCampAlphaMaskSequence?> _alphaMask(BaseCampMapObject object) =>
      _alphaMasks.putIfAbsent(object.assetId, () {
        return _scheduleAlphaDecode(() async {
          final bundled = baseCampObjectAssets[object.assetId];
          if (bundled != null) {
            final data = await rootBundle.load(bundled);
            return _BaseCampAlphaMaskSequence.decode(data.buffer.asUint8List());
          }
          final stored = await read(object.assetId);
          return stored == null
              ? null
              : _BaseCampAlphaMaskSequence.decode(stored.bytes);
        });
      });

  Future<T> _scheduleAlphaDecode<T>(Future<T> Function() decode) {
    final result = Completer<T>();
    _alphaDecodeTail = _alphaDecodeTail.then((_) async {
      // Keep alpha decoding serialized to bound peak memory, but do not gate
      // each facility on a rendered frame. iOS may throttle those frames after
      // an idle reopen, turning six harmless pacing waits into seconds before
      // the atomic facility reveal can complete.
      await Future<void>.value();
      try {
        result.complete(await decode());
      } catch (error, stackTrace) {
        result.completeError(error, stackTrace);
      }
    });
    return result.future;
  }

  void invalidate(String assetId) {
    _reads.remove(assetId);
    _alphaMasks.remove(assetId);
  }
}

class _BaseCampMapObjectPositioned extends StatelessWidget {
  const _BaseCampMapObjectPositioned({
    required this.object,
    required this.geometry,
    this.assetResolver,
    this.onResolved,
    this.highlightOpacity = 0,
    this.lighting,
    required this.lightingPreview,
    this.lightingClock,
  });
  final BaseCampMapObject object;
  final BaseCampMapGeometry geometry;
  final BaseCampMapAssetResolver? assetResolver;
  final ValueChanged<bool>? onResolved;
  final double highlightOpacity;
  final BaseCampLightingConfiguration? lighting;
  final BaseCampLightingPreview lightingPreview;
  final DateTime Function()? lightingClock;

  @override
  Widget build(BuildContext context) {
    final asset = baseCampObjectAssets[object.assetId];
    final selected = highlightOpacity > 0;
    final lightingLayer =
        lighting != null &&
            asset != null &&
            baseCampLightingTargets.contains(object.assetId)
        ? BaseCampLightingLayer(
            source: AssetImage(asset),
            configuration: lighting,
            target: object.assetId,
            preview: lightingPreview,
            clock: lightingClock,
          )
        : null;
    final position = geometry.sourceToViewport(object.position);
    final width =
        baseCampObjectNominalSize.width * geometry.scale * object.scale;
    final height =
        baseCampObjectNominalSize.height * geometry.scale * object.scale;
    return Positioned(
      key: ValueKey('base-camp-object-${object.id}'),
      left: position.dx - width * object.anchor.dx,
      top: position.dy - height * object.anchor.dy,
      width: width,
      height: height,
      child: Transform.rotate(
        angle: object.rotation,
        alignment: Alignment(
          object.anchor.dx * 2 - 1,
          object.anchor.dy * 2 - 1,
        ),
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            if (highlightOpacity > 0)
              Positioned(
                left: width * .13,
                right: width * .13,
                bottom: height * .06,
                height: height * .24,
                child: CustomPaint(
                  painter: _FacilityGroundLight(highlightOpacity),
                ),
              ),
            // Environmental lighting remains above ordinary buildings. Keep
            // the selected object's cyan artwork glow above that mask so its
            // state stays visible without changing the map's day/night clock.
            if (selected && lightingLayer != null) lightingLayer,
            BaseCampMapObjectImage(
              assetId: object.assetId,
              bundledAsset: asset,
              storedAsset: asset == null
                  ? assetResolver?.read(object.assetId)
                  : null,
              onFirstFrameResolved: onResolved,
              highlightOpacity: highlightOpacity,
            ),
            if (!selected && lightingLayer != null) lightingLayer,
          ],
        ),
      ),
    );
  }
}

class _FacilityGroundLight extends CustomPainter {
  const _FacilityGroundLight(this.opacity);
  final double opacity;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(1, size.height / size.width);
    final rect = Rect.fromLTWH(0, 0, size.width, size.width);
    canvas.drawOval(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(rect.center, size.width / 2, [
          const Color(0xff58eaff).withValues(alpha: .48 * opacity),
          const Color(0xff58eaff).withValues(alpha: 0),
        ]),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FacilityGroundLight old) => old.opacity != opacity;
}

/// A transparent, alpha-aware hit surface over the facility art.  It shares
/// the exact source transform, anchor, scale and rotation used by the image,
/// but never paints a rectangular affordance of its own.
class _BaseCampAlphaFacilityTarget extends StatelessWidget {
  const _BaseCampAlphaFacilityTarget({
    required this.facility,
    required this.object,
    required this.geometry,
    required this.configuration,
    required this.assetResolver,
    required this.enabled,
    required this.onPressed,
  });

  final BaseCampFacility facility;
  final BaseCampMapObject object;
  final BaseCampMapGeometry geometry;
  final BaseCampMapConfiguration configuration;
  final BaseCampMapAssetResolver assetResolver;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final path = Path()
      ..addPolygon(
        baseCampFacilityOutlineForConfiguration(
              baseCampFacilities.firstWhere((slot) => slot.id == object.id),
              configuration,
            )
            .map(
              (point) => geometry.sourceToViewport(
                Offset(
                  point.dx * baseCampMapSourceSize.width,
                  point.dy * baseCampMapSourceSize.height,
                ),
              ),
            )
            .toList(growable: false),
        true,
      );
    return Positioned.fill(
      key: ValueKey('base-camp-facility-${facility.id}'),
      child: _FacilityPathHitRegion(
        path: path,
        enabled: enabled,
        child: Semantics(
          button: true,
          label: '${facility.label} facility',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? onPressed : null,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _FacilityPathHitRegion extends SingleChildRenderObjectWidget {
  const _FacilityPathHitRegion({
    required this.path,
    required this.enabled,
    required super.child,
  });
  final Path path;
  final bool enabled;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFacilityPath(path, enabled);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderFacilityPath renderObject,
  ) {
    renderObject
      ..path = path
      ..enabled = enabled;
  }
}

class _RenderFacilityPath extends RenderProxyBox {
  _RenderFacilityPath(this.path, this.enabled);
  Path path;
  bool enabled;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      enabled &&
      path.contains(position) &&
      super.hitTest(result, position: position);
}

/// Resolves bundled art synchronously and user-imported art from IndexedDB.
/// A missing local binary remains explicit instead of silently substituting a
/// different facility image or modifying persisted object metadata.
class BaseCampMapObjectImage extends StatefulWidget {
  const BaseCampMapObjectImage({
    super.key,
    required this.assetId,
    this.bundledAsset,
    this.storedAsset,
    this.onFirstFrameResolved,
    this.highlightOpacity = 0,
  });

  final String assetId;
  final String? bundledAsset;
  final Future<BaseCampStoredAsset?>? storedAsset;
  final ValueChanged<bool>? onFirstFrameResolved;
  final double highlightOpacity;

  @override
  State<BaseCampMapObjectImage> createState() => _BaseCampMapObjectImageState();
}

class _BaseCampMapObjectImageState extends State<BaseCampMapObjectImage> {
  late Future<BaseCampStoredAsset?> _asset;
  ImageProvider<Object>? _provider;
  String? _providerIdentity;
  bool _precacheStarted = false;
  bool _decodeReady = false;
  bool _displayRecorded = false;
  bool _failureRecorded = false;
  bool _resolvedReported = false;
  late final Stopwatch _loadWatch;

  @override
  void initState() {
    super.initState();
    _loadWatch = Stopwatch();
    _restartLoad();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundled = widget.bundledAsset;
    if (bundled != null) {
      _setProvider(AssetImage(bundled), bundled);
    }
  }

  @override
  void didUpdateWidget(BaseCampMapObjectImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetId != widget.assetId ||
        oldWidget.bundledAsset != widget.bundledAsset ||
        oldWidget.storedAsset != widget.storedAsset) {
      _restartLoad();
      final bundled = widget.bundledAsset;
      if (bundled != null) _setProvider(AssetImage(bundled), bundled);
    }
  }

  void _restartLoad() {
    _provider = null;
    _providerIdentity = null;
    _precacheStarted = false;
    _decodeReady = false;
    _displayRecorded = false;
    _failureRecorded = false;
    _resolvedReported = false;
    _loadWatch
      ..reset()
      ..start();
    _asset = widget.bundledAsset == null
        ? widget.storedAsset ?? BaseCampAssetStore().read(widget.assetId)
        : Future<BaseCampStoredAsset?>.value(null);
    SystemDiagnostics.instance.record(
      'ASSET',
      'FACILITY_ASSET_LOAD_START',
      fields: <String, Object?>{'asset': _assetName},
    );
  }

  String get _assetName => widget.bundledAsset ?? widget.assetId;

  void _setProvider(ImageProvider<Object> provider, String identity) {
    if (_providerIdentity == identity) return;
    _provider = provider;
    _providerIdentity = identity;
    _precacheStarted = false;
    unawaited(_prepareProvider(provider, identity));
  }

  Future<void> _prepareProvider(
    ImageProvider<Object> provider,
    String identity,
  ) async {
    if (_precacheStarted) return;
    _precacheStarted = true;
    final cache = await baseCampImageCacheFields(provider, context);
    if (!mounted || identity != _providerIdentity) return;
    try {
      await baseCampPrecacheImage(provider, context);
      if (!mounted || identity != _providerIdentity) return;
      _decodeReady = true;
      recordBaseCampAssetReady(identity);
      SystemDiagnostics.instance.record(
        'ASSET',
        'FACILITY_ASSET_READY',
        fields: <String, Object?>{
          'asset': identity,
          'durationMs': _loadWatch.elapsedMilliseconds,
          ...cache,
        },
      );
      SystemDiagnostics.instance.record(
        'ASSET',
        'FACILITY_ASSET_LOAD_COMPLETE',
        fields: <String, Object?>{
          'asset': identity,
          'stage': 'decodeReady',
          'durationMs': _loadWatch.elapsedMilliseconds,
        },
      );
    } catch (error) {
      _recordFailure(identity, error, stage: 'decodeReady');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bundled = widget.bundledAsset;
    if (bundled != null) {
      return _withSelectionGlow(() => _image(_provider!, bundled));
    }
    return FutureBuilder<BaseCampStoredAsset?>(
      future: _asset,
      builder: (context, snapshot) {
        final asset = snapshot.data;
        if (asset != null) {
          _setProvider(MemoryImage(asset.bytes), widget.assetId);
          return _withSelectionGlow(
            () => _image(_provider!, widget.assetId, bytes: asset.bytes.length),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox.expand();
        }
        if (snapshot.hasError) {
          _recordFailure(widget.assetId, snapshot.error!, stage: 'storageRead');
        } else {
          _recordFailure(
            widget.assetId,
            StateError('missing stored asset'),
            stage: 'storageRead',
          );
        }
        return Semantics(
          label: 'Missing Base Camp asset',
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.fromBorderSide(
                BorderSide(color: Color(0xFF68E8F2), width: 1),
              ),
              color: Color(0x66101316),
            ),
            child: Center(
              child: Text(
                'MISSING\nASSET',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFFB8F8FF), fontSize: 8),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _image(ImageProvider<Object> provider, String asset, {int? bytes}) =>
      Image(
        image: provider,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.high,
        frameBuilder: (context, child, frame, synchronous) {
          if (frame != null || synchronous) {
            _recordDisplayed(asset, bytes: bytes);
          }
          return child;
        },
        errorBuilder: (context, error, stackTrace) {
          _recordFailure(asset, error, stage: 'display');
          return const SizedBox.expand();
        },
      );

  void _recordDisplayed(String asset, {int? bytes}) {
    if (_displayRecorded) return;
    _displayRecorded = true;
    _loadWatch.stop();
    recordBaseCampAssetReady(asset);
    SystemDiagnostics.instance.record(
      'ASSET',
      'FACILITY_ASSET_DISPLAY_COMPLETE',
      fields: <String, Object?>{
        'asset': asset,
        'fileBytes': ?bytes,
        'decodeReadyBeforeDisplay': _decodeReady,
        'durationMs': _loadWatch.elapsedMilliseconds,
      },
    );
    _reportResolved(true);
  }

  void _recordFailure(String asset, Object error, {required String stage}) {
    if (_failureRecorded) return;
    _failureRecorded = true;
    SystemDiagnostics.instance.record(
      'ASSET',
      'ASSET_LOAD_FAILED',
      fields: <String, Object?>{
        'asset': asset,
        'stage': stage,
        'errorType': error.runtimeType.toString(),
      },
    );
    _reportResolved(false);
  }

  void _reportResolved(bool displayed) {
    if (_resolvedReported) return;
    _resolvedReported = true;
    widget.onFirstFrameResolved?.call(displayed);
  }

  Widget _withSelectionGlow(Widget Function() createImage) {
    final opacity = widget.highlightOpacity;
    if (opacity <= 0) return createImage();
    // Each layer uses the image alpha itself, not its rectangular layout box.
    // Animated GIF frames are repainted by Image, so the glow follows their
    // current transparent frame without a separate facility polygon.
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        // The broad layer is deliberately painted first: it expands only the
        // image alpha, never the object's rectangular layout bounds.
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: ColorFiltered(
            colorFilter: ColorFilter.mode(
              const Color(0xFF63E8FF).withValues(alpha: .8 * opacity),
              BlendMode.srcIn,
            ),
            child: createImage(),
          ),
        ),
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: ColorFiltered(
            colorFilter: ColorFilter.mode(
              const Color(0xFF63E8FF).withValues(alpha: opacity),
              BlendMode.srcIn,
            ),
            child: createImage(),
          ),
        ),
        createImage(),
        ColorFiltered(
          colorFilter: ColorFilter.mode(
            const Color(0xFF63E8FF).withValues(alpha: .52 * opacity),
            BlendMode.srcATop,
          ),
          child: createImage(),
        ),
      ],
    );
  }
}

/// Decodes every frame so an animated facility's hit mask follows its current
/// visible alpha rather than its rectangular image bounds.
@immutable
class _BaseCampAlphaMaskSequence {
  const _BaseCampAlphaMaskSequence(this.frames, this.durations);

  final List<_BaseCampAlphaMask> frames;
  final List<Duration> durations;

  static Future<_BaseCampAlphaMaskSequence?> decode(Uint8List encoded) async {
    // Hit testing never needs the full 1600px facility source. Bounding the
    // dedicated alpha decode avoids retaining a second full-resolution copy
    // of every facility while preserving sub-pixel accuracy at map scale.
    final codec = await ui.instantiateImageCodec(
      encoded,
      targetWidth: 512,
      allowUpscaling: false,
    );
    try {
      final frames = <_BaseCampAlphaMask>[];
      final durations = <Duration>[];
      for (var index = 0; index < codec.frameCount; index++) {
        final frame = await codec.getNextFrame();
        try {
          final mask = await _BaseCampAlphaMask.fromImage(frame.image);
          if (mask == null) return null;
          frames.add(mask);
          durations.add(frame.duration);
        } finally {
          frame.image.dispose();
        }
      }
      return frames.isEmpty
          ? null
          : _BaseCampAlphaMaskSequence(frames, durations);
    } finally {
      codec.dispose();
    }
  }

  bool contains(Offset position, Size outputSize, Duration elapsed) {
    final total = durations.fold<Duration>(
      Duration.zero,
      (sum, duration) => sum + duration,
    );
    if (total <= Duration.zero) {
      return frames.first.contains(position, outputSize);
    }
    var remaining = elapsed.inMicroseconds % total.inMicroseconds;
    for (var index = 0; index < frames.length; index++) {
      final duration = durations[index].inMicroseconds;
      if (remaining < duration || index == frames.length - 1) {
        return frames[index].contains(position, outputSize);
      }
      remaining -= duration;
    }
    return false;
  }
}

/// A decoded RGBA alpha frame for image-space hit testing.
@immutable
class _BaseCampAlphaMask {
  const _BaseCampAlphaMask(this.width, this.height, this.alpha);

  final int width;
  final int height;
  final Uint8List alpha;

  static Future<_BaseCampAlphaMask?> fromImage(ui.Image image) async {
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (rgba == null) return null;
    final pixels = rgba.buffer.asUint8List();
    final alpha = Uint8List(image.width * image.height);
    for (var index = 0; index < alpha.length; index++) {
      alpha[index] = pixels[index * 4 + 3];
    }
    return _BaseCampAlphaMask(image.width, image.height, alpha);
  }

  bool contains(Offset localPosition, Size outputSize) {
    if (outputSize.isEmpty) return false;
    final fitted = applyBoxFit(
      BoxFit.contain,
      Size(width.toDouble(), height.toDouble()),
      outputSize,
    );
    final destination = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & outputSize,
    );
    if (!destination.contains(localPosition)) return false;
    final x =
        ((localPosition.dx - destination.left) / destination.width * width)
            .floor()
            .clamp(0, width - 1);
    final y =
        ((localPosition.dy - destination.top) / destination.height * height)
            .floor()
            .clamp(0, height - 1);
    return alpha[y * width + x] > 12;
  }
}

class BaseCampWalkerPreviewLayer extends StatelessWidget {
  const BaseCampWalkerPreviewLayer({
    super.key,
    required this.elapsed,
    required this.reducedMotion,
    required this.configuration,
    required this.geometry,
  });

  final Duration elapsed;
  final bool reducedMotion;
  final BaseCampMapConfiguration configuration;
  final BaseCampMapGeometry geometry;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final spriteHeight =
            geometry.scale * BaseCampWalkingSettings.spriteHeight;
        return Stack(
          fit: StackFit.expand,
          children: [
            for (final defaultRoute in <BaseCampWalkerRoute>[
              baseCampRouteA,
              ...baseCampWalkerRoutes,
            ])
              if (configuration.routes[defaultRoute.id] case final points?)
                _BaseCampGifWalkerPositioned(
                  route: defaultRoute.withSourcePoints(points),
                  pose: baseCampWalkerPoseForRoute(
                    defaultRoute.withSourcePoints(points),
                    elapsed,
                  ),
                  geometry: geometry,
                  spriteHeight: spriteHeight * configuration.soldierScale,
                  reducedMotion: reducedMotion,
                  assetForPose: defaultRoute.id == 'route-a'
                      ? (pose) => pose.direction.dx >= 0
                            ? baseCampWalkerRearUpperRightAsset
                            : baseCampWalkerFrontAsset
                      : null,
                )
              else
                _BaseCampGifWalkerPositioned(
                  route: defaultRoute,
                  pose: baseCampWalkerPose(defaultRoute.id, elapsed),
                  geometry: geometry,
                  spriteHeight: spriteHeight * configuration.soldierScale,
                  reducedMotion: reducedMotion,
                  assetForPose: defaultRoute.id == 'route-a'
                      ? (pose) => pose.direction.dx >= 0
                            ? baseCampWalkerRearUpperRightAsset
                            : baseCampWalkerFrontAsset
                      : null,
                ),
            for (final soldier in configuration.staticSoldiers)
              if (soldier.visible)
                _BaseCampStaticSoldierPositioned(
                  soldier: soldier,
                  geometry: geometry,
                  elapsed: elapsed,
                  spriteHeight:
                      spriteHeight * configuration.soldierScale * soldier.scale,
                  reducedMotion: reducedMotion,
                ),
          ],
        );
      },
    );
  }
}

class _BaseCampStaticSoldierPositioned extends StatelessWidget {
  const _BaseCampStaticSoldierPositioned({
    required this.soldier,
    required this.geometry,
    required this.elapsed,
    required this.spriteHeight,
    required this.reducedMotion,
  });
  final BaseCampStaticSoldier soldier;
  final BaseCampMapGeometry geometry;
  final Duration elapsed;
  final double spriteHeight;
  final bool reducedMotion;
  @override
  Widget build(BuildContext context) {
    final point = geometry.sourceToViewport(soldier.position);
    final width = spriteHeight * .6;
    final phase =
        elapsed.inMilliseconds / 1000 / soldier.breathingPeriod * math.pi * 2 +
        soldier.id.hashCode;
    final breath = (!reducedMotion && soldier.breathing)
        ? math.sin(phase) * .006 * soldier.breathingIntensity
        : 0.0;
    final asset = switch (soldier.direction) {
      'back' => baseCampWalkerRearUpperRightAsset,
      'right' => baseCampWalkerDownRightAsset,
      'left' => baseCampWalkerUpLeftAsset,
      _ => baseCampWalkerFrontAsset,
    };
    return Positioned(
      key: ValueKey('base-camp-static-soldier-${soldier.id}'),
      left: point.dx - width / 2,
      top: point.dy - spriteHeight,
      width: width,
      height: spriteHeight,
      child: Transform.scale(
        alignment: Alignment.bottomCenter,
        scaleY: 1 + breath,
        child: _BaseCampGifWalker(
          assetPath: asset,
          walking: false,
          reducedMotion: reducedMotion,
        ),
      ),
    );
  }
}

class _BaseCampGifWalkerPositioned extends StatelessWidget {
  const _BaseCampGifWalkerPositioned({
    required this.route,
    required this.pose,
    required this.geometry,
    required this.spriteHeight,
    required this.reducedMotion,
    this.assetForPose,
  });

  final BaseCampWalkerRoute route;
  final BaseCampWalkerPose pose;
  final BaseCampMapGeometry geometry;
  final double spriteHeight;
  final bool reducedMotion;
  final String Function(BaseCampWalkerPose pose)? assetForPose;

  @override
  Widget build(BuildContext context) {
    final width = spriteHeight * .6;
    final position = geometry.sourceToViewport(pose.sourcePosition);
    return Positioned(
      key: ValueKey('base-camp-walker-${route.id}'),
      left: position.dx - width / 2,
      top: position.dy - spriteHeight,
      width: width,
      height: spriteHeight,
      child: _BaseCampGifWalker(
        assetPath:
            assetForPose?.call(pose) ??
            (pose.usesDownRightAsset
                ? baseCampWalkerDownRightAsset
                : baseCampWalkerUpLeftAsset),
        walking: pose.isWalking,
        reducedMotion: reducedMotion,
      ),
    );
  }
}

/// Uses the approved animated asset while travelling, and its decoded first
/// GIF frame at route endpoints so a stopped walker does not keep stepping.
class _BaseCampGifWalker extends StatefulWidget {
  const _BaseCampGifWalker({
    required this.assetPath,
    required this.walking,
    required this.reducedMotion,
  });

  final String assetPath;
  final bool walking;
  final bool reducedMotion;

  @override
  State<_BaseCampGifWalker> createState() => _BaseCampGifWalkerState();
}

class _BaseCampGifWalkerState extends State<_BaseCampGifWalker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _frames;

  Duration get _cycleDuration => Duration(
    milliseconds:
        baseCampWalkerFrameAssets(widget.assetPath).length *
        baseCampWalkerFrameDuration(widget.assetPath).inMilliseconds,
  );

  @override
  void initState() {
    super.initState();
    _frames = AnimationController(vsync: this, duration: _cycleDuration);
    _syncAnimation();
  }

  @override
  void didUpdateWidget(_BaseCampGifWalker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetPath != widget.assetPath) {
      _frames
        ..duration = _cycleDuration
        ..value = 0;
    }
    _syncAnimation();
  }

  void _syncAnimation() {
    if (widget.walking && !widget.reducedMotion) {
      if (!_frames.isAnimating) _frames.repeat();
    } else {
      _frames
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _frames.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frames = baseCampWalkerFrameAssets(widget.assetPath);
    return AnimatedBuilder(
      animation: _frames,
      builder: (_, _) {
        final index = widget.walking && !widget.reducedMotion
            ? (_frames.value * frames.length).floor() % frames.length
            : 0;
        return Image.asset(
          frames[index],
          key: ValueKey('${widget.assetPath}:$index'),
          fit: BoxFit.contain,
          filterQuality: FilterQuality.none,
          gaplessPlayback: true,
          cacheHeight: baseCampWalkerDecodeHeight,
          frameBuilder: (context, child, frame, synchronous) {
            if (frame != null || synchronous) {
              recordBaseCampAssetReady(frames[index]);
            }
            return child;
          },
        );
      },
    );
  }
}
