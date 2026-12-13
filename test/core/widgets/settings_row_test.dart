import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/widgets/settings_row.dart';

void main() {
  testWidgets('rows keep trailing chevrons aligned and subtitles on one line', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildOrbitTheme(),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              SettingsRowGroup(
                title: 'Test',
                rows: [
                  const SettingsRow(
                    key: Key('row-with-value'),
                    icon: LucideIcons.palette,
                    title: 'Appearance',
                    subtitle:
                        'A deliberately long subtitle which must stay one line',
                    trailingValue: 'A deliberately long trailing value',
                  ),
                  SettingsRow(
                    key: const Key('row-with-control'),
                    icon: LucideIcons.slidersHorizontal,
                    title: 'Preferences',
                    subtitle:
                        'Another long subtitle that must stay on one line',
                    trailing: const SizedBox(width: 96, height: 48),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    final firstChevron = tester.getTopRight(
      find.byKey(const Key('settings-row-chevron-Appearance')),
    );
    final secondChevron = tester.getTopRight(
      find.byKey(const Key('settings-row-chevron-Preferences')),
    );
    expect(firstChevron.dx, secondChevron.dx);

    for (final title in ['Appearance', 'Preferences']) {
      final subtitle = tester.widget<Text>(
        find.byKey(Key('settings-row-subtitle-$title')),
      );
      expect(subtitle.maxLines, 1);
      expect(subtitle.overflow, TextOverflow.ellipsis);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('rows grow without clipping at increased text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildOrbitTheme(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: SettingsRow(
              icon: LucideIcons.database,
              title: 'Backup and restore',
              subtitle: 'Back up your data to a file',
              trailingValue: 'A long value that should remain ellipsized',
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(
      tester
          .widget<Text>(
            find.byKey(const Key('settings-row-subtitle-Backup and restore')),
          )
          .maxLines,
      1,
    );
  });
}
