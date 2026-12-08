part of 'app_database.dart';

/// Small key/value store for app-level metadata (schema markers, first-run
/// flags, cached settings).
class AppMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// One row per habit the user tracks. `kind` is 'check' | 'count' |
/// 'duration'; `target`/`unit` apply to count and duration habits.
/// `scheduleMask` is a bitmask Mon=1 … Sun=64 (127 = every day).
/// `archivedAt` is a soft delete — archived habits keep their logs.
class Habits extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get icon => text().nullable()();
  TextColumn get kind => text()();
  IntColumn get target => integer().nullable()();
  TextColumn get unit => text().nullable()();
  IntColumn get scheduleMask => integer().withDefault(const Constant(127))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get archivedAt => integer().nullable()();

  @override
  List<String> get customConstraints => [
    "CHECK (kind IN ('check', 'count', 'duration'))",
  ];
}

/// One row per habit per day — "did it / how much". `value` is 1 for check
/// habits. UNIQUE(habitId, day): at most one log per habit per day.
@TableIndex(name: 'idx_habit_logs_day', columns: {#day})
@TableIndex(name: 'idx_habit_logs_habit_day', columns: {#habitId, #day})
class HabitLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get habitId =>
      integer().references(Habits, #id, onDelete: KeyAction.cascade)();
  TextColumn get day => text()();
  IntColumn get value => integer()();
  TextColumn get note => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  List<Set<Column>>? get uniqueKeys => [
    {habitId, day},
  ];
}

/// Exactly one row (enforced by `id = 1`) — the user's body/goals.
class Profile extends Table {
  IntColumn get id => integer()();
  TextColumn get name => text().nullable()();
  RealColumn get heightCm => real().nullable()();
  IntColumn get birthYear => integer().nullable()();
  IntColumn get kcalTarget => integer().nullable()();
  IntColumn get proteinTargetG => integer().nullable()();
  IntColumn get updatedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (id = 1)'];
}

/// One weigh-in per day; `weightGrams` keeps grams as integers.
class WeightEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get day => text()();
  IntColumn get weightGrams => integer()();

  @override
  List<Set<Column>>? get uniqueKeys => [
    {day},
  ];
}

/// One logged food/meal item. Macro grams are nullable estimates.
@TableIndex(name: 'idx_food_entries_day', columns: {#day})
class FoodEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get day => text()();
  TextColumn get meal => text()();
  TextColumn get name => text()();
  IntColumn get kcal => integer()();
  RealColumn get proteinG => real().nullable()();
  RealColumn get carbsG => real().nullable()();
  RealColumn get fatG => real().nullable()();
  IntColumn get createdAt => integer()();

  @override
  List<String> get customConstraints => [
    "CHECK (meal IN ('breakfast', 'lunch', 'snack', 'dinner'))",
  ];
}

/// Spending/income buckets for the Wallet tab. Seeded with defaults in the
/// v1→v2 migration.
class MoneyCategories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get icon => text().nullable()();
  TextColumn get kind => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get archivedAt => integer().nullable()();

  @override
  List<String> get customConstraints => [
    "CHECK (kind IN ('expense', 'income'))",
  ];
}

/// One money movement. `amountPaisa` is always positive — `kind` carries
/// the direction. Money is integer paisa (1 NPR = 100 paisa).
@TableIndex(name: 'idx_transactions_day', columns: {#day})
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get day => text()();
  IntColumn get amountPaisa => integer()();
  TextColumn get kind => text()();
  IntColumn get categoryId => integer().references(
    MoneyCategories,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get note => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  List<String> get customConstraints => [
    "CHECK (amount_paisa > 0)",
    "CHECK (kind IN ('expense', 'income'))",
  ];
}

/// One spending budget per calendar month ('YYYY-MM').
class MonthlyBudgets extends Table {
  TextColumn get month => text()();
  IntColumn get amountPaisa => integer()();

  @override
  Set<Column> get primaryKey => {month};

  @override
  List<String> get customConstraints => [
    'CHECK (amount_paisa >= 0)',
  ];
}

/// One spending budget per expense category per month ('YYYY-MM').
/// Added in schema v3 — per-category limits had nowhere to live in v2.
@TableIndex(name: 'idx_category_budgets_month', columns: {#month})
class CategoryBudgets extends Table {
  TextColumn get month => text()();
  IntColumn get categoryId => integer().references(
    MoneyCategories,
    #id,
    onDelete: KeyAction.restrict,
  )();
  IntColumn get amountPaisa => integer()();

  @override
  Set<Column> get primaryKey => {month, categoryId};

  @override
  List<String> get customConstraints => [
    'CHECK (amount_paisa >= 0)',
  ];
}
