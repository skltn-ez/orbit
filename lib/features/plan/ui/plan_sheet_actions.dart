import 'package:flutter/material.dart';

import '../../../core/db/app_database.dart';
import 'plan_item_sheet.dart';

/// Opens the Plan editor sheet for [day] and reports what happened.
///
/// The sheet returns a [PlanSheetResult] carrying the message and the undo
/// action, so the caller shows the same "saved / Undo" snackbar every time.
/// Shared by the Plan tab and by Today's "Create new" menu — the two entry
/// points must behave identically.
Future<void> openPlanSheet(
  BuildContext context, {
  required String day,
  PlanItem? item,
  PlanEvent? event,
}) async {
  final result = await PlanItemSheet.show(
    context,
    day: day,
    item: item,
    event: event,
  );
  if (result == null || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(result.message),
      action: SnackBarAction(label: 'Undo', onPressed: () => result.undo()),
    ),
  );
}
