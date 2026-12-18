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
  TextColumn get description => text().nullable()();
  TextColumn get priority => text()();
  TextColumn get status => text()();
  TextColumn get dueDate => text().nullable()();
  TextColumn get assignedTo => text().nullable()();
  BoolColumn get isRecurring => boolean().withDefault(const Constant(false))();
  TextColumn get recurrenceRule => text().nullable()();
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

/// Generic FIFO offline mutation queue scoped by `household_id`.
class PendingSyncOperations extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get householdId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operation => text()();
  TextColumn get payload => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Local SQLite database powering HomeOS offline cache and sync queue.
@DriftDatabase(
  tables: [
    CachedHouseholds,
    CachedTasks,
    CachedExpenses,
    CachedBudgets,
    PendingSyncOperations,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'homeos_cache'));

  /// In-memory SQLite database for automated tests.
  AppDatabase.inMemory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(cachedTasks, cachedTasks.description);
        await m.addColumn(cachedTasks, cachedTasks.isRecurring);
        await m.addColumn(cachedTasks, cachedTasks.recurrenceRule);
        await m.createTable(pendingSyncOperations);
      }
    },
  );

  /// Replaces all cached household memberships for [userId].
  Future<void> replaceHouseholds(
    String userId,
    List<CachedHouseholdsCompanion> rows,
  ) {
    return transaction(() async {
      await (delete(
        cachedHouseholds,
      )..where((t) => t.userId.equals(userId))).go();
      if (rows.isNotEmpty) {
        await batch((b) => b.insertAll(cachedHouseholds, rows));
      }
    });
  }

  /// Returns all cached household memberships for [userId].
  Future<List<CachedHousehold>> getHouseholdsForUser(String userId) {
    return (select(
      cachedHouseholds,
    )..where((t) => t.userId.equals(userId))).get();
  }

  /// Replaces cached tasks, expenses, and budgets for [householdId] atomically.
  Future<void> replaceDashboardSnapshot({
    required String householdId,
    required List<CachedTasksCompanion> tasks,
    required List<CachedExpensesCompanion> expenses,
    required List<CachedBudgetsCompanion> budgets,
  }) {
    return transaction(() async {
      await (delete(
        cachedTasks,
      )..where((t) => t.householdId.equals(householdId))).go();
      await (delete(
        cachedExpenses,
      )..where((t) => t.householdId.equals(householdId))).go();
      await (delete(
        cachedBudgets,
      )..where((t) => t.householdId.equals(householdId))).go();

      await batch((b) {
        if (tasks.isNotEmpty) b.insertAll(cachedTasks, tasks);
        if (expenses.isNotEmpty) b.insertAll(cachedExpenses, expenses);
        if (budgets.isNotEmpty) b.insertAll(cachedBudgets, budgets);
      });
    });
  }

  /// Inserts or updates a single task row in the local cache.
  Future<void> upsertTask(CachedTasksCompanion task) {
    return into(cachedTasks).insertOnConflictUpdate(task);
  }

  /// Replaces cached tasks for [householdId] atomically.
  Future<void> replaceTasksForHousehold(
    String householdId,
    List<CachedTasksCompanion> rows,
  ) {
    return transaction(() async {
      await (delete(
        cachedTasks,
      )..where((t) => t.householdId.equals(householdId))).go();
      if (rows.isNotEmpty) {
        await batch((b) => b.insertAll(cachedTasks, rows));
      }
    });
  }

  /// Replaces a locally generated task ID with its synced server row.
  Future<void> replaceTaskId({
    required String localId,
    required CachedTasksCompanion syncedTask,
  }) {
    return transaction(() async {
      await (delete(cachedTasks)..where((t) => t.id.equals(localId))).go();
      await into(cachedTasks).insertOnConflictUpdate(syncedTask);
    });
  }

  /// Deletes a single cached task scoped by [householdId].
  Future<int> deleteTask({
    required String householdId,
    required String taskId,
  }) {
    return (delete(cachedTasks)..where(
          (t) => t.householdId.equals(householdId) & t.id.equals(taskId),
        ))
        .go();
  }

  /// Enqueues an offline mutation for later synchronization.
  Future<int> enqueueSyncOperation(PendingSyncOperationsCompanion op) {
    return into(pendingSyncOperations).insert(op);
  }

  /// Returns queued sync operations for [householdId] in FIFO order.
  Future<List<PendingSyncOperation>> getPendingSyncOperations(
    String householdId, {
    String? entityType,
  }) {
    final query = select(pendingSyncOperations)
      ..where((t) {
        final matchHousehold = t.householdId.equals(householdId);
        if (entityType == null) return matchHousehold;
        return matchHousehold & t.entityType.equals(entityType);
      })
      ..orderBy([(t) => OrderingTerm.asc(t.id)]);
    return query.get();
  }

  /// Removes a completed sync operation by [id].
  Future<int> deletePendingSyncOperation(int id) {
    return (delete(pendingSyncOperations)..where((t) => t.id.equals(id))).go();
  }

  /// Reassigns queued operations from a temporary [fromEntityId] to [toEntityId].
  Future<int> remapPendingSyncEntityId({
    required String householdId,
    required String entityType,
    required String fromEntityId,
    required String toEntityId,
  }) {
    return (update(pendingSyncOperations)..where(
          (t) =>
              t.householdId.equals(householdId) &
              t.entityType.equals(entityType) &
              t.entityId.equals(fromEntityId),
        ))
        .write(PendingSyncOperationsCompanion(entityId: Value(toEntityId)));
  }

  /// Deletes all queued sync operations for [entityId] in [householdId].
  Future<int> deletePendingSyncOperationsForEntity({
    required String householdId,
    required String entityType,
    required String entityId,
  }) {
    return (delete(pendingSyncOperations)..where(
          (t) =>
              t.householdId.equals(householdId) &
              t.entityType.equals(entityType) &
              t.entityId.equals(entityId),
        ))
        .go();
  }

  /// Returns cached tasks belonging to [householdId].
  Future<List<CachedTask>> getTasksForHousehold(String householdId) {
    return (select(
      cachedTasks,
    )..where((t) => t.householdId.equals(householdId))).get();
  }

  /// Returns cached expenses belonging to [householdId].
  Future<List<CachedExpense>> getExpensesForHousehold(String householdId) {
    return (select(
      cachedExpenses,
    )..where((t) => t.householdId.equals(householdId))).get();
  }

  /// Returns cached budgets belonging to [householdId].
  Future<List<CachedBudget>> getBudgetsForHousehold(String householdId) {
    return (select(
      cachedBudgets,
    )..where((t) => t.householdId.equals(householdId))).get();
  }
}
