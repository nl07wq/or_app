import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/themes/base_camp/base_camp_lighting_configuration.dart';
import 'package:or_app/features/themes/base_camp/base_camp_lighting_editor.dart';
import 'package:or_app/features/themes/base_camp/base_camp_lighting_presets.dart';
import 'package:or_app/features/themes/base_camp/base_camp_map_configuration.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_lighting_layer.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'V1 preset expansion preserves changes, deletions and ID collisions',
    () {
      final old = (jsonDecode(baseCampLightingV1PresetJson) as List)
          .map((row) => BaseCampLightArea.parse(row as Map, preset: true))
          .toList();
      final disabled = old[1].copyWith(enabled: false, strength: 20);
      final custom = old[3].copyWith(id: 'L19', name: 'User light', warmth: 13);
      final legacy = BaseCampLightingConfiguration([
        old.first,
        disabled,
        custom,
        custom.copyWith(id: 'L19-preset-1'),
      ]).toJson()..remove('presetRevision');
      final expanded = BaseCampLightingConfiguration.tryParse(legacy)!;
      expect(expanded.areas.map((a) => a.id), [
        'L01',
        'L02',
        'L19',
        'L19-preset-1',
        'L19-preset-2',
        'L20',
        'L21',
        'L22',
      ]);
      expect(expanded.areas.first.regions.last.role, BaseCampLightRole.halo);
      expect(expanded.areas[1].toJson(), disabled.toJson());
      expect(expanded.areas[2].toJson(), custom.toJson());
      final saved = expanded.toJson();
      expect(BaseCampLightingConfiguration.tryParse(saved)!.toJson(), saved);
      final removed = BaseCampLightingConfiguration(
        expanded.areas.where((a) => a.id != 'L20'),
      );
      expect(
        BaseCampLightingConfiguration.tryParse(removed.toJson())!.toJson(),
        removed.toJson(),
      );
    },
  );

  test('subregion effects and geometry serialize independently', () {
    final lamp = BaseCampLightingConfiguration.defaults.areas.first;
    final core = lamp.regions.first;
    final halo = lamp.regions.last.withEffects({
      'enabled': false,
      'strength': 29,
      'brightness': -12,
      'warmth': 15,
      'saturation': 75,
      'feather': 8,
      'replacement': 40,
      'glow': 7,
    });
    final edited = lamp.copyWith(regions: [core, halo]);
    final decoded = BaseCampLightArea.parse(edited.toJson());
    expect(decoded.forRegion(decoded.regions.first).strength, 100);
    expect(decoded.forRegion(decoded.regions.last).strength, 29);
    expect(decoded.forRegion(decoded.regions.last).enabled, false);
    expect(decoded.toJson(), edited.toJson());
  });

  testWidgets('authored patch changes only local DAY pixels', (tester) async {
    final preset = BaseCampLightingConfiguration.defaults.areas.first;
    final key = GlobalKey();
    Future<void> show(BaseCampLightingPreview preview) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: SizedBox.square(
                dimension: 320,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const Image(image: baseCampMapImageProvider),
                    BaseCampLightingLayer(
                      source: baseCampMapImageProvider,
                      configuration: BaseCampLightingConfiguration([preset]),
                      target: 'terrain',
                      preview: preview,
                      expectedSize: baseCampMapArtworkSize,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        await precacheImage(baseCampMapImageProvider, key.currentContext!);
        await precacheImage(
          AssetImage('${baseCampLightingAssetDirectory}L01-0.png'),
          key.currentContext!,
        );
      });
      await tester.pump();
    }

    Future<List<int>> capture() async {
      final image =
          (key.currentContext!.findRenderObject() as RenderRepaintBoundary)
              .toImageSync();
      try {
        return (await tester.runAsync(
          () async => (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List(),
        ))!;
      } finally {
        image.dispose();
      }
    }

    await show(BaseCampLightingPreview.night);
    final night = await capture();
    await show(BaseCampLightingPreview.day);
    final day = await capture();
    var totalDifferences = 0;
    for (var y = 0; y < 320; y++) {
      for (var x = 0; x < 320; x++) {
        final index = (y * 320 + x) * 4;
        if (night[index] == day[index] &&
            night[index + 1] == day[index + 1] &&
            night[index + 2] == day[index + 2]) {
          continue;
        }
        expect(
          (Offset(x / 320, y / 320) - preset.regions.first.bounds.center)
              .distance,
          lessThan(.035),
        );
        totalDifferences++;
      }
    }
    expect(totalDifferences, greaterThan(12));
  });

  test('existing 06:00/18:00 phase, smooth edges and midnight', () {
    double at(int hour, [int minute = 0, int day = 1]) =>
        baseCampLightingDayFactor(DateTime(2026, 12, day, hour, minute));
    expect(
      [at(0), at(5), at(6), at(7), at(12), at(17), at(18), at(19), at(0, 0, 2)],
      [0, 0, .5, 1, 1, 1, .5, 0, 0],
    );
    expect(at(5, 30), closeTo(.15625, .00001));
    expect(at(18, 30), closeTo(.15625, .00001));
  });

  test(
    '22 editable defaults and isolated JSON round trip with MAP/WATER',
    () async {
      final defaults = BaseCampLightingConfiguration.defaults;
      expect(defaults.areas.map((area) => area.id), [
        for (var n = 1; n <= 22; n++) 'L${n.toString().padLeft(2, '0')}',
      ]);
      expect(
        defaults.areas.every((area) => area.enabled && area.glow == 0),
        isTrue,
      );
      final map = BaseCampMapConfiguration.defaults();
      expect(map.lighting, isNull);
      final saved = map.copyWith(lighting: defaults).toJson();
      final restored = BaseCampMapConfiguration.tryParse(
        jsonDecode(jsonEncode(saved)),
      )!;
      expect(restored.lighting?.toJson(), defaults.toJson());
      expect(restored.toJson()['waterFx'], saved['waterFx']);
      saved['lighting'] = {
        'version': 1,
        'artwork': baseCampLightingArtwork,
        'areas': [null],
      };
      final invalid = BaseCampMapConfiguration.tryParse(saved)!;
      expect(invalid.lighting, isNull);
      expect(invalid.toJson()['waterFx'], saved['waterFx']);
    },
  );

  test(
    'explicit SAVE verifies existing map storage and restores edited values',
    () async {
      SharedPreferences.setMockInitialValues({});
      final defaults = BaseCampLightingConfiguration.defaults;
      final map = BaseCampMapConfiguration.defaults();
      final edited = BaseCampLightingConfiguration([
        defaults.areas.first.copyWith(
          strength: 56,
          glow: 12,
          name: 'Local edit',
        ),
        ...defaults.areas.skip(1),
      ]);
      final writer = BaseCampMapConfigurationController();
      addTearDown(writer.dispose);
      await writer.save(map.copyWith(lighting: edited));
      final reader = BaseCampMapConfigurationController();
      addTearDown(reader.dispose);
      await reader.load();
      expect(reader.value.lighting?.toJson(), edited.toJson());
    },
  );

  test(
    'map and rotated facility artwork coordinates round trip at different scales',
    () async {
      final defaults = BaseCampLightingConfiguration.defaults;
      for (final width in [1254.0, 390.0, 320.0, 640.0]) {
        final coordinates = BaseCampLightCoordinates(
          BaseCampMapConfiguration.defaults(),
          BaseCampMapGeometry.contain(Size(width, 600)),
        );
        for (final area in defaults.areas) {
          final frame = coordinates.frame(area.target)!;
          for (final point in area.regions.first.points) {
            final mapped = coordinates.toViewport(area.target, frame, point);
            expect(
              (coordinates.fromViewport(area.target, frame, mapped) - point)
                  .distance,
              lessThan(1e-9),
            );
          }
        }
      }
    },
  );

  testWidgets(
    'night skips the correction layer and resume resamples the clock',
    (tester) async {
      final config = BaseCampLightingConfiguration.defaults;
      var now = DateTime(2026, 12, 1, 2);
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox.expand(
            child: BaseCampLightingLayer(
              source: baseCampMapImageProvider,
              configuration: config,
              target: 'terrain',
              preview: BaseCampLightingPreview.auto,
              expectedSize: baseCampMapArtworkSize,
              clock: () => now,
            ),
          ),
        ),
      );
      final painter = find.byKey(const ValueKey('base-camp-lighting-terrain'));
      expect(painter, findsNothing);
      now = DateTime(2026, 12, 1, 12);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(painter, findsOneWidget);
      now = DateTime(2026, 12, 2, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(painter, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final width in [320.0, 390.0]) {
    testWidgets(
      'select, edit, duplicate, delete and undo at ${width.toInt()}px',
      (tester) async {
        final defaults = BaseCampLightingConfiguration.defaults;
        final editor = BaseCampLightingEditor(defaults, defaults);
        addTearDown(editor.dispose);
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: BaseCampLightingControls(editor, onImport: () async {}),
              ),
            ),
          ),
        );
        for (final area in defaults.areas) {
          editor.select(area);
          expect(editor.selected?.id, area.id);
        }
        await tester.pump();
        await tester.tap(find.text('DAY'));
        await tester.pump();
        expect(editor.preview, BaseCampLightingPreview.day);
        await tester.tap(find.text('DUPLICATE'));
        await tester.pump();
        expect(editor.value.areas, hasLength(23));
        await tester.tap(find.text('DELETE'));
        await tester.pump();
        expect(editor.value.areas, hasLength(22));
        await tester.tap(find.text('UNDO'));
        await tester.pump();
        expect(editor.value.areas, hasLength(23));
        await tester.tap(find.text('REDO'));
        await tester.pump();
        expect(editor.value.areas, hasLength(22));
        editor.select(defaults.areas.first);
        editor.changeShape(BaseCampLightShape.polygon);
        await tester.pump();
        expect(editor.region?.points, hasLength(4));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
