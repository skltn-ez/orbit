import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/widgets/donut_chart.dart';

Widget _wrap(Widget child, {bool disableAnimations = false}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: MaterialApp(
      theme: buildOrbitTheme(),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  testWidgets('renders segments and centerLabel with data', (tester) async {
    final colors = OrbitColors.dark;
    await tester.pumpWidget(
      _wrap(
        DonutChart(
          segments: [
            DonutSegment(value: 600, color: colors.money),
            DonutSegment(
              value: 300,
              color: colors.money.withValues(alpha: 0.6),
            ),
            DonutSegment(
              value: 100,
              color: colors.money.withValues(alpha: 0.3),
            ),
          ],
          centerLabel: 'Rs 10K',
          showPercentages: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rs 10K'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
    // 60% and 30% are >= 8%, 10% is >= 8% too.
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('30%'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('renders empty and all-zero segments with centerLabel', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const DonutChart(segments: [], centerLabel: 'Rs 0')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rs 0'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);
    expect(tester, meetsGuideline(androidTapTargetGuideline));

    await tester.pumpWidget(
      _wrap(
        DonutChart(
          segments: [
            DonutSegment(value: 0, color: OrbitColors.dark.money),
            DonutSegment(value: 0, color: OrbitColors.dark.hairline),
          ],
          centerLabel: 'Rs 0',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rs 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('settles immediately when animations are disabled', (
    tester,
  ) async {
    final colors = OrbitColors.dark;
    await tester.pumpWidget(
      _wrap(
        DonutChart(
          segments: [
            DonutSegment(value: 75, color: colors.money),
            DonutSegment(value: 25, color: colors.money.withValues(alpha: 0.4)),
          ],
          centerLabel: 'Rs 1K',
          showPercentages: true,
        ),
        disableAnimations: true,
      ),
    );
    // Single pump — no pumpAndSettle needed when animations are disabled.
    await tester.pump();
    expect(find.text('Rs 1K'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);

    // Updating data also settles immediately with animations disabled.
    await tester.pumpWidget(
      _wrap(
        DonutChart(
          segments: [
            DonutSegment(value: 50, color: colors.money),
            DonutSegment(value: 50, color: colors.money.withValues(alpha: 0.4)),
          ],
          centerLabel: 'Rs 2K',
          showPercentages: true,
        ),
        disableAnimations: true,
      ),
    );
    await tester.pump();
    expect(find.text('Rs 2K'), findsOneWidget);
    expect(find.text('50%'), findsNWidgets(2));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('centerCaption sits above centerLabel', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const DonutChart(
          segments: [],
          centerCaption: 'Total',
          centerLabel: 'Rs 8.4K',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Total'), findsOneWidget);
    expect(find.text('Rs 8.4K'), findsOneWidget);
    final captionY = tester.getCenter(find.text('Total')).dy;
    final valueY = tester.getCenter(find.text('Rs 8.4K')).dy;
    expect(captionY, lessThan(valueY));
    expect(tester.takeException(), isNull);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('trackColor paints the full ring; default is hairline', (
    tester,
  ) async {
    const boundaryKey = Key('donut-boundary');
    final colors = OrbitColors.dark;

    // Samples the top of the ring: size 176, stroke 24 -> radius 76,
    // centre 88, so the stroke centre sits at (88, 12) on a 1x canvas.
    Future<ui.Color> ringPixel(Color? track) async {
      await tester.pumpWidget(
        _wrap(
          RepaintBoundary(
            key: boundaryKey,
            child: DonutChart(
              segments: const [],
              centerLabel: 'Rs 0',
              trackColor: track,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundaryKey),
      );
      final image = (await tester.runAsync(boundary.toImage))!;
      final bytes = (await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
      ))!;
      final i = (12 * image.width + 88) * 4;
      return ui.Color.fromARGB(
        255,
        bytes.getUint8(i),
        bytes.getUint8(i + 1),
        bytes.getUint8(i + 2),
      );
    }

    final surface2 = await ringPixel(colors.surface2);
    expect(surface2.toARGB32(), colors.surface2.toARGB32());

    final defaultRing = await ringPixel(null);
    expect(defaultRing.toARGB32(), colors.hairline.toARGB32());
  });
}
