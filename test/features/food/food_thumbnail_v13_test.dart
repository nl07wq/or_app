import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/food/models/food_catalog_models.dart';
import 'package:or_app/features/food/widgets/food_supply_v13.dart';
import 'package:or_app/features/food/widgets/food_thumbnail.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';

void main() {
  test('V13 artwork covers the stable IDs and unset package', () {
    const ids = [
      'meat',
      'fish',
      'egg',
      'dairy',
      'grain',
      'vegetable',
      'fruit',
      'snack',
      'drink',
      'condiment',
      'protein',
      'plate',
      'soup',
      'surimi',
      'riceBall',
      'noodles',
      'bread',
      'friedFood',
      'fuel',
    ];
    expect(FoodVisualKey.values.map((key) => key.stableId), ids);
    for (final id in ['not_set', ...ids]) {
      final svg = File(
        'assets/images/food_thumbnail_v13/$id.svg',
      ).readAsStringSync();
      expect(svg, contains('<svg'));
      expect(svg, isNot(contains('url(#missing')));
    }
    for (final key in FoodVisualKey.values) {
      expect(FoodVisualKey.fromStableId(key.stableId), key);
    }
  });

  for (final width in [320, 390]) {
    testWidgets('V13 selector and display render all motifs at ${width}px', (
      tester,
    ) async {
      final font = File(r'C:\Windows\Fonts\arial.ttf');
      if (font.existsSync()) {
        final loader = FontLoader('EvidenceArial')
          ..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
        await loader.load();
      }
      tester.view.physicalSize = Size(width.toDouble(), 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: BaseCampScreenEntry(
            screen: BaseCampScreen.food,
            child: Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  height: 560,
                  child: RepaintBoundary(
                    key: boundary,
                    child: ColoredBox(
                      color: const Color(0xffe4dcc1),
                      child: GridView.count(
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: width == 320 ? 4 : 5,
                        childAspectRatio: .85,
                        children: [
                          for (final key in <FoodVisualKey?>[
                            null,
                            ...FoodVisualKey.values,
                          ])
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                FoodSupplyThumbnail(
                                  visualKey: key,
                                  width: 52,
                                  height: 52,
                                ),
                                Text(
                                  key == null
                                      ? 'NOT SET'
                                      : foodVisualKeyLabel(key),
                                  style: const TextStyle(
                                    fontFamily: 'EvidenceArial',
                                    fontSize: 10,
                                    color: Color(0xff3e4834),
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        for (final key in <FoodVisualKey?>[null, ...FoodVisualKey.values]) {
          final loader = SvgAssetLoader(
            'assets/images/food_thumbnail_v13/${key?.stableId ?? 'not_set'}.svg',
          );
          final picture = await vg.loadPicture(loader, null);
          picture.picture.dispose();
        }
      });
      await tester.pumpAndSettle();
      expect(find.byType(SvgPicture), findsNWidgets(20));
      expect(tester.takeException(), isNull);
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      const capture = bool.fromEnvironment('FOOD_THUMB_CAPTURE');
      if (capture) {
        await tester.runAsync(() async {
          final image = await render.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final dir = Directory('build/food_thumbnail_v13_evidence')
            ..createSync(recursive: true);
          File(
            '${dir.path}/motifs_$width.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
    });
  }

  testWidgets('standard thumbnail keeps its existing rendering', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: FoodThumbnail(visualKey: FoodVisualKey.meat)),
    );
    expect(find.byType(SvgPicture), findsNothing);
    expect(find.byKey(const ValueKey('food-thumbnail-meat')), findsOneWidget);
  });
}
