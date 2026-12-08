import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/time/clock.dart';

/// CRUD + watch streams for the Fuel tab: weigh-ins and food entries.
class FuelRepository {
  FuelRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  int get _nowMs => _clock().millisecondsSinceEpoch;

  // ---- weight ----

  /// Weigh-ins, newest day first.
  Stream<List<WeightEntry>> watchWeightEntries() {
    return (_db.select(_db.weightEntries)
          ..orderBy([(t) => OrderingTerm.desc(t.day)]))
        .watch();
  }

  /// Sets the weigh-in for [day] ('YYYY-MM-DD'); one row per day.
  Future<void> upsertWeightEntry({
    required String day,
    required int weightGrams,
  }) {
    return _db
        .into(_db.weightEntries)
        .insert(
          WeightEntriesCompanion.insert(day: day, weightGrams: weightGrams),
          mode: InsertMode.insertOrReplace,
        );
  }

  Future<void> deleteWeightEntry(int id) {
    return (_db.delete(_db.weightEntries)..where((t) => t.id.equals(id))).go();
  }

  // ---- food ----

  /// Food entries, optionally filtered to one day; newest first.
  Stream<List<FoodEntry>> watchFoodEntries({String? day}) {
    final query = _db.select(_db.foodEntries)
      ..orderBy([
        (t) => OrderingTerm.desc(t.day),
        (t) => OrderingTerm.desc(t.id),
      ]);
    if (day != null) query.where((t) => t.day.equals(day));
    return query.watch();
  }

  /// Logs a food item. [meal] must be 'breakfast' | 'lunch' | 'snack' |
  /// 'dinner'. Macro grams are optional estimates.
  Future<int> addFoodEntry({
    required String day,
    required String meal,
    required String name,
    required int kcal,
    double? proteinG,
    double? carbsG,
    double? fatG,
  }) {
    return _db
        .into(_db.foodEntries)
        .insert(
          FoodEntriesCompanion.insert(
            day: day,
            meal: meal,
            name: name,
            kcal: kcal,
            proteinG: Value(proteinG),
            carbsG: Value(carbsG),
            fatG: Value(fatG),
            createdAt: _nowMs,
          ),
        );
  }

  /// Updates an entry. Null scalar params mean "leave unchanged".
  /// Macro params are drift [Value]s so callers can distinguish "leave
  /// unchanged" (omit) from "clear" (`const Value(null)`): the food
  /// sheet always sends all three — a blank field clears the macro.
  Future<void> updateFoodEntry(
    int id, {
    String? day,
    String? meal,
    String? name,
    int? kcal,
    Value<double?>? proteinG,
    Value<double?>? carbsG,
    Value<double?>? fatG,
  }) {
    return (_db.update(_db.foodEntries)..where((t) => t.id.equals(id))).write(
      FoodEntriesCompanion(
        day: day == null ? const Value.absent() : Value(day),
        meal: meal == null ? const Value.absent() : Value(meal),
        name: name == null ? const Value.absent() : Value(name),
        kcal: kcal == null ? const Value.absent() : Value(kcal),
        proteinG: proteinG ?? const Value.absent(),
        carbsG: carbsG ?? const Value.absent(),
        fatG: fatG ?? const Value.absent(),
      ),
    );
  }

  Future<void> deleteFoodEntry(int id) {
    return (_db.delete(_db.foodEntries)..where((t) => t.id.equals(id))).go();
  }
}

final fuelRepositoryProvider = Provider<FuelRepository>(
  (ref) => FuelRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
  ),
);
