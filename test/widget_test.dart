import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/widgets/nav_bar.dart';

void main() {
  testWidgets('OrbitApp shows the Today tab and the five nav items', (
    tester,
  ) async {
    await tester.pumpWidget(ProviderScope(child: OrbitApp(router: buildOrbitRouter())));
    await tester.pumpAndSettle();

    expect(find.text('Today'), findsWidgets);
    for (final tab in OrbitTab.values) {
      // 'Today' also appears as the screen title, so allow multiple.
      expect(find.text(tab.label), findsWidgets);
    }
    expect(tester.takeException(), isNull);
  });
}
