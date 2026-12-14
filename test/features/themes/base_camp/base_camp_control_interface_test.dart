import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/features/themes/base_camp/base_camp_retro_theme.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_access_key.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_hydration_unit.dart';

void main() {
  setUpAll(() async {
    final loader = FontLoader(baseCampPixelFontFamily)
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/PressStart2P-Regular.ttf').readAsBytesSync(),
          ),
        ),
      );
    await loader.load();
  });

  testWidgets('hydration fits both LCD palettes and a short viewport', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final capture = GlobalKey();
    final amount = ValueNotifier<double?>(1250);
    addTearDown(amount.dispose);
    final settings = DeviceSettingsController.instance;
    final original = settings.value;
    addTearDown(() => settings.resetForTesting(original));
    settings.resetForTesting(original.copyWith(baseCampLcdNegative: false));
    final frames = Platform.environment['OR_APP_HYDRATION_FRAMES'];
    final presets = <int>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xff11150f),
          body: Align(
            alignment: Alignment.bottomCenter,
            child: RepaintBoundary(
              key: capture,
              child: ValueListenableBuilder(
                valueListenable: amount,
                builder: (context, value, _) => BaseCampHydrationUnit(
                  water: value,
                  target: 2900,
                  controller: controller,
                  saving: false,
                  validationMessage: null,
                  onPreset: presets.add,
                  onSave: () {},
                  onCancel: () {},
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

    for (final ms in [0, 100, 200, 300, 400]) {
      if (ms > 0) await tester.pump(const Duration(milliseconds: 100));
      await _capture(tester, capture, frames, 'hydration-light-$ms');
    }
    for (final preset in [50, 100, 250, 500, 750, 1000]) {
      final key = find.widgetWithText(OutlinedButton, '+$preset');
      expect(tester.getSize(key).height, greaterThanOrEqualTo(44));
      await tester.tap(key);
    }
    expect(presets, [50, 100, 250, 500, 750, 1000]);

    settings.resetForTesting(original.copyWith(baseCampLcdNegative: true));
    await tester.pump();
    await _capture(tester, capture, frames, 'hydration-dark-400');
    amount.value = 6500;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    amount.value = 7000;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _capture(tester, capture, frames, 'hydration-dark-over-target');
    await tester.binding.setSurfaceSize(const Size(320, 360));
    await tester.pump();
    await tester.ensureVisible(find.text('CANCEL'));
    await tester.pumpAndSettle();
    expect(find.text('CANCEL').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('physical key moves its face while its hit area stays put', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 100,
              child: BaseCampAccessKey(
                label: 'COMMAND CENTER',
                onPressed: () => calls++,
              ),
            ),
          ),
        ),
      ),
    );
    final button = find.widgetWithText(TextButton, 'COMMAND CENTER');
    final face = find.descendant(
      of: button,
      matching: find.byType(AnimatedContainer),
    );
    final bounds = tester.getRect(button);
    expect(bounds.height, greaterThanOrEqualTo(44));
    final gesture = await tester.startGesture(bounds.center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<AnimatedContainer>(face).transform!.storage[13], 2);
    expect(tester.getRect(button), bounds);
    await gesture.up();
    expect(calls, 1);
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedContainer>(face).transform!.storage[13], 0);
  });
}

Future<void> _capture(
  WidgetTester tester,
  GlobalKey key,
  String? folder,
  String name,
) async {
  if (folder == null) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    try {
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      final file = File('$folder/$name.png')
        ..parent.createSync(recursive: true);
      file.writeAsBytesSync(png.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}
