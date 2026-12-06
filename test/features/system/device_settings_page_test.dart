import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/core/services/touch_ripple_audio.dart';
import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/core/widgets/operation_card.dart';
import 'package:or_app/features/system/pages/device_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('CLASSIC selector switches across all three persisted modes', (
    tester,
  ) async {
    final controller = DeviceSettingsController();
    await controller.initialize();
    await tester.pumpWidget(
      MaterialApp(home: DeviceSettingsPage(controller: controller)),
    );
    final selector = find.byKey(
      const ValueKey('device-settings-presentation-theme'),
    );
    await tester.scrollUntilVisible(selector, 200);
    await tester.ensureVisible(selector);
    for (final (label, mode) in [
      ('CLASSIC', AppPresentationTheme.classic),
      ('STANDARD', AppPresentationTheme.standard),
      ('BASE CAMP', AppPresentationTheme.baseCamp),
      ('CLASSIC', AppPresentationTheme.classic),
      ('BASE CAMP', AppPresentationTheme.baseCamp),
    ]) {
      await tester.tap(
        find.descendant(of: selector, matching: find.text(label)),
      );
      await tester.pumpAndSettle();
      expect(controller.value.presentationTheme, mode);
    }
    await controller.restore(controller.snapshot());
    final restarted = DeviceSettingsController();
    await restarted.initialize();
    expect(restarted.value.presentationTheme, AppPresentationTheme.baseCamp);
  });

  for (final width in [320.0, 375.0, 390.0, 430.0]) {
    testWidgets('settings are usable at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = DeviceSettingsController();
      await controller.initialize();
      await tester.pumpWidget(
        MaterialApp(home: DeviceSettingsPage(controller: controller)),
      );
      final master = find.byKey(
        const ValueKey('device-settings-master se-slider'),
      );
      expect(tester.getSize(master).width, greaterThan(150));
      await tester.drag(master, const Offset(-40, 0));
      await tester.pump();
      expect(controller.value.masterVolume, lessThan(1));
      final reduced = find.byKey(
        const ValueKey('device-settings-reduced-motion'),
      );
      await tester.scrollUntilVisible(reduced, 200);
      await tester.ensureVisible(reduced);
      await tester.pumpAndSettle();
      await tester.tap(reduced);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ON').last);
      await tester.pumpAndSettle();
      expect(controller.value.reducedMotion, ReducedMotionPreference.on);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('presentation theme selection updates the persisted controller', (
    tester,
  ) async {
    final controller = DeviceSettingsController();
    await controller.initialize();
    await tester.pumpWidget(
      MaterialApp(home: DeviceSettingsPage(controller: controller)),
    );

    final selector = find.byKey(
      const ValueKey('device-settings-presentation-theme'),
    );
    await tester.scrollUntilVisible(selector, 200);
    await tester.tap(find.text('BASE CAMP').last);
    await tester.pump();

    expect(controller.value.presentationTheme, AppPresentationTheme.baseCamp);
  });

  testWidgets('muted previews are silent and sliders preview only at release', (
    tester,
  ) async {
    final original = DeviceSettingsController.instance.value;
    addTearDown(
      () => DeviceSettingsController.instance.resetForTesting(original),
    );
    DeviceSettingsController.instance.resetForTesting(const DeviceSettings());
    final audio = _RecordingAudio();
    await tester.pumpWidget(
      MaterialApp(
        home: GlobalTouchRipple(
          audio: audio,
          child: const DeviceSettingsPage(),
        ),
      ),
    );
    final slider = find.byKey(const ValueKey('device-settings-command-slider'));
    final gesture = await tester.startGesture(tester.getCenter(slider));
    await gesture.moveBy(const Offset(-20, 0));
    await tester.pump();
    expect(audio.played, isEmpty);
    await gesture.up();
    await tester.pump();
    expect(audio.played, [TouchFeedbackSound.success]);
    audio.played.clear();
    DeviceSettingsController.instance.update(
      DeviceSettingsController.instance.value.copyWith(muted: true),
    );
    await tester.pump();
    await tester.drag(slider, const Offset(-30, 0));
    await tester.pump(const Duration(milliseconds: 150));
    expect(audio.played, isEmpty);
  });

  testWidgets('REJECTED slider previews failure once at release', (
    tester,
  ) async {
    final original = DeviceSettingsController.instance.value;
    addTearDown(
      () => DeviceSettingsController.instance.resetForTesting(original),
    );
    DeviceSettingsController.instance.resetForTesting(const DeviceSettings());
    final audio = _RecordingAudio();
    await tester.pumpWidget(
      MaterialApp(
        home: GlobalTouchRipple(
          audio: audio,
          child: const DeviceSettingsPage(),
        ),
      ),
    );

    final slider = find.byKey(
      const ValueKey('device-settings-rejected-slider'),
    );
    final gesture = await tester.startGesture(tester.getCenter(slider));
    await gesture.moveBy(const Offset(-20, 0));
    await tester.pump();
    expect(audio.played, isEmpty);
    await gesture.up();
    await tester.pump();

    expect(audio.played, [TouchFeedbackSound.failure]);
  });

  testWidgets('sound inventory exposes every active semantic sound', (
    tester,
  ) async {
    final controller = DeviceSettingsController();
    await controller.initialize();
    await tester.pumpWidget(
      MaterialApp(home: DeviceSettingsPage(controller: controller)),
    );
    for (final entry in touchFeedbackSoundInventory) {
      final preview = find.byKey(ValueKey('audio-preview-${entry.sound.name}'));
      await tester.scrollUntilVisible(preview, 200);
      expect(preview, findsOneWidget);
      expect(find.text(entry.semanticName), findsWidgets);
      expect(
        find.textContaining('${entry.volumeCategory}  •  '),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('audio-volume-${entry.sound.name}')),
        findsNothing,
      );
    }
    for (final label in [
      'COMMAND',
      'EXIT',
      'REJECTED',
      'AMBIENT',
      'PAGE FLIP',
      'CURSOR',
      'ENTER',
    ]) {
      expect(
        find.byKey(ValueKey('device-settings-${label.toLowerCase()}-slider')),
        findsOneWidget,
      );
    }
  });

  testWidgets('upper PAGE FLIP, CURSOR, and ENTER sliders own their sounds', (
    tester,
  ) async {
    final original = DeviceSettingsController.instance.value;
    addTearDown(
      () => DeviceSettingsController.instance.resetForTesting(original),
    );
    DeviceSettingsController.instance.resetForTesting(const DeviceSettings());
    final audio = _RecordingAudio();
    await tester.pumpWidget(
      MaterialApp(
        home: GlobalTouchRipple(
          audio: audio,
          child: const DeviceSettingsPage(),
        ),
      ),
    );

    for (final (label, sound) in [
      ('PAGE FLIP', TouchFeedbackSound.pageFlip),
      ('CURSOR', TouchFeedbackSound.cursor),
      ('ENTER', TouchFeedbackSound.enter),
    ]) {
      final slider = find.byKey(
        ValueKey('device-settings-${label.toLowerCase()}-slider'),
      );
      await tester.scrollUntilVisible(slider, 200);
      final control = tester.widget<Slider>(slider);
      control.onChanged!(.6);
      await tester.pump();
      expect(audio.played, isEmpty);
      control.onChangeEnd!(.6);
      await tester.pump();
      expect(audio.played, [sound]);
      audio.played.clear();
    }
    expect(DeviceSettingsController.instance.value.pageFlipSoundVolume, .6);
    expect(DeviceSettingsController.instance.value.cursorSoundVolume, .6);
    expect(DeviceSettingsController.instance.value.enterSoundVolume, .6);
  });

  testWidgets('sound inventory stays inside the AUDIO settings card', (
    tester,
  ) async {
    final controller = DeviceSettingsController();
    await controller.initialize();
    await tester.pumpWidget(
      MaterialApp(home: DeviceSettingsPage(controller: controller)),
    );
    final inventory = find.text('SOUND INVENTORY');
    await tester.scrollUntilVisible(inventory, 200);
    final audioCard = find.ancestor(
      of: inventory,
      matching: find.byType(OperationCard),
    );
    expect(audioCard, findsOneWidget);
    expect(
      find.descendant(of: audioCard, matching: find.byType(Slider)),
      findsNWidgets(8),
    );
    expect(
      find.descendant(of: audioCard, matching: find.text('AMBIENT')),
      findsOneWidget,
    );
  });

  testWidgets('audio diagnostics exposes the isolated AudioBuffer route', (
    tester,
  ) async {
    TouchRippleAudioDiagnostics.enabledForTesting = true;
    addTearDown(() {
      TouchRippleAudioDiagnostics.enabledForTesting = null;
      TouchRippleAudioDiagnostics.clear();
    });
    final controller = DeviceSettingsController();
    await controller.initialize();
    await tester.pumpWidget(
      MaterialApp(home: DeviceSettingsPage(controller: controller)),
    );

    final audioBuffer = find.byKey(
      const ValueKey('audio-diagnostic-rejected-audio-buffer'),
    );
    await tester.scrollUntilVisible(audioBuffer, 300);
    expect(audioBuffer, findsOneWidget);
    expect(
      find.byKey(const ValueKey('audio-diagnostic-rejected-web-audio')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('audio-diagnostic-command-audio-buffer')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('audio-diagnostic-rejected-direct-html')),
      findsOneWidget,
    );
  });

  testWidgets('settings controls remain input-silent while applying changes', (
    tester,
  ) async {
    final controller = DeviceSettingsController();
    await controller.initialize();
    final audio = _RecordingAudio();
    await tester.pumpWidget(
      MaterialApp(
        home: GlobalTouchRipple(
          audio: audio,
          child: DeviceSettingsPage(controller: controller),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('device-settings-mute')));
    await tester.pump();

    expect(controller.value.muted, isTrue);
    expect(audio.played, isEmpty);
    expect(find.text('MASTER SE'), findsOneWidget);
  });

  testWidgets('ripple preference hides only the passive visual effect', (
    tester,
  ) async {
    final original = DeviceSettingsController.instance.value;
    DeviceSettingsController.instance.resetForTesting(
      original.copyWith(rippleEnabled: false),
    );
    final audio = _RecordingAudio();
    var ripples = 0;
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: GlobalTouchRipple(
            audio: audio,
            onRippleEventCreated: (_) => ripples++,
            child: const SizedBox.expand(),
          ),
        ),
      );

      await tester.tapAt(const Offset(20, 20));
      await tester.pump(const Duration(milliseconds: 40));

      expect(ripples, 0);
      expect(audio.played, [TouchFeedbackSound.water]);
    } finally {
      DeviceSettingsController.instance.resetForTesting(original);
    }
  });

  testWidgets(
    'ambient system preferences apply independently and immediately',
    (tester) async {
      final controller = DeviceSettingsController();
      await controller.initialize();
      await tester.pumpWidget(
        MaterialApp(home: DeviceSettingsPage(controller: controller)),
      );

      final circuit = find.byKey(
        const ValueKey('device-settings-ambient-circuit'),
      );
      final processing = find.byKey(
        const ValueKey('device-settings-ambient-processing'),
      );
      await tester.scrollUntilVisible(circuit, 300);
      await tester.ensureVisible(circuit);
      await tester.pumpAndSettle();

      await tester.tap(circuit);
      await tester.pump();
      expect(controller.value.ambientCircuitEnabled, isFalse);
      expect(controller.value.ambientProcessingEnabled, isTrue);

      await tester.tap(processing);
      await tester.pump();
      expect(controller.value.ambientCircuitEnabled, isFalse);
      expect(controller.value.ambientProcessingEnabled, isFalse);

      await tester.tap(circuit);
      await tester.pump();
      expect(controller.value.ambientCircuitEnabled, isTrue);
      expect(controller.value.ambientProcessingEnabled, isFalse);

      await tester.tap(processing);
      await tester.pump();
      expect(controller.value.ambientCircuitEnabled, isTrue);
      expect(controller.value.ambientProcessingEnabled, isTrue);
    },
  );

  testWidgets('MID-REAR density changes immediately through Device Settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = DeviceSettingsController();
    await controller.initialize();
    await tester.pumpWidget(
      MaterialApp(home: DeviceSettingsPage(controller: controller)),
    );

    final density = find.byKey(
      const ValueKey('device-settings-mid-rear-density'),
    );
    await tester.scrollUntilVisible(density, 300);
    await tester.pumpAndSettle();
    await tester.tap(density);
    await tester.pumpAndSettle();
    await tester.tap(find.text('HIGH — 31').last);
    await tester.pumpAndSettle();
    expect(
      controller.value.commandCenterMidRearDensity,
      CommandCenterMidRearDensity.high,
    );
  });

  for (final width in [320.0, 390.0, 900.0]) {
    testWidgets('ambient peer controls use the responsive layout at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = DeviceSettingsController();
      await controller.initialize();
      await tester.pumpWidget(
        MaterialApp(home: DeviceSettingsPage(controller: controller)),
      );
      final circuit = find.byKey(
        const ValueKey('device-settings-ambient-circuit'),
      );
      final processing = find.byKey(
        const ValueKey('device-settings-ambient-processing'),
      );
      await tester.scrollUntilVisible(circuit, 300);
      await tester.ensureVisible(circuit);
      await tester.ensureVisible(processing);
      await tester.pumpAndSettle();

      final circuitRect = tester.getRect(circuit);
      final processingRect = tester.getRect(processing);
      if (width >= 620) {
        expect(processingRect.left, greaterThan(circuitRect.left));
        expect(processingRect.top, closeTo(circuitRect.top, 1));
      } else {
        expect(processingRect.top, greaterThan(circuitRect.top));
      }
      expect(tester.takeException(), isNull);
    });
  }
}

class _RecordingAudio implements TouchRippleAudio {
  final played = <TouchFeedbackSound>[];

  @override
  void dispose() {}

  @override
  void playFromUserGesture(TouchFeedbackSound sound) => played.add(sound);

  @override
  void prepare() {}
}
