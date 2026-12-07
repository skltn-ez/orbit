import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';
part 'tables.dart';

@DriftDatabase(tables: [AppMeta])
class AppDatabase extends _$AppDatabase {
  /// Production constructor — opens the on-device SQLite database.
  AppDatabase() : super(driftDatabase(name: 'orbit'));

  /// Test constructor — pass e.g. `NativeDatabase.memory()`.
  AppDatabase.test(super.executor);

  @override
  int get schemaVersion => 1;
}
