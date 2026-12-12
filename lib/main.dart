import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/services/active_session_heartbeat.dart';
import 'core/services/device_settings_controller.dart';
import 'core/services/font_readiness_service.dart';
import 'core/services/navigation_diagnostic_binding.dart';
import 'core/services/startup_diagnostic.dart';
import 'core/services/startup_initialization_service.dart';
import 'core/services/system_diagnostics.dart';
import 'features/notifications/services/notification_profile_controller.dart';

Future<void> main() async {
  NavigationDiagnosticWidgetsFlutterBinding();
  final systemDiagnostics = SystemDiagnostics.instance;
  systemDiagnostics
    ..beginSession()
    ..installGlobalErrorHandlers()
    ..installNavigationBoundaryHandlers()
    ..installStartupTimingHandlers()
    ..recordBrowserStartupTiming()
    ..record('APPLICATION', 'DART_MAIN_ENTER');
  _installFlutterErrorDiagnostics(systemDiagnostics);
  _injectMalformedNavigationMessageForVerification(systemDiagnostics);
  // Device preferences and canonical IndexedDB verification are independent.
  // Starting both before the first await removes their former serial wait,
  // while StartupGate still owns the exact same readiness and failure UI.
  final initializationService = StartupInitializationService();
  final initialization = initializationService.initialize();
  final fontReadiness = FontReadinessService.instance.ensureReady();
  await systemDiagnostics.traceStage<void>(
    'device_settings_initialization',
    DeviceSettingsController.instance.initialize,
  );
  systemDiagnostics.resolvePresentation(
    DeviceSettingsController.instance.value.presentationTheme.name,
  );
  final diagnostic = StartupDiagnostic.instance;
  diagnostic.beginRun();
  diagnostic.record(
    'DART',
    'DART_MAIN_ENTER',
    fields: {'bootSessionClaim': diagnostic.bootSessionClaim()},
  );
  final activeSession = ActiveSessionHeartbeat.instance;
  final session = activeSession.classifyAtStartup();
  diagnostic.record(
    'DART',
    'ACTIVE_SESSION_HEARTBEAT_CLASSIFIED',
    fields: {
      'classification': session.classification.name,
      'heartbeatPresent': session.heartbeatPresent,
      'heartbeatAgeMs': session.heartbeatAgeMs,
      'sessionTimeoutMs': ActiveSessionHeartbeat.sessionTimeout.inMilliseconds,
    },
  );
  activeSession.start();
  diagnostic.record('DART', 'RUN_APP_REQUESTED');

  runApp(OperationRebootApp(initializationService: initializationService));
  // Both services are single-flight. OperationRebootApp observes the same
  // instances, so these references only make their intentional overlap clear.
  unawaited(initialization);
  unawaited(fontReadiness);
  unawaited(_initializeNotificationProfile(diagnostic));
}

const _uriEvidenceInjectionEnabled = bool.fromEnvironment(
  'OR_APP_URI_EVIDENCE_INJECTION',
);

void _injectMalformedNavigationMessageForVerification(
  SystemDiagnostics diagnostics,
) {
  if (!_uriEvidenceInjectionEnabled) return;
  scheduleMicrotask(() {
    diagnostics.record(
      'NAVIGATION',
      'URI_EVIDENCE_INJECTION_START',
      fields: const <String, Object?>{'buildTimeOptIn': true},
    );
    // This deliberately bypasses Uri construction in SystemNavigator and
    // reaches the same flutter/navigation engine handler as production route
    // reports. It is excluded from normal builds by the compile-time flag.
    unawaited(
      SystemChannels.navigation.invokeMethod<void>(
        'routeInformationUpdated',
        <String, Object?>{
          'uri': 'http://or-app.invalid:bad/path?probe=%25#uri-evidence-v2',
          'state': const <String, Object?>{'orAppUriEvidenceInjection': true},
          'replace': true,
        },
      ),
    );
  });
}

void _installFlutterErrorDiagnostics(SystemDiagnostics diagnostics) {
  final previousFlutterHandler = FlutterError.onError;
  FlutterError.onError = (details) {
    diagnostics.record(
      'FLUTTER',
      'FLUTTER_ERROR',
      fields: <String, Object?>{
        'exceptionType': details.exception.runtimeType.toString(),
        'exception': _boundedDiagnosticText(details.exceptionAsString(), 2000),
        if (details.library != null) 'library': details.library,
        if (details.context != null) 'context': details.context.toString(),
      },
    );
    if (previousFlutterHandler != null) {
      previousFlutterHandler(details);
    } else {
      FlutterError.presentError(details);
    }
  };
  final previousPlatformHandler = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    diagnostics.record(
      'DART',
      'UNHANDLED_ASYNC_ERROR',
      fields: <String, Object?>{
        'errorType': error.runtimeType.toString(),
        'error': _boundedDiagnosticText(error.toString(), 2000),
        'stack': _boundedDiagnosticText(stackTrace.toString(), 6000),
      },
    );
    return previousPlatformHandler?.call(error, stackTrace) ?? false;
  };
}

String _boundedDiagnosticText(String value, int limit) => value.length <= limit
    ? value
    : '${value.substring(0, limit)}\n...[TRUNCATED]';

/// Notifications are an optional post-startup integration.  They must never
/// prevent Flutter from rendering its first frame when browser storage is
/// unavailable or a previous PWA session left it in a transient failure state.
Future<void> _initializeNotificationProfile(
  StartupDiagnostic diagnostic,
) async {
  try {
    await NotificationProfileController.instance.initialize();
    unawaited(NotificationProfileController.instance.startBackgroundRecovery());
    diagnostic.record('DART', 'NOTIFICATION_PROFILE_INITIALIZED');
  } catch (error) {
    diagnostic.record(
      'DART',
      'NOTIFICATION_PROFILE_INITIALIZATION_FAILED',
      fields: {'errorType': error.runtimeType.toString()},
    );
  }
}
