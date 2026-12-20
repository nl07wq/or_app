import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/theme/command_console_typography.dart';
import 'package:or_app/features/themes/base_camp/base_camp_retro_theme.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_access_key.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_console.dart';

void main() {
  testWidgets('Command console typography is scoped and covers access keys', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: BaseCampRetroTheme.apply(ThemeData()),
        home: Scaffold(
          body: Column(
            children: [
              const Expanded(
                child: CommandConsoleTypographyScope(
                  child: BaseCampConsole(
                    title: 'COMMAND',
                    child: Column(
                      children: [
                        Text('日本語 / 123'),
                        BaseCampAccessKey(label: 'REPORT', onPressed: null),
                      ],
                    ),
                  ),
                ),
              ),
              const BaseCampAccessKey(label: 'OTHER', onPressed: null),
            ],
          ),
        ),
      ),
    );
    TextStyle effective(String text) {
      final element = tester.element(find.text(text));
      return DefaultTextStyle.of(
        element,
      ).style.merge(tester.widget<Text>(find.text(text)).style);
    }

    expect(effective('日本語 / 123').fontFamily, CommandConsoleTypography.family);
    expect(effective('日本語 / 123').fontFamilyFallback, ['MPlus1Code']);
    expect(effective('REPORT').fontFamily, CommandConsoleTypography.family);
    expect(
      effective('OR-APP // COMMAND').fontFamily,
      CommandConsoleTypography.family,
    );
    expect(effective('OTHER').fontFamily, CommandConsoleTypography.family);
  });

  test('console hierarchy uses available weights', () {
    final theme = CommandConsoleTypography.apply(ThemeData().textTheme);
    expect(theme.headlineLarge!.fontWeight, FontWeight.w700);
    expect(theme.titleMedium!.fontWeight, FontWeight.w600);
    expect(theme.labelMedium!.fontWeight, FontWeight.w500);
    expect(theme.bodyMedium!.fontWeight, FontWeight.w400);
  });
}
