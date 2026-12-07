import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// The app's single Drift database. Closed automatically when the provider
/// is disposed.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
