import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/notifications/models/notification_configuration.dart';

/// The explicit application preference for motion. [system] follows the
/// platform, while [on] and [off] are explicit application overrides.
enum ReducedMotionPreference { system, on, off }

/// Selects an independently owned presentation layer while retaining the
/// application's single data, repository, and operation implementation.
///
/// [standard] is deliberately the backwards-compatible default so existing
/// installations do not acquire a new visual presentation unexpectedly.
enum AppPresentationTheme {
  standard,
  baseCamp,
  classic;

  bool get decorativeEffects => this != classic;
}

/// Developer-only Soldier image treatment. [original] preserves the released
/// assets byte-for-byte; other values select one deterministic nearest-neighbor
/// pixelation level for the owning motion profile.
enum SoldierPixelationLevel {
  original(1, 'PIXEL LV.0'),
  fine(6, 'PIXEL LV.1'),
  medium(8, 'PIXEL LV.2'),
  coarse(9, 'PIXEL LV.3'),
  extreme(11, 'PIXEL LV.4');

  const SoldierPixelationLevel(this.referenceBlockSize, this.controlLabel);

  /// Target block size in the shared Soldier viewport's logical pixels.
  /// Source dimensions never change this screen-space density.
  final int referenceBlockSize;
  final String controlLabel;
}

/// MID-REAR is the only user-adjustable Command Center Data Rain layer.
/// The exact 390px allocations are deliberately part of the preference
/// contract so backup/restore preserves the requested visual comparison.
enum CommandCenterMidRearDensity {
  low(12),
  medium(21),
  high(31);

  const CommandCenterMidRearDensity(this.streamsAt390);

  final int streamsAt390;
}

enum DeviceFeedbackChannel { command, exit, rejected, ambient }

/// Individual sound controls are deliberately separate from semantic
/// channels: PAGE FLIP, CURSOR, and ENTER remain COMMAND events while still
/// retaining their own user-adjustable multiplier.
enum DeviceFeedbackSound {
  water,
  accepted,
  rejected,
  exit,
  pageFlip,
  cursor,
  enter,
}

/// OR-APP-local presentation and feedback preferences.
///
/// The defaults intentionally multiply the released feedback levels by 1.0
/// and leave every existing visual effect enabled.
@immutable
class DeviceSettings {
  const DeviceSettings({
    this.masterVolume = 1,
    this.muted = false,
    this.commandVolume = 1,
    this.exitVolume = 1,
    this.rejectedVolume = 1,
    this.ambientVolume = 1,
    this.waterSoundVolume = 1,
    this.acceptedSoundVolume = 1,
    this.rejectedSoundVolume = 1,
    this.exitSoundVolume = 1,
    this.pageFlipSoundVolume = 1,
    this.cursorSoundVolume = 1,
    this.enterSoundVolume = 1,
    this.brightness = 1,
    this.rippleEnabled = true,
    this.ambientCircuitEnabled = true,
    this.ambientProcessingEnabled = true,
    this.commandCenterMidRearDensity = CommandCenterMidRearDensity.low,
    this.ambientKineticFieldEnabled = true,
    this.ambientWildlifeEnabled = true,
    this.reducedMotion = ReducedMotionPreference.system,
    this.notificationPrivacyMode = NotificationPrivacyMode.contentHidden,
    this.presentationTheme = AppPresentationTheme.standard,
    this.baseCampLcdNegative = false,
    SoldierPixelationLevel breathingPixelLevel =
        SoldierPixelationLevel.original,
    SoldierPixelationLevel regripPixelLevel = SoldierPixelationLevel.original,
    SoldierPixelationLevel? soldierPixelationLevel,
  }) : breathingPixelLevel = soldierPixelationLevel ?? breathingPixelLevel,
       regripPixelLevel = soldierPixelationLevel ?? regripPixelLevel;

  static const minimumBrightness = .35;

  final double masterVolume;
  final bool muted;
  final double commandVolume;
  final double exitVolume;
  final double rejectedVolume;
  final double ambientVolume;
  final double waterSoundVolume;
  final double acceptedSoundVolume;
  final double rejectedSoundVolume;
  final double exitSoundVolume;
  final double pageFlipSoundVolume;
  final double cursorSoundVolume;
  final double enterSoundVolume;
  final double brightness;
  final bool rippleEnabled;
  final bool ambientCircuitEnabled;
  final bool ambientProcessingEnabled;
  final CommandCenterMidRearDensity commandCenterMidRearDensity;
  final bool ambientKineticFieldEnabled;
  final bool ambientWildlifeEnabled;
  final ReducedMotionPreference reducedMotion;
  final NotificationPrivacyMode notificationPrivacyMode;
  final AppPresentationTheme presentationTheme;

  /// Local BASE CAMP terminal preference. It deliberately remains separate
  /// from the application presentation theme.
  final bool baseCampLcdNegative;

  /// Local developer visual setting. It does not affect formal records or the
  /// Soldier alignment/timing contracts.
  final SoldierPixelationLevel breathingPixelLevel;
  final SoldierPixelationLevel regripPixelLevel;

  /// Compatibility view for callers that still construct or inspect the V1.6
  /// shared setting. New rendering code must use the motion-specific fields.
  SoldierPixelationLevel get soldierPixelationLevel => breathingPixelLevel;

  double volumeMultiplierFor(DeviceFeedbackChannel channel) {
    if (muted) return 0;
    final roleVolume = switch (channel) {
      DeviceFeedbackChannel.ambient => ambientVolume,
      DeviceFeedbackChannel.command => commandVolume,
      DeviceFeedbackChannel.exit => exitVolume,
      DeviceFeedbackChannel.rejected => rejectedVolume,
    };
    return masterVolume * roleVolume;
  }

  double soundVolumeMultiplierFor(DeviceFeedbackSound sound) => switch (sound) {
    DeviceFeedbackSound.water => waterSoundVolume,
    DeviceFeedbackSound.accepted => acceptedSoundVolume,
    DeviceFeedbackSound.rejected => rejectedSoundVolume,
    DeviceFeedbackSound.exit => exitSoundVolume,
    DeviceFeedbackSound.pageFlip => pageFlipSoundVolume,
    DeviceFeedbackSound.cursor => cursorSoundVolume,
    DeviceFeedbackSound.enter => enterSoundVolume,
  };

  DeviceSettings copyWithSoundVolume(DeviceFeedbackSound sound, double value) =>
      switch (sound) {
        DeviceFeedbackSound.water => copyWith(waterSoundVolume: value),
        DeviceFeedbackSound.accepted => copyWith(acceptedSoundVolume: value),
        DeviceFeedbackSound.rejected => copyWith(rejectedSoundVolume: value),
        DeviceFeedbackSound.exit => copyWith(exitSoundVolume: value),
        DeviceFeedbackSound.pageFlip => copyWith(pageFlipSoundVolume: value),
        DeviceFeedbackSound.cursor => copyWith(cursorSoundVolume: value),
        DeviceFeedbackSound.enter => copyWith(enterSoundVolume: value),
      };

  /// Resolves the tri-state preference used by every OR-APP visual effect.
  bool resolvesReducedMotion(bool platformReducedMotion) =>
      switch (reducedMotion) {
        ReducedMotionPreference.system => platformReducedMotion,
        ReducedMotionPreference.on => true,
        ReducedMotionPreference.off => false,
      };

  DeviceSettings copyWith({
    double? masterVolume,
    bool? muted,
    double? commandVolume,
    double? exitVolume,
    double? rejectedVolume,
    double? ambientVolume,
    double? waterSoundVolume,
    double? acceptedSoundVolume,
    double? rejectedSoundVolume,
    double? exitSoundVolume,
    double? pageFlipSoundVolume,
    double? cursorSoundVolume,
    double? enterSoundVolume,
    double? brightness,
    bool? rippleEnabled,
    bool? ambientCircuitEnabled,
    bool? ambientProcessingEnabled,
    CommandCenterMidRearDensity? commandCenterMidRearDensity,
    bool? ambientKineticFieldEnabled,
    bool? ambientWildlifeEnabled,
    ReducedMotionPreference? reducedMotion,
    NotificationPrivacyMode? notificationPrivacyMode,
    AppPresentationTheme? presentationTheme,
    bool? baseCampLcdNegative,
    SoldierPixelationLevel? breathingPixelLevel,
    SoldierPixelationLevel? regripPixelLevel,
    SoldierPixelationLevel? soldierPixelationLevel,
  }) => DeviceSettings(
    masterVolume: masterVolume ?? this.masterVolume,
    muted: muted ?? this.muted,
    commandVolume: commandVolume ?? this.commandVolume,
    exitVolume: exitVolume ?? this.exitVolume,
    rejectedVolume: rejectedVolume ?? this.rejectedVolume,
    ambientVolume: ambientVolume ?? this.ambientVolume,
    waterSoundVolume: waterSoundVolume ?? this.waterSoundVolume,
    acceptedSoundVolume: acceptedSoundVolume ?? this.acceptedSoundVolume,
    rejectedSoundVolume: rejectedSoundVolume ?? this.rejectedSoundVolume,
    exitSoundVolume: exitSoundVolume ?? this.exitSoundVolume,
    pageFlipSoundVolume: pageFlipSoundVolume ?? this.pageFlipSoundVolume,
    cursorSoundVolume: cursorSoundVolume ?? this.cursorSoundVolume,
    enterSoundVolume: enterSoundVolume ?? this.enterSoundVolume,
    brightness: brightness ?? this.brightness,
    rippleEnabled: rippleEnabled ?? this.rippleEnabled,
    ambientCircuitEnabled: ambientCircuitEnabled ?? this.ambientCircuitEnabled,
    ambientProcessingEnabled:
        ambientProcessingEnabled ?? this.ambientProcessingEnabled,
    commandCenterMidRearDensity:
        commandCenterMidRearDensity ?? this.commandCenterMidRearDensity,
    ambientKineticFieldEnabled:
        ambientKineticFieldEnabled ?? this.ambientKineticFieldEnabled,
    ambientWildlifeEnabled:
        ambientWildlifeEnabled ?? this.ambientWildlifeEnabled,
    reducedMotion: reducedMotion ?? this.reducedMotion,
    notificationPrivacyMode:
        notificationPrivacyMode ?? this.notificationPrivacyMode,
    presentationTheme: presentationTheme ?? this.presentationTheme,
    baseCampLcdNegative: baseCampLcdNegative ?? this.baseCampLcdNegative,
    breathingPixelLevel:
        soldierPixelationLevel ??
        breathingPixelLevel ??
        this.breathingPixelLevel,
    regripPixelLevel:
        soldierPixelationLevel ?? regripPixelLevel ?? this.regripPixelLevel,
  ).normalized();

  DeviceSettings normalized() => DeviceSettings(
    masterVolume: _unit(masterVolume),
    muted: muted,
    commandVolume: _unit(commandVolume),
    exitVolume: _unit(exitVolume),
    rejectedVolume: _unit(rejectedVolume),
    ambientVolume: _unit(ambientVolume),
    waterSoundVolume: _unit(waterSoundVolume),
    acceptedSoundVolume: _unit(acceptedSoundVolume),
    rejectedSoundVolume: _unit(rejectedSoundVolume),
    exitSoundVolume: _unit(exitSoundVolume),
    pageFlipSoundVolume: _unit(pageFlipSoundVolume),
    cursorSoundVolume: _unit(cursorSoundVolume),
    enterSoundVolume: _unit(enterSoundVolume),
    brightness: _brightness(brightness),
    rippleEnabled: rippleEnabled,
    ambientCircuitEnabled: ambientCircuitEnabled,
    ambientProcessingEnabled: ambientProcessingEnabled,
    commandCenterMidRearDensity: commandCenterMidRearDensity,
    ambientKineticFieldEnabled: ambientKineticFieldEnabled,
    ambientWildlifeEnabled: ambientWildlifeEnabled,
    reducedMotion: reducedMotion,
    notificationPrivacyMode: notificationPrivacyMode,
    presentationTheme: presentationTheme,
    baseCampLcdNegative: baseCampLcdNegative,
    breathingPixelLevel: breathingPixelLevel,
    regripPixelLevel: regripPixelLevel,
  );

  Map<String, Object?> toJson() => {
    'masterVolume': masterVolume,
    'muted': muted,
    'commandVolume': commandVolume,
    'exitVolume': exitVolume,
    'rejectedVolume': rejectedVolume,
    'ambientVolume': ambientVolume,
    'waterSoundVolume': waterSoundVolume,
    'acceptedSoundVolume': acceptedSoundVolume,
    'rejectedSoundVolume': rejectedSoundVolume,
    'exitSoundVolume': exitSoundVolume,
    'pageFlipSoundVolume': pageFlipSoundVolume,
    'cursorSoundVolume': cursorSoundVolume,
    'enterSoundVolume': enterSoundVolume,
    'brightness': brightness,
    'rippleEnabled': rippleEnabled,
    'ambientCircuitEnabled': ambientCircuitEnabled,
    'ambientProcessingEnabled': ambientProcessingEnabled,
    'commandCenterMidRearDensity': commandCenterMidRearDensity.name,
    'ambientKineticFieldEnabled': ambientKineticFieldEnabled,
    'ambientWildlifeEnabled': ambientWildlifeEnabled,
    'reducedMotion': reducedMotion.name,
    'notificationPrivacyMode': notificationPrivacyMode.name,
    'presentationTheme': presentationTheme.name,
    'baseCampLcdNegative': baseCampLcdNegative,
    'breathingPixelLevel': breathingPixelLevel.name,
    'regripPixelLevel': regripPixelLevel.name,
  };

  factory DeviceSettings.fromJson(Object? raw) {
    if (raw is! Map) return const DeviceSettings();
    final json = Map<Object?, Object?>.from(raw);
    double number(String key, double fallback) {
      final value = json[key];
      return value is num ? value.toDouble() : fallback;
    }

    bool flag(String key, bool fallback) {
      final value = json[key];
      return value is bool ? value : fallback;
    }

    final reducedName = json['reducedMotion'];
    ReducedMotionPreference? reducedMotion;
    for (final candidate in ReducedMotionPreference.values) {
      if (candidate.name == reducedName) {
        reducedMotion = candidate;
        break;
      }
    }
    final privacyName = json['notificationPrivacyMode'];
    NotificationPrivacyMode? notificationPrivacyMode;
    for (final candidate in NotificationPrivacyMode.values) {
      if (candidate.name == privacyName) {
        notificationPrivacyMode = candidate;
        break;
      }
    }
    final presentationThemeName = json['presentationTheme'];
    AppPresentationTheme? presentationTheme;
    // `newTheme` was the V1 persisted identifier.  It maps to the single
    // canonical Base Camp presentation on read; new writes use `baseCamp`.
    if (presentationThemeName == 'newTheme') {
      presentationTheme = AppPresentationTheme.baseCamp;
    }
    for (final candidate in AppPresentationTheme.values) {
      if (candidate.name == presentationThemeName) {
        presentationTheme = candidate;
        break;
      }
    }
    final densityName = json['commandCenterMidRearDensity'];
    CommandCenterMidRearDensity? commandCenterMidRearDensity;
    for (final candidate in CommandCenterMidRearDensity.values) {
      if (candidate.name == densityName) {
        commandCenterMidRearDensity = candidate;
        break;
      }
    }
    SoldierPixelationLevel? pixelLevel(Object? raw) {
      final name = raw?.toString().trim().toLowerCase();
      for (final candidate in SoldierPixelationLevel.values) {
        if (candidate.name == name ||
            candidate.controlLabel.toLowerCase() == name) {
          return candidate;
        }
      }
      return switch (name) {
        'original' => SoldierPixelationLevel.original,
        'fine' => SoldierPixelationLevel.fine,
        'medium' => SoldierPixelationLevel.medium,
        'coarse' => SoldierPixelationLevel.coarse,
        _ => null,
      };
    }

    final legacyPixelLevel = pixelLevel(json['soldierPixelationLevel']);
    final breathingPixelLevel =
        pixelLevel(json['breathingPixelLevel']) ?? legacyPixelLevel;
    final regripPixelLevel =
        pixelLevel(json['regripPixelLevel']) ?? legacyPixelLevel;
    return DeviceSettings(
      masterVolume: number('masterVolume', 1),
      muted: flag('muted', false),
      commandVolume: number('commandVolume', 1),
      exitVolume: number('exitVolume', 1),
      rejectedVolume: number('rejectedVolume', 1),
      ambientVolume: number('ambientVolume', 1),
      waterSoundVolume: number('waterSoundVolume', 1),
      acceptedSoundVolume: number('acceptedSoundVolume', 1),
      rejectedSoundVolume: number('rejectedSoundVolume', 1),
      exitSoundVolume: number('exitSoundVolume', 1),
      pageFlipSoundVolume: number('pageFlipSoundVolume', 1),
      cursorSoundVolume: number('cursorSoundVolume', 1),
      enterSoundVolume: number('enterSoundVolume', 1),
      brightness: number('brightness', 1),
      rippleEnabled: flag('rippleEnabled', true),
      ambientCircuitEnabled: flag('ambientCircuitEnabled', true),
      ambientProcessingEnabled: flag('ambientProcessingEnabled', true),
      commandCenterMidRearDensity:
          commandCenterMidRearDensity ?? CommandCenterMidRearDensity.low,
      ambientKineticFieldEnabled: flag('ambientKineticFieldEnabled', true),
      ambientWildlifeEnabled: flag('ambientWildlifeEnabled', true),
      reducedMotion: reducedMotion ?? ReducedMotionPreference.system,
      notificationPrivacyMode:
          notificationPrivacyMode ?? NotificationPrivacyMode.contentHidden,
      presentationTheme: presentationTheme ?? AppPresentationTheme.standard,
      baseCampLcdNegative: flag('baseCampLcdNegative', false),
      breathingPixelLevel:
          breathingPixelLevel ?? SoldierPixelationLevel.original,
      regripPixelLevel: regripPixelLevel ?? SoldierPixelationLevel.original,
    ).normalized();
  }

  static double _unit(double value) =>
      value.isFinite ? value.clamp(0, 1).toDouble() : 1;
  static double _brightness(double value) =>
      value.isFinite ? value.clamp(minimumBrightness, 1).toDouble() : 1;
}

/// A small, local-only preference store.  It intentionally does not share
/// identity, health, schedule, or operation data stores.
class DeviceSettingsController extends ValueNotifier<DeviceSettings> {
  DeviceSettingsController({
    Future<SharedPreferences> Function()? preferencesLoader,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance,
       super(const DeviceSettings());

  static const storageKey = 'or_app_device_settings_v1';
  static final instance = DeviceSettingsController();

  final Future<SharedPreferences> Function() _preferencesLoader;
  bool _initialized = false;
  Future<void>? _initializing;
  Future<void> _writeQueue = Future.value();

  Future<void> initialize() {
    if (_initialized) return Future.value();
    return _initializing ??= _load();
  }

  Future<void> _load() async {
    try {
      final preferences = await _preferencesLoader();
      final encoded = preferences.getString(storageKey);
      if (encoded != null) value = DeviceSettings.fromJson(jsonDecode(encoded));
    } catch (_) {
      // Invalid or unavailable local preference storage must never block boot.
      value = const DeviceSettings();
    } finally {
      _initialized = true;
    }
  }

  void update(DeviceSettings next) {
    value = next.normalized();
    unawaited(_enqueuePersist(value));
  }

  Future<void> restore(Map<String, Object?> raw) async {
    value = DeviceSettings.fromJson(raw);
    await _enqueuePersist(value);
  }

  Map<String, Object?> snapshot() => value.toJson();

  Future<void> _enqueuePersist(DeviceSettings settings) {
    final write = _writeQueue.then((_) => _persist(settings));
    _writeQueue = write;
    return write;
  }

  Future<void> _persist(DeviceSettings settings) async {
    try {
      final preferences = await _preferencesLoader();
      await preferences.setString(storageKey, jsonEncode(settings.toJson()));
    } catch (_) {
      // Settings are convenience data; retain the live choice if persistence
      // is temporarily unavailable rather than failing the surrounding UI.
    }
  }

  @visibleForTesting
  void resetForTesting(DeviceSettings settings) {
    value = settings.normalized();
    _initialized = true;
  }
}
