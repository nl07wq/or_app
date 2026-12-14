import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../../core/services/system_diagnostics.dart';
import '../../../../core/state/app_initialization_state.dart';
import '../../../../core/widgets/boot_sequence.dart';
import 'base_camp_boot_terminal.dart';

/// Initialization remains owned by StartupGate. This gate only holds the
/// BASE CAMP presentation while the canonical startup proceeds independently.
class BaseCampBootSequenceGate extends StatefulWidget {
  const BaseCampBootSequenceGate({
    super.key,
    required this.initialization,
    required this.fallbackBuilder,
    required this.onPresentationReleased,
    this.onEvent,
  });

  final ValueListenable<AppInitializationState> initialization;
  final Widget Function(AppInitializationState state) fallbackBuilder;
  final VoidCallback onPresentationReleased;
  final BootSequenceEventListener? onEvent;

  @override
  State<BaseCampBootSequenceGate> createState() =>
      _BaseCampBootSequenceGateState();
}

const _presentationEnd = Duration(milliseconds: 4000);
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
  InitializationStage? _lastStage;
  PersistenceMode? _lastMode;
  final _frame = ValueNotifier(const BaseCampBootFrame(0));
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker((elapsed) {
      _elapsed = _offset + elapsed;
      _update(widget.initialization.value);
    });
    _emit(BootSequenceEventType.bootStart);
    widget.initialization.addListener(_onState);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SystemDiagnostics.instance.record(
        'STARTUP',
        'BASE_CAMP_BOOT_FIRST_FRAME',
        fields: {
          'stage': widget.initialization.value.currentStage.name,
          'mode': widget.initialization.value.mode.name,
          'visualBudgetMs': _presentationEnd.inMilliseconds,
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
    _update(widget.initialization.value);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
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
    final newFrame = BaseCampBootFrame(
      _reducedMotion ? 4000 : _elapsed.inMilliseconds.clamp(0, 4000),
      databaseReady:
          ready ||
          switch (state.currentStage) {
            InitializationStage.verifyingRepositories ||
            InitializationStage.restoringDailyState ||
            InitializationStage.complete => true,
            _ => false,
          },
      statusReady:
          ready ||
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

    final lateReadyHold =
        _readyAt != null && _elapsed - _readyAt! < _readyAcknowledgement;
    if (state.mode == PersistenceMode.maintenance ||
        state.mode == PersistenceMode.legacyReadOnly ||
        ready &&
            (_reducedMotion ||
                _elapsed >= _presentationEnd && !lateReadyHold)) {
      _release(state);
      return;
    }
    final running =
        state.mode != PersistenceMode.failed &&
        !_reducedMotion &&
        _foreground &&
        _tickerEnabled &&
        (_elapsed < _presentationEnd || ready && lateReadyHold);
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
      }
      widget.onPresentationReleased();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    widget.initialization.removeListener(_onState);
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<AppInitializationState>(
        valueListenable: widget.initialization,
        builder: (context, state, _) {
          if (state.mode == PersistenceMode.failed) {
            return widget.fallbackBuilder(state);
          }
          return BaseCampBootTerminal(
            frame: _frame,
            onSkip: () {
              SystemDiagnostics.instance.record(
                'STARTUP',
                'BASE_CAMP_BOOT_SKIPPED',
                fields: {'visualElapsedMs': _elapsed.inMilliseconds},
              );
              _release(widget.initialization.value, skipped: true);
            },
          );
        },
      );
}
