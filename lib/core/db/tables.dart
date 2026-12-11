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

  /// Pause window as Kathmandu 'YYYY-MM-DD' day keys (both inclusive), or
  /// null. Added in schema v7; a paused day does not count in the engine.
  TextColumn get pausedFrom => text().nullable()();
  TextColumn get pausedUntil => text().nullable()();

  /// "Done by Focus": minutes of focus that tick this habit. Added in
  /// schema v8; null until the habit opts in.
  IntColumn get focusMinutes => integer().nullable()();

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

/// A weekly recurring plan entry — a class, a training session, an exam
/// block or anything else that repeats on chosen weekdays. Added in schema
/// v4. `startMinute`/`endMinute` are integer minutes since midnight in
/// Asia/Kathmandu (0 … 1440), never timestamps; `weekdayMask` uses the same
/// Mon=1 … Sun=64 bits as `habits.scheduleMask`. `validFrom`/`validUntil`
/// are inclusive 'YYYY-MM-DD' day keys (a semester window) and `archivedAt`
/// is a soft delete.
@TableIndex(name: 'idx_plan_items_archived', columns: {#archivedAt})
class PlanItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get kind => text()();
  /// Mon=1 … Sun=64 bitmask. No default and a 1..127 CHECK: an entry with
  /// no weekdays would never appear anywhere, so the DB refuses it.
  IntColumn get weekdayMask => integer()();
  IntColumn get startMinute => integer()();
  IntColumn get endMinute => integer()();
  TextColumn get location => text().nullable()();
  TextColumn get note => text().nullable()();
  TextColumn get validFrom => text().nullable()();
  TextColumn get validUntil => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get archivedAt => integer().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  List<String> get customConstraints => [
    "CHECK (kind IN ('class', 'training', 'exam', 'other'))",
    'CHECK (weekday_mask >= 1 AND weekday_mask <= 127)',
    'CHECK (start_minute >= 0 AND start_minute <= 1439)',
    'CHECK (end_minute >= 1 AND end_minute <= 1440)',
    'CHECK (end_minute > start_minute)',
  ];
}

/// A one-off plan entry on one day (an exam, an appointment). Added in
/// schema v4. Same minute and date rules as [PlanItems]; no weekday mask
/// and no semester window because a one-off happens exactly once.
@TableIndex(name: 'idx_plan_events_day', columns: {#day})
class PlanEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get kind => text()();
  TextColumn get day => text()();
  IntColumn get startMinute => integer()();
  IntColumn get endMinute => integer()();
  TextColumn get location => text().nullable()();
  TextColumn get note => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  List<String> get customConstraints => [
    "CHECK (kind IN ('class', 'training', 'exam', 'other'))",
    'CHECK (start_minute >= 0 AND start_minute <= 1439)',
    'CHECK (end_minute >= 1 AND end_minute <= 1440)',
    'CHECK (end_minute > start_minute)',
  ];
}

/// One to-do on the Today tab. Added in schema v5.
///
/// `dueDay` is a 'YYYY-MM-DD' Kathmandu day key or null (no date); `doneAt`
/// is UTC milliseconds (null = still open), the same instant encoding as
/// [Habits.createdAt]. Titles are 1..120 characters — enforced by the DB so
/// an empty row can never exist.
@TableIndex(name: 'idx_todos_done_at', columns: {#doneAt})
@TableIndex(name: 'idx_todos_due_day', columns: {#dueDay})
class Todos extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get dueDay => text().nullable()();
  IntColumn get doneAt => integer().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  List<String> get customConstraints => [
    'CHECK (length(title) BETWEEN 1 AND 120)',
  ];
}

/// One step of a "steps" habit ("Water", "Stretch", …). Added in schema v5.
///
/// A steps habit keeps `habits.kind = 'count'` and `habits.target` = the
/// number of ACTIVE steps; this table is the checklist behind it. `archivedAt`
/// is a soft delete so removing a step never erases its history, and a hard
/// habit delete cascades here.
@TableIndex(name: 'idx_habit_steps_habit', columns: {#habitId})
class HabitSteps extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get habitId =>
      integer().references(Habits, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get archivedAt => integer().nullable()();

  @override
  List<String> get customConstraints => [
    'CHECK (length(title) BETWEEN 1 AND 60)',
  ];
}

/// Key/value app settings the user can change (Appearance theme and custom
/// colours). Added in schema v6.
///
/// Separate from [AppMeta], which holds internal bookkeeping: these values
/// are user preferences and a backup must carry them.
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// One checked step on one day. Added in schema v5.
///
/// `habit_logs.value` is kept in sync with this table (count of rows for the
/// habit + day) inside the same transaction, so the engine never has to know
/// about steps. UNIQUE(stepId, day) makes a step idempotent per day.
@TableIndex(
  name: 'idx_habit_step_logs_habit_day',
  columns: {#habitId, #day},
)
class HabitStepLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get stepId =>
      integer().references(HabitSteps, #id, onDelete: KeyAction.cascade)();
  IntColumn get habitId =>
      integer().references(Habits, #id, onDelete: KeyAction.cascade)();
  TextColumn get day => text()();
  IntColumn get createdAt => integer()();

  @override
  List<Set<Column>>? get uniqueKeys => [
    {stepId, day},
  ];
}

/// One user note, optionally tagged to a habit or a Kathmandu day. Added in
/// schema v8. `createdAt`/`updatedAt` are UTC milliseconds like every other
/// instant; `dayKey` is a 'YYYY-MM-DD' Kathmandu day key or null.
/// `habitId` uses ON DELETE SET NULL so deleting a habit never erases a
/// note. Notes never leave the phone except inside the user's own backup.
@TableIndex(name: 'idx_notes_updated', columns: {#updatedAt})
@TableIndex(name: 'idx_notes_habit', columns: {#habitId})
@TableIndex(name: 'idx_notes_day', columns: {#dayKey})
class Notes extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get body => text().withDefault(const Constant(''))();
  IntColumn get pinned => integer().withDefault(const Constant(0))();
  IntColumn get habitId => integer()
      .nullable()
      .references(Habits, #id, onDelete: KeyAction.setNull)();
  TextColumn get dayKey => text().nullable()();

  @override
  List<String> get customConstraints => [
    'CHECK (pinned IN (0, 1))',
  ];
}

/// One focus timer run (Timer, Pomodoro round or Flowtime session). Added in
/// schema v8. `startedAt`/`endedAt` are UTC milliseconds; `endedAt` null
/// means the session is still running or the app was killed mid-session —
/// elapsed time is always derived from `startedAt`. `plannedMin` is null
/// for Flowtime. `habitId` uses ON DELETE SET NULL like [Notes].
@TableIndex(name: 'idx_focus_sessions_started', columns: {#startedAt})
class FocusSessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get startedAt => integer()();
  IntColumn get endedAt => integer().nullable()();
  IntColumn get plannedMin => integer().nullable()();
  TextColumn get mode => text()();
  IntColumn get habitId => integer()
      .nullable()
      .references(Habits, #id, onDelete: KeyAction.setNull)();
  IntColumn get completed => integer().withDefault(const Constant(0))();

  @override
  List<String> get customConstraints => [
    "CHECK (mode IN ('timer', 'pomodoro', 'flowtime'))",
    'CHECK (completed IN (0, 1))',
  ];
}
