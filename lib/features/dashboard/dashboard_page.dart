import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, Path, PathMetric;

import 'package:flutter/material.dart';

import 'package:material_symbols_icons/symbols.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/engine/activity_summary.dart';
import '../../core/engine/food_summary.dart';
import '../../core/engine/operation_status.dart';
import '../../core/engine/training_summary.dart';
import '../../core/models/meal_data.dart';
import '../../core/repositories/food_repository.dart';
import '../food/widgets/food_supply_v13.dart';
import '../../core/navigation/app_routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_radius.dart';
import '../../core/widgets/operation_button.dart';
import '../../core/widgets/operation_card.dart';
import '../../core/widgets/dashboard_glass_card.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/status_lamp.dart';
import '../system/widgets/system_menu_button.dart';
import '../../core/widgets/operation_text_field.dart';
import '../../core/services/daily_log_mutation_guard.dart';
import '../../core/services/device_settings_controller.dart';
import '../../core/services/system_diagnostics.dart';
import '../../core/services/touch_ripple_audio.dart';
import '../../core/widgets/confirmed_log_message.dart';
import '../../core/widgets/holographic_ambient_background.dart';
import '../../core/widgets/presentation_capabilities.dart';
import '../../core/widgets/global_touch_ripple.dart';
import '../../core/state/app_initialization_state.dart';

import '../food/services/food_submit_service.dart';
import '../food/data/water_quick_presets.dart';
import '../food/widgets/food_saved_floating_hud.dart';
import '../morning/models/morning_fact.dart';
import '../morning/models/morning_fact_state.dart';

import '../food/models/food_summary_state.dart';
import '../activity/models/activity_summary_state.dart';

import '../training/models/training_summary_state.dart';
import '../command_center/models/daily_command_read_model.dart';
import '../command_center/services/daily_command_read_model_builder.dart';
import '../command_center/widgets/daily_command_item.dart';
import '../command_center/widgets/semantic_help_popover.dart';
import '../command_center/pages/command_center_page.dart'
    show
        CommandCenterPage,
        CommandCenterSection,
        cycleStateHelp,
        cycleStateIconFor,
        cycleStateShortLabelFor;
import '../command_center/widgets/brief_debrief_page.dart' show BriefDebriefTab;
import '../repositories/app_repository_container.dart';
import '../operation_date/models/operation_local_date.dart';
import '../operation_date/models/operation_state.dart';
import '../operation_date/services/daily_finalize_coordinator_factory.dart';
import '../operation_date/services/operation_date_service.dart';
import '../operation_date/state/finalize_date_transition.dart';
import '../operation_date/widgets/operation_date_presentation_switcher.dart';
import '../report_sync/models/daily_debrief_record.dart';
import '../report_sync/models/daily_debrief_state.dart';
import '../report_sync/models/morning_brief_state.dart';
import '../schedule/models/schedule_plan_revision.dart';
import '../schedule/models/schedule_record.dart';
import '../schedule/pages/calendar_page.dart';

import 'models/dynamic_daily_target.dart';
import 'services/dashboard_plan_information_service.dart';
import 'services/dynamic_daily_target_service.dart';
import 'widgets/operation_ambient_animation.dart';
import 'widgets/dashboard_ambient_wildlife_stage.dart';
import '../system/pages/ambient_wildlife_v2.dart';
import '../themes/base_camp/widgets/base_camp_map.dart';
import '../themes/base_camp/widgets/base_camp_hydration_unit.dart';
import 'dashboard_startup_trace.dart';

/// A presentation-only switch. Dashboard state, data loading, navigation, and
/// all operation behavior remain shared between the two theme entrypoints.
enum DashboardQuickAccessPresentation { standard, baseCamp }

/// Dashboard-specific page-space circuitry. The normalised coordinates are
/// intentionally composed for the broad Dashboard viewport rather than the
/// Calendar plane or the former narrow SCHEDULE panel.
const dashboardPageCircuitRoutes = <HolographicCircuitRoute>[
  HolographicCircuitRoute(
    nodePointIndexes: [3, 6],
    points: [
      Offset(-.12, .16),
      Offset(.12, .16),
      Offset(.22, .25),
      Offset(.38, .25),
      Offset(.46, .16),
      Offset(.67, .16),
      Offset(.76, .27),
      Offset(1.10, .27),
    ],
  ),
  HolographicCircuitRoute(
    nodePointIndexes: [2, 5, 8],
    topologyTraces: [
      HolographicCircuitTopologyTrace(
        kind: HolographicCircuitTopologyKind.parallel,
        activationPointIndex: 3,
        points: [
          Offset(.31, .70),
          Offset(.36, .66),
          Offset(.50, .66),
          Offset(.59, .56),
          Offset(.70, .56),
        ],
      ),
    ],
    points: [
      Offset(-.10, .82),
      Offset(.10, .82),
      Offset(.21, .70),
      Offset(.31, .70),
      Offset(.31, .57),
      Offset(.46, .57),
      Offset(.57, .46),
      Offset(.70, .46),
      Offset(.70, .34),
      Offset(.90, .34),
      Offset(1.12, .22),
    ],
  ),
  // Central vertical PCB backbone spanning the upper, middle, and lower page.
  HolographicCircuitRoute(
    nodePointIndexes: [2, 5, 8],
    points: [
      Offset(.49, -.12),
      Offset(.49, .11),
      Offset(.42, .18),
      Offset(.42, .35),
      Offset(.52, .35),
      Offset(.52, .52),
      Offset(.45, .59),
      Offset(.45, .77),
      Offset(.56, .77),
      Offset(.56, 1.12),
    ],
  ),
  // Central horizontal PCB backbone with a restrained offset through centre.
  HolographicCircuitRoute(
    nodePointIndexes: [3, 6, 9],
    points: [
      Offset(-.12, .50),
      Offset(.10, .50),
      Offset(.20, .41),
      Offset(.36, .41),
      Offset(.44, .50),
      Offset(.59, .50),
      Offset(.67, .41),
      Offset(.82, .41),
      Offset(.82, .54),
      Offset(.97, .54),
      Offset(1.12, .44),
    ],
  ),
  HolographicCircuitRoute(
    terminalNode: true,
    nodePointIndexes: [3, 6],
    topologyTraces: [
      HolographicCircuitTopologyTrace(
        kind: HolographicCircuitTopologyKind.branch,
        activationPointIndex: 3,
        terminalNode: true,
        points: [
          Offset(.34, .40),
          Offset(.45, .29),
          Offset(.58, .29),
          Offset(.67, .20),
        ],
      ),
    ],
    points: [
      Offset(-.12, .64),
      Offset(.12, .64),
      Offset(.23, .53),
      Offset(.34, .40),
      Offset(.34, .54),
      Offset(.48, .54),
      Offset(.59, .65),
      Offset(.75, .65),
      Offset(.86, .76),
      Offset(1.10, .76),
    ],
  ),
  HolographicCircuitRoute(
    terminalNode: true,
    nodePointIndexes: [3, 6],
    topologyTraces: [
      HolographicCircuitTopologyTrace(
        kind: HolographicCircuitTopologyKind.parallel,
        activationPointIndex: 3,
        points: [
          Offset(.69, .76),
          Offset(.62, .80),
          Offset(.49, .80),
          Offset(.39, .70),
          Offset(.25, .70),
        ],
      ),
    ],
    points: [
      Offset(1.12, .88),
      Offset(.91, .88),
      Offset(.80, .77),
      Offset(.69, .77),
      Offset(.69, .64),
      Offset(.54, .64),
      Offset(.42, .53),
      Offset(.28, .53),
      Offset(.16, .42),
      Offset(-.10, .42),
    ],
  ),
];

const dashboardPageCircuitTrafficScenarios =
    <HolographicCircuitTrafficScenario>[
      HolographicCircuitTrafficScenario([HolographicCircuitTrafficEntry(0)]),
      HolographicCircuitTrafficScenario([HolographicCircuitTrafficEntry(1)]),
      HolographicCircuitTrafficScenario([
        HolographicCircuitTrafficEntry(2),
        HolographicCircuitTrafficEntry(5, startDelay: .8),
      ]),
      HolographicCircuitTrafficScenario([HolographicCircuitTrafficEntry(3)]),
      HolographicCircuitTrafficScenario([HolographicCircuitTrafficEntry(4)]),
      HolographicCircuitTrafficScenario([
        HolographicCircuitTrafficEntry(5),
        HolographicCircuitTrafficEntry(0, startDelay: .75),
      ]),
    ];

/// A single, pre-planned electrical phase for the Dashboard brand sign.
///
/// The phases are intentionally data rather than frame-time randomness: an
/// event chooses one plan once, then plays it deterministically to recovery.
@immutable
class DashboardNeonFaultPhase {
  const DashboardNeonFaultPhase({
    required this.duration,
    required this.coreIntensity,
    required this.innerGlowIntensity,
    required this.outerGlowIntensity,
    required this.logoIntensity,
    required this.frameTubeIntensity,
    required this.frameReflectionIntensity,
  });

  final Duration duration;
  final double coreIntensity;
  final double innerGlowIntensity;
  final double outerGlowIntensity;
  final double logoIntensity;
  final double frameTubeIntensity;
  final double frameReflectionIntensity;

  bool get isFullyIlluminated =>
      coreIntensity == 1 &&
      innerGlowIntensity == 1 &&
      outerGlowIntensity == 1 &&
      logoIntensity == 1 &&
      frameTubeIntensity == 1 &&
      frameReflectionIntensity == 1;
}

/// A named, weighted electrical fault plan for the physical Dashboard sign.
@immutable
class DashboardNeonFaultFamily {
  const DashboardNeonFaultFamily({
    required this.name,
    required this.weight,
    required this.phases,
  });

  final String name;
  final int weight;
  final List<DashboardNeonFaultPhase> phases;
}

/// Pre-planned, irregular old-neon fault plans used by the header.
class DashboardNeonFaultPatterns {
  DashboardNeonFaultPatterns._();

  static const minimumInterval = Duration(seconds: 20);
  static const maximumInterval = Duration(seconds: 60);

  static const stable = DashboardNeonFaultPhase(
    duration: Duration.zero,
    coreIntensity: 1,
    innerGlowIntensity: 1,
    outerGlowIntensity: 1,
    logoIntensity: 1,
    frameTubeIntensity: 1,
    frameReflectionIntensity: 1,
  );

  static const _sharedDip = DashboardNeonFaultPhase(
    duration: Duration(milliseconds: 85),
    coreIntensity: .4,
    innerGlowIntensity: .2,
    outerGlowIntensity: .05,
    logoIntensity: .35,
    frameTubeIntensity: .2,
    frameReflectionIntensity: .16,
  );
  static const _sharedDark = DashboardNeonFaultPhase(
    duration: Duration(milliseconds: 92),
    coreIntensity: 0,
    innerGlowIntensity: .02,
    outerGlowIntensity: 0,
    logoIntensity: .03,
    frameTubeIntensity: .02,
    frameReflectionIntensity: .05,
  );
  static const _weakRestrike = DashboardNeonFaultPhase(
    duration: Duration(milliseconds: 65),
    coreIntensity: .55,
    innerGlowIntensity: .18,
    outerGlowIntensity: .07,
    logoIntensity: .45,
    frameTubeIntensity: .18,
    frameReflectionIntensity: .18,
  );
  static const _sharedRecovery = DashboardNeonFaultPhase(
    duration: Duration(milliseconds: 110),
    coreIntensity: 1,
    innerGlowIntensity: .72,
    outerGlowIntensity: .5,
    logoIntensity: .72,
    frameTubeIntensity: .55,
    frameReflectionIntensity: .46,
  );
  static const _wordmarkWeak = DashboardNeonFaultPhase(
    duration: Duration(milliseconds: 78),
    coreIntensity: .2,
    innerGlowIntensity: .06,
    outerGlowIntensity: .01,
    logoIntensity: .56,
    frameTubeIntensity: .74,
    frameReflectionIntensity: .2,
  );
  static const _wordmarkDark = DashboardNeonFaultPhase(
    duration: Duration(milliseconds: 58),
    coreIntensity: 0,
    innerGlowIntensity: 0,
    outerGlowIntensity: 0,
    logoIntensity: .42,
    frameTubeIntensity: .66,
    frameReflectionIntensity: .12,
  );
  static const _logoContact = DashboardNeonFaultPhase(
    duration: Duration(milliseconds: 120),
    coreIntensity: .9,
    innerGlowIntensity: .6,
    outerGlowIntensity: .38,
    logoIntensity: .05,
    frameTubeIntensity: .86,
    frameReflectionIntensity: .32,
  );
  static const _logoReturn = DashboardNeonFaultPhase(
    duration: Duration(milliseconds: 78),
    coreIntensity: 1,
    innerGlowIntensity: .82,
    outerGlowIntensity: .62,
    logoIntensity: .46,
    frameTubeIntensity: .92,
    frameReflectionIntensity: .55,
  );
  static const _logoFirst = DashboardNeonFaultPhase(
    duration: Duration(milliseconds: 96),
    coreIntensity: .12,
    innerGlowIntensity: .03,
    outerGlowIntensity: 0,
    logoIntensity: .62,
    frameTubeIntensity: .34,
    frameReflectionIntensity: .26,
  );
  static const _nearRecovery = DashboardNeonFaultPhase(
    duration: Duration(milliseconds: 140),
    coreIntensity: 1,
    innerGlowIntensity: .65,
    outerGlowIntensity: .42,
    logoIntensity: .8,
    frameTubeIntensity: .62,
    frameReflectionIntensity: .4,
  );

  /// Each plan is 350--900ms, begins stable, and settles in its stable state.
  static const families = <DashboardNeonFaultFamily>[
    DashboardNeonFaultFamily(
      name: 'shared_transformer_dip',
      weight: 34,
      phases: [
        stable,
        _sharedDip,
        _sharedDark,
        _weakRestrike,
        _sharedRecovery,
        stable,
      ],
    ),
    DashboardNeonFaultFamily(
      name: 'failed_shared_restrike',
      weight: 28,
      phases: [
        stable,
        _sharedDark,
        _weakRestrike,
        DashboardNeonFaultPhase(
          duration: Duration(milliseconds: 70),
          coreIntensity: 0,
          innerGlowIntensity: 0,
          outerGlowIntensity: 0,
          logoIntensity: .02,
          frameTubeIntensity: .04,
          frameReflectionIntensity: .05,
        ),
        DashboardNeonFaultPhase(
          duration: Duration(milliseconds: 60),
          coreIntensity: .7,
          innerGlowIntensity: .25,
          outerGlowIntensity: .1,
          logoIntensity: .55,
          frameTubeIntensity: .26,
          frameReflectionIntensity: .22,
        ),
        DashboardNeonFaultPhase(
          duration: Duration(milliseconds: 45),
          coreIntensity: .12,
          innerGlowIntensity: .03,
          outerGlowIntensity: 0,
          logoIntensity: .1,
          frameTubeIntensity: .08,
          frameReflectionIntensity: .08,
        ),
        _nearRecovery,
        stable,
      ],
    ),
    DashboardNeonFaultFamily(
      name: 'wordmark_tube_instability',
      weight: 20,
      phases: [
        stable,
        _wordmarkWeak,
        _wordmarkDark,
        DashboardNeonFaultPhase(
          duration: Duration(milliseconds: 55),
          coreIntensity: .64,
          innerGlowIntensity: .14,
          outerGlowIntensity: .04,
          logoIntensity: .64,
          frameTubeIntensity: .76,
          frameReflectionIntensity: .22,
        ),
        _wordmarkWeak,
        _sharedRecovery,
        stable,
      ],
    ),
    DashboardNeonFaultFamily(
      name: 'logo_emblem_contact',
      weight: 8,
      phases: [
        stable,
        _logoContact,
        DashboardNeonFaultPhase(
          duration: Duration(milliseconds: 48),
          coreIntensity: .94,
          innerGlowIntensity: .7,
          outerGlowIntensity: .45,
          logoIntensity: .32,
          frameTubeIntensity: .9,
          frameReflectionIntensity: .42,
        ),
        _logoContact,
        _logoReturn,
        stable,
      ],
    ),
    DashboardNeonFaultFamily(
      name: 'staged_logo_first_recovery',
      weight: 10,
      phases: [
        stable,
        _sharedDip,
        _sharedDark,
        _logoFirst,
        DashboardNeonFaultPhase(
          duration: Duration(milliseconds: 62),
          coreIntensity: .62,
          innerGlowIntensity: .13,
          outerGlowIntensity: .03,
          logoIntensity: .72,
          frameTubeIntensity: .38,
          frameReflectionIntensity: .28,
        ),
        _wordmarkWeak,
        DashboardNeonFaultPhase(
          duration: Duration(milliseconds: 110),
          coreIntensity: 1,
          innerGlowIntensity: .78,
          outerGlowIntensity: .54,
          logoIntensity: .85,
          frameTubeIntensity: .7,
          frameReflectionIntensity: .52,
        ),
        stable,
      ],
    ),
    DashboardNeonFaultFamily(
      name: 'frame_perimeter_contact',
      weight: 7,
      phases: [
        stable,
        DashboardNeonFaultPhase(
          duration: Duration(milliseconds: 74),
          coreIntensity: .92,
          innerGlowIntensity: .72,
          outerGlowIntensity: .48,
          logoIntensity: .76,
          frameTubeIntensity: .18,
          frameReflectionIntensity: .22,
        ),
        DashboardNeonFaultPhase(
          duration: Duration(milliseconds: 49),
          coreIntensity: .88,
          innerGlowIntensity: .68,
          outerGlowIntensity: .45,
          logoIntensity: .72,
          frameTubeIntensity: .48,
          frameReflectionIntensity: .34,
        ),
        DashboardNeonFaultPhase(
          duration: Duration(milliseconds: 67),
          coreIntensity: .94,
          innerGlowIntensity: .74,
          outerGlowIntensity: .52,
          logoIntensity: .78,
          frameTubeIntensity: .04,
          frameReflectionIntensity: .14,
        ),
        DashboardNeonFaultPhase(
          duration: Duration(milliseconds: 165),
          coreIntensity: 1,
          innerGlowIntensity: .84,
          outerGlowIntensity: .62,
          logoIntensity: .84,
          frameTubeIntensity: .58,
          frameReflectionIntensity: .44,
        ),
        stable,
      ],
    ),
  ];

  static List<List<DashboardNeonFaultPhase>> get patterns =>
      families.map((family) => family.phases).toList(growable: false);

  static DashboardNeonFaultFamily choose(math.Random random) {
    final totalWeight = families.fold<int>(
      0,
      (total, family) => total + family.weight,
    );
    var selection = random.nextInt(totalWeight);
    for (final family in families) {
      selection -= family.weight;
      if (selection < 0) return family;
    }
    return families.last;
  }

  static Duration intervalFor(math.Random random) {
    final span =
        maximumInterval.inMilliseconds - minimumInterval.inMilliseconds;
    return Duration(
      milliseconds: minimumInterval.inMilliseconds + random.nextInt(span + 1),
    );
  }
}

/// Fixed, device-independent geometry for the compact physical neon sign.
/// Keeping it data-backed lets the visual contract be tested without relying
/// on blur-fringe pixels.
abstract final class DashboardNeonTubeGeometry {
  // The physical body, illuminated perimeter, and content envelope are three
  // distinct layers. Frame/perimeter tightening must never consume the
  // wordmark's safe breathing room.
  // The wider body grows the illuminated perimeter and content envelope
  // together. The physical-frame/perimeter seam intentionally stays fixed.
  static const signWidth = 128.0;
  static const signHeight = 42.0;
  static const physicalFrameRadius = 6.0;
  static const physicalFrameStrokeWidth = 1.0;
  static const perimeterHorizontalInset = .5;
  static const perimeterVerticalInset = 1.0;
  static const perimeterRadius = 5.0;
  static const signHorizontalPadding = 1.0;
  static const contentSafeHorizontalClearance = 3.0;
  static const contentSafeVerticalClearance = 2.0;
  static const v2LogoSize = 33.0;
  static const logoScaleFromV2 = .92;
  static const logoSize = v2LogoSize * logoScaleFromV2;
  static const logoWordmarkGap = 1.0;
  // Measured from the supplied 1290px transparent canvas at alpha > 8.
  static const logoVisibleWidthFraction = 1259 / 1290;
  static const logoVisibleHeightFraction = 1185 / 1290;
  static const logoVisibleWidth = logoSize * logoVisibleWidthFraction;
  static const logoVisibleHeight = logoSize * logoVisibleHeightFraction;
  static const logoPaintOffsetX = -2.0;
  static const logoOuterGlowOpacity = .48;
  static const logoNeonEdgeOpacity = 1.0;
  static const logoHotCoreOpacity = 1.0;
  static const logoOuterGlowSigma = 3.8;
  static const logoNeonEdgeSigma = .35;
  // The alpha row retains only the supplied PNG's brightest white/ice-blue
  // line work. Transparent and mid-blue pixels remain transparent, producing
  // a narrow Hot Core without redrawing or thickening the emblem geometry.
  static const logoHotCoreColorMatrix = <double>[
    0,
    0,
    0,
    0,
    226,
    0,
    0,
    0,
    0,
    249,
    0,
    0,
    0,
    0,
    255,
    2.126,
    7.152,
    .722,
    0,
    -2000,
  ];
  // Compensate the centred row by half the V2 size reduction so the frozen
  // wordmark origin remains exactly where it was in V2.
  static const lockupOffsetX = (v2LogoSize - logoSize) / 2;

  static const wordmarkWidth = 80.0;
  static const wordmarkHeight = 22.0;
  static const glyphTop = 2.0;
  static const glyphBottom = 20.0;
  static const glyphHeight = glyphBottom - glyphTop;
  static const wordmarkPaintLeft = 1.0;
  static const wordmarkPaintRight = 78.6;
  static const ovalWidth = 12.0;
  // The R bowl deliberately fills the upper half of the character.  It is
  // wide like the technical O, rather than a small box above a separate leg.
  static const rWidth = 12.0;
  static const rBowlWidth = 12.0;
  static const rBowlHeight = 11.0;
  static const rTopLeftChamferLength = 0.0;
  static const rTopRightChamferLength = 2.0;
  static const rBottomRightChamferLength = 0.0;
  static const lFootWidth = 10.0;
  static const chamferLength = 2.0;
  static const topLeftChamferLength = 0.0;
  static const topRightChamferLength = 2.0;
  static const bottomRightChamferLength = 0.0;
  static const bottomLeftChamferLength = 0.0;
  // The accepted R is translated as part of the expanded punctuation rhythm;
  // its local bowl and steep-leg geometry are otherwise unchanged.
  static const rLegStart = Offset(29, 13);
  static const rLegEnd = Offset(33.2, 20);
  static const previousRLegEnd = Offset(36.2, 20);
  static const tubeWidth = 2.1;
  static const hotCoreWidth = .75;
  static const periodRadius = .4;
  static const periodBaselineY = 18.4;
  static const finalPeriodCenterX = 78.2;
  static const finalPeriodCenter = Offset(finalPeriodCenterX, periodBaselineY);
  static const periodCenters = <Offset>[
    // The enlarged content envelope gives each low punctuation point a clear,
    // technically even dark gap on both sides without changing its size or
    // baseline.
    Offset(17.6, periodBaselineY),
    Offset(38.6, periodBaselineY),
    Offset(57.4, periodBaselineY),
    finalPeriodCenter,
  ];

  static const lockupWidth = logoSize + logoWordmarkGap + wordmarkWidth;
  static const paintedLockupWidth =
      logoSize + logoWordmarkGap + wordmarkPaintRight;
  static const lockupLeft =
      physicalFrameStrokeWidth +
      signHorizontalPadding +
      ((innerSignWidth - lockupWidth) / 2) +
      lockupOffsetX;
  static const wordmarkOriginX = lockupLeft + logoSize + logoWordmarkGap;
  static const finalPeriodTubeRight =
      wordmarkOriginX + finalPeriodCenterX + periodRadius;
  static final outerPhysicalFrameBounds = Rect.fromLTWH(
    0,
    0,
    signWidth,
    signHeight,
  );
  static final outerPhysicalFrameInnerBounds = Rect.fromLTWH(
    physicalFrameStrokeWidth,
    physicalFrameStrokeWidth,
    signWidth - (physicalFrameStrokeWidth * 2),
    signHeight - (physicalFrameStrokeWidth * 2),
  );
  static final innerNeonPerimeterBounds = Rect.fromLTWH(
    outerPhysicalFrameInnerBounds.left +
        signHorizontalPadding +
        perimeterHorizontalInset,
    outerPhysicalFrameInnerBounds.top + perimeterVerticalInset,
    outerPhysicalFrameInnerBounds.width -
        ((signHorizontalPadding + perimeterHorizontalInset) * 2),
    outerPhysicalFrameInnerBounds.height - (perimeterVerticalInset * 2),
  );
  static final contentSafeBounds = Rect.fromLTWH(
    innerNeonPerimeterBounds.left + contentSafeHorizontalClearance,
    innerNeonPerimeterBounds.top + contentSafeVerticalClearance,
    innerNeonPerimeterBounds.width - (contentSafeHorizontalClearance * 2),
    innerNeonPerimeterBounds.height - (contentSafeVerticalClearance * 2),
  );
  static const innerSignWidth =
      signWidth - (signHorizontalPadding * 2) - (physicalFrameStrokeWidth * 2);
  static const leftContentClearance =
      ((innerSignWidth - lockupWidth) / 2) +
      lockupOffsetX -
      perimeterHorizontalInset;
  static const rightContentClearance =
      ((innerSignWidth - paintedLockupWidth) / 2) -
      lockupOffsetX -
      perimeterHorizontalInset;
  static const paintedLogoLeftClearance =
      leftContentClearance + logoPaintOffsetX;
  static const logoVisibleHorizontalInset = (logoSize - logoVisibleWidth) / 2;
  static const logoVisibleLeftClearance =
      paintedLogoLeftClearance + logoVisibleHorizontalInset;
  static const logoVisibleRight =
      lockupLeft +
      logoPaintOffsetX +
      logoVisibleHorizontalInset +
      logoVisibleWidth;
  static const wordmarkVisibleLeft = wordmarkOriginX + wordmarkPaintLeft;
  static const logoWordmarkVisibleGap = wordmarkVisibleLeft - logoVisibleRight;

  static double logoOuterGlowAlphaFor(DashboardNeonFaultPhase phase) =>
      logoOuterGlowOpacity * phase.outerGlowIntensity * phase.logoIntensity;
  static double logoNeonEdgeAlphaFor(DashboardNeonFaultPhase phase) =>
      logoNeonEdgeOpacity * phase.innerGlowIntensity * phase.logoIntensity;
  static double logoHotCoreAlphaFor(DashboardNeonFaultPhase phase) =>
      logoHotCoreOpacity * phase.coreIntensity * phase.logoIntensity;
}

/// The emblem's three alpha-constrained neon layers.
///
/// Keeping these layers together guarantees that every colour and blur pass
/// uses the supplied PNG alpha. In particular, [BlendMode.srcIn] prevents the
/// Neon Edge colour from being added to transparent canvas pixels.
class DashboardNeonLogo extends StatefulWidget {
  const DashboardNeonLogo({required this.phase, this.boundaryKey, super.key});

  final DashboardNeonFaultPhase phase;
  final Key? boundaryKey;

  @override
  State<DashboardNeonLogo> createState() => _DashboardNeonLogoState();
}

class _DashboardNeonLogoState extends State<DashboardNeonLogo> {
  static const _emblemImage = AssetImage(
    'assets/icons/dashboard_orlo_emblem_128_transparent.png',
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Begin decoding before this widget's first paint without delaying the
    // Dashboard frame. The three neon layers then resolve the same cache key.
    unawaited(precacheImage(_emblemImage, context));
  }

  @override
  Widget build(BuildContext context) {
    final glowColor = AppColors.information;
    return RepaintBoundary(
      key: widget.boundaryKey,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Opacity(
            opacity: DashboardNeonTubeGeometry.logoOuterGlowAlphaFor(
              widget.phase,
            ),
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(
                sigmaX: DashboardNeonTubeGeometry.logoOuterGlowSigma,
                sigmaY: DashboardNeonTubeGeometry.logoOuterGlowSigma,
              ),
              child: Image(
                image: _emblemImage,
                height: DashboardNeonTubeGeometry.logoSize,
                fit: BoxFit.contain,
                color: glowColor,
                colorBlendMode: BlendMode.srcIn,
              ),
            ),
          ),
          Opacity(
            opacity: DashboardNeonTubeGeometry.logoNeonEdgeAlphaFor(
              widget.phase,
            ),
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(
                sigmaX: DashboardNeonTubeGeometry.logoNeonEdgeSigma,
                sigmaY: DashboardNeonTubeGeometry.logoNeonEdgeSigma,
              ),
              child: Image(
                image: _emblemImage,
                height: DashboardNeonTubeGeometry.logoSize,
                fit: BoxFit.contain,
                color: const Color(0xff35dcff),
                colorBlendMode: BlendMode.srcIn,
              ),
            ),
          ),
          Opacity(
            opacity: DashboardNeonTubeGeometry.logoHotCoreAlphaFor(
              widget.phase,
            ),
            child: ColorFiltered(
              colorFilter: const ColorFilter.matrix(
                DashboardNeonTubeGeometry.logoHotCoreColorMatrix,
              ),
              child: Image(
                image: _emblemImage,
                key: const ValueKey('dashboard-brand-logo'),
                height: DashboardNeonTubeGeometry.logoSize,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    this.quickAccessPresentation = DashboardQuickAccessPresentation.standard,
    this.onInteractive,
  });

  final DashboardQuickAccessPresentation quickAccessPresentation;
  final VoidCallback? onInteractive;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late final _startupTrace = DashboardStartupTrace(
    renderer: 'sharedDashboard',
    dataSources: const {
      'operationDate',
      'plan',
      'command',
      'targets',
      'briefDebrief',
    },
    isVisibleRoute: () => ModalRoute.of(context)?.isCurrent ?? true,
    onInteractive: widget.onInteractive,
  );
  late Future<OperationLocalDate> _operationDateFuture;
  late Future<DashboardPlanInformation> _planInformationFuture;
  late final FinalizeDateTransition? _dashboardFinalizeTransition;
  int _operationDateTransitionToken = 0;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey<AmbientWildlifeV2ProductionStageState> _ambientStageKey =
      GlobalKey();
  final GlobalKey _wildlifeNaturalSlotKey = GlobalKey();
  final GlobalKey _dashboardViewportKey = GlobalKey();
  Rect? _wildlifeStageRect;
  bool _wildlifeMeasurementQueued = false;
  bool _topBandPinned = false;

  @override
  void initState() {
    super.initState();
    final finalizeTransition = FinalizeDateTransitionStore.take();
    _dashboardFinalizeTransition = finalizeTransition;
    _operationDateFuture = SystemDiagnostics.instance.traceStage(
      'initial_dashboard_operation_date_load',
      () => finalizeTransition == null
          ? const OperationDateService().current()
          : Future.value(finalizeTransition.fromDate),
      fields: <String, Object?>{
        'presentation':
            DeviceSettingsController.instance.value.presentationTheme.name,
      },
    );
    _planInformationFuture = SystemDiagnostics.instance.traceStage(
      'initial_dashboard_plan_load',
      _loadPlanInformation,
      fields: <String, Object?>{
        'presentation':
            DeviceSettingsController.instance.value.presentationTheme.name,
      },
    );
    schedulePlanRevisionNotifier.addListener(_refreshPlanInformation);
    _scrollController.addListener(_scheduleWildlifeMeasurement);
    if (finalizeTransition != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _playFinalizeDateTransition(finalizeTransition);
      });
    }
  }

  @override
  void dispose() {
    _startupTrace.dispose();
    schedulePlanRevisionNotifier.removeListener(_refreshPlanInformation);
    _scrollController.removeListener(_scheduleWildlifeMeasurement);
    _scrollController.dispose();
    super.dispose();
  }

  Future<DashboardPlanInformation> _loadPlanInformation() async {
    final operationDate = await _operationDateFuture;
    return DashboardPlanInformationService(
      AppRepositoryRegistry.container.schedules,
      reminders: AppRepositoryRegistry.container.reminders,
    ).loadFor(operationDate.value);
  }

  void _refreshPlanInformation() {
    if (!mounted) return;
    setState(() => _planInformationFuture = _loadPlanInformation());
  }

  Future<void> _openCalendarForDate(String localDate) async {
    final date = DateTime.tryParse(localDate);
    if (date == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => CalendarPage(initialDate: date)),
    );
    _refreshPlanInformation();
  }

  void _openBaseCampFacility(BaseCampFacility facility) {
    final route = switch (facility.id) {
      'status' => AppRoutes.morning,
      'food' => AppRoutes.food,
      'training' => AppRoutes.training,
      'activity' => AppRoutes.activity,
      'command-center' => AppRoutes.commandCenter,
      _ => null,
    };
    if (route != null) Navigator.of(context).pushNamed(route);
  }

  Widget _quickAccess() => ValueListenableBuilder<DeviceSettings>(
    valueListenable: DeviceSettingsController.instance,
    builder: (context, settings, _) {
      final useBaseCamp =
          widget.quickAccessPresentation ==
              DashboardQuickAccessPresentation.baseCamp ||
          settings.presentationTheme == AppPresentationTheme.baseCamp;
      if (useBaseCamp) {
        return BaseCampMap(onFacilityPressed: _openBaseCampFacility);
      }
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MorningButton(),
          AppSpacing.gapMD,
          _FoodButton(),
          AppSpacing.gapMD,
          _TrainingButton(),
          AppSpacing.gapMD,
          _ActivityButton(),
          AppSpacing.gapMD,
          _CommandCenterButton(),
        ],
      );
    },
  );

  void _scheduleWildlifeMeasurement() {
    if (widget.quickAccessPresentation ==
        DashboardQuickAccessPresentation.baseCamp) {
      return;
    }
    final topBandPinned =
        _scrollController.hasClients && _scrollController.offset > 0;
    if (_topBandPinned != topBandPinned) {
      setState(() => _topBandPinned = topBandPinned);
    }
    if (!DeviceSettingsController
        .instance
        .value
        .presentationTheme
        .decorativeEffects) {
      return;
    }
    if (_wildlifeMeasurementQueued || !mounted) return;
    _wildlifeMeasurementQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _wildlifeMeasurementQueued = false;
      if (!mounted) return;
      final slot = _wildlifeNaturalSlotKey.currentContext?.findRenderObject();
      final viewport = _dashboardViewportKey.currentContext?.findRenderObject();
      if (slot is! RenderBox || viewport is! RenderBox) return;
      final naturalOrigin = slot.localToGlobal(Offset.zero, ancestor: viewport);
      final naturalRect = naturalOrigin & slot.size;
      final next = dashboardAdaptiveAmbientStageRect(
        naturalSlotRect: naturalRect,
        viewportSize: viewport.size,
        safeBottom: MediaQuery.paddingOf(context).bottom,
      );
      if (_wildlifeStageRect != next) setState(() => _wildlifeStageRect = next);
    });
  }

  @override
  Widget build(BuildContext context) {
    ModalRoute.isCurrentOf(context);
    _startupTrace
      ..rendered(DeviceSettingsController.instance.value.presentationTheme)
      ..navigationReady();
    final isReadOnly = appInitializationController.value.isReadOnly;
    final isBaseCamp =
        widget.quickAccessPresentation ==
        DashboardQuickAccessPresentation.baseCamp;
    return Builder(
      builder: (context) {
        return ValueListenableBuilder<MorningFact?>(
          valueListenable: morningFactNotifier,
          builder: (context, morningFact, _) {
            return ValueListenableBuilder<FoodSummary?>(
              valueListenable: foodSummaryNotifier,
              builder: (context, foodSummary, _) {
                return ValueListenableBuilder<TrainingSummary?>(
                  valueListenable: trainingSummaryNotifier,
                  builder: (context, trainingSummary, _) {
                    return ValueListenableBuilder<ActivitySummary>(
                      valueListenable: activitySummaryNotifier,
                      builder: (context, activitySummary, _) {
                        return Scaffold(
                          extendBodyBehindAppBar: true,
                          appBar: operationAppBar(
                            context,
                            backgroundColor: _topBandPinned
                                ? Colors.transparent
                                : null,
                            surfaceTintColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            scrolledUnderElevation: 0,
                            leadingWidth: 56,
                            leading:
                                isBaseCamp ||
                                    !PresentationCapabilities.decorationsOf(
                                      context,
                                    )
                                ? null
                                : ValueListenableBuilder<DeviceSettings>(
                                    valueListenable:
                                        DeviceSettingsController.instance,
                                    builder: (context, settings, _) =>
                                        _DashboardAmbientManualTrigger(
                                          onPressed:
                                              settings.ambientWildlifeEnabled
                                              ? () => _ambientStageKey
                                                    .currentState
                                                    ?.triggerManualSequence()
                                              : null,
                                        ),
                                  ),
                            title:
                                PresentationCapabilities.staticAppBarOf(context)
                                ? const Text('O.R.L.O.')
                                : isBaseCamp
                                ? null
                                : const _DashboardNeonBrandMark(),
                            actions: const [SystemMenuButton()],
                          ),
                          body: LayoutBuilder(
                            builder: (context, dashboardConstraints) {
                              final useLargeLayout =
                                  dashboardConstraints.maxWidth >= 900;
                              final decorations =
                                  PresentationCapabilities.decorationsOf(
                                    context,
                                  );
                              if (!isBaseCamp && decorations) {
                                _scheduleWildlifeMeasurement();
                              }
                              final fallbackStageRect = Rect.fromLTWH(
                                AppSpacing.lg,
                                dashboardConstraints.maxHeight -
                                    MediaQuery.paddingOf(context).bottom -
                                    DashboardAmbientWildlifeStage.height,
                                dashboardConstraints.maxWidth -
                                    (AppSpacing.lg * 2),
                                DashboardAmbientWildlifeStage.height,
                              );
                              return Stack(
                                key: _dashboardViewportKey,
                                children: [
                                  if (decorations)
                                    ValueListenableBuilder<DeviceSettings>(
                                      valueListenable:
                                          DeviceSettingsController.instance,
                                      builder: (context, settings, _) =>
                                          Positioned.fill(
                                            child: HolographicAmbientBackground(
                                              key: const ValueKey(
                                                'dashboard-page-ambient',
                                              ),
                                              painterKey: const ValueKey(
                                                'dashboard-page-ambient-painter',
                                              ),
                                              enabled: settings
                                                  .ambientCircuitEnabled,
                                              routes:
                                                  dashboardPageCircuitRoutes,
                                              trafficScenarios:
                                                  dashboardPageCircuitTrafficScenarios,
                                            ),
                                          ),
                                    ),
                                  ListView(
                                    key: const ValueKey(
                                      'dashboard-scroll-view',
                                    ),
                                    controller: _scrollController,
                                    padding: EdgeInsets.fromLTRB(
                                      AppSpacing.lg,
                                      // Scaffold includes the AppBar in the
                                      // body inset when extending behind it.
                                      MediaQuery.paddingOf(context).top +
                                          AppSpacing.md,
                                      AppSpacing.lg,
                                      AppSpacing.lg,
                                    ),
                                    children: [
                                      Center(
                                        child: ConstrainedBox(
                                          key: const ValueKey(
                                            'dashboard-main-content',
                                          ),
                                          constraints: const BoxConstraints(
                                            maxWidth: 1280,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              _OperationDateCard(
                                                operationDateFuture:
                                                    _operationDateFuture,
                                                transitionToken:
                                                    _operationDateTransitionToken,
                                                finalizeTransition:
                                                    _dashboardFinalizeTransition,
                                              ),
                                              AppSpacing.gapSM,
                                              FutureBuilder<
                                                DashboardPlanInformation
                                              >(
                                                future: _planInformationFuture,
                                                builder: (context, snapshot) {
                                                  if (snapshot.hasData) {
                                                    _startupTrace.dataReady(
                                                      'operationDate',
                                                    );
                                                    _startupTrace.dataReady(
                                                      'plan',
                                                    );
                                                  }
                                                  return DashboardScheduleCard(
                                                    information: snapshot.data,
                                                    loading:
                                                        snapshot.connectionState !=
                                                            ConnectionState
                                                                .done &&
                                                        !snapshot.hasError,
                                                    onOpenDate:
                                                        _openCalendarForDate,
                                                  );
                                                },
                                              ),
                                              AppSpacing.gapLG,
                                              ValueListenableBuilder<int>(
                                                valueListenable:
                                                    morningBriefRevisionNotifier,
                                                builder: (context, revision, _) =>
                                                    _DashboardOperationOverview(
                                                      onDataReady: _startupTrace
                                                          .dataReady,
                                                      morningFact: morningFact,
                                                      foodSummary: foodSummary,
                                                      trainingSummary:
                                                          trainingSummary,
                                                      activitySummary:
                                                          activitySummary,
                                                      refreshToken:
                                                          _operationDateTransitionToken,
                                                      morningBriefRevision:
                                                          revision,
                                                      useLargeLayout:
                                                          useLargeLayout,
                                                      onWaterTap: isReadOnly
                                                          ? null
                                                          : () =>
                                                                _showQuickWaterInput(
                                                                  context,
                                                                ),
                                                    ),
                                              ),
                                              AppSpacing.gapXL,
                                              SectionHeader(
                                                icon: Icons.bolt_outlined,
                                                title: 'QUICK ACCESS',
                                              ),
                                              AppSpacing.gapSM,
                                              _quickAccess(),
                                              if (!isBaseCamp) ...[
                                                AppSpacing.gapMD,
                                                SizedBox(
                                                  key: _wildlifeNaturalSlotKey,
                                                  height:
                                                      DashboardAmbientWildlifeStage
                                                          .height,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_topBandPinned)
                                    Positioned(
                                      left: 0,
                                      top: 0,
                                      right: 0,
                                      // The fixed AppBar owns the original
                                      // sticky geometry. The body-stack glass
                                      // fills that toolbar band only; adding
                                      // MediaQuery's top inset here would
                                      // create a second vertical extent.
                                      height: kToolbarHeight,
                                      child:
                                          const _DashboardPinnedTopBandGlass(),
                                    ),
                                  if (!isBaseCamp && decorations)
                                    ValueListenableBuilder<DeviceSettings>(
                                      valueListenable:
                                          DeviceSettingsController.instance,
                                      builder: (context, settings, _) =>
                                          Positioned.fromRect(
                                            rect:
                                                _wildlifeStageRect ??
                                                fallbackStageRect,
                                            child:
                                                DashboardAmbientWildlifeStage(
                                                  enabled: settings
                                                      .ambientWildlifeEnabled,
                                                  productionStageKey:
                                                      _ambientStageKey,
                                                ),
                                          ),
                                    ),
                                ],
                              );
                            },
                          ),
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _playFinalizeDateTransition(
    FinalizeDateTransition transition,
  ) async {
    if (!mounted) return;
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    await _waitUntilDashboardIsVisible();
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    setState(() {
      _operationDateFuture = Future.value(transition.toDate);
      _planInformationFuture = _loadPlanInformation();
      _operationDateTransitionToken++;
    });
  }

  Future<void> _waitUntilDashboardIsVisible() async {
    final routeAnimation = ModalRoute.of(context)?.animation;
    if (routeAnimation == null ||
        routeAnimation.status == AnimationStatus.completed) {
      return;
    }
    final completer = Completer<void>();
    void listener(AnimationStatus status) {
      if (status == AnimationStatus.completed && !completer.isCompleted) {
        routeAnimation.removeStatusListener(listener);
        completer.complete();
      }
    }

    routeAnimation.addStatusListener(listener);
    listener(routeAnimation.status);
    await completer.future;
  }

  void _showQuickWaterInput(BuildContext context) =>
      showDashboardQuickWaterInput(context);
}

/// Opens the shared quick-water flow without duplicating its mutation and
/// validation contract in theme-specific Dashboard presentations.
void showDashboardQuickWaterInput(
  BuildContext context, {
  String? baseCampDate,
  double? waterTarget,
  bool fieldSupply = false,
}) {
  GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: !fieldSupply,
    enableDrag: !fieldSupply,
    useSafeArea: baseCampDate != null,
    backgroundColor: baseCampDate != null ? Colors.transparent : null,
    sheetAnimationStyle: baseCampDate == null
        ? null
        : MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(reverseDuration: Duration(milliseconds: 400)),
    builder: (_) => _QuickWaterSheet(
      dashboardContext: context,
      baseCampDate: baseCampDate,
      waterTarget: waterTarget,
      fieldSupply: fieldSupply,
    ),
  );
}

class _OperationDateCard extends StatelessWidget {
  const _OperationDateCard({
    required this.operationDateFuture,
    required this.transitionToken,
    required this.finalizeTransition,
  });

  final Future<OperationLocalDate> operationDateFuture;
  final int transitionToken;
  final FinalizeDateTransition? finalizeTransition;

  @override
  Widget build(BuildContext context) => DashboardGlassCard(
    key: const ValueKey('dashboard-weather-glass-operation-date'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.calendar_today_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            AppSpacing.gapSM,
            Text(
              'OPERATION DATE',
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ],
        ),
        AppSpacing.gapSM,
        OperationDatePresentationSwitcher(
          operationDateFuture: operationDateFuture,
          transitionToken: transitionToken,
          finalizeTransition: finalizeTransition,
        ),
      ],
    ),
  );
}

/// The Progress grid keeps its Weather-glass base, with this deliberately
/// low-strength wash carrying the same state colour already used by the tile.
/// It is intentionally much quieter than a standalone active-state card: the
/// grid can show eight semantic surfaces at once.
@visibleForTesting
const double operationProgressSemanticTintOpacity = .10;

/// Resolves presentation-only tile tint from the canonical Progress state.
/// No colour state is stored separately: a normal rebuild immediately follows
/// a completion or target-state change.
@visibleForTesting
Color? operationProgressSemanticSurfaceTintColor({
  required DynamicTargetState? targetState,
  required DailyCommandCompletionItem? completion,
  required bool completed,
}) {
  final targetColor = switch (targetState) {
    DynamicTargetState.green ||
    DynamicTargetState.greenHigh => AppColors.success,
    DynamicTargetState.yellowLow ||
    DynamicTargetState.yellowHigh => AppColors.warning,
    DynamicTargetState.redLow || DynamicTargetState.redHigh => AppColors.danger,
    DynamicTargetState.neutral || null => null,
  };
  if (targetColor != null) {
    return targetColor;
  }

  return switch (completion?.state) {
    DailyCommandModuleState.recorded => AppColors.success,
    DailyCommandModuleState.missing ||
    DailyCommandModuleState.invalid => AppColors.danger,
    DailyCommandModuleState.optionalMissing => null,
    null => completed ? AppColors.success : null,
  };
}

LinearGradient _operationProgressGlassGradient(
  ColorScheme scheme, {
  required Color? semanticTint,
}) => LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    (semanticTint ?? scheme.primary).withValues(
      alpha: semanticTint == null ? .085 : operationProgressSemanticTintOpacity,
    ),
    scheme.surface.withValues(alpha: .24),
    scheme.surfaceContainerHigh.withValues(alpha: .13),
  ],
);

/// Full-size, non-interactive display material for Dashboard outer planes.
/// It intentionally leaves the content and any nested Progress tile material
/// untouched while allowing the page ambient to be attenuated through it.
class _DashboardHolographicOuterSurface extends StatelessWidget {
  const _DashboardHolographicOuterSurface({
    required this.surfaceKey,
    required this.scanlineKey,
    required this.child,
  });

  final Key surfaceKey;
  final Key scanlineKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Theme(
      data: Theme.of(context).copyWith(
        cardColor: Colors.transparent,
        cardTheme: Theme.of(context).cardTheme.copyWith(
          color: Colors.transparent,
          surfaceTintColor: Colors.transparent,
        ),
      ),
      child: OperationCard(
        padding: EdgeInsets.zero,
        child: Container(
          key: surfaceKey,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: AppRadius.large,
            gradient: DashboardGlassCard.gradient(scheme),
            boxShadow: [
              BoxShadow(
                color: scheme.primary.withValues(alpha: .07),
                blurRadius: 22,
                offset: const Offset(-3, -2),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: .34),
                blurRadius: 24,
                offset: const Offset(4, 10),
              ),
            ],
          ),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              if (PresentationCapabilities.decorationsOf(context))
                Positioned.fill(
                  child: HolographicScanlineOverlay(key: scanlineKey),
                ),
              Padding(padding: AppSpacing.cardPadding, child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class DashboardScheduleCard extends StatefulWidget {
  const DashboardScheduleCard({
    super.key,
    required this.information,
    required this.loading,
    required this.onOpenDate,
  });

  static const _visibleRowLimit = 3;

  final DashboardPlanInformation? information;
  final bool loading;
  final ValueChanged<String> onOpenDate;

  @override
  State<DashboardScheduleCard> createState() => _DashboardScheduleCardState();
}

@visibleForTesting
double dashboardScheduleFinalTailY({
  required Rect lastMarker,
  required double subtitleBottom,
  required double paintHeight,
  double? controlTop,
}) {
  final desired = math.max(lastMarker.bottom + 8, subtitleBottom + 20);
  final limit = math.min(
    paintHeight - 4,
    controlTop == null ? double.infinity : controlTop - 4,
  );
  return math.min(desired, limit);
}

class _DashboardScheduleCardState extends State<DashboardScheduleCard> {
  bool _expanded = false;
  final _timelineKey = GlobalKey();
  final _overflowKey = GlobalKey();
  final _markerKeys = <String, GlobalKey>{};
  final _detailKeys = <String, GlobalKey>{};
  List<Rect> _timelineMarkerBounds = const [];
  double? _finalTailY;

  void _measureTimeline(
    List<DashboardPlanInformationEntry> entries,
    bool tail,
  ) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final parent =
          _timelineKey.currentContext?.findRenderObject() as RenderBox?;
      if (parent == null) return;
      final markerBounds = <Rect>[];
      for (final entry in entries) {
        final box =
            _markerKeys[entry.record.id]?.currentContext?.findRenderObject()
                as RenderBox?;
        if (box != null) {
          final origin = box.localToGlobal(Offset.zero, ancestor: parent);
          markerBounds.add(origin & box.size);
        }
      }
      double? finalTailY;
      if (markerBounds.isNotEmpty) {
        final last = entries.last;
        final detail =
            _detailKeys[last.record.id]?.currentContext?.findRenderObject()
                as RenderBox?;
        if (detail != null) {
          final detailBottom =
              detail.localToGlobal(Offset.zero, ancestor: parent).dy +
              detail.size.height;
          double? controlTop;
          if (tail) {
            final overflow =
                _overflowKey.currentContext?.findRenderObject() as RenderBox?;
            if (overflow != null) {
              controlTop = overflow
                  .localToGlobal(Offset.zero, ancestor: parent)
                  .dy;
            }
          }
          // The timeline owns a short continuation after the last record,
          // never a connector to the collapsed-items control.
          finalTailY = dashboardScheduleFinalTailY(
            lastMarker: markerBounds.last,
            subtitleBottom: detailBottom,
            paintHeight: parent.size.height,
            controlTop: controlTop,
          );
        }
      }
      final boundsChanged =
          markerBounds.length != _timelineMarkerBounds.length ||
          markerBounds.indexed.any((entry) {
            final previous = _timelineMarkerBounds[entry.$1];
            return (entry.$2.center - previous.center).distance > .1 ||
                (entry.$2.width - previous.width).abs() > .1 ||
                (entry.$2.height - previous.height).abs() > .1;
          });
      final tailChanged = finalTailY != _finalTailY;
      if (boundsChanged || tailChanged) {
        setState(() {
          _timelineMarkerBounds = markerBounds;
          _finalTailY = finalTailY;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries =
        widget.information?.entries ?? const <DashboardPlanInformationEntry>[];
    final visibleEntries =
        (_expanded
                ? entries
                : entries.take(DashboardScheduleCard._visibleRowLimit))
            .toList(growable: false);
    final hiddenCount = entries.length - visibleEntries.length;
    _measureTimeline(visibleEntries, hiddenCount > 0 && !_expanded);
    return _DashboardSchedulePilotSurface(
      onTap: widget.information == null
          ? null
          : () => widget.onOpenDate(widget.information!.operationDate),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _DashboardScheduleHeader(),
          AppSpacing.gapSM,
          Container(
            key: const ValueKey('dashboard-schedule-hud'),
            child: widget.loading
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                    child: Center(child: Text('予定を確認しています…')),
                  )
                : entries.isEmpty
                ? const _DashboardScheduleEmptyState()
                : Stack(
                    key: _timelineKey,
                    children: [
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            key: const ValueKey(
                              'dashboard-schedule-continuous-rail',
                            ),
                            painter: _DashboardScheduleTimelineRailPainter(
                              color: Theme.of(context).colorScheme.primary,
                              markerBounds: _timelineMarkerBounds,
                              finalTailY: _finalTailY,
                            ),
                          ),
                        ),
                      ),
                      Column(
                        children: [
                          for (
                            var index = 0;
                            index < visibleEntries.length;
                            index++
                          )
                            Padding(
                              padding: EdgeInsets.only(
                                top: index == 0 ? AppSpacing.xs : AppSpacing.sm,
                              ),
                              child: _DashboardScheduleRow(
                                entry: visibleEntries[index],
                                markerKey: _markerKeys.putIfAbsent(
                                  visibleEntries[index].record.id,
                                  GlobalKey.new,
                                ),
                                detailKey: _detailKeys.putIfAbsent(
                                  visibleEntries[index].record.id,
                                  GlobalKey.new,
                                ),
                                onTap: () => widget.onOpenDate(
                                  visibleEntries[index].record.localDate,
                                ),
                              ),
                            ),
                          const SizedBox(height: 24),
                          if (hiddenCount > 0 || _expanded)
                            Center(
                              child: TextButton(
                                key: _overflowKey,
                                onPressed: () =>
                                    setState(() => _expanded = !_expanded),
                                child: Text(
                                  _expanded ? '折りたたむ' : '他$hiddenCount件',
                                ),
                              ).actionableFeedback(),
                            ),
                        ],
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// SCHEDULE remains a floating display plane; the ambient environment now
/// belongs to the Dashboard page rather than this individual panel.
class _DashboardSchedulePilotSurface extends StatelessWidget {
  const _DashboardSchedulePilotSurface({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('dashboard-schedule'),
      margin: AppSpacing.cardMargin,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: AppRadius.large,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary.withValues(alpha: .12),
            scheme.surfaceContainerHigh.withValues(alpha: .15),
            scheme.surface.withValues(alpha: .06),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: .10),
            blurRadius: 28,
            offset: const Offset(-4, -3),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: .42),
            blurRadius: 30,
            offset: const Offset(5, 13),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.large,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              if (PresentationCapabilities.decorationsOf(context))
                const Positioned.fill(child: HolographicScanlineOverlay()),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: child,
              ),
            ],
          ),
        ).actionableFeedback(),
      ),
    );
  }
}

@Deprecated('Dashboard ambient circuitry is page-level.')
class DashboardScheduleCircuitPainter extends CustomPainter {
  const DashboardScheduleCircuitPainter({
    required this.seconds,
    required this.enabled,
    required this.color,
  });

  final double seconds;
  final bool enabled;
  final Color color;

  static const _routes = <_DashboardScheduleCircuitRoute>[
    _DashboardScheduleCircuitRoute(
      points: [
        Offset(-.10, .56),
        Offset(.14, .56),
        Offset(.22, .45),
        Offset(.49, .45),
        Offset(.56, .56),
        Offset(.82, .56),
        Offset(1.10, .42),
      ],
      nodes: [3, 5],
      terminal: true,
    ),
    _DashboardScheduleCircuitRoute(
      points: [
        Offset(.05, .22),
        Offset(.24, .22),
        Offset(.31, .32),
        Offset(.58, .32),
        Offset(.68, .22),
        Offset(.94, .22),
      ],
      nodes: [3],
      parallel: [Offset(.31, .36), Offset(.58, .36), Offset(.68, .26)],
    ),
    _DashboardScheduleCircuitRoute(
      points: [
        Offset(-.08, .76),
        Offset(.18, .76),
        Offset(.27, .64),
        Offset(.48, .64),
        Offset(.58, .74),
        Offset(.89, .74),
      ],
      nodes: [3],
      branch: [Offset(.48, .64), Offset(.59, .52), Offset(.78, .52)],
    ),
    _DashboardScheduleCircuitRoute(
      points: [
        Offset(.10, .38),
        Offset(.28, .38),
        Offset(.36, .48),
        Offset(.62, .48),
        Offset(.70, .38),
        Offset(.96, .38),
      ],
      nodes: [2, 4],
      parallel: [Offset(.36, .52), Offset(.62, .52), Offset(.70, .42)],
    ),
    _DashboardScheduleCircuitRoute(
      points: [
        Offset(-.10, .30),
        Offset(.16, .30),
        Offset(.25, .40),
        Offset(.53, .40),
        Offset(.62, .30),
        Offset(1.10, .30),
      ],
      nodes: [3, 4],
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (!enabled || size.isEmpty) return;
    final elapsed = seconds - .75;
    if (elapsed < 0) return;
    final resolved = _routes.map((route) => route.resolve(size)).toList();
    final travel = resolved
        .map(
          (route) =>
              route.metric.length / holographicCircuitSignalPixelsPerSecond,
        )
        .toList();
    final starts = <double>[];
    var cycle = 0.0;
    for (final value in travel) {
      starts.add(cycle);
      cycle += value + 1.75;
    }
    final firstCycle = math.max(0, ((elapsed - 20) / cycle).floor());
    final lastCycle = (elapsed / cycle).floor();
    for (var cycleIndex = firstCycle; cycleIndex <= lastCycle; cycleIndex++) {
      for (var index = 0; index < resolved.length; index++) {
        final age = elapsed - cycleIndex * cycle - starts[index];
        if (age < 0 || age > travel[index] + 20) continue;
        _paintRoute(canvas, resolved[index], age, travel[index]);
      }
    }
  }

  void _paintRoute(
    Canvas canvas,
    _ResolvedDashboardScheduleRoute route,
    double age,
    double travel,
  ) {
    _paintTrace(canvas, route.metric, age, travel);
    if (route.parallel != null) {
      _paintTrace(canvas, route.parallel!, age, travel);
    }
    if (route.branch != null) {
      _paintTrace(canvas, route.branch!, age, travel);
    }
    for (final distance in route.nodeDistances) {
      final nodeAge = age - distance / holographicCircuitSignalPixelsPerSecond;
      if (nodeAge >= 0 && nodeAge <= 20) {
        _paintNode(canvas, route.metric, distance, 1 - nodeAge / 20);
      }
    }
    if (route.definition.terminal && age >= travel && age <= travel + 20) {
      _paintNode(
        canvas,
        route.metric,
        route.metric.length,
        1 - (age - travel) / 20,
      );
    }
  }

  void _paintTrace(
    Canvas canvas,
    PathMetric metric,
    double age,
    double travel,
  ) {
    final fade = 1 - ((age - travel).clamp(0.0, 20.0) / 20);
    final revealed = math.min(
      metric.length,
      age * holographicCircuitSignalPixelsPerSecond,
    );
    if (revealed > 0) {
      final trace = Paint()
        ..color = color.withValues(alpha: .16 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.3);
      canvas.drawPath(metric.extractPath(0, revealed), trace);
    }
    if (age <= travel) {
      final head = age * holographicCircuitSignalPixelsPerSecond;
      final start = math.max(0.0, head - math.min(54.0, metric.length * .18));
      final signal = metric.extractPath(start, math.min(metric.length, head));
      final glow = Paint()
        ..color = color.withValues(alpha: .55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      final core = Paint()
        ..color = color.withValues(alpha: .95)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawPath(signal, glow);
      canvas.drawPath(signal, core);
    }
  }

  void _paintNode(
    Canvas canvas,
    PathMetric metric,
    double distance,
    double intensity,
  ) {
    final position = metric.getTangentForOffset(distance)?.position;
    if (position == null) return;
    final halo = Paint()
      ..color = color.withValues(alpha: .16 * intensity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    final ring = Paint()
      ..color = color.withValues(alpha: .58 * intensity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawCircle(position, 5.6, halo);
    canvas.drawCircle(
      position,
      holographicCircuitAmbientNodeDiameter / 2,
      ring,
    );
  }

  @override
  bool shouldRepaint(covariant DashboardScheduleCircuitPainter old) =>
      old.seconds != seconds || old.enabled != enabled || old.color != color;
}

class _DashboardScheduleCircuitRoute {
  const _DashboardScheduleCircuitRoute({
    required this.points,
    required this.nodes,
    this.parallel,
    this.branch,
    this.terminal = false,
  });
  final List<Offset> points;
  final List<int> nodes;
  final List<Offset>? parallel;
  final List<Offset>? branch;
  final bool terminal;
  _ResolvedDashboardScheduleRoute resolve(Size size) {
    Path make(List<Offset> values) {
      final path = Path()
        ..moveTo(values.first.dx * size.width, values.first.dy * size.height);
      for (final point in values.skip(1)) {
        path.lineTo(point.dx * size.width, point.dy * size.height);
      }
      return path;
    }

    final metric = make(points).computeMetrics().single;
    final distances = <double>[];
    var total = 0.0;
    for (var index = 1; index < points.length; index++) {
      final a = Offset(
        points[index - 1].dx * size.width,
        points[index - 1].dy * size.height,
      );
      final b = Offset(
        points[index].dx * size.width,
        points[index].dy * size.height,
      );
      total += (b - a).distance;
      if (nodes.contains(index)) distances.add(total);
    }
    return _ResolvedDashboardScheduleRoute(
      this,
      metric,
      distances,
      parallel == null ? null : make(parallel!).computeMetrics().single,
      branch == null ? null : make(branch!).computeMetrics().single,
    );
  }
}

class _ResolvedDashboardScheduleRoute {
  const _ResolvedDashboardScheduleRoute(
    this.definition,
    this.metric,
    this.nodeDistances,
    this.parallel,
    this.branch,
  );
  final _DashboardScheduleCircuitRoute definition;
  final PathMetric metric;
  final List<double> nodeDistances;
  final PathMetric? parallel;
  final PathMetric? branch;
}

class _DashboardScheduleHeader extends StatelessWidget {
  const _DashboardScheduleHeader();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(
        Icons.calendar_today_outlined,
        color: Theme.of(context).colorScheme.primary,
        semanticLabel: 'SCHEDULE',
      ),
      AppSpacing.gapSM,
      Text('SCHEDULE', style: Theme.of(context).textTheme.labelLarge),
    ],
  );
}

class _DashboardScheduleEmptyState extends StatelessWidget {
  const _DashboardScheduleEmptyState();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
    child: Center(
      child: Text(
        '予定はありません',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w400),
      ),
    ),
  );
}

class _DashboardScheduleTimelineRailPainter extends CustomPainter {
  const _DashboardScheduleTimelineRailPainter({
    required this.color,
    required this.markerBounds,
    required this.finalTailY,
  });
  final Color color;
  final List<Rect> markerBounds;
  final double? finalTailY;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: holographicTimelineRailOpacity)
      ..strokeWidth = holographicTimelineRailWidth
      ..strokeCap = StrokeCap.butt;
    for (var index = 0; index < markerBounds.length - 1; index++) {
      final upper = markerBounds[index];
      final lower = markerBounds[index + 1];
      canvas.drawLine(
        Offset(upper.center.dx, upper.bottom),
        Offset(lower.center.dx, lower.top),
        paint,
      );
    }
    if (markerBounds.isNotEmpty && finalTailY != null) {
      final last = markerBounds.last;
      final tailY = finalTailY!;
      final clampedTail = tailY.clamp(last.bottom + 8, size.height - 4);
      canvas.drawLine(
        Offset(last.center.dx, last.bottom),
        Offset(last.center.dx, clampedTail),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashboardScheduleTimelineRailPainter old) =>
      old.color != color ||
      old.markerBounds != markerBounds ||
      old.finalTailY != finalTailY;
}

class _DashboardScheduleRow extends StatelessWidget {
  const _DashboardScheduleRow({
    required this.entry,
    required this.onTap,
    required this.markerKey,
    required this.detailKey,
  });

  final DashboardPlanInformationEntry entry;
  final VoidCallback onTap;
  final Key markerKey;
  final Key detailKey;

  @override
  Widget build(BuildContext context) {
    final record = entry.record;
    final colorScheme = Theme.of(context).colorScheme;
    final accent = entry.isOverdue ? colorScheme.error : colorScheme.primary;
    return Semantics(
      button: true,
      label: '${_timeLabel(record)} ${record.title} ${_detailLabel(entry)}',
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: InkWell(
            key: ValueKey('dashboard-schedule-entry-${record.id}'),
            onTap: onTap,
            child: Container(
              key: ValueKey('dashboard-schedule-entry-hud-${record.id}'),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 48,
                    child: Text(
                      _timeLabel(record),
                      style: Theme.of(
                        context,
                      ).textTheme.labelMedium?.copyWith(color: accent),
                    ),
                  ),
                  Column(
                    children: [
                      KeyedSubtree(
                        key: markerKey,
                        child: Icon(
                          key: ValueKey(
                            'dashboard-schedule-anchor-${record.id}',
                          ),
                          Icons.circle_outlined,
                          size: holographicTimelineNodeIconSize,
                          color: colorScheme.primary.withValues(
                            alpha: holographicTimelineNodeOpacity,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          record.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        KeyedSubtree(
                          key: detailKey,
                          child: Row(
                            key: ValueKey(
                              'dashboard-schedule-detail-${record.id}',
                            ),
                            children: [
                              Icon(
                                record.kind == ScheduleEntryKind.reminder
                                    ? Icons.notifications_none
                                    : Icons.event_note_outlined,
                                size: 14,
                                color: accent,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: Text(
                                  _detailLabel(entry),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  const Icon(Icons.chevron_right, size: 20),
                ],
              ),
            ),
          ).actionableFeedback(),
        ),
      ),
    );
  }

  String _timeLabel(ScheduleRecord record) {
    if (record.allDay) return '終日';
    return record.startTime ?? '時刻未定';
  }

  String _detailLabel(DashboardPlanInformationEntry entry) {
    final record = entry.record;
    if (entry.isOverdue) {
      final date =
          '${record.localDate.substring(5, 7)}/${record.localDate.substring(8, 10)}';
      final time = record.allDay ? '終日' : record.startTime ?? '時刻未定';
      return '未完了のリマインダー · $date $time';
    }
    if (record.kind == ScheduleEntryKind.reminder) return 'リマインダー';
    final timing = record.startTime == null
        ? null
        : record.endTime == null
        ? record.startTime
        : '${record.startTime}–${record.endTime}';
    return ['予定', ?timing].join(' · ');
  }
}

class _DashboardOperationOverview extends StatefulWidget {
  const _DashboardOperationOverview({
    required this.onDataReady,
    required this.morningFact,
    required this.foodSummary,
    required this.trainingSummary,
    required this.activitySummary,
    required this.refreshToken,
    required this.morningBriefRevision,
    required this.useLargeLayout,
    required this.onWaterTap,
  });

  final ValueChanged<String> onDataReady;
  final MorningFact? morningFact;
  final FoodSummary? foodSummary;
  final TrainingSummary? trainingSummary;
  final ActivitySummary activitySummary;
  final int refreshToken;
  final int morningBriefRevision;
  final bool useLargeLayout;
  final VoidCallback? onWaterTap;

  @override
  State<_DashboardOperationOverview> createState() =>
      _DashboardOperationOverviewState();
}

class _DashboardOperationOverviewState
    extends State<_DashboardOperationOverview> {
  late Future<DailyCommandReadModel> _model = _load();
  String? _loadedOperationDate;

  @override
  void initState() {
    super.initState();
    dailyDebriefRevisionNotifier.addListener(_reloadForDailyDebriefChange);
  }

  @override
  void dispose() {
    dailyDebriefRevisionNotifier.removeListener(_reloadForDailyDebriefChange);
    super.dispose();
  }

  void _reloadForDailyDebriefChange() {
    if (!mounted) return;
    if (_loadedOperationDate != null &&
        _loadedOperationDate !=
            dailyDebriefRevisionNotifier.value.operationDate) {
      return;
    }
    setState(() => _model = _load());
  }

  @override
  void didUpdateWidget(covariant _DashboardOperationOverview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.morningFact != widget.morningFact ||
        oldWidget.foodSummary != widget.foodSummary ||
        oldWidget.trainingSummary != widget.trainingSummary ||
        oldWidget.activitySummary != widget.activitySummary ||
        oldWidget.refreshToken != widget.refreshToken ||
        oldWidget.morningBriefRevision != widget.morningBriefRevision) {
      _model = _load();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<DailyCommandReadModel>(
    future: _model,
    builder: (context, snapshot) {
      final model = snapshot.data;
      if (snapshot.hasData) widget.onDataReady('command');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(
            icon: Icons.dashboard_outlined,
            title: 'DAILY COMMAND',
          ),
          AppSpacing.gapSM,
          if (snapshot.connectionState != ConnectionState.done)
            const OperationCard(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (snapshot.hasError || model == null)
            const OperationCard(child: Text('Current Operationを読み込めませんでした。'))
          else
            _DailyCommandSummaryCard(model: model),
          AppSpacing.gapXL,
          const SectionHeader(
            icon: Icons.timeline_outlined,
            title: 'OPERATION PROGRESS',
          ),
          AppSpacing.gapSM,
          _ProgressCard(
            onDataReady: widget.onDataReady,
            morningFact: widget.morningFact,
            foodSummary: widget.foodSummary,
            trainingSummary: widget.trainingSummary,
            activitySummary: widget.activitySummary,
            refreshToken: widget.refreshToken,
            useLargeLayout: widget.useLargeLayout,
            onWaterTap: widget.onWaterTap,
            completionModel: model,
          ),
        ],
      );
    },
  );

  Future<DailyCommandReadModel> _load() async {
    final state = await AppRepositoryRegistry.container.operationState
        .requireCurrent();
    _loadedOperationDate = state.operationDate.value;
    final morningBrief = await AppRepositoryRegistry.container.morningBriefs
        .readByLocalDate(state.operationDate.value);
    var dailyDebriefFinalizeReady = false;
    if (state.phase == OperationPhase.awaitingDebrief) {
      final debrief = await AppRepositoryRegistry.container.dailyDebriefs
          .readByLocalDate(state.operationDate.value);
      if (debrief != null &&
          await AppRepositoryRegistry.container.dailyDebriefSources
                  .projectLifecycle(debrief) ==
              DailyDebriefLifecycleStatus.active) {
        try {
          await DailyFinalizeCoordinatorFactory.production()
              .validateCurrentSourceSnapshot(state);
          dailyDebriefFinalizeReady = true;
        } catch (_) {}
      }
    }
    return DailyCommandReadModelBuilder.build(
      operationState: state,
      status: widget.morningFact,
      food: widget.foodSummary,
      training: widget.trainingSummary,
      activity: widget.activitySummary,
      morningBrief: morningBrief,
      dailyDebriefFinalizeReady: dailyDebriefFinalizeReady,
    );
  }
}

class _DailyCommandSummaryCard extends StatelessWidget {
  const _DailyCommandSummaryCard({required this.model});

  final DailyCommandReadModel model;

  @override
  Widget build(BuildContext context) => _DashboardHolographicOuterSurface(
    surfaceKey: const ValueKey('daily-command-holographic-surface'),
    scanlineKey: const ValueKey('daily-command-holographic-scanlines'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          key: const ValueKey('daily-command-status-row'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 6,
              child: DailyCommandItem(
                icon: model.operationStatus == null
                    ? Icons.cancel_outlined
                    : Icons.check_circle_outline,
                label: 'OPERATION STATUS',
                value: model.operationStatus?.name.toUpperCase() ?? 'STANDBY',
                status: model.operationStatus,
                showStatusLamp: true,
                valueKey: const ValueKey('daily-command-status-value'),
                onValueTap: () => _showStatusReasonPreview(context, model),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              flex: 5,
              child: _DailyCommandCycleState(cycleState: model.cycleState),
            ),
          ],
        ),
        if (PresentationCapabilities.decorationsOf(context)) ...[
          AppSpacing.gapMD,
          _DailyCommandAmbientMonitor(status: model.operationStatus),
          AppSpacing.gapMD,
        ] else
          AppSpacing.gapLG,
        DailyCommandItem(
          icon: Icons.flag_outlined,
          label: 'COMMANDER INTENT',
          value: model.commanderIntent ?? '—',
        ),
      ],
    ),
  );
}

Future<void> _showStatusReasonPreview(
  BuildContext context,
  DailyCommandReadModel model,
) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    content: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 360,
        maxHeight: MediaQuery.sizeOf(context).height * .45,
      ),
      child: SingleChildScrollView(
        child: _DailyCommandStatusReasonPreview(model: model),
      ),
    ),
  ),
);

class _DailyCommandStatusReasonPreview extends StatelessWidget {
  const _DailyCommandStatusReasonPreview({required this.model});

  final DailyCommandReadModel model;

  @override
  Widget build(BuildContext context) {
    final status = model.operationStatus;
    final title = status?.name.toUpperCase() ?? 'STANDBY';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('OPERATION STATUS', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            StatusLamp(
              color: DailyCommandItem.statusColor(status),
              illuminated: status != null,
              semanticLabel: '${title.toLowerCase()} status lamp',
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Text('判定理由', style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(
          status == null
              ? 'DAILY BRIEF未作成\n判定理由はまだありません'
              : model.statusReasonSummary,
          key: const ValueKey('daily-command-status-reason-preview'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}

class _DailyCommandCycleState extends StatelessWidget {
  _DailyCommandCycleState({required this.cycleState})
    : _visibleAnchorKey = GlobalKey();

  final DailyCommandCycleState cycleState;
  final GlobalKey _visibleAnchorKey;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Symbols.page_info,
              size: 18,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: AppSpacing.xs),
            Text('CYCLE STATE', style: Theme.of(context).textTheme.labelLarge),
          ],
        ),
      ),
      AppSpacing.gapXS,
      SemanticHelpPopover(
        id: 'cycle-${cycleState.name}',
        title: cycleStateShortLabelFor(cycleState),
        description: cycleStateHelp(cycleState),
        constraints: const BoxConstraints(minWidth: 240, maxWidth: 280),
        visibleAnchorKey: _visibleAnchorKey,
        child: Semantics(
          button: true,
          label: 'CYCLE STATE ${cycleStateShortLabelFor(cycleState)}',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              KeyedSubtree(
                key: _visibleAnchorKey,
                child: Icon(
                  cycleStateIconFor(cycleState),
                  key: const ValueKey('dashboard-cycle-state-visible-icon'),
                  size: 18,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(cycleStateShortLabelFor(cycleState)),
            ],
          ),
        ),
      ),
    ],
  );
}

class _DailyCommandAmbientMonitor extends StatelessWidget {
  const _DailyCommandAmbientMonitor({required this.status});

  static const _borderWidth = 1.0;
  static const _radius = 6.0;

  final OperationStatus? status;

  @override
  Widget build(BuildContext context) {
    final color = _monitorColorFor(status);
    return Container(
      key: const ValueKey('daily-command-ambient-monitor'),
      decoration: BoxDecoration(
        color: AppColors.background.withValues(alpha: .28),
        border: Border.all(
          color: color.withValues(alpha: .56),
          width: _borderWidth,
        ),
        borderRadius: BorderRadius.circular(_radius),
      ),
      child: SizedBox(
        height:
            OperationAmbientAnimation.height +
            DailyCommandAmbientHudGeometry.verticalPadding * 2,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                key: const ValueKey('daily-command-ambient-monitor-grid'),
                painter: _DailyCommandAmbientGridPainter(color),
              ),
            ),
            Positioned(
              left: DailyCommandAmbientHudGeometry.horizontalPadding,
              right: DailyCommandAmbientHudGeometry.horizontalPadding,
              top: DailyCommandAmbientHudGeometry.verticalPadding,
              height: OperationAmbientAnimation.height,
              child: OperationAmbientAnimation(status: status),
            ),
            Positioned(
              key: const ValueKey('daily-command-ambient-monitor-identifier'),
              right:
                  DailyCommandAmbientHudGeometry.horizontalPadding +
                  DailyCommandAmbientHudGeometry.rightHudRightInset,
              top:
                  DailyCommandAmbientHudGeometry.verticalPadding +
                  DailyCommandAmbientHudGeometry.identifierTop,
              child: Text(
                'O.R.L.O.',
                style: AppTextStyles.bootTechnical.copyWith(
                  color: color.withValues(
                    alpha: DailyCommandAmbientHudGeometry.identifierOpacity,
                  ),
                  fontSize: DailyCommandAmbientHudGeometry.identifierFontSize,
                  height: 1,
                  letterSpacing: .15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _monitorColorFor(OperationStatus? status) => switch (status) {
  OperationStatus.green => AppColors.success,
  OperationStatus.yellow => AppColors.operationStatusYellow,
  OperationStatus.red => AppColors.danger,
  OperationStatus.black || null => AppColors.information,
};

class _DailyCommandAmbientGridPainter extends CustomPainter {
  const _DailyCommandAmbientGridPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = color.withValues(alpha: .10)
      ..strokeWidth = 1;
    const verticalSpacing = 24.0;
    const horizontalSpacing = 10.0;
    final lane = DailyCommandAmbientHudGeometry.laneBoundsFor(size);
    for (var x = lane.left; x <= lane.right; x += verticalSpacing) {
      canvas.drawLine(Offset(x, lane.top), Offset(x, lane.bottom), gridPaint);
    }
    for (var y = lane.top; y <= lane.bottom; y += horizontalSpacing) {
      canvas.drawLine(Offset(lane.left, y), Offset(lane.right, y), gridPaint);
    }

    final bracketPaint = Paint()
      ..color = color.withValues(
        alpha: DailyCommandAmbientHudGeometry.bracketOpacity,
      )
      ..strokeWidth = DailyCommandAmbientHudGeometry.cornerStrokeWidth
      ..strokeCap = StrokeCap.square;
    _drawCornerBrackets(canvas, size, bracketPaint);

    final bars = DailyCommandAmbientHudGeometry.barWidths;
    for (var index = 0; index < bars.length; index++) {
      final width = bars[index];
      final top =
          DailyCommandAmbientHudGeometry.verticalPadding +
          DailyCommandAmbientHudGeometry.rightBarsTop +
          index *
              (DailyCommandAmbientHudGeometry.rightBarHeight +
                  DailyCommandAmbientHudGeometry.rightBarGap);
      final paint = Paint()
        ..color = color.withValues(
          alpha: index == 1
              ? DailyCommandAmbientHudGeometry.primaryBarOpacity
              : DailyCommandAmbientHudGeometry.secondaryBarOpacity,
        )
        ..strokeWidth = DailyCommandAmbientHudGeometry.rightBarHeight;
      final right =
          size.width -
          DailyCommandAmbientHudGeometry.horizontalPadding -
          DailyCommandAmbientHudGeometry.rightHudRightInset;
      canvas.drawLine(Offset(right - width, top), Offset(right, top), paint);
    }
  }

  void _drawCornerBrackets(Canvas canvas, Size size, Paint paint) {
    final left = DailyCommandAmbientHudGeometry.cornerInset;
    final right = size.width - DailyCommandAmbientHudGeometry.cornerInset;
    final top = DailyCommandAmbientHudGeometry.cornerInset;
    final bottom = size.height - DailyCommandAmbientHudGeometry.cornerInset;
    final arm = DailyCommandAmbientHudGeometry.cornerArmLength;
    canvas
      ..drawLine(Offset(left, top + arm), Offset(left, top), paint)
      ..drawLine(Offset(left, top), Offset(left + arm, top), paint)
      ..drawLine(Offset(right - arm, top), Offset(right, top), paint)
      ..drawLine(Offset(right, top), Offset(right, top + arm), paint)
      ..drawLine(Offset(left, bottom - arm), Offset(left, bottom), paint)
      ..drawLine(Offset(left, bottom), Offset(left + arm, bottom), paint)
      ..drawLine(Offset(right - arm, bottom), Offset(right, bottom), paint)
      ..drawLine(Offset(right, bottom - arm), Offset(right, bottom), paint);
  }

  @override
  bool shouldRepaint(covariant _DailyCommandAmbientGridPainter oldDelegate) =>
      oldDelegate.color != color;
}

class DailyCommandAmbientHudGeometry {
  const DailyCommandAmbientHudGeometry._();

  static const horizontalPadding = 6.0;
  static const verticalPadding = 3.0;
  static const cornerArmLength = 4.0;
  static const cornerInset = 3.5;
  static const cornerStrokeWidth = 1.0;
  static const bracketOpacity = .58;
  static const identifierFontSize = 6.0;
  static const identifierOpacity = .58;
  static const identifierTop = 3.0;
  static const rightHudRightInset = 8.0;
  static const rightBarsTop = 16.0;
  static const rightBarHeight = 1.0;
  static const rightBarGap = 2.0;
  static const primaryBarOpacity = .46;
  static const secondaryBarOpacity = .28;
  static const barWidths = <double>[7, 10, 5];

  static Rect laneBoundsFor(Size size) => Rect.fromLTWH(
    horizontalPadding,
    verticalPadding,
    size.width - horizontalPadding * 2,
    OperationAmbientAnimation.height,
  );

  static List<Rect> cornerBoundsFor(Size size) {
    final halfStroke = cornerStrokeWidth / 2;
    final left = cornerInset - halfStroke;
    final right = size.width - cornerInset + halfStroke;
    final top = cornerInset - halfStroke;
    final bottom = size.height - cornerInset + halfStroke;
    final arm = cornerArmLength + cornerStrokeWidth;
    return [
      Rect.fromLTRB(left, top, left + arm, top + arm),
      Rect.fromLTRB(right - arm, top, right, top + arm),
      Rect.fromLTRB(left, bottom - arm, left + arm, bottom),
      Rect.fromLTRB(right - arm, bottom - arm, right, bottom),
    ];
  }

  static Rect barsBoundsFor(Size size) {
    final right =
        size.width -
        horizontalPadding -
        rightHudRightInset +
        rightBarHeight / 2;
    final lastBarTop =
        verticalPadding +
        rightBarsTop +
        (barWidths.length - 1) * (rightBarHeight + rightBarGap);
    return Rect.fromLTRB(
      right - barWidths.reduce((a, b) => a > b ? a : b),
      verticalPadding + rightBarsTop - rightBarHeight / 2,
      right,
      lastBarTop + rightBarHeight / 2,
    );
  }
}

class _ProgressCard extends StatefulWidget {
  final ValueChanged<String> onDataReady;
  final MorningFact? morningFact;
  final FoodSummary? foodSummary;
  final TrainingSummary? trainingSummary;
  final ActivitySummary activitySummary;
  final int refreshToken;
  final bool useLargeLayout;
  final VoidCallback? onWaterTap;
  final DailyCommandReadModel? completionModel;

  const _ProgressCard({
    required this.onDataReady,
    required this.morningFact,
    required this.foodSummary,
    required this.trainingSummary,
    required this.activitySummary,
    required this.refreshToken,
    required this.useLargeLayout,
    required this.onWaterTap,
    required this.completionModel,
  });

  @override
  State<_ProgressCard> createState() => _ProgressCardState();
}

class _ProgressCardState extends State<_ProgressCard> {
  late Future<DynamicDailyTargetResult> _targets = _loadDynamicTargets();
  late Future<_BriefDebriefProgress> _briefDebrief = _loadBriefDebrief();

  @override
  void didUpdateWidget(covariant _ProgressCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.morningFact != widget.morningFact ||
        oldWidget.foodSummary != widget.foodSummary ||
        oldWidget.trainingSummary != widget.trainingSummary ||
        oldWidget.activitySummary != widget.activitySummary ||
        oldWidget.refreshToken != widget.refreshToken ||
        oldWidget.completionModel != widget.completionModel) {
      _targets = _loadDynamicTargets();
      _briefDebrief = _loadBriefDebrief();
    }
  }

  @override
  Widget build(BuildContext context) {
    final mealCount = widget.foodSummary?.mealCount ?? 0;
    final calories = widget.foodSummary?.calories ?? 0;
    final protein = widget.foodSummary?.protein ?? 0;
    final hydrationMl = widget.foodSummary?.hydrationMl ?? 0;
    final waterRecorded = widget.foodSummary?.waterRecorded == true;
    return FutureBuilder<DynamicDailyTargetResult>(
      future: _targets,
      builder: (context, snapshot) {
        final targets = snapshot.data;
        if (snapshot.hasData) widget.onDataReady('targets');
        final estimatedTotalBurn = targets?.estimatedTotalBurnKcal;
        final exerciseCalories = targets?.exerciseKcal ?? 0;
        final energyStatus =
            targets?.exerciseStatus ??
            TrainingEnergyCalculationStatus.notCalculated;
        return FutureBuilder<_BriefDebriefProgress>(
          future: _briefDebrief,
          builder: (context, briefSnapshot) {
            if (briefSnapshot.hasData) widget.onDataReady('briefDebrief');
            return _DashboardHolographicOuterSurface(
              surfaceKey: const ValueKey(
                'operation-progress-holographic-surface',
              ),
              scanlineKey: const ValueKey(
                'operation-progress-holographic-scanlines',
              ),
              child: widget.useLargeLayout
                  ? Row(
                      key: const ValueKey('operation-progress-large-layout'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: _buildSummary(
                            context,
                            estimatedBaseBurn: targets?.estimatedBaseBurnKcal,
                            exerciseCalories: exerciseCalories,
                            energyStatus: energyStatus,
                            estimatedTotalBurn: estimatedTotalBurn,
                            large: true,
                          ),
                        ),
                        SizedBox(width: AppSpacing.xl),
                        Expanded(
                          flex: 3,
                          child: _buildProgressTiles(
                            mealCount: mealCount,
                            calories: calories,
                            protein: protein,
                            hydrationMl: hydrationMl,
                            waterRecorded: waterRecorded,
                            targets: targets,
                            completionModel: widget.completionModel,
                            briefDebrief:
                                briefSnapshot.data ??
                                const _BriefDebriefProgress(),
                            forceTwoColumns: true,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      key: const ValueKey('operation-progress-compact-layout'),
                      children: [
                        _buildSummary(
                          context,
                          estimatedBaseBurn: targets?.estimatedBaseBurnKcal,
                          exerciseCalories: exerciseCalories,
                          energyStatus: energyStatus,
                          estimatedTotalBurn: estimatedTotalBurn,
                          large: false,
                        ),
                        AppSpacing.gapLG,
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 800),
                            child: _buildProgressTiles(
                              mealCount: mealCount,
                              calories: calories,
                              protein: protein,
                              hydrationMl: hydrationMl,
                              waterRecorded: waterRecorded,
                              targets: targets,
                              completionModel: widget.completionModel,
                              briefDebrief:
                                  briefSnapshot.data ??
                                  const _BriefDebriefProgress(),
                            ),
                          ),
                        ),
                      ],
                    ),
            );
          },
        );
      },
    );
  }

  Future<DynamicDailyTargetResult> _loadDynamicTargets() async {
    final operationDate = await const OperationDateService().current();
    final repositories = AppRepositoryRegistry.container;
    return DynamicDailyTargetService(
      statusRepository: repositories.status,
      trainingRepository: repositories.training,
    ).loadForOperationDate(
      operationDate: operationDate.value,
      food: widget.foodSummary,
      activity: widget.activitySummary,
      training: widget.trainingSummary,
      trigger: 'dashboard_progress',
    );
  }

  Future<_BriefDebriefProgress> _loadBriefDebrief() async {
    final container = AppRepositoryRegistry.container;
    final state = await container.operationState.requireCurrent();
    final date = state.operationDate.value;
    final brief = await container.morningBriefs.readByLocalDate(date);
    final debrief = await container.dailyDebriefs.readByLocalDate(date);
    return _BriefDebriefProgress(
      briefRecorded: brief != null,
      // This card is a durable record indicator.  It deliberately asks the
      // formal debrief repository whether the record exists rather than
      // projecting temporary lifecycle or animation state into the dashboard.
      debriefRecorded: debrief != null,
    );
  }

  Widget _buildSummary(
    BuildContext context, {
    required double? estimatedBaseBurn,
    required double exerciseCalories,
    required TrainingEnergyCalculationStatus energyStatus,
    required double? estimatedTotalBurn,
    required bool large,
  }) {
    final metrics = [
      _ProgressSummaryMetric(
        label: 'WEIGHT',
        value: widget.morningFact == null
            ? '--'
            : widget.morningFact!.weight == null
            ? '未計測'
            : '${widget.morningFact!.weight!.toStringAsFixed(1)} kg',
        labelFirst: true,
      ),
      _ProgressSummaryMetric(
        label: 'SLEEP',
        value: widget.morningFact == null
            ? '--'
            : widget.morningFact!.sleepDuration == null
            ? '未計測'
            : _formatSleep(widget.morningFact!.sleepDuration!),
        labelFirst: true,
      ),
      _ProgressSummaryMetric(
        label: 'BASE BURN',
        value: estimatedBaseBurn == null
            ? '--'
            : '${estimatedBaseBurn.toStringAsFixed(0)} kcal',
        labelFirst: true,
      ),
      _ProgressSummaryMetric(
        label: 'EXERCISE',
        value: switch (energyStatus) {
          TrainingEnergyCalculationStatus.complete =>
            '${exerciseCalories.toStringAsFixed(0)} kcal',
          TrainingEnergyCalculationStatus.partial =>
            '${exerciseCalories.toStringAsFixed(0)} kcal\nPartial',
          TrainingEnergyCalculationStatus.notCalculated => 'Not calculated',
        },
        labelFirst: true,
      ),
      _ProgressSummaryMetric(
        label: 'EST. TOTAL BURN',
        value: estimatedTotalBurn == null
            ? 'Not calculated'
            : energyStatus == TrainingEnergyCalculationStatus.partial
            ? '${estimatedTotalBurn.toStringAsFixed(0)} kcal\nPartial'
            : '${estimatedTotalBurn.toStringAsFixed(0)} kcal',
        labelFirst: true,
      ),
    ];

    if (large) {
      return Column(
        key: const ValueKey('operation-summary'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'OPERATION SUMMARY',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          AppSpacing.gapMD,
          for (var index = 0; index < metrics.length; index++) ...[
            metrics[index],
            if (index != metrics.length - 1) AppSpacing.gapMD,
          ],
        ],
      );
    }

    return Column(
      key: const ValueKey('operation-summary'),
      children: [
        Row(
          children: [
            for (final metric in metrics.take(3)) Expanded(child: metric),
          ],
        ),
        AppSpacing.gapMD,
        Row(
          children: [
            for (final metric in metrics.skip(3)) Expanded(child: metric),
          ],
        ),
      ],
    );
  }

  Widget _buildProgressTiles({
    required int mealCount,
    required double calories,
    required double protein,
    required double hydrationMl,
    required bool waterRecorded,
    required DynamicDailyTargetResult? targets,
    required DailyCommandReadModel? completionModel,
    required _BriefDebriefProgress briefDebrief,
    bool forceTwoColumns = false,
  }) {
    final foodSummaryAvailable = widget.foodSummary != null && mealCount > 0;
    final foodRegistration = _OperationProgressFoodRegistration(mealCount);
    final waterRegistration = _OperationProgressWaterRegistration(
      waterRecorded,
    );
    return LayoutBuilder(
      key: const ValueKey('operation-progress-tiles'),
      builder: (context, constraints) {
        final useTwoColumns = forceTwoColumns || constraints.maxWidth >= 280;
        final tileWidth = useTwoColumns
            ? (constraints.maxWidth - AppSpacing.md) / 2
            : constraints.maxWidth;

        Widget tile({
          required String label,
          required String status,
          required double progress,
          VoidCallback? onTap,
          bool fullWidth = false,
          bool pairCell = false,
          bool overlayCompletionZone = false,
          bool keepQuickAddAffordance = false,
          _ProgressReferenceLayout? referenceLayout,
          bool summaryStatus = false,
          bool compactTitle = false,
          DynamicTargetState? targetState,
          DailyCommandCompletionItem? completion,
        }) {
          return SizedBox(
            key: ValueKey('operation-progress-$label'),
            width: pairCell
                ? double.infinity
                : fullWidth
                ? constraints.maxWidth
                : tileWidth,
            child: _ProgressRow(
              label: label,
              status: status,
              progress: progress,
              onTap: onTap,
              summaryStatus: summaryStatus,
              compactTitle: compactTitle,
              overlayCompletionZone: overlayCompletionZone,
              keepQuickAddAffordance: keepQuickAddAffordance,
              referenceLayout: referenceLayout,
              targetState: targetState,
              completion: completion,
            ),
          );
        }

        final waterStatus = _waterStatus(
          targets?.water,
          fallbackCurrent: widget.foodSummary?.waterRecorded == true
              ? hydrationMl
              : null,
        );
        final waterReferenceLayout = _ProgressReferenceLayout(
          title: 'WATER',
          status: waterStatus,
          includesQuickAdd: true,
        );

        final upperTiles = [
          tile(
            label: 'STATUS',
            status:
                completionModel?.statusCompletion.displayState ??
                (widget.morningFact == null ? '未完了' : '完了'),
            progress:
                completionModel?.statusCompletion.isComplete == true ||
                    (completionModel == null && widget.morningFact != null)
                ? 1.0
                : 0.0,
            completion: completionModel?.statusCompletion,
            summaryStatus: true,
            overlayCompletionZone: true,
            referenceLayout: waterReferenceLayout,
            onTap: () => Navigator.pushNamed(context, AppRoutes.morning),
          ),
          tile(
            label: 'FOOD',
            status: foodRegistration.displayRatio,
            progress: foodRegistration.progress,
            completion: foodRegistration.completion,
            summaryStatus: true,
            overlayCompletionZone: true,
            referenceLayout: waterReferenceLayout,
            onTap: () => Navigator.pushNamed(context, AppRoutes.food),
          ),
          tile(
            label: 'CALORIES',
            status: _rangeStatus(
              targets?.calories,
              unit: 'kcal',
              displayTarget: DynamicDailyTargetPresentation.caloriesTargetKcal(
                targets?.calories,
              ),
              formatCurrent: _formatIntegerValue,
              fallbackCurrent: foodSummaryAvailable ? calories : null,
            ),
            progress: _rangeProgress(targets?.calories),
            targetState: targets?.calories.state,
            referenceLayout: waterReferenceLayout,
          ),
          tile(
            label: 'PROTEIN',
            status: _rangeStatus(
              targets?.protein,
              unit: 'g',
              displayTarget: DynamicDailyTargetPresentation.proteinTargetG(
                targets?.protein,
              ),
              formatCurrent: _formatProtein,
              fallbackCurrent: foodSummaryAvailable ? protein : null,
            ),
            progress: _rangeProgress(targets?.protein),
            targetState: targets?.protein.state,
            referenceLayout: waterReferenceLayout,
          ),
        ];
        final activityStatus =
            completionModel?.activityCompletion.displayState ??
            (widget.activitySummary.isRecorded ? 'COMPLETE' : 'NO DATA');

        final waterTile = tile(
          label: 'WATER',
          status: waterStatus,
          progress: _waterProgress(targets?.water),
          targetState: targets?.water.state,
          pairCell: true,
          overlayCompletionZone: true,
          keepQuickAddAffordance: true,
          completion: waterRegistration.completion,
          onTap: widget.onWaterTap,
        );
        final trainingTile = tile(
          label: 'TRAINING',
          status: widget.trainingSummary?.completed == true
              ? 'COMPLETE'
              : 'NO DATA',
          progress: widget.trainingSummary?.completed == true ? 1.0 : 0.0,
          summaryStatus: true,
          pairCell: true,
          overlayCompletionZone: true,
          referenceLayout: waterReferenceLayout,
          completion:
              completionModel?.trainingCompletion ??
              DailyCommandCompletionItem(
                label: 'TRAINING',
                state: widget.trainingSummary?.completed == true
                    ? DailyCommandModuleState.recorded
                    : DailyCommandModuleState.optionalMissing,
                missingRequirements: const [],
              ),
          onTap: () => Navigator.pushNamed(context, AppRoutes.training),
        );
        final activityTile = tile(
          label: 'ACTIVITY',
          status: activityStatus,
          progress: completionModel?.activityCompletion.isComplete == true
              ? 1.0
              : completionModel == null && widget.activitySummary.isRecorded
              ? 1.0
              : 0.0,
          completion: completionModel?.activityCompletion,
          summaryStatus: true,
          pairCell: true,
          overlayCompletionZone: true,
          referenceLayout: waterReferenceLayout,
          onTap: () => Navigator.pushNamed(context, AppRoutes.activity),
        );
        final briefDebriefTile = tile(
          label: 'BRIEF / DEBRIEF',
          status: briefDebrief.displayState,
          progress: briefDebrief.isComplete ? 1 : 0,
          summaryStatus: true,
          compactTitle: true,
          pairCell: true,
          overlayCompletionZone: true,
          referenceLayout: waterReferenceLayout,
          completion: briefDebrief.completion,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CommandCenterPage(
                initialSection: CommandCenterSection.briefDebrief,
                initialBriefDebriefTab: briefDebrief.destinationTab,
              ),
            ),
          ),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: upperTiles,
            ),
            AppSpacing.gapMD,
            _OperationProgressPairRow(
              reference: waterTile,
              target: trainingTile,
              twoColumns: useTwoColumns,
            ),
            AppSpacing.gapMD,
            _OperationProgressPairRow(
              reference: activityTile,
              target: briefDebriefTile,
              twoColumns: useTwoColumns,
            ),
          ],
        );
      },
    );
  }

  String _formatSleep(Duration duration) {
    final minutes = duration.inMinutes.remainder(60);
    return '${duration.inHours}h ${minutes.toString().padLeft(2, '0')}m';
  }

  String _formatInteger(int value) => value.toString().replaceAllMapped(
    RegExp(r'(?<!^)(?=(\d{3})+$)'),
    (_) => ',',
  );

  String _rangeStatus(
    DynamicRangeTarget? target, {
    required String unit,
    required int? displayTarget,
    required String Function(double) formatCurrent,
    required double? fallbackCurrent,
  }) {
    final current = target?.current ?? fallbackCurrent ?? 0;
    final targetLabel = displayTarget == null
        ? '--'
        : _formatInteger(displayTarget);
    return '${formatCurrent(current)} / $targetLabel $unit';
  }

  double _rangeProgress(DynamicRangeTarget? target) {
    final current = target?.current;
    final low = target?.low;
    if (current == null || low == null || low <= 0) return 0;
    return (current / low).clamp(0.0, 1.0).toDouble();
  }

  String _waterStatus(
    DynamicWaterTarget? target, {
    required double? fallbackCurrent,
  }) {
    final current = target?.current ?? fallbackCurrent ?? 0;
    final displayTarget = DynamicDailyTargetPresentation.waterTargetMl(target);
    final targetLabel = displayTarget == null
        ? '--'
        : _formatInteger(displayTarget);
    return '${_formatIntegerValue(current)} / $targetLabel ml';
  }

  String _formatIntegerValue(double value) => _formatInteger(value.round());

  String _formatProtein(double value) => value == value.roundToDouble()
      ? _formatInteger(value.round())
      : value.toStringAsFixed(1);

  double _waterProgress(DynamicWaterTarget? target) {
    final current = target?.current;
    final goal = target?.finalTargetMl;
    if (current == null || goal == null || goal <= 0) return 0;
    return (current / goal).clamp(0.0, 1.0).toDouble();
  }
}

class _BriefDebriefProgress {
  const _BriefDebriefProgress({
    this.briefRecorded = false,
    this.debriefRecorded = false,
  });

  final bool briefRecorded;
  final bool debriefRecorded;

  bool get isComplete => briefRecorded && debriefRecorded;

  int get recordedCount => (briefRecorded ? 1 : 0) + (debriefRecorded ? 1 : 0);

  String get displayState => _OperationProgressRecordRatio(
    recordedCount,
    requiredCount: 2,
  ).displayState;

  BriefDebriefTab get destinationTab => !briefRecorded
      ? BriefDebriefTab.dailyBrief
      : !debriefRecorded
      ? BriefDebriefTab.dailyDebrief
      : BriefDebriefTab.dailyBrief;

  DailyCommandCompletionItem get completion => DailyCommandCompletionItem(
    label: 'BRIEF / DEBRIEF',
    state: isComplete
        ? DailyCommandModuleState.recorded
        : DailyCommandModuleState.missing,
    missingRequirements: [
      if (!briefRecorded) 'BRIEF',
      if (!debriefRecorded) 'DEBRIEF',
    ],
  );
}

/// OPERATION PROGRESS records FOOD and WATER independently from the broader
/// Daily Command finalization requirements. Both values are derived from the
/// canonical day summary: meals exclude water entries, while waterRecorded is
/// true only when at least one water record exists.
class _OperationProgressFoodRegistration {
  const _OperationProgressFoodRegistration(this.recordCount);

  static const requiredCount = 3;

  final int recordCount;

  int get displayedCount => recordCount.clamp(0, requiredCount).toInt();

  bool get isComplete => recordCount >= requiredCount;

  double get progress => displayedCount / requiredCount;

  String get displayRatio => _OperationProgressRecordRatio(
    displayedCount,
    requiredCount: requiredCount,
  ).displayState;

  DailyCommandCompletionItem get completion => DailyCommandCompletionItem(
    label: 'FOOD',
    state: isComplete
        ? DailyCommandModuleState.recorded
        : recordCount == 0
        ? DailyCommandModuleState.missing
        : DailyCommandModuleState.invalid,
    missingRequirements: isComplete ? const [] : const ['FOOD'],
  );
}

/// Shared count formatting keeps the visible FOOD and BRIEF / DEBRIEF
/// contracts identical while their independent repositories and progress bars
/// remain untouched.
class _OperationProgressRecordRatio {
  const _OperationProgressRecordRatio(
    this.recordedCount, {
    required this.requiredCount,
  });

  final int recordedCount;
  final int requiredCount;

  bool get isComplete => recordedCount >= requiredCount;

  String get displayState {
    if (isComplete) return 'COMPLETE';
    if (recordedCount <= 0) return 'NO DATA';
    return '$recordedCount / $requiredCount';
  }
}

class _OperationProgressWaterRegistration {
  const _OperationProgressWaterRegistration(this.isRecorded);

  final bool isRecorded;

  DailyCommandCompletionItem get completion => DailyCommandCompletionItem(
    label: 'WATER',
    state: isRecorded
        ? DailyCommandModuleState.recorded
        : DailyCommandModuleState.missing,
    missingRequirements: isRecorded ? const [] : const ['WATER'],
  );
}

class _ProgressSummaryMetric extends StatelessWidget {
  final String label;
  final String value;
  final bool labelFirst;

  const _ProgressSummaryMetric({
    required this.label,
    required this.value,
    this.labelFirst = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: labelFirst
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        if (labelFirst)
          Text(label, style: Theme.of(context).textTheme.labelSmall)
        else
          Text(value, style: Theme.of(context).textTheme.titleSmall),
        AppSpacing.gapXS,
        if (labelFirst)
          Text(
            value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          )
        else
          Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

/// Shared horizontal geometry for status-bearing OPERATION PROGRESS cards.
abstract final class _ProgressStatusAnchorGeometry {
  static const statusZoneWidth = 48.0;
  static const statusZoneRightPadding = AppSpacing.sm;
}

/// Shared typography for the five summary-state cards in OPERATION PROGRESS.
abstract final class _OperationProgressTypography {
  static TextStyle title(BuildContext context, {required bool compact}) {
    final base = Theme.of(context).textTheme.labelLarge ?? const TextStyle();
    return base.copyWith(
      color: Theme.of(context).colorScheme.onSurface,
      fontSize: compact ? 13 : base.fontSize,
      fontWeight: compact ? FontWeight.w500 : base.fontWeight,
      height: compact ? 1.2 : base.height,
      letterSpacing: compact ? 0 : base.letterSpacing,
    );
  }

  static TextStyle status(BuildContext context) => TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.2,
    letterSpacing: 0,
    color: Theme.of(context).colorScheme.onSurface,
  );
}

/// Target-only sizing reference that mirrors WATER's natural content.
/// WATER itself never consumes this layout.
class _ProgressReferenceLayout {
  const _ProgressReferenceLayout({
    required this.title,
    required this.status,
    this.includesQuickAdd = false,
  });

  final String title;
  final String status;
  final bool includesQuickAdd;
}

class _OperationProgressPairRow extends StatelessWidget {
  const _OperationProgressPairRow({
    required this.reference,
    required this.target,
    required this.twoColumns,
  });

  final Widget reference;
  final Widget target;
  final bool twoColumns;

  @override
  Widget build(BuildContext context) {
    if (!twoColumns) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [reference, AppSpacing.gapMD, target],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: reference),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: target),
      ],
    );
  }
}

class _ProgressRow extends StatelessWidget {
  final String label;
  final String status;
  final double progress;
  final VoidCallback? onTap;
  final bool summaryStatus;
  final bool compactTitle;
  final bool overlayCompletionZone;
  final bool keepQuickAddAffordance;
  final _ProgressReferenceLayout? referenceLayout;
  final DynamicTargetState? targetState;
  final DailyCommandCompletionItem? completion;

  const _ProgressRow({
    required this.label,
    required this.status,
    required this.progress,
    this.onTap,
    this.summaryStatus = false,
    this.compactTitle = false,
    this.overlayCompletionZone = false,
    this.keepQuickAddAffordance = false,
    this.referenceLayout,
    this.targetState,
    this.completion,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final completed = targetState == null
        ? progress >= 1
        : targetState == DynamicTargetState.green ||
              targetState == DynamicTargetState.greenHigh;
    final semanticColor = switch (targetState) {
      DynamicTargetState.green ||
      DynamicTargetState.greenHigh => AppColors.success,
      DynamicTargetState.yellowLow ||
      DynamicTargetState.yellowHigh => AppColors.warning,
      DynamicTargetState.redLow ||
      DynamicTargetState.redHigh => AppColors.danger,
      // Neutral means no value has been evaluated yet. Let the shared base
      // card border apply instead of treating it as a semantic state color.
      DynamicTargetState.neutral => null,
      _ => null,
    };
    final progressColor = targetState == DynamicTargetState.neutral
        ? colorScheme.outline
        : semanticColor;
    final semanticSurfaceTint = operationProgressSemanticSurfaceTintColor(
      targetState: targetState,
      completion: completion,
      completed: completed,
    );
    final titleText = compactTitle && MediaQuery.sizeOf(context).width < 390
        ? FittedBox(
            key: ValueKey('operation-progress-title-fit-$label'),
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              key: ValueKey('operation-progress-title-$label'),
              maxLines: 1,
              softWrap: false,
              style: _OperationProgressTypography.title(context, compact: true),
            ),
          )
        : Text(
            label,
            key: ValueKey('operation-progress-title-$label'),
            maxLines: compactTitle ? 1 : null,
            softWrap: !compactTitle,
            style: _OperationProgressTypography.title(
              context,
              compact: compactTitle,
            ),
          );
    // WATER's registration completion remains in the canonical model, but its
    // approved tile presentation has one action only: quick add.  Do not put
    // the completion help/check affordance beside that circular plus.
    final hasInlineWaterActions = keepQuickAddAffordance;
    final title = hasInlineWaterActions
        ? Row(
            children: [
              Expanded(
                child: Align(alignment: Alignment.centerLeft, child: titleText),
              ),
              const SizedBox(width: AppSpacing.sm),
              _WaterTileActions(onQuickAdd: onTap),
            ],
          )
        : titleText;
    Widget singleLineWaterStatus({required String text, Key? key}) =>
        LayoutBuilder(
          builder: (context, constraints) {
            return SizedBox(
              key: key,
              width: double.infinity,
              height: 20,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  style: _OperationProgressTypography.status(
                    context,
                  ).copyWith(fontSize: 14),
                ),
              ),
            );
          },
        );
    final status = Row(
      children: hasInlineWaterActions
          ? [
              Expanded(
                child: singleLineWaterStatus(
                  text: this.status,
                  key: ValueKey('operation-progress-status-$label'),
                ),
              ),
            ]
          : [
              Expanded(
                child: summaryStatus
                    ? FittedBox(
                        key: ValueKey('operation-progress-status-fit-$label'),
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          this.status,
                          key: ValueKey('operation-progress-status-$label'),
                          maxLines: 1,
                          softWrap: false,
                          style: _OperationProgressTypography.status(context),
                        ),
                      )
                    : Text(
                        this.status,
                        key: ValueKey('operation-progress-status-$label'),
                      ),
              ),
              if ((completion == null || keepQuickAddAffordance) &&
                  onTap != null) ...[
                SizedBox(width: AppSpacing.sm),
                Icon(
                  Icons.add_circle_outline,
                  size: 18,
                  color: colorScheme.primary,
                ),
              ],
            ],
    );
    final referenceTitle = referenceLayout == null
        ? null
        : Text(
            referenceLayout!.title,
            softWrap: true,
            style: _OperationProgressTypography.title(context, compact: false),
          );
    final referenceStatus = referenceLayout == null
        ? null
        : referenceLayout!.includesQuickAdd
        ? singleLineWaterStatus(text: referenceLayout!.status)
        : Row(children: [Expanded(child: Text(referenceLayout!.status))]);
    Widget waterSizedSlot({required Widget reference, required Widget child}) =>
        LayoutBuilder(
          builder: (context, constraints) => Stack(
            children: [
              ExcludeSemantics(
                child: Opacity(
                  opacity: 0,
                  child: SizedBox(
                    width: constraints.maxWidth,
                    child: reference,
                  ),
                ),
              ),
              Positioned(left: 0, right: 0, top: 0, child: child),
            ],
          ),
        );

    final titleSlot = referenceTitle == null
        ? title
        : waterSizedSlot(reference: referenceTitle, child: title);
    final statusSlot = referenceStatus == null
        ? status
        : waterSizedSlot(reference: referenceStatus, child: status);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        titleSlot,
        AppSpacing.gapXS,
        statusSlot,
        AppSpacing.gapXS,
        LinearProgressIndicator(
          value: progress,
          color: progressColor ?? (completed ? AppColors.success : null),
        ),
      ],
    );

    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(
        color: completed
            ? semanticColor ?? AppColors.success
            : semanticColor ??
                  colorScheme.outlineVariant.withValues(alpha: 0.6),
      ),
    );
    Widget glassInk({required Widget child}) => Ink(
      key: ValueKey('dashboard-weather-glass-$label'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: _operationProgressGlassGradient(
          colorScheme,
          semanticTint: semanticSurfaceTint,
        ),
      ),
      child: child,
    );
    if (hasInlineWaterActions) {
      return Material(
        color: Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: glassInk(
          child: Semantics(
            button: true,
            label: 'Open $label',
            child: InkWell(
              key: ValueKey('operation-progress-body-$label'),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: content,
              ),
            ).actionableFeedback(),
          ),
        ),
      );
    }
    if (completion != null && overlayCompletionZone) {
      return Material(
        color: Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: glassInk(
          child: Stack(
            children: [
              Semantics(
                button: true,
                label: 'Open $label',
                child: InkWell(
                  key: ValueKey('operation-progress-body-$label'),
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: content,
                  ),
                ).actionableFeedback(),
              ),
              Positioned(
                top: 0,
                right: 0,
                bottom: 0,
                child: SizedBox(
                  key: ValueKey('operation-progress-status-zone-$label'),
                  width: _ProgressStatusAnchorGeometry.statusZoneWidth,
                  child: _CompletionHelpButton(completion: completion!),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (completion != null) {
      return Material(
        color: Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: glassInk(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label: 'Open $label',
                  child: InkWell(
                    key: ValueKey('operation-progress-body-$label'),
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.md,
                      ),
                      child: content,
                    ),
                  ).actionableFeedback(),
                ),
              ),
              SizedBox(
                key: ValueKey('operation-progress-status-zone-$label'),
                width: _ProgressStatusAnchorGeometry.statusZoneWidth,
                child: _CompletionHelpButton(completion: completion!),
              ),
            ],
          ),
        ),
      );
    }

    final tile = Material(
      color: Colors.transparent,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: glassInk(
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: content,
          ),
        ).actionableFeedback(),
      ),
    );
    return tile;
  }
}

class _WaterTileActions extends StatelessWidget {
  const _WaterTileActions({required this.onQuickAdd});

  final VoidCallback? onQuickAdd;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      key: const ValueKey('operation-progress-water-actions'),
      width: 20,
      height: 20,
      child: Row(
        children: [
          SizedBox(
            key: const ValueKey('operation-progress-water-quick-add'),
            width: 20,
            height: 20,
            child: Semantics(
              button: true,
              label: 'Quick add WATER',
              child: InkResponse(
                radius: 12,
                onTap: onQuickAdd,
                child: Icon(
                  Icons.add_circle_outline,
                  size: 18,
                  color: colorScheme.primary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompletionHelpButton extends StatelessWidget {
  _CompletionHelpButton({required this.completion})
    : _visibleAnchorKey = GlobalKey();

  final DailyCommandCompletionItem completion;
  final GlobalKey _visibleAnchorKey;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final (icon, color) = switch (completion.state) {
      DailyCommandModuleState.recorded => (
        Icons.check_circle_outline,
        AppColors.operationProgressCompleteTextColor(colorScheme),
      ),
      DailyCommandModuleState.missing || DailyCommandModuleState.invalid => (
        Icons.error_outline,
        AppColors.operationProgressNotRecordedTextColor(colorScheme),
      ),
      DailyCommandModuleState.optionalMissing => (
        Icons.radio_button_unchecked,
        colorScheme.onSurfaceVariant,
      ),
    };
    return SemanticHelpPopover(
      id: 'completion-${completion.label.toLowerCase()}',
      title: completion.label,
      description: completion.displayState,
      secondary: completion.missingRequirements.isEmpty
          ? null
          : 'Missing: ${completion.missingRequirements.join(', ')}',
      descriptionColor: switch (completion.state) {
        DailyCommandModuleState.recorded =>
          AppColors.operationProgressCompleteTextColor(colorScheme),
        DailyCommandModuleState.missing || DailyCommandModuleState.invalid =>
          AppColors.operationProgressNotRecordedTextColor(colorScheme),
        DailyCommandModuleState.optionalMissing => colorScheme.onSurfaceVariant,
      },
      offset: const Offset(0, 4),
      constraints: const BoxConstraints(minWidth: 240, maxWidth: 300),
      visibleAnchorKey: _visibleAnchorKey,
      child: Semantics(
        button: true,
        label:
            '${completion.label} status: ${completion.displayState.toLowerCase()}',
        child: SizedBox(
          key: ValueKey('operation-progress-info-${completion.label}'),
          width: _ProgressStatusAnchorGeometry.statusZoneWidth,
          height: _ProgressStatusAnchorGeometry.statusZoneWidth,
          child: Padding(
            padding: const EdgeInsets.only(
              right: _ProgressStatusAnchorGeometry.statusZoneRightPadding,
            ),
            child: Center(
              child: KeyedSubtree(
                key: _visibleAnchorKey,
                child: Icon(
                  icon,
                  key: ValueKey(
                    completion.label == 'TRAINING'
                        ? (completion.state == DailyCommandModuleState.recorded
                              ? 'operation-progress-training-recorded'
                              : 'operation-progress-training-optional')
                        : 'operation-progress-completion-${completion.label}',
                  ),
                  color: color,
                  size: 20,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickWaterSheet extends StatefulWidget {
  final BuildContext dashboardContext;

  const _QuickWaterSheet({
    required this.dashboardContext,
    this.baseCampDate,
    this.waterTarget,
    this.fieldSupply = false,
  });

  final String? baseCampDate;
  final double? waterTarget;
  final bool fieldSupply;

  @override
  State<_QuickWaterSheet> createState() => _QuickWaterSheetState();
}

class _QuickWaterSheetState extends State<_QuickWaterSheet> {
  final _customAmountController = TextEditingController();
  bool _isSaving = false;
  int _recordSequence = 0;
  String? _validationMessage;
  double? _water;
  bool _saved = false;
  MealData? _pendingFieldRecord;

  @override
  void initState() {
    super.initState();
    final date = widget.baseCampDate;
    if (date != null) _loadWater(date);
  }

  Future<void> _loadWater(String date) async {
    try {
      final summary = await loadFoodSummary(localDate: date);
      if (mounted && !_saved) {
        setState(() => _water = _recordedWater(summary));
      }
    } catch (_) {
      // A failed read leaves the amount unavailable; saving uses its own guard.
    }
  }

  double? _recordedWater(FoodSummary? summary) =>
      summary?.waterRecorded == true ? summary!.hydrationMl : null;

  @override
  void dispose() {
    _customAmountController.dispose();
    super.dispose();
  }

  void _addDraftAmount(int amountMl) {
    final input = _customAmountController.text.trim();
    final currentAmount = input.isEmpty ? 0 : int.tryParse(input);
    if (currentAmount == null || currentAmount < 0) return;

    final nextAmount = currentAmount + amountMl;
    final nextText = nextAmount.toString();
    _customAmountController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
    );
    if (_validationMessage != null) {
      setState(() => _validationMessage = null);
    }
  }

  Future<void> _saveCustomAmount() async {
    if (_isSaving) return;

    final amountMl = int.tryParse(_customAmountController.text.trim());

    if (amountMl == null || amountMl <= 0) {
      setState(() => _validationMessage = '正の整数の ml を入力してください。');
      ActionableFeedbackRegion.resolveDeferred(
        ActionableFeedbackResult.unavailable,
      );
      FoodSavedFloatingHud.showFor(
        context,
        label: 'WATER',
        failed: true,
        detail: _validationMessage,
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _validationMessage = null;
    });

    try {
      final localDate =
          widget.baseCampDate ??
          (await const OperationDateService().current()).value;
      if (widget.fieldSupply &&
          localDate != (await const OperationDateService().current()).value) {
        if (mounted) {
          setState(() {
            _isSaving = false;
            _validationMessage = '対象日が変わりました。閉じて対象日を確認してください。';
          });
        }
        return;
      }
      final record = MealData(
        id: widget.fieldSupply && _pendingFieldRecord != null
            ? _pendingFieldRecord!.id
            : '${DateTime.now().microsecondsSinceEpoch}-${_recordSequence++}',
        date: localDate,
        mealType: 'Water',
        items: const [],
        memo: '',
        waterMl: amountMl.toDouble(),
      );
      if (widget.fieldSupply) {
        final pending = _pendingFieldRecord;
        final existing = pending == null
            ? null
            : (await FoodRepository.getAll())
                  .where((e) => e.id == pending.id)
                  .firstOrNull;
        if (existing != null) {
          if (existing.waterMl != pending!.waterMl ||
              existing.date != pending.date) {
            throw StateError('Water record readback mismatch');
          }
          if (existing.waterMl != amountMl.toDouble()) {
            throw StateError('Previously saved water amount differs');
          }
          await refreshFoodSummary(localDate: localDate);
        } else {
          _pendingFieldRecord = record;
          await FoodSubmitService.save(record, operationLocalDate: localDate);
          final readBack = (await FoodRepository.getAll())
              .where((e) => e.id == record.id)
              .toList();
          if (readBack.length != 1 ||
              readBack.single.waterMl != record.waterMl ||
              readBack.single.date != localDate) {
            throw StateError('Water readback failed');
          }
        }
      } else {
        await FoodSubmitService.save(record, operationLocalDate: localDate);
      }

      if (!mounted || !widget.dashboardContext.mounted) return;

      ActionableFeedbackRegion.resolveDeferred(
        ActionableFeedbackResult.accepted,
      );
      if (widget.baseCampDate != null) {
        if (ModalRoute.isCurrentOf(context) == true) {
          setState(() {
            _saved = true;
            _water = _recordedWater(foodSummaryNotifier.value);
          });
          Navigator.of(context).pop();
        }
      } else {
        Navigator.of(context).pop();
      }
      FoodSavedFloatingHud.showFor(widget.dashboardContext, label: 'WATER');
    } on ConfirmedDailyLogException catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ActionableFeedbackRegion.resolveDeferred(
        ActionableFeedbackResult.unavailable,
      );
      showConfirmedLogMessage(context, error);
      FoodSavedFloatingHud.showFor(context, label: 'WATER', failed: true);
    } catch (_) {
      if (!mounted) return;

      setState(() => _isSaving = false);
      ActionableFeedbackRegion.resolveDeferred(
        ActionableFeedbackResult.unavailable,
      );
      FoodSavedFloatingHud.showFor(context, label: 'WATER', failed: true);
    }
  }

  Widget _buildFieldSupply(BuildContext context) {
    const ink = Color(0xff424b37);
    const border = Color(0xff94876c);
    return Theme(
      data: foodSupplyTheme(Theme.of(context)),
      child: PopScope(
        canPop: !_isSaving,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            top: false,
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Material(
                  color: const Color(0xffe4dcc1),
                  borderRadius: BorderRadius.circular(8),
                  clipBehavior: Clip.antiAlias,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'QUICK WATER ADD',
                          style: TextStyle(
                            color: ink,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '対象日  ${widget.baseCampDate}',
                          style: const TextStyle(color: ink),
                        ),
                        if (_water != null)
                          Text(
                            '記録済み  ${_water!.toStringAsFixed(0)} ml',
                            style: const TextStyle(color: ink),
                          ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final amount in WaterQuickPresets.valuesMl)
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: ink,
                                  side: const BorderSide(color: border),
                                  minimumSize: const Size(48, 44),
                                ),
                                onPressed: _isSaving
                                    ? null
                                    : () => _addDraftAmount(amount),
                                child: Text('+$amount ml'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _customAmountController,
                          enabled: !_isSaving,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: ink),
                          decoration: InputDecoration(
                            labelText: '追加量 (ml)',
                            labelStyle: const TextStyle(color: ink),
                            filled: true,
                            fillColor: const Color(0xfff0e8d1),
                            border: const OutlineInputBorder(),
                            errorText: _validationMessage,
                          ),
                          onChanged: (_) {
                            if (_validationMessage != null) {
                              setState(() => _validationMessage = null);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: ink,
                            foregroundColor: const Color(0xffe5dec6),
                            minimumSize: const Size(0, 44),
                          ),
                          onPressed: _isSaving ? null : _saveCustomAmount,
                          child: Text(_isSaving ? '保存中' : 'SAVE WATER'),
                        ),
                        TextButton(
                          onPressed: _isSaving
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Text(
                            'キャンセル',
                            style: TextStyle(color: ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.fieldSupply) {
      return _buildFieldSupply(context);
    }
    if (widget.baseCampDate != null) {
      return BaseCampHydrationUnit(
        water: _water,
        target: widget.waterTarget,
        controller: _customAmountController,
        saving: _isSaving,
        validationMessage: _validationMessage,
        onPreset: _addDraftAmount,
        onSave: _saveCustomAmount,
        onChanged: (_) {
          if (_validationMessage != null) {
            setState(() => _validationMessage = null);
          }
        },
        onCancel: () {
          GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
          Navigator.of(context).pop();
        },
      );
    }
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
        child: OperationCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.water_drop_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  SizedBox(width: AppSpacing.sm),
                  Text(
                    'QUICK WATER LOG',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
              AppSpacing.gapMD,
              ValueListenableBuilder<FoodSummary?>(
                valueListenable: foodSummaryNotifier,
                builder: (context, summary, _) => Text(
                  'CURRENT WATER  ${(summary?.hydrationMl ?? 0).toStringAsFixed(0)} ml',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              AppSpacing.gapMD,
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: WaterQuickPresets.valuesMl
                    .map(
                      (amount) => OutlinedButton(
                        onPressed: _isSaving
                            ? null
                            : () => _addDraftAmount(amount),
                        child: Text('+$amount ml'),
                      ).actionableFeedback(),
                    )
                    .toList(),
              ),
              AppSpacing.gapLG,
              OperationTextField(
                controller: _customAmountController,
                label: 'Amount (ml)',
                keyboardType: TextInputType.number,
                onChanged: (_) {
                  if (_validationMessage != null) {
                    setState(() => _validationMessage = null);
                  }
                },
              ),
              if (_validationMessage != null) ...[
                AppSpacing.gapXS,
                Text(
                  _validationMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              AppSpacing.gapMD,
              OperationButton(
                icon: Icons.save_outlined,
                text: 'Save Water',
                deferFeedback: true,
                onPressed: _isSaving ? null : _saveCustomAmount,
              ),
              TextButton(
                onPressed: _isSaving
                    ? null
                    : () {
                        GlobalTouchRipple.previewFeedback(
                          TouchFeedbackSound.cursor,
                        );
                        Navigator.of(context).pop();
                      },
                child: const Text('Cancel'),
              ).actionableFeedback(role: ActionableFeedbackRole.silent),
            ],
          ),
        ),
      ),
    );
  }
}

class _MorningButton extends StatelessWidget {
  const _MorningButton();

  @override
  Widget build(BuildContext context) {
    return _DashboardQuickAccessButton(
      icon: Icons.play_arrow,
      label: 'STATUS',
      onPressed: () => Navigator.pushNamed(context, AppRoutes.morning),
    );
  }
}

class _FoodButton extends StatelessWidget {
  const _FoodButton();

  @override
  Widget build(BuildContext context) {
    return _DashboardQuickAccessButton(
      icon: Icons.restaurant,
      label: 'FOOD',
      onPressed: () => Navigator.pushNamed(context, AppRoutes.food),
    );
  }
}

class _ActivityButton extends StatelessWidget {
  const _ActivityButton();

  @override
  Widget build(BuildContext context) {
    return _DashboardQuickAccessButton(
      icon: Icons.directions_walk_outlined,
      label: 'ACTIVITY',
      onPressed: () => Navigator.pushNamed(context, AppRoutes.activity),
    );
  }
}

class _TrainingButton extends StatelessWidget {
  const _TrainingButton();

  @override
  Widget build(BuildContext context) {
    return _DashboardQuickAccessButton(
      icon: Icons.fitness_center,
      label: 'TRAINING',
      onPressed: () => Navigator.pushNamed(context, AppRoutes.training),
    );
  }
}

class _CommandCenterButton extends StatelessWidget {
  const _CommandCenterButton();

  @override
  Widget build(BuildContext context) {
    return _DashboardQuickAccessButton(
      icon: Icons.flag,
      label: 'COMMAND CENTER',
      onPressed: () => Navigator.pushNamed(context, AppRoutes.commandCenter),
    );
  }
}

/// Dashboard navigation keeps the original full content width so the complete
/// action stack reads as one aligned Dashboard surface.
class _DashboardQuickAccessButton extends StatelessWidget {
  const _DashboardQuickAccessButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      key: ValueKey('dashboard-quick-access-button-$label'),
      width: double.infinity,
      height: 44,
      child: ActionableFeedbackRegion(
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  scheme.surfaceContainerHigh.withValues(alpha: .34),
                  AppColors.background.withValues(alpha: .52),
                  scheme.primary.withValues(alpha: .07),
                ],
              ),
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .18),
                  blurRadius: 7,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onPressed,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: scheme.primary),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Material used only while the Dashboard's fixed AppBar is covering scrolled
/// content. It lives in the production body stack, directly above the
/// scrolling Dashboard and ambient layers, so its backdrop samples the actual
/// content the fixed AppBar is covering. The normal unpinned AppBar continues
/// to use its existing theme.
class _DashboardPinnedTopBandGlass extends StatelessWidget {
  const _DashboardPinnedTopBandGlass();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ClipRect(
      key: const ValueKey('dashboard-pinned-top-band-glass'),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            // This layer is constrained by the production Stack to the
            // AppBar's existing sticky bounds. Keep the material translucent
            // enough for the blurred Dashboard/Ambient beneath to remain
            // perceptible; no shadow is used because it would visually extend
            // the fixed band beyond those original bounds.
            color: AppColors.background.withValues(alpha: .58),
            border: Border(
              bottom: BorderSide(
                color: AppColors.information.withValues(alpha: .10),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Isolated AppBar-title renderer for the O.R.L.O. neon sign.  It remains
/// idle while lit normally; timers exist only to schedule and play rare fault
/// events, so the Dashboard itself is never rebuilt for the effect.
class _DashboardNeonBrandMark extends StatefulWidget {
  const _DashboardNeonBrandMark();

  @override
  State<_DashboardNeonBrandMark> createState() =>
      _DashboardNeonBrandMarkState();
}

class _DashboardNeonBrandMarkState extends State<_DashboardNeonBrandMark>
    with WidgetsBindingObserver {
  final math.Random _random = math.Random();
  Timer? _nextFaultTimer;
  Timer? _phaseTimer;
  DashboardNeonFaultPhase _phase = DashboardNeonFaultPatterns.stable;
  bool _reducedMotion = false;
  bool _appActive = true;
  bool _tickerEnabled = true;
  var _dependenciesReady = false;

  bool get _motionAllowed => !_reducedMotion && _appActive && _tickerEnabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion =
        !PresentationCapabilities.decorationsOf(context) ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (_dependenciesReady &&
        _reducedMotion == reducedMotion &&
        _tickerEnabled == tickerEnabled) {
      return;
    }
    _dependenciesReady = true;
    _reducedMotion = reducedMotion;
    _tickerEnabled = tickerEnabled;
    _resetAndSchedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    _resetAndSchedule();
  }

  void _resetAndSchedule() {
    _nextFaultTimer?.cancel();
    _phaseTimer?.cancel();
    if (mounted && _phase != DashboardNeonFaultPatterns.stable) {
      setState(() => _phase = DashboardNeonFaultPatterns.stable);
    } else {
      _phase = DashboardNeonFaultPatterns.stable;
    }
    if (_motionAllowed) _scheduleNextFault();
  }

  void _scheduleNextFault() {
    _nextFaultTimer?.cancel();
    if (!mounted || !_motionAllowed) return;
    _nextFaultTimer = Timer(
      DashboardNeonFaultPatterns.intervalFor(_random),
      _startFault,
    );
  }

  void _startFault() {
    if (!mounted || !_motionAllowed) return;
    _playPhase(DashboardNeonFaultPatterns.choose(_random).phases, 1);
  }

  void _playPhase(List<DashboardNeonFaultPhase> plan, int index) {
    if (!mounted || !_motionAllowed) return;
    if (index >= plan.length) {
      setState(() => _phase = DashboardNeonFaultPatterns.stable);
      _scheduleNextFault();
      return;
    }
    setState(() => _phase = plan[index]);
    _phaseTimer = Timer(plan[index].duration, () {
      _playPhase(plan, index + 1);
    });
  }

  @override
  void dispose() {
    _nextFaultTimer?.cancel();
    _phaseTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glowColor = AppColors.information;
    final physicalFrameColor = Color.lerp(
      const Color(0xFF18262C),
      const Color(0xFF24414A),
      _phase.frameReflectionIntensity,
    )!;

    return RepaintBoundary(
      key: const ValueKey('dashboard-neon-brand-mark'),
      child: Semantics(
        label: 'O.R.L.O.',
        child: Container(
          key: const ValueKey('dashboard-neon-physical-sign'),
          height: DashboardNeonTubeGeometry.signHeight,
          width: DashboardNeonTubeGeometry.signWidth,
          padding: const EdgeInsets.symmetric(
            horizontal: DashboardNeonTubeGeometry.signHorizontalPadding,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFF07141B),
            borderRadius: BorderRadius.circular(
              DashboardNeonTubeGeometry.physicalFrameRadius,
            ),
            border: Border.all(color: physicalFrameColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: glowColor.withValues(
                  alpha: .035 * _phase.frameReflectionIntensity,
                ),
                blurRadius: 5,
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5),
                      gradient: RadialGradient(
                        center: const Alignment(.35, 0),
                        radius: 1.25,
                        colors: [
                          glowColor.withValues(
                            alpha: .045 * _phase.frameReflectionIntensity,
                          ),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    key: const ValueKey('dashboard-neon-perimeter-tube'),
                    painter: _DashboardNeonPerimeterPainter(
                      intensity: _phase.frameTubeIntensity,
                      outerGlowIntensity: _phase.outerGlowIntensity,
                    ),
                  ),
                ),
              ),
              const _DashboardNeonSignFasteners(),
              Center(
                child: Transform.translate(
                  offset: const Offset(
                    DashboardNeonTubeGeometry.lockupOffsetX,
                    0,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Transform.translate(
                        offset: const Offset(
                          DashboardNeonTubeGeometry.logoPaintOffsetX,
                          0,
                        ),
                        child: SizedBox(
                          key: const ValueKey('dashboard-brand-logo-slot'),
                          height: DashboardNeonTubeGeometry.logoSize,
                          width: DashboardNeonTubeGeometry.logoSize,
                          child: DashboardNeonLogo(
                            phase: _phase,
                            boundaryKey: const ValueKey(
                              'dashboard-neon-logo-alpha-boundary',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(
                        width: DashboardNeonTubeGeometry.logoWordmarkGap,
                      ),
                      _DashboardNeonTubeWordmark(
                        key: const ValueKey('dashboard-brand-wordmark'),
                        phase: _phase,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardAmbientManualTrigger extends StatelessWidget {
  const _DashboardAmbientManualTrigger({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      button: true,
      label: 'Run ambient wildlife',
      child: SizedBox(
        key: const ValueKey('dashboard-ambient-manual-trigger'),
        width: 44,
        height: 44,
        child: IconButton(
          tooltip: 'Run ambient wildlife',
          onPressed: onPressed,
          icon: Icon(Symbols.pets, color: const Color(0xC738BDF8), size: 20),
        ).actionableFeedback(),
      ),
    ),
  );
}

/// Fixed vector tubing for the brand wordmark.  ShareTechMono was audited but
/// rejected here because its filled glyphs do not read as a single bent tube.
class _DashboardNeonTubeWordmark extends StatelessWidget {
  const _DashboardNeonTubeWordmark({super.key, required this.phase});

  final DashboardNeonFaultPhase phase;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: DashboardNeonTubeGeometry.wordmarkWidth,
      height: DashboardNeonTubeGeometry.wordmarkHeight,
      child: CustomPaint(
        painter: _DashboardNeonTubeWordmarkPainter(phase: phase),
      ),
    ),
  );
}

/// The perimeter is a separate low-intensity neon tube, inset from the
/// physical frame so the sign retains visible mechanical depth when unlit.
class _DashboardNeonPerimeterPainter extends CustomPainter {
  const _DashboardNeonPerimeterPainter({
    required this.intensity,
    required this.outerGlowIntensity,
  });

  final double intensity;
  final double outerGlowIntensity;

  @override
  void paint(Canvas canvas, Size size) {
    final horizontalInset = DashboardNeonTubeGeometry.perimeterHorizontalInset;
    final verticalInset = DashboardNeonTubeGeometry.perimeterVerticalInset;
    final insetRect = Rect.fromLTWH(
      horizontalInset,
      verticalInset,
      size.width - (horizontalInset * 2),
      size.height - (verticalInset * 2),
    );
    final tube = RRect.fromRectAndRadius(
      insetRect,
      const Radius.circular(DashboardNeonTubeGeometry.perimeterRadius),
    );
    const cyan = AppColors.information;

    _stroke(
      canvas,
      tube,
      color: cyan.withValues(alpha: .12 * intensity * outerGlowIntensity),
      width: 4.5,
      blur: 3.5,
    );
    _stroke(
      canvas,
      tube,
      color: cyan.withValues(alpha: .35 * intensity),
      width: 2.1,
      blur: 1.3,
    );
    _stroke(
      canvas,
      tube,
      color: cyan.withValues(alpha: .62 * intensity),
      width: 1.2,
    );
    _stroke(
      canvas,
      tube,
      color: const Color(0xFFE2F9FF).withValues(alpha: .48 * intensity),
      width: .5,
    );
  }

  void _stroke(
    Canvas canvas,
    RRect tube, {
    required Color color,
    required double width,
    double? blur,
  }) {
    canvas.drawRRect(
      tube,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color
        ..isAntiAlias = true
        ..maskFilter = blur == null
            ? null
            : MaskFilter.blur(BlurStyle.normal, blur),
    );
  }

  @override
  bool shouldRepaint(_DashboardNeonPerimeterPainter oldDelegate) =>
      oldDelegate.intensity != intensity ||
      oldDelegate.outerGlowIntensity != outerGlowIntensity;
}

/// A cached, deliberately fixed vector alphabet for the single O.R.L.O.
/// sign.  The paths are invariant; fault phases only repaint light layers.
class _DashboardNeonTubeWordmarkPainter extends CustomPainter {
  const _DashboardNeonTubeWordmarkPainter({required this.phase});

  final DashboardNeonFaultPhase phase;

  static final _tubes = _buildTubes();
  static const _dots = DashboardNeonTubeGeometry.periodCenters;

  static List<Path> _buildTubes() => [
    _singleChamferO(1),
    Path()
      ..moveTo(22.2, 20)
      ..lineTo(22.2, 2),
    Path()
      ..moveTo(22.2, 2)
      ..lineTo(32.2, 2)
      ..lineTo(34.2, 4)
      ..lineTo(34.2, 13)
      ..lineTo(22.2, 13),
    Path()
      ..moveTo(29, 13)
      ..lineTo(33.2, 20),
    Path()
      ..moveTo(43, 2)
      ..lineTo(43, 20)
      ..lineTo(53, 20),
    _singleChamferO(61.8),
  ];

  static Path _singleChamferO(double left) => Path()
    ..moveTo(left, 2)
    ..lineTo(left + 10, 2)
    ..lineTo(left + 12, 4)
    ..lineTo(left + 12, 20)
    ..lineTo(left, 20)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    const cyan = AppColors.information;
    final hotCore = Color.lerp(cyan, const Color(0xFFE2F9FF), .86)!;

    _drawLayer(
      canvas,
      color: cyan.withValues(alpha: .16 * phase.outerGlowIntensity),
      strokeWidth: 6,
      blur: 6,
    );
    _drawLayer(
      canvas,
      color: cyan.withValues(alpha: .58 * phase.innerGlowIntensity),
      strokeWidth: 3.7,
      blur: 2.1,
    );
    _drawLayer(
      canvas,
      color: cyan.withValues(alpha: .9 * phase.coreIntensity),
      strokeWidth: DashboardNeonTubeGeometry.tubeWidth,
    );
    _drawLayer(
      canvas,
      color: hotCore.withValues(alpha: phase.coreIntensity),
      strokeWidth: DashboardNeonTubeGeometry.hotCoreWidth,
    );
  }

  void _drawLayer(
    Canvas canvas, {
    required Color color,
    required double strokeWidth,
    double? blur,
  }) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color
      ..isAntiAlias = true
      ..maskFilter = blur == null
          ? null
          : MaskFilter.blur(BlurStyle.normal, blur);
    for (final path in _tubes) {
      canvas.drawPath(path, paint);
    }
    for (final dot in _dots) {
      canvas.drawRect(
        Rect.fromCenter(
          center: dot,
          width: DashboardNeonTubeGeometry.periodRadius * 2,
          height: DashboardNeonTubeGeometry.periodRadius * 2,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashboardNeonTubeWordmarkPainter oldDelegate) =>
      oldDelegate.phase.coreIntensity != phase.coreIntensity ||
      oldDelegate.phase.innerGlowIntensity != phase.innerGlowIntensity ||
      oldDelegate.phase.outerGlowIntensity != phase.outerGlowIntensity;
}

/// Static mechanical anchors which remain visible when the neon loses power.
class _DashboardNeonSignFasteners extends StatelessWidget {
  const _DashboardNeonSignFasteners();

  @override
  Widget build(BuildContext context) {
    const positions = [
      Alignment.topLeft,
      Alignment.topRight,
      Alignment.bottomLeft,
      Alignment.bottomRight,
    ];
    return IgnorePointer(
      child: Stack(
        children: [
          for (final alignment in positions)
            Align(
              alignment: alignment,
              child: Container(
                width: 2,
                height: 2,
                margin: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  color: Color(0xFF3A4D55),
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
