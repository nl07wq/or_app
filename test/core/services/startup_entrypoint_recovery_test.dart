import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'first Flutter frame is not gated by notification profile initialization',
    () {
      final source = File('lib/main.dart').readAsStringSync();
      final runApp = source.indexOf('runApp(');
      final notificationStart = source.indexOf(
        'unawaited(_initializeNotificationProfile(diagnostic));',
      );

      expect(runApp, greaterThanOrEqualTo(0));
      expect(notificationStart, greaterThan(runApp));
      expect(
        source.indexOf(
          'await NotificationProfileController.instance.initialize();',
        ),
        greaterThan(runApp),
      );
      expect(source, contains('NOTIFICATION_PROFILE_INITIALIZATION_FAILED'));
      expect(
        source,
        contains('startBackgroundRecovery()'),
        reason: 'configured profiles must reconcile after repository startup',
      );
      expect(
        source.indexOf(
          'final initialization = initializationService.initialize();',
        ),
        lessThan(
          source.indexOf('DeviceSettingsController.instance.initialize,'),
        ),
        reason: 'database and device settings startup must overlap',
      );
      expect(
        source,
        contains('initializationService: initializationService'),
        reason: 'the prestarted single-flight service must own StartupGate',
      );
    },
  );

  test('release-matched main bundle starts without normal recovery delay', () {
    final source = File('web/index.html').readAsStringSync();
    final startFlutter = source.indexOf('const startFlutter = function ()');
    final preload = source.indexOf("mainPreload.rel = 'preload'");
    final versionedMain = source.indexOf(
      "mainPreload.href = 'main.dart.js?or_app_release=__OR_APP_RELEASE__'",
    );
    final bootstrap = source.indexOf(
      "bootstrap.src = 'flutter_bootstrap.js?or_app_release=__OR_APP_RELEASE__'",
    );

    expect(startFlutter, greaterThanOrEqualTo(0));
    expect(preload, lessThan(source.indexOf('src="assets/food_input/')));
    expect(versionedMain, greaterThan(preload));
    expect(bootstrap, greaterThan(versionedMain));
    expect(source, contains("mainPreload.as = 'script'"));
    expect(source, contains("mainPreload.fetchPriority = 'high'"));
    expect(source, contains('mainPreloadRequestedMs'));
    expect(source, contains('mainPreloadLoadedMs'));
    expect(source, contains('bootstrapPreloadRequestedMs'));
    expect(
      source,
      contains('if (!legacyFlutterControllerAtStart) preloadEntrypoints()'),
    );
    expect(source, isNot(contains('href="https://www.gstatic.com"')));
    expect(source, contains("startFlutter();"));
    expect(
      source,
      contains("window.__orAppStartupRecovery.finally(startFlutter)"),
    );
    expect(source, contains("'background_cleanup'"));
    expect(source, contains("'legacy_controller_gate'"));
    expect(source, contains('legacyFlutterControllerAtStart'));
    expect(source, contains("module.rel = 'modulepreload'"));
    expect(source, contains("wasm.type = 'application/wasm'"));
    expect(source, contains("wasm.crossOrigin = 'anonymous'"));
    expect(source, contains("wasm.href = variant + 'canvaskit.wasm'"));
    expect(source, isNot(contains("wasm.crossOrigin = 'use-credentials'")));
  });

  test('startup host has no additional pre-Flutter presentation', () {
    final source = File('web/index.html').readAsStringSync();

    expect(source, isNot(contains('id="or-app-preflutter"')));
    expect(source, isNot(contains('PRE-FLIGHT SYSTEM')));
    expect(source, isNot(contains('preFlutterHostCreatedMs')));
    expect(source, contains('firstContentfulPaintMs'));
    expect(source, isNot(contains('setTimeout')));
  });

  test('pre-Dart evidence is bounded and survives an interrupted launch', () {
    final source = File('web/index.html').readAsStringSync();

    expect(source, contains('or_app.pre_dart_evidence.v1'));
    expect(source, contains('records.slice(-5)'));
    expect(source, contains("status: 'document_started'"));
    expect(source, contains("window.__orAppMarkPreDart = function"));
    expect(source, contains("'bootstrap_requested'"));
    expect(source, contains("'bootstrap_loaded'"));
    expect(source, contains("'main_preload_loaded'"));
    expect(source, contains("'main_preload_failed'"));
  });

  test('custom Flutter bootstrap separates evaluation and engine timing', () {
    final source = File('web/flutter_bootstrap.js').readAsStringSync();

    expect(source, contains('onEntrypointLoaded'));
    expect(source, contains('entrypointLoadedMs'));
    expect(source, contains('engineInitializeStartMs'));
    expect(source, contains('engineInitializeCompleteMs'));
    expect(source, contains('engineResourceTimingsJson'));
    expect(source, contains('food_input_bridge'));
    expect(source, contains("config: {"));
    expect(source, contains("canvasKitBaseUrl: 'canvaskit/'"));
    expect(
      source,
      contains("source: entry.name.startsWith(location.origin + '/')"),
    );
    expect(source, contains('fetchWaitMs'));
    expect(source, contains('downloadMs'));
    expect(source, contains('runAppStartMs'));
    expect(source, contains('runAppCompleteMs'));
    expect(source, contains("new CustomEvent('or-app-run-app-complete')"));
    expect(source, isNot(contains('or-app-preflutter')));
    expect(source, contains('await engineInitializer.initializeEngine()'));
    expect(source, contains('await appRunner.runApp()'));
  });

  test(
    'web release supplies the existing CanvasKit Roboto fallback locally',
    () {
      final deploy = File('.github/workflows/deploy.yml').readAsStringSync();
      final bootstrap = File('web/flutter_bootstrap.js').readAsStringSync();
      const asset = 'startup-fonts/roboto-v32-35b02ca2.woff2';

      expect(File('web/assets/$asset').readAsBytesSync().take(4), [
        119,
        79,
        70,
        50,
      ]);
      expect(
        File('web/assets/startup-fonts/Roboto-LICENSE.txt').existsSync(),
        isTrue,
      );
      expect(deploy, contains(asset));
      expect(
        deploy,
        contains("b'roboto/v32/KFOmCnqEu92Fr1Me4GZLCzYlKw.woff2'"),
      );
      expect(
        deploy,
        contains("'family': 'Roboto', 'fonts': [{'asset': font_asset}]"),
      );
      expect(deploy, contains('hashlib.sha256'));
      expect(bootstrap, contains('FontManifest'));
      expect(bootstrap, contains('roboto-v32-35b02ca2'));
      expect(bootstrap, isNot(contains('fontFallbackBaseUrl')));
    },
  );

  test('web release skips only unused rounded and sharp icon faces', () {
    final deploy = File('.github/workflows/deploy.yml').readAsStringSync();
    expect(
      deploy,
      contains("'MaterialSymbolsRounded', 'MaterialSymbolsSharp'"),
    );
    expect(deploy, isNot(contains("'MaterialSymbolsOutlined'")));
    expect(
      deploy,
      contains(
        "family['family'].startswith('packages/material_symbols_icons/')",
      ),
    );
    expect(deploy, contains("encode('ascii') not in engine"));
  });

  test('completed runApp timing refreshes the existing diagnostic session', () {
    final mainSource = File('lib/main.dart').readAsStringSync();
    final diagnostics = File(
      'lib/core/services/system_diagnostics_web.dart',
    ).readAsStringSync();

    expect(mainSource, contains('..installStartupTimingHandlers()'));
    expect(diagnostics, contains("on['or-app-run-app-complete']"));
    expect(diagnostics, contains('BROWSER_STARTUP_TIMING_COMPLETE'));
    expect(diagnostics, contains("'runAppCompleteMs'"));
    expect(diagnostics, contains("'firstContentfulPaintMs'"));
  });
}
