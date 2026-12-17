import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Cached household memberships per user for offline startup.
class CachedHouseholds extends Table {
  TextColumn get userId => text()();
  TextColumn get householdId => text()();
  TextColumn get name => text()();
  TextColumn get inviteCode => text()();
  TextColumn get ownerId => text()();
  TextColumn get role => text()();
  DateTimeColumn get createdAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {userId, householdId};
}

/// Cached tasks scoped by `household_id`.
class CachedTasks extends Table {
  TextColumn get id => text()();
  TextColumn get householdId => text()();
  TextColumn get title => text()();
  TextColumn get priority => text()();
  TextColumn get status => text()();
  TextColumn get dueDate => text().nullable()();
  TextColumn get assignedTo => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached expenses scoped by `household_id`.
class CachedExpenses extends Table {
  TextColumn get id => text()();
  TextColumn get householdId => text()();
  TextColumn get description => text()();
  RealColumn get amount => real()();
  TextColumn get date => text()();
  TextColumn get categoryName => text().nullable()();
  DateTimeColumn get createdAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached budgets scoped by `household_id`.
class CachedBudgets extends Table {
  TextColumn get id => text()();
  TextColumn get householdId => text()();
  RealColumn get amount => real()();
  TextColumn get period => text()();
  TextColumn get startDate => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local SQLite database powering HomeOS offline cache and future sync queue.
@DriftDatabase(
  tables: [CachedHouseholds, CachedTasks, CachedExpenses, CachedBudgets],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'homeos_cache'));

  /// In-memory SQLite database for automated tests.
  AppDatabase.inMemory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  /// Replaces all cached household memberships for [userId].
  Future<void> replaceHouseholds(
    String userId,
    List<CachedHouseholdsCompanion> rows,
  ) {
    return transaction(() async {
      await (delete(cachedHouseholds)..where((t) => t.userId.equals(userId)))
          .go();
      if (rows.isNotEmpty) {
        await batch((b) => b.insertAll(cachedHouseholds, rows));
      }
    });
  }

  /// Returns all cached household memberships for [userId].
  Future<List<CachedHousehold>> getHouseholdsForUser(String userId) {
    return (select(cachedHouseholds)..where((t) => t.userId.equals(userId)))
        .get();
  }

  /// Replaces cached tasks, expenses, and budgets for [householdId] atomically.
  Future<void> replaceDashboardSnapshot({
    required String householdId,
    required List<CachedTasksCompanion> tasks,
    required List<CachedExpensesCompanion> expenses,
    required List<CachedBudgetsCompanion> budgets,
  }) {
    return transaction(() async {
      await (delete(cachedTasks)
            ..where((t) => t.householdId.equals(householdId)))
          .go();
      await (delete(cachedExpenses)
            ..where((t) => t.householdId.equals(householdId)))
          .go();
      await (delete(cachedBudgets)
            ..where((t) => t.householdId.equals(householdId)))
          .go();

      await batch((b) {
        if (tasks.isNotEmpty) b.insertAll(cachedTasks, tasks);
        if (expenses.isNotEmpty) b.insertAll(cachedExpenses, expenses);
        if (budgets.isNotEmpty) b.insertAll(cachedBudgets, budgets);
      });
    });
  }

  /// Returns cached tasks belonging to [householdId].
  Future<List<CachedTask>> getTasksForHousehold(String householdId) {
    return (select(cachedTasks)
          ..where((t) => t.householdId.equals(householdId)))
        .get();
  }

  /// Returns cached expenses belonging to [householdId].
  Future<List<CachedExpense>> getExpensesForHousehold(String householdId) {
    return (select(cachedExpenses)
          ..where((t) => t.householdId.equals(householdId)))
        .get();
  }

  /// Returns cached budgets belonging to [householdId].
  Future<List<CachedBudget>> getBudgetsForHousehold(String householdId) {
    return (select(cachedBudgets)
          ..where((t) => t.householdId.equals(householdId)))
        .get();
  }
}
