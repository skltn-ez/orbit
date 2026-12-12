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
    expect(OrbitSizes.chipHeight, 52);
    expect(OrbitSizes.segmentHeight, 36);
    expect(OrbitSizes.bigFieldHeight, 64);
    expect(OrbitSizes.amountFieldWidth, 180);
    expect(OrbitSizes.stepperValueWidth, 28);
    expect(OrbitSizes.rowLabelWidth, 56);
    expect(OrbitSizes.loadingInset, 32);
    expect(OrbitSizes.fieldBorder, 1.5);
    expect(OrbitSizes.fieldPaddingVertical, 14);
    expect(OrbitSizes.hairline, 1);
    expect(OrbitSizes.iconSmall, 16);
    expect(OrbitSizes.iconMedium, 18);
    expect(OrbitSizes.iconLarge, 20);
  });
}
