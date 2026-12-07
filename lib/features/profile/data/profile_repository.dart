import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/time/clock.dart';

/// CRUD + watch stream for the single-row profile (body stats and daily
/// targets used by the Fuel tab).
class ProfileRepository {
  ProfileRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  /// The profile row, or null if never saved. Emits on every change.
  Stream<ProfileData?> watchProfile() {
    return (_db.select(_db.profile)..where((t) => t.id.equals(1)))
        .watchSingleOrNull();
  }

  Future<ProfileData?> getProfile() {
    return (_db.select(_db.profile)..where((t) => t.id.equals(1)))
        .getSingleOrNull();
  }

  /// Creates or replaces the single profile row (id = 1).
  Future<void> saveProfile({
    String? name,
    double? heightCm,
    int? birthYear,
    int? kcalTarget,
    int? proteinTargetG,
  }) {
    return _db
        .into(_db.profile)
        .insert(
          ProfileCompanion.insert(
            id: const Value(1),
            name: Value(name),
            heightCm: Value(heightCm),
            birthYear: Value(birthYear),
            kcalTarget: Value(kcalTarget),
            proteinTargetG: Value(proteinTargetG),
            updatedAt: Value(_clock().millisecondsSinceEpoch),
          ),
          mode: InsertMode.insertOrReplace,
        );
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
  ),
);
