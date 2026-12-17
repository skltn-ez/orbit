import 'package:flutter/material.dart';

import '../theme/orbit_theme.dart';
import 'orbit_button.dart';
import 'orbit_sheet.dart';

/// Confirmation sheet replacing Material `AlertDialog` confirms.
///
/// Opens through [showOrbitSheet] (above the nav bar, squircle top). Title
/// in `sheetTitle`, optional [message] in `body`/`text2`, and two
/// [OrbitButton]s side by side — cancel on the left, confirm on the right.
/// [destructive] turns the confirm button coral (`filled`).
///
/// Returns true on confirm, false on cancel or any dismissal.
Future<bool> showOrbitConfirm(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  bool destructive = false,
  String cancelLabel = 'Cancel',
}) async {
  final colors = context.orbitColors;
  final text = context.orbitText;
  final space = context.orbitSpace;

  final result = await showOrbitSheet<bool>(
    context,
    builder: (sheetContext) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          space.space5,
          space.space2,
          space.space5,
          space.space5,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: text.sheetTitle.copyWith(color: colors.ink),
            ),
            if (message != null) ...[
              SizedBox(height: space.space2),
              Text(
                message,
                style: text.body.copyWith(color: colors.text2),
              ),
            ],
            SizedBox(height: space.space5),
            Row(
              children: [
                Expanded(
                  child: OrbitButton(
                    label: cancelLabel,
                    variant: OrbitButtonVariant.secondary,
                    expand: true,
                    onPressed: () =>
                        Navigator.of(sheetContext).pop(false),
                  ),
                ),
                SizedBox(width: space.space3),
                Expanded(
                  child: OrbitButton(
                    key: const Key('orbit-confirm-action'),
                    label: confirmLabel,
                    variant: destructive
                        ? OrbitButtonVariant.destructive
                        : OrbitButtonVariant.primary,
                    filled: destructive,
                    expand: true,
                    onPressed: () =>
                        Navigator.of(sheetContext).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
  return result ?? false;
}
