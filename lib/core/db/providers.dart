import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// The app's single Drift database. Closed automatically when the provider
/// is disposed. The close is guarded: a backup restore closes the database
/// explicitly before swapping the file, and the dispose that follows would
/// otherwise close it a second time.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close().catchError((_) {}));
  return db;
});
