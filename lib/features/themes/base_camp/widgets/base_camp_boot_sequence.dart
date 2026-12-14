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
      _update(widget.initialization.value);
    });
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
    _update(widget.initialization.value);
  }

  @override
  void didUpdateWidget(BaseCampBootSequenceGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialization == widget.initialization) return;
    oldWidget.initialization.removeListener(_onState);
    widget.initialization.addListener(_onState);
    FontReadinessService.instance.addListener(_onState);
    _update(widget.initialization.value);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      _foregroundTime.start();
    } else {
      _foregroundTime.stop();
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
      _scheduleMeasurement();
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
      widget.onPresentationReleased();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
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
        builder: (context, state, _) {
          if (state.mode == PersistenceMode.failed) {
            return const SizedBox.shrink();
          }
          return SizedBox.expand(
            key: _surface,
            child: BaseCampBootTerminal(
              frame: _frame,
              targets: _bounds,
              onSkip: () {
                SystemDiagnostics.instance.record(
                  'STARTUP',
                  'BASE_CAMP_BOOT_SKIPPED',
                  fields: {'visualElapsedMs': _elapsed.inMilliseconds},
                );
                _release(widget.initialization.value, skipped: true);
              },
            ),
          );
        },
      );
}
