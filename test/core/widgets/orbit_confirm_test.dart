import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/prefs/prefs_providers.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/widgets/orbit_button.dart';
import 'package:orbit/core/widgets/orbit_confirm.dart';

import '../../helpers/orbit_test_harness.dart';

void main() {
  setUp(useOrbitReducedMotion);

  /// Pumps a host whose button opens [showOrbitConfirm]; [onResult]
  /// receives the returned bool (null while unanswered).
  Future<void> pumpConfirm(
    WidgetTester tester, {
    bool destructive = false,
    void Function(bool?)? onResult,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          prefsProvider.overrideWith(
            (ref) => Stream.value(const PrefsState()),
          ),
        ],
        child: orbitTestFrame(
          child: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () async {
                    final result = await showOrbitConfirm(
                      context,
                      title: 'Delete note?',
                      message: 'This cannot be undone.',
                      confirmLabel: 'Delete',
                      destructive: destructive,
                    );
                    onResult?.call(result);
                  },
                  child: const Text('ask'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
  }

  testWidgets('confirm returns true', (tester) async {
    bool? result;
    await pumpConfirm(tester, onResult: (r) => result = r);

    expect(find.text('Delete note?'), findsOneWidget);
    expect(find.text('This cannot be undone.'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('cancel returns false', (tester) async {
    bool? result;
    await pumpConfirm(tester, onResult: (r) => result = r);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('dismissing the sheet returns false', (tester) async {
    bool? result;
    await pumpConfirm(tester, onResult: (r) => result = r);

    // Tap the barrier above the sheet.
    await tester.tapAt(const Offset(400, 40));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('destructive confirm is a filled coral button', (tester) async {
    await pumpConfirm(tester, destructive: true);

    final button = tester.widget<OrbitButton>(
      find.byKey(const Key('orbit-confirm-action')),
    );
    expect(button.variant, OrbitButtonVariant.destructive);
    expect(button.filled, isTrue);

    final context = tester.element(find.byKey(const Key('orbit-confirm-action')));
    final colors = context.orbitColors;
    final material = tester.widget<Material>(
      find.descendant(
        of: find.byKey(const Key('orbit-confirm-action')),
        matching: find.byType(Material),
      ),
    );
    expect(material.color, colors.alert);
  });
}
