import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/features/fuel/data/fuel_repository.dart';

void main() {
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  late AppDatabase db;
  late FuelRepository repo;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    repo = FuelRepository(db, () => fixedInstant);
  });

  tearDown(() => db.close());

  test('upsertWeightEntry keeps one row per day', () async {
    await repo.upsertWeightEntry(day: '2026-03-10', weightGrams: 70000);
    await repo.upsertWeightEntry(day: '2026-03-10', weightGrams: 70100);
    await repo.upsertWeightEntry(day: '2026-03-11', weightGrams: 69900);
    final entries = await db.select(db.weightEntries).get();
    expect(entries, hasLength(2));
    final day10 = entries.singleWhere((e) => e.day == '2026-03-10');
    expect(day10.weightGrams, 70100);
  });

  test('watchWeightEntries emits newest day first', () async {
    final emissions = <List<WeightEntry>>[];
    final sub = repo.watchWeightEntries().listen(emissions.add);
    addTearDown(sub.cancel);

    await repo.upsertWeightEntry(day: '2026-03-10', weightGrams: 70000);
    await repo.upsertWeightEntry(day: '2026-03-12', weightGrams: 69900);
    await pumpEventQueue();
    expect(emissions.last.map((e) => e.day), ['2026-03-12', '2026-03-10']);
  });

  test('addFoodEntry stores macros and clock-based createdAt', () async {
    final id = await repo.addFoodEntry(
      day: '2026-03-11',
      meal: 'lunch',
      name: 'Dal bhat',
      kcal: 650,
      proteinG: 25.5,
      carbsG: 80,
      fatG: 20.25,
    );
    final entry = await (db.select(
      db.foodEntries,
    )..where((t) => t.id.equals(id))).getSingle();
    expect(entry.meal, 'lunch');
    expect(entry.kcal, 650);
    expect(entry.proteinG, 25.5);
    expect(entry.createdAt, fixedInstant.millisecondsSinceEpoch);
  });

  test('watchFoodEntries filters by day', () async {
    await repo.addFoodEntry(
      day: '2026-03-10',
      meal: 'breakfast',
      name: 'Toast',
      kcal: 200,
    );
    await repo.addFoodEntry(
      day: '2026-03-11',
      meal: 'dinner',
      name: 'Soup',
      kcal: 300,
    );
    final dayEntries = await repo.watchFoodEntries(day: '2026-03-11').first;
    expect(dayEntries, hasLength(1));
    expect(dayEntries.single.name, 'Soup');
  });

  test('updateFoodEntry and deleteFoodEntry', () async {
    final id = await repo.addFoodEntry(
      day: '2026-03-11',
      meal: 'snack',
      name: 'Apple',
      kcal: 95,
    );
    await repo.updateFoodEntry(id, kcal: 100, proteinG: const Value(0.5));
    var entry = await (db.select(
      db.foodEntries,
    )..where((t) => t.id.equals(id))).getSingle();
    expect(entry.kcal, 100);
    expect(entry.proteinG, 0.5);
    expect(entry.name, 'Apple'); // untouched fields preserved

    await repo.deleteFoodEntry(id);
    expect(await db.select(db.foodEntries).get(), isEmpty);
  });

  test('updateFoodEntry clears macros with Value(null), keeps with absent',
      () async {
    final id = await repo.addFoodEntry(
      day: '2026-03-11',
      meal: 'snack',
      name: 'Yogurt',
      kcal: 150,
      proteinG: 10,
      carbsG: 12,
      fatG: 4,
    );

    // Omitting macro params leaves them unchanged.
    await repo.updateFoodEntry(id, kcal: 160);
    var entry = await (db.select(
      db.foodEntries,
    )..where((t) => t.id.equals(id))).getSingle();
    expect(entry.proteinG, 10);
    expect(entry.carbsG, 12);
    expect(entry.fatG, 4);

    // Value(null) clears the macro to NULL.
    await repo.updateFoodEntry(
      id,
      proteinG: const Value(null),
      fatG: const Value(null),
    );
    entry = await (db.select(
      db.foodEntries,
    )..where((t) => t.id.equals(id))).getSingle();
    expect(entry.proteinG, isNull);
    expect(entry.carbsG, 12); // not mentioned -> unchanged
    expect(entry.fatG, isNull);
  });
}
