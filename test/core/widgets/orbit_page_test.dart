import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/core/widgets/orbit_header_button.dart';
import 'package:orbit/core/widgets/orbit_page.dart';

import '../../helpers/orbit_test_harness.dart';

/// pageTitle is 26 — pinned here so the test does not depend on the token
/// class agreeing with itself.
const double _pageTitleSize = 26;

void main() {
  setUp(useOrbitReducedMotion);

  Widget host({
    required String title,
    List<Widget> actions = const [],
    Widget? body,
    List<Widget>? slivers,
    double textScale = 1,
  }) {
    return orbitTestFrame(
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: OrbitPage(
            title: title,
            actions: actions,
            body: slivers == null ? (body ?? const SizedBox.shrink()) : null,
            slivers: slivers,
          ),
        ),
      ),
    );
  }

  testWidgets('renders the back button and a pageTitle-styled title', (
    tester,
  ) async {
    await tester.pumpWidget(host(title: 'Settings'));
    await tester.pumpAndSettle();

    expect(find.byType(OrbitHeaderButton), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    final title = tester.widget<Text>(find.text('Settings'));
    expect(title.style?.fontSize, _pageTitleSize);
    expect(title.maxLines, 2);
    expect(title.overflow, isNot(TextOverflow.ellipsis));
  });

  testWidgets('back button pops the route', (tester) async {
    await tester.pumpWidget(
      orbitTestFrame(
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const OrbitPage(
                      title: 'Pushed',
                      body: SizedBox.shrink(),
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Pushed'), findsOneWidget);

    await tester.tap(find.byType(OrbitHeaderButton));
    await tester.pumpAndSettle();
    expect(find.text('Pushed'), findsNothing);
  });

  testWidgets('trailing actions render after the title', (tester) async {
    await tester.pumpWidget(
      host(
        title: 'Focus stats',
        actions: [
          OrbitHeaderButton(
            icon: LucideIcons.history,
            label: 'History',
            onTap: () {},
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OrbitHeaderButton), findsNWidgets(2));
  });

  testWidgets('long title clips at two lines without ellipsizing at 320dp '
      'and 1.3 text scale', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const title = 'A very long pushed page title that must wrap';
    await tester.pumpWidget(host(title: title, textScale: 1.3));
    await tester.pumpAndSettle();

    final paragraph = tester.renderObject<RenderParagraph>(
      find.text(title),
    );
    // Two lines of pageTitle at 1.3 scale: 26 * (32/26) * 1.3 * 2 = 83.2.
    expect(paragraph.size.height, lessThanOrEqualTo(84));
  });
}
