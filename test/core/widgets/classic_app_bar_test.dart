import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/core/theme/app_theme.dart';
import 'package:or_app/core/widgets/operation_app_bar.dart';
import 'package:or_app/core/widgets/presentation_capabilities.dart';
import 'package:or_app/features/command_center/pages/command_center_page.dart';
import 'package:or_app/features/command_center/widgets/command_center_hud_sign.dart';
import 'package:or_app/features/morning/morning_page.dart';
import 'package:or_app/features/morning/widgets/status_crt_back_button.dart';
import 'package:or_app/features/morning/widgets/status_crt_monitor_title.dart';
import 'package:or_app/features/operation_date/models/operation_local_date.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/themes/base_camp/base_camp_retro_theme.dart';
import 'package:or_app/features/training/training_edit_page.dart';
import 'package:or_app/features/training/widgets/training_dot_matrix_title.dart';
import 'package:or_app/features/training/widgets/training_led_back_button.dart';
import 'package:or_app/features/training_analysis/pages/training_analysis_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppInitializationController()..markReady();
    AppRepositoryRegistry.beginStartup(controller: controller);
    final container = AppRepositoryContainer.indexedDb(FakeIndexedDbDatabase());
    await container.operationState.createInitial(
      OperationLocalDate.parse('2026-08-25'),
    );
    AppRepositoryRegistry.install(container);
  });
  tearDown(AppRepositoryRegistry.resetForTesting);

  for (final size in const [
    Size(320, 844),
    Size(375, 667),
    Size(390, 844),
    Size(430, 844),
    Size(844, 390),
  ]) {
    testWidgets('nested CLASSIC titles and back navigation at $size', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          theme: StandardTheme.theme,
          builder: (context, child) => PresentationCapabilities(
            decorativeEffects: false,
            staticAppBar: true,
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              appBar: operationAppBar(context, title: const Text('ROOT')),
            ),
          ),
        ),
      );
      expect(find.text('◀'), findsNothing);
      for (final (page, wording, height) in const <(Widget, String, double)>[
        (CommandCenterPage(), 'COMMAND CENTER', 62),
        (TrainingAnalysisPage(), 'TRAINING ANALYSIS REPORT', 56),
        (TrainingEditPage(), 'TRAINING EDIT', 56),
        (TrainingMasterPage(equipment: false), 'EXERCISE EDIT', 56),
        (TrainingMasterPage(equipment: true), 'EQUIPMENT EDIT', 56),
      ]) {
        nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        final bar = find
            .ancestor(of: find.text(wording), matching: find.byType(AppBar))
            .first;
        final title = find.descendant(of: bar, matching: find.text(wording));
        final triangle = find.descendant(of: bar, matching: find.text('◀'));
        expect(title, findsOneWidget);
        expect(triangle, findsOneWidget);
        expect(tester.getSize(bar).height, height);
        expect(tester.getCenter(title).dx, closeTo(size.width / 2, 0.1));
        final text = tester.widget<Text>(title);
        expect(text.style?.color, Colors.white);
        expect(text.style?.fontWeight, FontWeight.bold);
        expect(text.style?.fontSize, 20);
        expect(tester.widget<Text>(triangle).style?.fontSize, 24);
        expect(tester.widget<Text>(triangle).style?.color, Colors.white);
        final render = tester.renderObject<RenderParagraph>(
          find.descendant(of: title, matching: find.byType(RichText)),
        );
        final glyphs = render.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: wording.length),
        );
        expect(glyphs, isNotEmpty);
        for (final glyph in glyphs) {
          expect(
            render.localToGlobal(glyph.toRect().topLeft).dx,
            greaterThan(0),
          );
          expect(
            render.localToGlobal(glyph.toRect().bottomRight).dx,
            lessThan(size.width),
          );
        }
        expect(find.byType(CommandCenterHudSign), findsNothing);
        expect(find.byType(TrainingDotMatrixTitle), findsNothing);
        expect(find.byType(TrainingLedBackButton), findsNothing);
        final back = find
            .descendant(of: bar, matching: find.byType(IconButton))
            .first;
        expect(tester.getSize(back).shortestSide, greaterThanOrEqualTo(48));
        await tester.tap(back);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        expect(find.text('ROOT'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('retained page switches Standard, Classic, Base Camp and back', (
    tester,
  ) async {
    final mode = ValueNotifier(AppPresentationTheme.standard);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        theme: StandardTheme.theme,
        builder: (_, child) => ValueListenableBuilder(
          valueListenable: mode,
          child: child,
          builder: (_, mode, child) => Theme(
            data: mode == AppPresentationTheme.baseCamp
                ? BaseCampRetroTheme.apply(StandardTheme.theme)
                : StandardTheme.theme,
            child: PresentationCapabilities(
              decorativeEffects: mode.decorativeEffects,
              staticAppBar: mode == AppPresentationTheme.classic,
              child: child!,
            ),
          ),
        ),
        home: const Scaffold(),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const MorningPage()),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(StatusCrtMonitorTitle), findsOneWidget);
    expect(find.byType(StatusCrtBackButton), findsOneWidget);
    mode.value = AppPresentationTheme.classic;
    await tester.pump();
    expect(find.byType(StatusCrtMonitorTitle), findsNothing);
    expect(find.byType(StatusCrtBackButton), findsNothing);
    expect(find.byType(ClassicBackButton), findsOneWidget);
    mode.value = AppPresentationTheme.baseCamp;
    await tester.pump();
    expect(find.byType(ClassicBackButton), findsNothing);
    expect(find.text('◀'), findsNothing);
    mode.value = AppPresentationTheme.standard;
    await tester.pump();
    expect(find.byType(StatusCrtMonitorTitle), findsOneWidget);
    expect(find.byType(StatusCrtBackButton), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    mode.dispose();
  });
}
