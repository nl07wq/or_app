import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/core/services/font_readiness_service.dart';
import 'package:or_app/core/services/startup_initialization_service.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/core/widgets/ambient_page_scaffold.dart';
import 'package:or_app/core/widgets/boot_sequence.dart';
import 'package:or_app/core/widgets/presentation_capabilities.dart';
import 'package:or_app/core/widgets/startup_gate.dart';
import 'package:or_app/features/activity/activity_page.dart';
import 'package:or_app/features/activity/widgets/activity_ambient_kinetic_field.dart';
import 'package:or_app/features/body_history/pages/data_center_history_page.dart';
import 'package:or_app/features/command_center/widgets/command_center_hud_sign.dart';
import 'package:or_app/features/command_center/pages/command_center_page.dart';
import 'package:or_app/features/command_center/widgets/command_center_ambient_processing.dart';
import 'package:or_app/features/food/food_page.dart';
import 'package:or_app/features/food/widgets/food_ambient_comparison.dart';
import 'package:or_app/features/morning/morning_page.dart';
import 'package:or_app/features/morning/widgets/status_radial_spectrum_ambient.dart';
import 'package:or_app/core/widgets/holographic_ambient_background.dart';
import 'package:or_app/features/schedule/pages/calendar_page.dart';
import 'package:or_app/features/system/pages/animations_sandbox_page.dart';
import 'package:or_app/features/system/pages/device_settings_page.dart';
import 'package:or_app/features/training/training_page.dart';
import 'package:or_app/features/training/widgets/training_ambient_comparison.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import '../../repositories/indexed_db/fake_indexed_db_database.dart';

void main() {
  test(
    'CLASSIC and released identifiers keep their settings round trip',
    () async {
      SharedPreferences.setMockInitialValues({});
      final device = DeviceSettingsController();
      await device.initialize();
      expect(device.value.presentationTheme, AppPresentationTheme.standard);
      for (final mode in AppPresentationTheme.values) {
        await device.restore(
          device.value.copyWith(presentationTheme: mode).toJson(),
        );
        final restarted = DeviceSettingsController();
        await restarted.initialize();
        expect(restarted.value.presentationTheme, mode);
        expect(restarted.snapshot()['presentationTheme'], mode.name);
        expect(mode.decorativeEffects, mode != AppPresentationTheme.classic);
      }
    },
  );

  testWidgets('retained route disposes ambient on repeat mode changes', (
    tester,
  ) async {
    final effects = ValueNotifier(true);
    var constructed = 0;
    var presses = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<bool>(
          valueListenable: effects,
          builder: (context, enabled, child) => PresentationCapabilities(
            decorativeEffects: enabled,
            child: AmbientPageScaffold(
              appBar: AppBar(title: const Text('Route')),
              ambient: (_) {
                constructed++;
                return const ActivityAmbientBackground();
              },
              body: child!,
            ),
          ),
          child: Center(
            child: TextButton(
              onPressed: () => presses++,
              child: const Text('SAVE'),
            ),
          ),
        ),
      ),
    );
    for (var cycle = 0; cycle < 3; cycle++) {
      effects.value = false;
      await tester.pump();
      expect(find.byType(ActivityAmbientBackground), findsNothing);
      final before = constructed;
      await tester.pump(const Duration(seconds: 2));
      expect(constructed, before);
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();
      effects.value = true;
      await tester.pump();
      expect(find.byType(ActivityAmbientBackground), findsOneWidget);
    }
    expect(presses, 3);
    await tester.pumpWidget(const SizedBox.shrink());
    effects.dispose();
  });

  for (final size in const [
    Size(320, 680),
    Size(375, 667),
    Size(390, 844),
    Size(430, 900),
    Size(844, 390),
  ]) {
    testWidgets('CLASSIC route surfaces at ${size.width} × ${size.height}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      AppRepositoryRegistry.install(
        AppRepositoryContainer.indexedDb(FakeIndexedDbDatabase()),
      );
      addTearDown(AppRepositoryRegistry.resetForTesting);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final route in const <Widget>[
        ActivityPage(),
        MorningPage(),
        TrainingPage(),
        DataCenterHistoryPage(),
        FoodPage(),
        CommandCenterPage(),
        CalendarPage(),
        DeviceSettingsPage(),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(route.runtimeType),
            home: PresentationCapabilities(
              decorativeEffects: false,
              staticAppBar: true,
              child: route,
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(Scaffold), findsWidgets);
        expect(find.byType(CommandCenterHudSign), findsNothing);
        final appBar = tester.widget<AppBar>(find.byType(AppBar));
        expect(appBar.centerTitle, isTrue);
        final title = tester.widget<Text>(
          find
              .descendant(
                of: find.byType(AppBar),
                matching: find.byWidgetPredicate(
                  (widget) => widget is Text && widget.data != '◀',
                ),
              )
              .first,
        );
        expect(title.style?.color, Colors.white);
        expect(title.style?.fontSize, 20);
        expect(find.byType(ActivityAmbientBackground), findsNothing);
        expect(find.byType(StatusAmbientBackground), findsNothing);
        expect(find.byType(TrainingAmbientComparison), findsNothing);
        expect(find.byType(HolographicAmbientBackground), findsNothing);
        expect(find.byType(FoodAmbientComparison), findsNothing);
        expect(find.byType(CommandCenterAmbientProcessing), findsNothing);
        expect(
          find.byKey(const ValueKey('history-ambient-dataVault')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }

  testWidgets(
    'CLASSIC sandbox keeps tools while suppressing ambient playback',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PresentationCapabilities(
            decorativeEffects: false,
            child: AnimationsSandboxPage(),
          ),
        ),
      );
      expect(find.text('ANIMATIONS SANDBOX'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Dashboard AMBIENT preview is disabled in CLASSIC.'),
        360,
      );
      expect(
        find.byKey(const ValueKey('dashboard-preview-play')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('ambient-wildlife-v2-section')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('startup without BOOT still waits for initialization', (
    tester,
  ) async {
    final controller = AppInitializationController();
    final service = StartupInitializationService(controller: controller);
    await FontReadinessService.instance.ensureReady();
    await tester.pumpWidget(
      MaterialApp(
        home: StartupGate(
          service: service,
          showBootSequence: false,
          child: const Text('MAIN UI'),
        ),
      ),
    );
    expect(
      find.byKey(const ValueKey('startup-initializing-view')),
      findsOneWidget,
    );
    expect(find.byType(BootSequenceGate), findsNothing);
    expect(find.text('MAIN UI'), findsNothing);
    controller.markReady();
    await tester.pump();
    expect(find.text('MAIN UI'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
