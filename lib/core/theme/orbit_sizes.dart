import 'package:flutter/material.dart';

/// Orbit component-size tokens for the redesigned sheets.
///
/// These are raw logical-pixel sizes that no colour/spacing/radius/type
/// token covers. `test/core/theme/orbit_sizes_test.dart` pins every value
/// so a change has to be deliberate.
abstract final class OrbitSizes {
  /// Width of the bottom-sheet drag handle (40).
  static const double sheetHandleWidth = 40;

  /// Height of the bottom-sheet drag handle (4); its radius is half of this.
  static const double sheetHandleHeight = 4;

  /// Standard control and tap-target height: Flutter's minimum interactive
  /// dimension (48). Also the height of standard sheet text fields.
  static const double controlHeight = kMinInteractiveDimension;

  /// Tall full-width controls: CTAs and the weight stepper (52).
  static const double controlTall = 52;

  /// Compact square controls: sheet close buttons, weekday cells and row
  /// action buttons (44).
  static const double controlCompact = 44;

  /// Minimum height of a Settings row (64).
  static const double settingsRowMinHeight = 64;

  /// Horizontal padding inside a Settings row (14).
  static const double settingsRowPaddingHorizontal = 14;

  /// Vertical padding inside a Settings row (12).
  static const double settingsRowPaddingVertical = 12;

  /// Gap between the Settings row icon tile and its text (12).
  static const double settingsRowIconGap = 12;

  /// Diameter of the selected-theme indicator (24).
  static const double selectedIndicatorSize = 24;

  /// Small square controls: weekly stepper buttons and the add-step row (40).
  static const double controlSmall = 40;

  /// Today habit card: gap between the header row and the dash strip (12,
  /// mockup v2).
  static const double habitStripGap = 12;

  /// Today habit card: bottom padding under the dash strip (14, mockup v2).
  static const double habitCardBottomPadding = 14;

  /// Plan add/edit sheet: gap kept above the sheet, below the status bar,
  /// so the Plan header and day strip stay visible behind it (176). The
  /// sheet has this fixed height in both Weekly and One-off modes and its
  /// content scrolls.
  static const double planSheetTopGap = 176;

  /// Height of the recent-food chip strip (52).
  static const double chipHeight = 52;

  /// Meal segmented-control segment height (36).
  static const double segmentHeight = 36;

  /// Height of the large kcal number fields (64).
  static const double bigFieldHeight = 64;

  /// Width of the transaction amount field (180).
  static const double amountFieldWidth = 180;

  /// Height of a wallet keypad key; keys stretch to fill their grid cell
  /// (46, WalletCalc mockup).
  static const double keypadKey = 46;

  /// Height of the transaction sheet's two-row category strip (2 x 36).
  static const double categoryStripHeight = 72;

  /// Height of a category chip in the transaction sheet (36, WalletCalc
  /// mockup).
  static const double categoryChipHeight = 36;

  /// Height of the transaction sheet's date pill beside the note field
  /// (36).
  static const double datePillHeight = 36;

  /// Row height in the transaction sheet's date overlay (36).
  static const double dayPickerRow = 36;

  /// Width of the date overlay card, right-aligned to the date pill (140).
  static const double dayPickerWidth = 140;

  /// Height of the date overlay card: about five rows (180); it also never
  /// grows past the space above the keypad.
  static const double dayPickerHeight = 180;

  /// Elevation of the date overlay card above the sheet (8).
  static const double dayPickerElevation = 8;

  /// Width of the weekly-count number between its steppers (28).
  static const double stepperValueWidth = 28;

  /// Width of the label column in the pause sheet's date rows (56).
  static const double rowLabelWidth = 56;

  /// Padding around the habit-sheet loading spinner (32).
  static const double loadingInset = 32;

  /// Resting border width of sheet text fields and bordered rows (1.5).
  static const double fieldBorder = 1.5;

  /// Vertical content padding inside the habit-sheet text fields (14).
  static const double fieldPaddingVertical = 14;

  /// Hairline dividers and top borders (1).
  static const double hairline = 1;

  /// Small icon glyph size in sheet controls (16).
  static const double iconSmall = 16;

  /// Medium icon glyph size: sheet close buttons (18).
  static const double iconMedium = 18;

  /// Large icon glyph size: habit icon tiles (20).
  static const double iconLarge = 20;

  /// Extra-small icon glyph size (14) — extends the iconSmall/Medium/Large
  /// scale downward.
  static const double iconXSmall = 14;

  /// Extra-large icon glyph size (22) — nav bar icons.
  static const double iconXLarge = 22;

  /// Double-extra-large icon glyph size (24).
  static const double iconXXLarge = 24;

  /// Width of a Plan day-strip chip (46).
  static const double planStripChipWidth = 46;

  /// Height of a Plan day-strip chip (64).
  static const double planStripChipHeight = 64;

  /// Gap between Plan day-strip chips (6); chip pitch is width + gap (52).
  static const double planStripGap = 6;

  /// Dot under a Plan strip chip or calendar day (4).
  static const double planDotSize = 4;

  /// Height of a month-calendar day cell (44).
  static const double planCalendarCellHeight = 44;

  /// Width of the time column in the calendar preview rows (44).
  static const double planPreviewTimeWidth = 44;

  /// Divider bar in the calendar preview rows: 3 x 28.
  static const double planPreviewDividerWidth = 3;
  static const double planPreviewDividerHeight = 28;

  /// Width of the full nav pill; it never grows past this (350).
  static const double navPillWidth = 350;

  /// Width of the compact icon-only nav pill (236).
  static const double navPillCompactWidth = 236;

  /// Height of the compact nav pill (52); the full pill is 68.
  static const double navPillCompactHeight = 52;

  /// Padding inside the nav pill in both states (6).
  static const double navPillPadding = 6;

  /// Compact nav item box: 40 x 40, radius 20 — a circle that fits the
  /// 52px pill's inner 40px exactly.
  static const double navItemCompact = 40;
  static const double navItemCompactRadius = 20;

  /// Pushed-page header: height of the single-line header row — the 48dp
  /// back button (OrbitHeaderButton.size). Titles that wrap to two lines
  /// make the row taller.
  static const double pageHeaderHeight = 48;

  /// Pushed-page header: gap between the back button and the title, and
  /// between the title and each trailing action (8 — the mockups' 4px row
  /// gap plus the title's 4px left margin).
  static const double pageTitleInset = 8;

  /// Pushed-page header: gap between the header row and the content below
  /// it (14, redesign mockups).
  static const double pageHeaderGap = 14;

  /// Today hero inner padding, horizontal (14).
  static const double heroPadH = 14;

  /// Today hero inner padding, vertical (16).
  static const double heroPadV = 16;

  /// Today hero count line size (28).
  static const double heroCount = 28;

  /// Today hero progress ring box (58).
  static const double heroRing = 58;

  /// Today glance card padding (12).
  static const double glancePad = 12;

  /// Today glance icon tile edge (28).
  static const double glanceTile = 28;

  /// Today glance value size (17).
  static const double glanceValue = 17;

  /// Today Next up card padding, horizontal (12).
  static const double nextUpPadH = 12;

  /// Today Next up card padding, vertical (10).
  static const double nextUpPadV = 10;

  /// Width of the quote's left rule (2).
  static const double quoteRuleWidth = 2;

  /// Today quote text size (13).
  static const double quoteTextSize = 13;

  /// Height of the quote's left rule (18) and the card's vertical padding
  /// (15) — together with the 18px line they make the 48dp tap target.
  static const double quoteRuleHeight = 18;
  static const double quotePadV = 15;

  /// Log-sheet count slider: track height (8).
  static const double sliderTrackHeight = 8;

  /// Log-sheet count slider: thumb diameter (28); the hit area is
  /// [controlHeight] (48).
  static const double sliderThumb = 28;

  /// Log-sheet count slider: target notch, 3 x 18.
  static const double sliderNotchWidth = 3;
  static const double sliderNotchHeight = 18;

  /// Wallet categories & budgets: segmented tab height (40).
  static const double manageTabHeight = 40;

  /// Wallet categories & budgets: category row height (60).
  static const double manageRowHeight = 60;

  /// Wallet categories & budgets: category icon tile edge (34).
  static const double manageTile = 34;

  /// Wallet categories & budgets: icon tile corner radius (8).
  static const double manageTileRadius = 8;

  /// Wallet categories & budgets: category span in the 7-column icon grid
  /// (36).
  static const double manageIconCell = 36;

  /// Wallet categories & budgets: icon grid column count (7).
  static const int manageIconColumns = 7;

  /// Wallet categories & budgets: overall budget bar thickness (6).
  static const double manageBarThickness = 6;

  /// Wallet categories & budgets: per-category bar thickness (4).
  static const double manageCategoryBarThickness = 4;
}
