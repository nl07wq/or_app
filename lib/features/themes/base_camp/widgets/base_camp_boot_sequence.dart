import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../../../core/services/font_readiness_service.dart';

import '../../../../core/services/system_diagnostics.dart';
import '../../../../core/state/app_initialization_state.dart';
import '../../../../core/widgets/boot_sequence.dart';
import 'base_camp_boot_console_v3.dart';

/// Initialization remains owned by StartupGate. This gate only holds the
/// BASE CAMP presentation while the canonical startup proceeds independently.
class BaseCampBootSequenceGate extends StatefulWidget {
  const BaseCampBootSequenceGate({
    super.key,
    required this.initialization,
    required this.dashboardContext,
    required this.onPresentationReleased,
    this.onEvent,
  });

  final ValueListenable<AppInitializationState> initialization;
  final BuildContext? Function() dashboardContext;
  final VoidCallback onPresentationReleased;
  final BootSequenceEventListener? onEvent;

  @override
  State<BaseCampBootSequenceGate> createState() =>
      _BaseCampBootSequenceGateState();
}

const _consoleEnd = 4000;
const _presentationEnd = 4700;
const _readyAcknowledgement = Duration(milliseconds: 300);

class _BaseCampBootSequenceGateState extends State<BaseCampBootSequenceGate>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  bool _releaseScheduled = false;
  bool _systemInitializedEmitted = false;
  bool _reducedMotion = false;
  bool _foreground = true;
  bool _tickerEnabled = true;
  Duration _elapsed = Duration.zero;
  Duration _offset = Duration.zero;
  Duration? _readyAt;
  Duration? _splitAt;
  Duration? _layoutReadyAt;
  Duration _splitWait = Duration.zero;
  final _foregroundTime = Stopwatch();
  final _surface = GlobalKey();
  final _targets = <String, Element>{};
  BaseCampBootTargets? _bounds;
  bool _measurementScheduled = false;
  bool _splitGeometryChecked = false;
  (Size, EdgeInsets, double)? _viewport;
  late final _pacing = _BootPacing();
  bool _pacingReported = false;
  InitializationStage? _lastStage;
  PersistenceMode? _lastMode;
  final _frame = ValueNotifier(const BaseCampBootFrame(0));
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (_foreground) _foregroundTime.start();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker((elapsed) {
      _elapsed = _offset + elapsed;
      final previous = _frame.value;
      _update(widget.initialization.value);
      _pacing.sample(
        SchedulerBinding.instance.currentSystemFrameTimeStamp,
        _frame.value,
        previous,
        initializationReady:
            widget.initialization.value.mode ==
            PersistenceMode.indexedDbReadWrite,
        dashboardLaidOut: _bounds != null,
      );
    });
    SchedulerBinding.instance.addTimingsCallback(_pacing.timings);
    _emit(BootSequenceEventType.bootStart);
    widget.initialization.addListener(_onState);
    FontReadinessService.instance.addListener(_onState);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SystemDiagnostics.instance.record(
        'STARTUP',
        'BASE_CAMP_BOOT_FIRST_FRAME',
        fields: {
          'stage': widget.initialization.value.currentStage.name,
          'mode': widget.initialization.value.mode.name,
          'visualBudgetMs': _presentationEnd,
        },
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaQuery.maybeOf(context);
    _reducedMotion =
        media?.disableAnimations == true || media?.accessibleNavigation == true;
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (!_tickerEnabled) _pacing.suspend();
    if (media != null) {
      final viewport = (media.size, media.padding, media.devicePixelRatio);
      if (_viewport != viewport) {
        _viewport = viewport;
        _splitGeometryChecked = false;
        // Keep a running split on the same clock. Refresh the render boxes
        // after the new viewport is laid out, before its next painted frame.
        _scheduleMeasurement();
      }
    }
    _update(widget.initialization.value);
  }

  @override
  void didUpdateWidget(BaseCampBootSequenceGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialization == widget.initialization) return;
    oldWidget.initialization.removeListener(_onState);
    widget.initialization.addListener(_onState);
    _update(widget.initialization.value);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      _foregroundTime.start();
    } else {
      _foregroundTime.stop();
      _pacing.suspend();
    }
    _update(widget.initialization.value);
  }

  void _onState() => _update(widget.initialization.value);

  void _emit(BootSequenceEventType type) => widget.onEvent?.call(
    BootSequenceEvent(type: type, occurredAt: DateTime.now()),
  );

  void _update(AppInitializationState state) {
    if (_releaseScheduled) return;
    final ready = state.mode == PersistenceMode.indexedDbReadWrite;
    if (!ready) _readyAt = null;
    if (ready && !_systemInitializedEmitted) {
      _systemInitializedEmitted = true;
      _emit(BootSequenceEventType.systemInitialized);
    }
    if (ready) _readyAt ??= _elapsed;
    if (_lastStage != state.currentStage || _lastMode != state.mode) {
      _lastStage = state.currentStage;
      _lastMode = state.mode;
      SystemDiagnostics.instance.record(
        'STARTUP',
        'BASE_CAMP_BOOT_STATE',
        fields: {
          'stage': state.currentStage.name,
          'mode': state.mode.name,
          'visualElapsedMs': _elapsed.inMilliseconds,
        },
      );
    }
    final elapsedMs = _elapsed.inMilliseconds;
    final readyHoldSatisfied =
        _readyAt != null && _elapsed - _readyAt! >= _readyAcknowledgement;
    if (!ready || _bounds == null) _splitAt = null;
    if (ready &&
        _bounds != null &&
        elapsedMs >= _consoleEnd &&
        readyHoldSatisfied &&
        _splitAt == null) {
      final normalSplit = const Duration(milliseconds: _consoleEnd);
      final acknowledged = _readyAt! + _readyAcknowledgement;
      _splitAt = [
        _layoutReadyAt!,
        acknowledged,
        normalSplit,
      ].reduce((a, b) => a > b ? a : b);
      _splitWait = _splitAt! - normalSplit;
      SystemDiagnostics.instance.record(
        'STARTUP',
        'BASE_CAMP_BOOT_SPLIT_STARTED',
        fields: {
          'visualElapsedMs': elapsedMs,
          'additionalWaitMs': _splitWait.inMilliseconds,
          ..._bounds!.diagnostics,
        },
      );
    }
    final splitAt = _splitAt;
    final visualMs = splitAt == null
        ? elapsedMs.clamp(0, _consoleEnd)
        : (_consoleEnd + (_elapsed - splitAt).inMilliseconds).clamp(
            _consoleEnd,
            _presentationEnd,
          );
    final newFrame = BaseCampBootFrame(
      visualMs,
      databaseReady:
          ready ||
          state.mode == PersistenceMode.initializing &&
              switch (state.currentStage) {
                InitializationStage.verifyingRepositories ||
                InitializationStage.restoringDailyState ||
                InitializationStage.complete => true,
                _ => false,
              },
      statusReady:
          ready ||
          state.mode == PersistenceMode.initializing &&
              switch (state.currentStage) {
                InitializationStage.migratingActivity ||
                InitializationStage.migratingFood ||
                InitializationStage.migratingTraining ||
                InitializationStage.migratingCustomTrainingExercises ||
                InitializationStage.migratingConfirmation ||
                InitializationStage.verifyingCustomTrainingExercises ||
                InitializationStage.verifyingRepositories ||
                InitializationStage.restoringDailyState ||
                InitializationStage.complete => true,
                _ => false,
              },
      systemReady: ready,
    );
    if (_frame.value != newFrame) _frame.value = newFrame;

    if (state.mode == PersistenceMode.maintenance ||
        state.mode == PersistenceMode.legacyReadOnly ||
        ready &&
            (_reducedMotion ||
                FontReadinessService.instance.state ==
                    FontReadinessState.failed ||
                visualMs == _presentationEnd)) {
      _release(state);
      return;
    }
    if (ready && !_reducedMotion && _foreground && _tickerEnabled) {
      if (_bounds == null || !_splitGeometryChecked && elapsedMs >= 3800) {
        _scheduleMeasurement();
      }
    }
    final running =
        state.mode != PersistenceMode.failed &&
        !_reducedMotion &&
        _foreground &&
        _tickerEnabled &&
        (elapsedMs < _consoleEnd ||
            ready && !readyHoldSatisfied ||
            splitAt != null);
    if (running && !_ticker.isActive) {
      _offset = _elapsed;
      _ticker.start();
    } else if (!running && _ticker.isActive) {
      _ticker.stop();
      _pacing.suspend();
    }
  }

  void _release(AppInitializationState state, {bool skipped = false}) {
    if (_releaseScheduled) return;
    _releaseScheduled = true;
    _ticker.stop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = widget.initialization.value;
      if (!skipped &&
          (current.mode == PersistenceMode.failed ||
              state.mode == PersistenceMode.indexedDbReadWrite &&
                  current.mode != PersistenceMode.indexedDbReadWrite)) {
        _releaseScheduled = false;
        _update(current);
        return;
      }
      if (!skipped && current.mode == PersistenceMode.indexedDbReadWrite) {
        _emit(BootSequenceEventType.bootComplete);
        final bounds = _bounds;
        if (_splitAt != null && bounds != null) {
          SystemDiagnostics.instance.record(
            'STARTUP',
            'BASE_CAMP_BOOT_HANDOFF',
            fields: {
              'visualElapsedMs': _elapsed.inMilliseconds,
              'visualBudgetMs': _presentationEnd,
              'additionalWaitMs': _splitWait.inMilliseconds,
              'foregroundWallMs': _foregroundTime.elapsedMilliseconds,
              ...bounds.diagnostics,
            },
          );
        }
      }
      _reportPacing(skipped ? 'skipped' : current.mode.name);
      widget.onPresentationReleased();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  void _reportPacing(String outcome) {
    if (_pacingReported || _pacing.isEmpty) return;
    _pacingReported = true;
    final diagnostics = SystemDiagnostics.instance;
    final events = diagnostics.sessions.lastOrNull?['events'];
    final preparation = <Map<String, Object?>>[];
    if (events is List) {
      for (final event in events.reversed) {
        if (event is! Map) continue;
        final name = event['event'];
        if (name == 'BASE_CAMP_BOOT_FIRST_FRAME') break;
        if (name is! String ||
            !(name.startsWith('FACILITY_OBJECT') ||
                name.startsWith('MAP_BACKGROUND_LOAD') ||
                name == 'DASHBOARD_DATA_LOAD_START' ||
                name == 'DASHBOARD_DATA_LOAD_COMPLETE')) {
          continue;
        }
        final fields = event['fields'];
        if (fields is! Map) continue;
        preparation.add({
          'event': name,
          for (final key in [
            'dartMainElapsedMs',
            'durationMs',
            'acquisitionMs',
            'decodeMs',
            'alphaMaskMs',
            'eventLoopYieldMs',
          ])
            if (fields[key] is num) key: fields[key],
        });
        if (preparation.length == 24) break;
      }
    }
    diagnostics.record(
      'STARTUP',
      'BASE_CAMP_BOOT_FRAME_PACING',
      fields: {
        'outcome': outcome,
        'visualBudgetMs': _presentationEnd,
        'foregroundWallMs': _foregroundTime.elapsedMilliseconds,
        'actualPresentationIntervalsAvailable': false,
        'preparationEvents': preparation.reversed.toList(growable: false),
        ..._pacing.summary(),
      },
    );
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_pacing.timings);
    _reportPacing(widget.initialization.value.mode.name);
    widget.initialization.removeListener(_onState);
    FontReadinessService.instance.removeListener(_onState);
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  static const _targetKeys = {
    'base-camp-dashboard-app-bar',
    'base-camp-tactical-terminal',
    'base-camp-home-map-region',
    'base-camp-home-map-viewport',
    'base-camp-soldier-display-window',
    'base-camp-terminal-safe-content',
  };

  void _scheduleMeasurement({bool requestFrame = true}) {
    if (_measurementScheduled) return;
    _measurementScheduled = true;
    if (requestFrame) SchedulerBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementScheduled = false;
      if (!mounted ||
          _releaseScheduled ||
          !_foreground ||
          !_tickerEnabled ||
          widget.initialization.value.mode !=
              PersistenceMode.indexedDbReadWrite) {
        return;
      }
      final root = widget.dashboardContext();
      final render = _surface.currentContext?.findRenderObject();
      if (root is! Element || render is! RenderBox || !render.hasSize) return;
      _targets.removeWhere((_, element) => !element.mounted);
      if (_targets.length < _targetKeys.length) {
        void visit(Element element) {
          final key = element.widget.key;
          if (key is ValueKey<String> && _targetKeys.contains(key.value)) {
            _targets[key.value] = element;
          }
          if (_targets.length < _targetKeys.length) {
            element.visitChildElements(visit);
          }
        }

        root.visitChildElements(visit);
      }
      Rect? bounds(String key) {
        final box = _targets[key]?.findRenderObject();
        if (box is! RenderBox ||
            !box.attached ||
            !box.hasSize ||
            box.size.isEmpty) {
          return null;
        }
        final global = MatrixUtils.transformRect(
          box.getTransformTo(null),
          Offset.zero & box.size,
        );
        return Rect.fromPoints(
          render.globalToLocal(global.topLeft),
          render.globalToLocal(global.bottomRight),
        );
      }

      final appBar = bounds('base-camp-dashboard-app-bar');
      final terminal = bounds('base-camp-tactical-terminal');
      final map = bounds('base-camp-home-map-region');
      final mapViewport = bounds('base-camp-home-map-viewport');
      final soldier = bounds('base-camp-soldier-display-window');
      final terminalContent = bounds('base-camp-terminal-safe-content');
      if (appBar == null ||
          terminal == null ||
          map == null ||
          mapViewport == null ||
          soldier == null ||
          terminalContent == null) {
        if (_bounds != null) {
          setState(() => _bounds = null);
          _layoutReadyAt = null;
          _update(widget.initialization.value);
        }
        if (!_ticker.isActive) _scheduleMeasurement(requestFrame: false);
        return;
      }
      final targets = BaseCampBootTargets(
        appBar: appBar,
        terminal: terminal,
        map: map,
        mapViewport: mapViewport,
        soldier: soldier,
        terminalContent: terminalContent,
      );
      if (_elapsed.inMilliseconds >= 3800) _splitGeometryChecked = true;
      if (targets != _bounds) {
        if (_bounds == null) {
          _layoutReadyAt = _elapsed;
          SystemDiagnostics.instance.record(
            'STARTUP',
            'BASE_CAMP_BOOT_DASHBOARD_LAID_OUT',
            fields: {
              'visualElapsedMs': _elapsed.inMilliseconds,
              ...targets.diagnostics,
            },
          );
        }
        setState(() => _bounds = targets);
        // A completed console can wait without a ticker for layout.
        if (!_ticker.isActive && _elapsed.inMilliseconds >= _consoleEnd) {
          _update(widget.initialization.value);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<AppInitializationState>(
        valueListenable: widget.initialization,
        builder: (context, state, child) => state.mode == PersistenceMode.failed
            ? const SizedBox.shrink()
            : child!,
        child: SizedBox.expand(
          key: _surface,
          child: BaseCampBootTerminal(
            frame: _frame,
            targets: _bounds,
            onSkip: _skip,
          ),
        ),
      );

  void _skip() {
    SystemDiagnostics.instance.record(
      'STARTUP',
      'BASE_CAMP_BOOT_SKIPPED',
      fields: {'visualElapsedMs': _elapsed.inMilliseconds},
    );
    _release(widget.initialization.value, skipped: true);
  }
}

/// Scheduler timestamps are native frame-clock samples, not display-present
/// acknowledgements. Timing batches can arrive after the gate has closed.
class _BootPacing {
  static const _maxSamples = 1400;
  final _samples = <int, _BootPacingSample>{};
  int? _previousUs;
  int _suspensions = 0;

  bool get isEmpty => _samples.isEmpty;

  void suspend() {
    if (_previousUs != null) _suspensions++;
    _previousUs = null;
  }

  void sample(
    Duration stamp,
    BaseCampBootFrame frame,
    BaseCampBootFrame previous, {
    required bool initializationReady,
    required bool dashboardLaidOut,
  }) {
    final now = stamp.inMicroseconds;
    final before = _previousUs;
    _previousUs = now;
    if (_samples.length >= _maxSamples) return;
    final elapsed = frame.elapsedMs;
    final phase = switch (elapsed) {
      < 210 => 'darkHold',
      < 490 => 'powerOn',
      < 665 => 'lineHold',
      < 1085 => 'raster',
      < 1295 => 'stabilization',
      < 3000 => 'typing',
      < 3475 => 'typingAndLink',
      < 3600 => 'link',
      < 4000 => 'ready',
      4000 when !initializationReady || !dashboardLaidOut => 'readinessWait',
      < 4100 => 'split',
      < 4300 => 'splitAndReveal',
      < 4550 => 'reveal',
      _ => 'handoffHold',
    };
    _samples[now] = _BootPacingSample(
      phase: phase,
      elapsedMs: elapsed,
      intervalUs: before == null ? null : now - before,
      artworkChanged: frame.changesArtworkFrom(previous),
      expectedCharacters: frame.expectedCharacterCount,
      visibleCharacters: frame.visibleCharacterCount,
      initializationReady: initializationReady,
      dashboardLaidOut: dashboardLaidOut,
    );
  }

  void timings(List<FrameTiming> timings) {
    for (final timing in timings) {
      final scheduledAt = timing.timestampInMicroseconds(FramePhase.vsyncStart);
      final sample = _samples[scheduledAt];
      if (sample == null) continue;
      sample.buildUs = timing.buildDuration.inMicroseconds;
      sample.rasterUs = timing.rasterDuration.inMicroseconds;
    }
  }

  Map<String, Object?> summary() {
    final phases = <String, List<_BootPacingSample>>{};
    for (final sample in _samples.values) {
      (phases[sample.phase] ??= []).add(sample);
    }
    return {
      'intervalSource': 'schedulerSystemFrameTimestamp',
      'visibilityScope': 'foregroundOnly',
      'flutterTimingMatch': 'exactVsyncStart',
      'assetActivityCorrelation': 'sharedDiagnosticsDartMainClock',
      'frameTimingBatchMayBeIncomplete': true,
      'foregroundTickerSamples': _samples.length,
      'callbackToDisplayTimingAvailable': false,
      'suspensions': _suspensions,
      'samplesCapped': _samples.length == _maxSamples,
      'phases': {
        for (final entry in phases.entries)
          entry.key: _phaseSummary(entry.value),
      },
    };
  }

  Map<String, Object?> _phaseSummary(List<_BootPacingSample> phase) {
    var lateRun = 0;
    var longestLateRun = 0;
    var longestLateMotionRun = 0;
    var lateMotionRun = 0;
    var maxVisibleDelta = 0;
    var maxExpectedDelta = 0;
    var previous = phase.first;
    final lateFrames = <Map<String, Object?>>[];
    for (final sample in phase) {
      final interval = sample.intervalUs ?? 0;
      final late = interval > 33300;
      lateRun = late ? lateRun + 1 : 0;
      lateMotionRun = late && sample.artworkChanged ? lateMotionRun + 1 : 0;
      longestLateRun = math.max(longestLateRun, lateRun);
      longestLateMotionRun = math.max(longestLateMotionRun, lateMotionRun);
      final delta = sample.visibleCharacters - previous.visibleCharacters;
      final expectedDelta =
          sample.expectedCharacters - previous.expectedCharacters;
      maxVisibleDelta = math.max(maxVisibleDelta, delta);
      maxExpectedDelta = math.max(maxExpectedDelta, expectedDelta);
      if (interval >= 50000 && lateFrames.length < 8) {
        lateFrames.add({
          'elapsedMs': sample.elapsedMs,
          'callbackIntervalMs': interval / 1000,
          'buildMs': sample.buildUs == null ? null : sample.buildUs! / 1000,
          'rasterMs': sample.rasterUs == null ? null : sample.rasterUs! / 1000,
          'expectedCharacters': sample.expectedCharacters,
          'visibleCharacters': sample.visibleCharacters,
          'expectedDelta': expectedDelta,
          'visibleDelta': delta,
          'artworkChanged': sample.artworkChanged,
          'initializationReady': sample.initializationReady,
          'dashboardLaidOut': sample.dashboardLaidOut,
        });
      }
      previous = sample;
    }
    return {
      'firstElapsedMs': phase.first.elapsedMs,
      'lastElapsedMs': phase.last.elapsedMs,
      'artworkChanges': phase.where((sample) => sample.artworkChanged).length,
      'dashboardLaidOutSamples': phase
          .where((sample) => sample.dashboardLaidOut)
          .length,
      'expectedCharacters': phase.last.expectedCharacters,
      'visibleCharacters': phase.last.visibleCharacters,
      'maxExpectedDelta': maxExpectedDelta,
      'maxVisibleDelta': maxVisibleDelta,
      'longestConsecutiveAbove33Ms': longestLateRun,
      'longestConsecutiveMotionAbove33Ms': longestLateMotionRun,
      'callbackIntervalMs': _distribution(
        phase.map((sample) => sample.intervalUs),
      ),
      'buildMs': _distribution(phase.map((sample) => sample.buildUs)),
      'rasterMs': _distribution(phase.map((sample) => sample.rasterUs)),
      'lateFrameExamples': lateFrames,
    };
  }

  Map<String, Object?> _distribution(Iterable<int?> values) {
    final sorted = values.whereType<int>().toList()..sort();
    final count = sorted.length;
    if (count == 0) return {'count': count};
    double percentile(double fraction) =>
        sorted[(count * fraction).ceil() - 1] / 1000;
    return {
      'count': count,
      'median': count.isOdd
          ? sorted[count ~/ 2] / 1000
          : (sorted[count ~/ 2 - 1] + sorted[count ~/ 2]) / 2000,
      'p90': percentile(.9),
      'p95': percentile(.95),
      'p99': percentile(.99),
      'max': sorted.last / 1000,
      for (final limit in [33300, 50000, 100000, 200000])
        'above${limit / 1000}Ms': sorted.where((value) => value > limit).length,
    };
  }
}

class _BootPacingSample {
  _BootPacingSample({
    required this.phase,
    required this.elapsedMs,
    required this.intervalUs,
    required this.artworkChanged,
    required this.expectedCharacters,
    required this.visibleCharacters,
    required this.initializationReady,
    required this.dashboardLaidOut,
  });

  final String phase;
  final int elapsedMs;
  final int? intervalUs;
  final bool artworkChanged;
  final int expectedCharacters, visibleCharacters;
  final bool initializationReady, dashboardLaidOut;
  int? buildUs, rasterUs;
}
