import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_boot_sequence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final bytes = File(
      'assets/fonts/PressStart2P-Regular.ttf',
    ).readAsBytesSync();
    await (FontLoader(
      'PressStart2P',
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  testWidgets('renders all approval timestamps and checks INV independence', (
    tester,
  ) async {
    final output = Platform.environment['OR_APP_BOOT_SCREENSHOT_DIR'];
    await tester.binding.setSurfaceSize(const Size(420, 912));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(
      () => DeviceSettingsController.instance.resetForTesting(
        const DeviceSettings(),
      ),
    );
    final ready = ValueNotifier(
      const AppInitializationState(
        mode: PersistenceMode.indexedDbReadWrite,
        currentStage: InitializationStage.complete,
      ),
    );
    final key = GlobalKey();
    Uint8List? normal;
    for (final inverted in [false, true]) {
      DeviceSettingsController.instance.resetForTesting(
        DeviceSettings(
          presentationTheme: AppPresentationTheme.baseCamp,
          baseCampLcdNegative: inverted,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: key,
            child: BaseCampBootSequenceGate(
              initialization: ready,
              fallbackBuilder: (_) => const SizedBox(),
              onPresentationReleased: () {},
            ),
          ),
        ),
      );
      var elapsed = 0;
      for (final ms
          in (inverted
              ? [3800]
              : [
                  0,
                  150,
                  300,
                  400,
                  550,
                  700,
                  825,
                  950,
                  1100,
                  1250,
                  1550,
                  1700,
                  1850,
                  2100,
                  2500,
                  2850,
                  3250,
                  3550,
                  3800,
                  3967,
                ])) {
        await tester.pump(Duration(milliseconds: ms - elapsed));
        elapsed = ms;
        if (output == null && ms != 3800) continue;
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final bytes = await tester.runAsync(() async {
          final image = await boundary.toImage();
          try {
            final png = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            return png.buffer.asUint8List();
          } finally {
            image.dispose();
          }
        });
        if (ms == 3800) {
          if (inverted) {
            expect(bytes, orderedEquals(normal!));
          } else {
            normal = bytes;
          }
        }
        if (output != null) {
          Directory(output).createSync(recursive: true);
          File(
            '$output/boot-${inverted ? 'inv-' : ''}$ms.png',
          ).writeAsBytesSync(bytes!);
        }
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
    ready.dispose();
  });
}
