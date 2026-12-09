import '../../../core/db/app_database.dart';

/// Key/value access to `app_settings` (user-changeable settings such as the
/// Appearance theme). Added in schema v6 so a backup carries the theme.
class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  /// A live snapshot of every setting.
  Stream<Map<String, String>> watchAll() =>
      _db.select(_db.appSettings).watch().map(
        (rows) => {for (final row in rows) row.key: row.value},
      );

  Future<String?> get(String key) async {
    final row = await (_db.select(
      _db.appSettings,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> set(String key, String value) =>
      _db.into(_db.appSettings).insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: key, value: value),
      );

  Future<void> remove(String key) =>
      (_db.delete(_db.appSettings)..where((t) => t.key.equals(key))).go();
}
