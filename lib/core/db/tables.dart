part of 'app_database.dart';

/// Small key/value store for app-level metadata (schema markers, first-run
/// flags, cached settings). Feature tables arrive in Phase 1.
class AppMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
