import 'package:flutter/widgets.dart';

import '../../core/services/device_settings_controller.dart';
import '../../core/services/system_diagnostics.dart';

/// Records route readiness separately from decorative component milestones.
class DashboardStartupTrace with WidgetsBindingObserver {
  DashboardStartupTrace({
    required this.renderer,
    required this.dataSources,
    required this.isVisibleRoute,
    this.onInteractive,
  }) {
    WidgetsBinding.instance.addObserver(this);
  }

  final String renderer;
  final Set<String> dataSources;
  final bool Function() isVisibleRoute;
  final VoidCallback? onInteractive;
  final Set<String> _readySources = {};
  AppPresentationTheme? _presentation;
  bool _frameRecorded = false;
  bool _dataRecorded = false;
  bool _interactiveRecorded = false;
  bool _queued = false;
  bool _disposed = false;
  bool _navigationReady = false;
  String _reason = 'dashboard_entry';

  void rendered(AppPresentationTheme presentation) {
    if (_presentation != presentation) {
      if (_presentation != null) _reason = 'presentation_switch';
      _presentation = presentation;
      _frameRecorded = _dataRecorded = _interactiveRecorded = false;
      _record('DASHBOARD_GENERATION_START');
    }
    _scheduleFrame();
  }

  void dataReady(String source) {
    if (_readySources.add(source)) _scheduleFrame();
  }

  void navigationReady() {
    _navigationReady = true;
    _scheduleFrame();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _scheduleFrame();
  }

  void _scheduleFrame() {
    if (_disposed || _queued || _interactiveRecorded) return;
    _queued = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _queued = false;
      if (_disposed || _presentation == null) return;
      final dataReady = _readySources.containsAll(dataSources);
      if (dataReady && !_dataRecorded) {
        _dataRecorded = true;
        _record('DASHBOARD_DATA_READY');
      }
      if (binding.lifecycleState != AppLifecycleState.resumed ||
          !isVisibleRoute()) {
        return;
      }
      if (!_frameRecorded) {
        _frameRecorded = true;
        _record(
          'DASHBOARD_FIRST_FRAME',
          measurement: 'foreground_flutter_frame',
        );
      }
      if (_dataRecorded && _navigationReady && !_interactiveRecorded) {
        _interactiveRecorded = true;
        _record('INTERACTIVE_READY', measurement: 'foreground_flutter_frame');
        onInteractive?.call();
      }
    });
    binding.ensureVisualUpdate();
  }

  void _record(String event, {String? measurement}) {
    SystemDiagnostics.instance.record(
      'DASHBOARD',
      event,
      fields: {
        'presentation': _presentation!.name,
        'effectivePresentation': _presentation!.name,
        'renderer': renderer,
        'reason': _reason,
        'measurement': ?measurement,
      },
    );
  }

  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
  }
}
