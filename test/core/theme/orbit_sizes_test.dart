import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_sizes.dart';

/// Pins every [OrbitSizes] value so a change is deliberate.
void main() {
  test('component sizes are pinned', () {
    expect(OrbitSizes.sheetHandleWidth, 40);
    expect(OrbitSizes.sheetHandleHeight, 4);
    expect(OrbitSizes.controlHeight, 48);
    expect(OrbitSizes.controlHeight, kMinInteractiveDimension);
    expect(OrbitSizes.controlTall, 52);
    expect(OrbitSizes.controlCompact, 44);
    expect(OrbitSizes.controlSmall, 40);
    expect(OrbitSizes.habitStripGap, 12);
    expect(OrbitSizes.habitCardBottomPadding, 14);
    expect(OrbitSizes.planSheetTopGap, 176);
    expect(OrbitSizes.chipHeight, 52);
    expect(OrbitSizes.segmentHeight, 36);
    expect(OrbitSizes.bigFieldHeight, 64);
    expect(OrbitSizes.amountFieldWidth, 180);
    expect(OrbitSizes.keypadKey, 46);
    expect(OrbitSizes.stepperValueWidth, 28);
    expect(OrbitSizes.rowLabelWidth, 56);
    expect(OrbitSizes.loadingInset, 32);
    expect(OrbitSizes.fieldBorder, 1.5);
    expect(OrbitSizes.fieldPaddingVertical, 14);
    expect(OrbitSizes.hairline, 1);
    expect(OrbitSizes.iconSmall, 16);
    expect(OrbitSizes.iconMedium, 18);
    expect(OrbitSizes.iconLarge, 20);
    expect(OrbitSizes.planStripChipWidth, 46);
    expect(OrbitSizes.planStripChipHeight, 64);
    expect(OrbitSizes.planStripGap, 6);
    expect(OrbitSizes.planDotSize, 4);
    expect(OrbitSizes.planCalendarCellHeight, 44);
    expect(OrbitSizes.planPreviewTimeWidth, 44);
    expect(OrbitSizes.planPreviewDividerWidth, 3);
    expect(OrbitSizes.planPreviewDividerHeight, 28);
    expect(OrbitSizes.navPillWidth, 350);
    expect(OrbitSizes.navPillCompactWidth, 236);
    expect(OrbitSizes.navPillCompactHeight, 52);
    expect(OrbitSizes.navPillPadding, 6);
    expect(OrbitSizes.navItemCompact, 40);
    expect(OrbitSizes.navItemCompactRadius, 20);
    expect(OrbitSizes.heroPadH, 14);
    expect(OrbitSizes.heroPadV, 16);
    expect(OrbitSizes.heroCount, 28);
    expect(OrbitSizes.heroRing, 58);
    expect(OrbitSizes.glancePad, 12);
    expect(OrbitSizes.glanceTile, 28);
    expect(OrbitSizes.glanceValue, 17);
    expect(OrbitSizes.nextUpPadH, 12);
    expect(OrbitSizes.nextUpPadV, 10);
  });
}
