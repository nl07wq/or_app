import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_boot_console_v3.dart';

void main() {
  test('approved power, typing, readiness, and transfer milestones', () {
    expect(const BaseCampBootFrame(210).lineIntensity, 0);
    expect(const BaseCampBootFrame(350).lineIntensity, .5);
    expect(const BaseCampBootFrame(490).lineIntensity, 1);
    expect(const BaseCampBootFrame(600).lineIntensity, 1);
    expect(const BaseCampBootFrame(665).rasterFraction, 0);
    expect(const BaseCampBootFrame(1085).rasterFraction, 1);
    expect(baseCampBootLogs.length, 22);
    expect(
      [
        for (var i = 0; i < 22; i++)
          if (baseCampBootLogs[i].$2.isEmpty) i,
      ],
      [5, 10, 16],
    );
    var maxRow = -1;
    var observedPartial = false;
    for (var ms = 1295; ms < 3475; ms++) {
      final frame = BaseCampBootFrame(ms);
      if (frame.cursor case (final row, final character)) {
        expect(character, frame.logPrefix(row).length);
        if (row > maxRow) {
          expect(character, 0);
          maxRow = row;
        }
      }
      final prefix = frame.logPrefix(0);
      observedPartial |=
          prefix.isNotEmpty && prefix.length < baseCampBootLogs[0].$2.length;
    }
    expect(observedPartial, isTrue);
    expect(maxRow, 21);
    expect(const BaseCampBootFrame(3475).cursor, isNull);
    for (var row = 0; row < 22; row++) {
      const ready = BaseCampBootFrame(
        3475,
        databaseReady: true,
        statusReady: true,
        systemReady: true,
      );
      expect(ready.logPrefix(row), baseCampBootLogs[row].$2);
      if ([9, 15, 21].contains(row)) {
        expect(
          const BaseCampBootFrame(3475).logPrefix(row),
          endsWith('CHECKING'),
        );
      }
    }
    expect(const BaseCampBootFrame(3600).complete, isFalse);
    expect(const BaseCampBootFrame(3599, systemReady: true).complete, isFalse);
    expect(const BaseCampBootFrame(3600, systemReady: true).complete, isTrue);
    expect(
      List.generate(
        24,
        (i) => i,
      ).where(const BaseCampBootFrame(3000).blockOn).length,
      5,
    );
    expect(
      List.generate(
        24,
        (i) => i,
      ).where(const BaseCampBootFrame(3600, systemReady: true).blockOn).length,
      24,
    );
  });

  test(
    'artwork stays static only during approved holds or unchanged typing',
    () {
      expect(
        const BaseCampBootFrame(
          150,
        ).changesArtworkFrom(const BaseCampBootFrame(0)),
        isFalse,
      );
      expect(
        const BaseCampBootFrame(
          350,
        ).changesArtworkFrom(const BaseCampBootFrame(320)),
        isTrue,
      );
      expect(
        const BaseCampBootFrame(
          600,
        ).changesArtworkFrom(const BaseCampBootFrame(490)),
        isFalse,
      );
      expect(
        const BaseCampBootFrame(
          850,
        ).changesArtworkFrom(const BaseCampBootFrame(832)),
        isTrue,
      );
      expect(
        const BaseCampBootFrame(
          3450,
          systemReady: true,
        ).changesArtworkFrom(const BaseCampBootFrame(3450)),
        isTrue,
      );
      expect(
        const BaseCampBootFrame(
          4700,
        ).changesArtworkFrom(const BaseCampBootFrame(4550)),
        isFalse,
      );
      for (var ms = 1295; ms <= 3475; ms++) {
        final frame = BaseCampBootFrame(
          ms,
          databaseReady: true,
          statusReady: true,
          systemReady: true,
        );
        expect(frame.visibleCharacterCount, frame.expectedCharacterCount);
        expect(
          frame.visibleCharacterCount,
          List.generate(
            22,
            frame.logPrefix,
          ).fold(0, (sum, text) => sum + text.length),
        );
      }
      expect(
        const BaseCampBootFrame(3475).visibleCharacterCount,
        const BaseCampBootFrame(3475).expectedCharacterCount + 9,
      );
    },
  );

  test('split reaches unequal measured inputs without geometry drift', () {
    const targets = BaseCampBootTargets(
      appBar: Rect.fromLTWH(0, 0, 390, 56),
      terminal: Rect.fromLTWH(12, 68, 366, 249),
      map: Rect.fromLTWH(12, 323, 366, 366),
      mapViewport: Rect.fromLTWH(19, 330, 352, 352),
      soldier: Rect.fromLTWH(23, 104, 123, 95),
    );
    const housing = Rect.fromLTWH(8, 8, 374, 801);
    final (initialTop, initialBottom) = targets.shells(housing, 4000);
    expect(initialTop.bottom, closeTo(8 + 801 * 249 / 615, 1e-9));
    expect(initialBottom.top, initialTop.bottom);
    expect(targets.shells(housing, 4300), (targets.terminal, targets.map));
    expect(targets.shells(housing, 4700), (targets.terminal, targets.map));
  });

  testWidgets(
    'fullscreen geometry follows safe viewport and skip remains callable',
    (tester) async {
      final frame = ValueNotifier(const BaseCampBootFrame(3475));
      addTearDown(frame.dispose);
      var skipped = 0;
      for (final size in const [
        Size(320, 568),
        Size(390, 844),
        Size(430, 932),
        Size(844, 390),
      ]) {
        await tester.binding.setSurfaceSize(size);
        const padding = EdgeInsets.fromLTRB(12, 30, 14, 22);
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(size: size, padding: padding),
              child: BaseCampBootTerminal(
                frame: frame,
                onSkip: () => skipped++,
              ),
            ),
          ),
        );
        final housing = tester.getRect(
          find.byKey(const ValueKey('base-camp-boot-housing')),
        );
        expect(
          housing,
          Rect.fromLTRB(20, 38, size.width - 22, size.height - 30),
        );
        final crt = tester.getRect(
          find.byKey(const ValueKey('base-camp-boot-crt')),
        );
        expect(
          housing.contains(crt.topLeft) && housing.contains(crt.bottomRight),
          isTrue,
        );
        await tester.tap(find.byKey(const ValueKey('base-camp-boot-skip')));
        expect(tester.takeException(), isNull);
      }
      expect(skipped, 4);
      await tester.binding.setSurfaceSize(null);
    },
  );

  testWidgets('optional deterministic captures of the standalone console', (
    tester,
  ) async {
    final folder = Platform.environment['OR_APP_BOOT_V3_FRAMES'];
    if (folder == null) return;
    await tester.runAsync(() async {
      for (final (family, asset) in [
        ('PressStart2P', 'assets/fonts/PressStart2P-Regular.ttf'),
        ('MPlus1Code', 'assets/fonts/MPLUS1Code-wght.ttf'),
      ]) {
        await (FontLoader(family)..addFont(rootBundle.load(asset))).load();
      }
    });
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final frame = ValueNotifier(const BaseCampBootFrame(0));
    addTearDown(frame.dispose);
    final capture = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: capture,
          child: BaseCampBootTerminal(frame: frame, onSkip: () {}),
        ),
      ),
    );
    for (final ms in const [
      0,
      210,
      350,
      490,
      600,
      665,
      850,
      1085,
      1295,
      1500,
      1800,
      2200,
      2600,
      3000,
      3475,
      3600,
      3990,
      4000,
    ]) {
      frame.value = BaseCampBootFrame(
        ms,
        databaseReady: true,
        statusReady: true,
        systemReady: true,
      );
      await tester.pump();
      await tester.runAsync(() async {
        final boundary =
            capture.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage();
        try {
          final png = await image.toByteData(format: ImageByteFormat.png);
          final file = File('$folder/$ms.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
    }
  });
}
