import 'dart:async';
import 'dart:convert';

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
  TextColumn get payerId => text().nullable()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get categoryName => text().nullable()();
  DateTimeColumn get createdAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached expense categories scoped by `household_id`.
class CachedExpenseCategories extends Table {
  TextColumn get id => text()();
  TextColumn get householdId => text()();
  TextColumn get name => text()();
  TextColumn get icon => text().nullable()();
  TextColumn get color => text().nullable()();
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

/// Cached shopping lists scoped by `household_id`.
class CachedShoppingLists extends Table {
  TextColumn get id => text()();
  TextColumn get householdId => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached shopping list items scoped by `household_id` and `list_id`.
class CachedShoppingListItems extends Table {
  TextColumn get id => text()();
  TextColumn get listId => text()();
  TextColumn get householdId => text()();
  TextColumn get addedBy => text().nullable()();
  TextColumn get itemName => text()();
  TextColumn get quantity => text().nullable()();
  TextColumn get category => text().nullable()();
  BoolColumn get isPurchased => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached inventory categories scoped by `household_id`.
class CachedInventoryCategories extends Table {
  TextColumn get id => text()();
  TextColumn get householdId => text()();
  TextColumn get name => text()();
  TextColumn get icon => text().nullable()();
  DateTimeColumn get createdAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached inventory items scoped by `household_id`.
class CachedInventoryItems extends Table {
  TextColumn get id => text()();
  TextColumn get householdId => text()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get categoryName => text().nullable()();
  TextColumn get name => text()();
  TextColumn get brand => text().nullable()();
  RealColumn get currentQuantity => real()();
  TextColumn get unit => text()();
  RealColumn get minimumThreshold => real()();
  TextColumn get expirationDate => text().nullable()();
  TextColumn get location => text().nullable()();
  DateTimeColumn get lastRestockedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached maintenance assets scoped by `household_id`.
class CachedAssets extends Table {
  TextColumn get id => text()();
  TextColumn get householdId => text()();
  TextColumn get name => text()();
  TextColumn get category => text()();
  TextColumn get modelNumber => text().nullable()();
  TextColumn get serialNumber => text().nullable()();
  TextColumn get purchaseDate => text().nullable()();
  TextColumn get warrantyExpiry => text().nullable()();
  TextColumn get location => text().nullable()();
  TextColumn get manualUrl => text().nullable()();
  TextColumn get createdBy => text().nullable()();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached maintenance logs scoped by `household_id` and `asset_id`.
class CachedMaintenanceLogs extends Table {
  TextColumn get id => text()();
  TextColumn get assetId => text()();
  TextColumn get householdId => text()();
  TextColumn get taskName => text()();
  TextColumn get performedBy => text().nullable()();
  TextColumn get serviceDate => text().nullable()();
  RealColumn get cost => real().nullable()();
  TextColumn get notes => text().nullable()();
  TextColumn get nextServiceDate => text().nullable()();
  TextColumn get createdBy => text().nullable()();
  DateTimeColumn get createdAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached household documents scoped by `household_id`.
class CachedDocuments extends Table {
  TextColumn get id => text()();
  TextColumn get householdId => text()();
  TextColumn get title => text()();
  TextColumn get category => text()();
  TextColumn get fileUrl => text()();
  TextColumn get fileKey => text()();
  TextColumn get relatedType => text().nullable()();
  TextColumn get relatedId => text().nullable()();
  TextColumn get createdBy => text().nullable()();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();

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
    CachedExpenseCategories,
    CachedBudgets,
    CachedShoppingLists,
    CachedShoppingListItems,
    CachedInventoryCategories,
    CachedInventoryItems,
    CachedAssets,
    CachedMaintenanceLogs,
    CachedDocuments,
    PendingSyncOperations,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'homeos_cache'));

  /// In-memory SQLite database for automated tests.
  AppDatabase.inMemory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 7;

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
      if (from < 3) {
        await m.createTable(cachedShoppingLists);
        await m.createTable(cachedShoppingListItems);
      }
      if (from < 4) {
        await m.addColumn(cachedExpenses, cachedExpenses.payerId);
        await m.addColumn(cachedExpenses, cachedExpenses.categoryId);
        await m.createTable(cachedExpenseCategories);
      }
      if (from < 5) {
        await m.createTable(cachedInventoryCategories);
        await m.createTable(cachedInventoryItems);
      }
      if (from < 6) {
        await m.createTable(cachedAssets);
        await m.createTable(cachedMaintenanceLogs);
      }
      if (from < 7) {
        await m.createTable(cachedDocuments);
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
    List<String>? entityTypes,
  }) {
    final query = select(pendingSyncOperations)
      ..where((t) {
        final matchHousehold = t.householdId.equals(householdId);
        if (entityTypes != null) {
          return matchHousehold & t.entityType.isIn(entityTypes);
        }
        if (entityType != null) {
          return matchHousehold & t.entityType.equals(entityType);
        }
        return matchHousehold;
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

  /// Watches cached tasks belonging to [householdId] for reactive updates.
  Stream<List<CachedTask>> watchTasksForHousehold(String householdId) {
    return Stream.multi((controller) {
      var cancelled = false;
      Future<void> emitCurrent() async {
        final rows = await getTasksForHousehold(householdId);
        if (!cancelled && !controller.isClosed) {
          controller.add(rows);
        }
      }

      unawaited(emitCurrent());
      final sub = tableUpdates(TableUpdateQuery.onTable(cachedTasks)).listen((
        _,
      ) {
        if (!cancelled) {
          unawaited(emitCurrent());
        }
      });
      controller.onCancel = () async {
        cancelled = true;
        await sub.cancel();
      };
    });
  }

  /// Watches cached tasks, assets, and maintenance logs for [householdId].
  Stream<
    ({
      List<CachedTask> tasks,
      List<CachedAsset> assets,
      List<CachedMaintenanceLog> maintenanceLogs,
    })
  >
  watchLocalReminderSnapshot(String householdId) {
    return Stream.multi((controller) {
      var cancelled = false;
      Future<void> emitCurrent() async {
        final tasks = await getTasksForHousehold(householdId);
        final assets = await getAssetsForHousehold(householdId);
        final maintenanceLogs = await getMaintenanceLogsForHousehold(
          householdId,
        );
        if (!cancelled && !controller.isClosed) {
          controller.add((
            tasks: tasks,
            assets: assets,
            maintenanceLogs: maintenanceLogs,
          ));
        }
      }

      unawaited(emitCurrent());
      final sub = tableUpdates(
        TableUpdateQuery.onAllTables([
          cachedTasks,
          cachedAssets,
          cachedMaintenanceLogs,
        ]),
      ).listen((_) {
        if (!cancelled) {
          unawaited(emitCurrent());
        }
      });
      controller.onCancel = () async {
        cancelled = true;
        await sub.cancel();
      };
    });
  }

  /// Returns cached expenses belonging to [householdId], newest first.
  Future<List<CachedExpense>> getExpensesForHousehold(String householdId) {
    return (select(cachedExpenses)
          ..where((t) => t.householdId.equals(householdId))
          ..orderBy([(t) => OrderingTerm.desc(t.date)]))
        .get();
  }

  /// Inserts or updates a single expense row in the local cache.
  Future<void> upsertExpense(CachedExpensesCompanion expense) {
    return into(cachedExpenses).insertOnConflictUpdate(expense);
  }

  /// Deletes a single cached expense scoped by [householdId].
  Future<int> deleteExpense({
    required String householdId,
    required String expenseId,
  }) {
    return (delete(cachedExpenses)..where(
          (t) => t.householdId.equals(householdId) & t.id.equals(expenseId),
        ))
        .go();
  }

  /// Inserts or updates a single budget row in the local cache.
  Future<void> upsertBudget(CachedBudgetsCompanion budget) {
    return into(cachedBudgets).insertOnConflictUpdate(budget);
  }

  /// Replaces a locally generated expense ID with its synced server row.
  Future<void> replaceExpenseId({
    required String localId,
    required CachedExpensesCompanion syncedExpense,
  }) {
    return transaction(() async {
      await (delete(cachedExpenses)..where((t) => t.id.equals(localId))).go();
      await into(cachedExpenses).insertOnConflictUpdate(syncedExpense);
    });
  }

  /// Replaces cached expense categories for [householdId] atomically.
  Future<void> replaceExpenseCategoriesForHousehold(
    String householdId,
    List<CachedExpenseCategoriesCompanion> rows,
  ) {
    return transaction(() async {
      await (delete(
        cachedExpenseCategories,
      )..where((t) => t.householdId.equals(householdId))).go();
      if (rows.isNotEmpty) {
        await batch((b) => b.insertAll(cachedExpenseCategories, rows));
      }
    });
  }

  /// Returns cached expense categories for [householdId] sorted by name.
  Future<List<CachedExpenseCategory>> getExpenseCategoriesForHousehold(
    String householdId,
  ) {
    return (select(cachedExpenseCategories)
          ..where((t) => t.householdId.equals(householdId))
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
  }

  /// Replaces cached expenses, budgets, and categories for [householdId].
  Future<void> replaceExpensesDataForHousehold({
    required String householdId,
    required List<CachedExpensesCompanion> expenses,
    required List<CachedBudgetsCompanion> budgets,
    required List<CachedExpenseCategoriesCompanion> categories,
  }) {
    return transaction(() async {
      await (delete(
        cachedExpenses,
      )..where((t) => t.householdId.equals(householdId))).go();
      await (delete(
        cachedBudgets,
      )..where((t) => t.householdId.equals(householdId))).go();
      await (delete(
        cachedExpenseCategories,
      )..where((t) => t.householdId.equals(householdId))).go();

      await batch((b) {
        if (expenses.isNotEmpty) b.insertAll(cachedExpenses, expenses);
        if (budgets.isNotEmpty) b.insertAll(cachedBudgets, budgets);
        if (categories.isNotEmpty) {
          b.insertAll(cachedExpenseCategories, categories);
        }
      });
    });
  }

  /// Returns cached budgets belonging to [householdId].
  Future<List<CachedBudget>> getBudgetsForHousehold(String householdId) {
    return (select(
      cachedBudgets,
    )..where((t) => t.householdId.equals(householdId))).get();
  }

  /// Replaces cached shopping lists and items for [householdId] atomically.
  Future<void> replaceShoppingDataForHousehold({
    required String householdId,
    required List<CachedShoppingListsCompanion> lists,
    required List<CachedShoppingListItemsCompanion> items,
  }) {
    return transaction(() async {
      await (delete(
        cachedShoppingListItems,
      )..where((t) => t.householdId.equals(householdId))).go();
      await (delete(
        cachedShoppingLists,
      )..where((t) => t.householdId.equals(householdId))).go();
      await batch((b) {
        if (lists.isNotEmpty) b.insertAll(cachedShoppingLists, lists);
        if (items.isNotEmpty) b.insertAll(cachedShoppingListItems, items);
      });
    });
  }

  /// Inserts or updates a single shopping list row in the local cache.
  Future<void> upsertShoppingList(CachedShoppingListsCompanion list) {
    return into(cachedShoppingLists).insertOnConflictUpdate(list);
  }

  /// Inserts or updates a single shopping list item row in the local cache.
  Future<void> upsertShoppingListItem(CachedShoppingListItemsCompanion item) {
    return into(cachedShoppingListItems).insertOnConflictUpdate(item);
  }

  /// Returns cached shopping lists for [householdId] newest first.
  Future<List<CachedShoppingList>> getShoppingListsForHousehold(
    String householdId,
  ) {
    return (select(cachedShoppingLists)
          ..where((t) => t.householdId.equals(householdId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  /// Returns cached shopping list items for [householdId] oldest first.
  Future<List<CachedShoppingListItem>> getShoppingItemsForHousehold(
    String householdId,
  ) {
    return (select(cachedShoppingListItems)
          ..where((t) => t.householdId.equals(householdId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  /// Replaces a local shopping list ID and updates child items and queued ops.
  Future<void> replaceShoppingListId({
    required String householdId,
    required String localListId,
    required CachedShoppingListsCompanion syncedList,
  }) {
    final syncedListId = syncedList.id.value;
    return transaction(() async {
      await (delete(
        cachedShoppingLists,
      )..where((t) => t.id.equals(localListId))).go();
      await into(cachedShoppingLists).insertOnConflictUpdate(syncedList);
      await (update(cachedShoppingListItems)..where(
            (t) =>
                t.householdId.equals(householdId) &
                t.listId.equals(localListId),
          ))
          .write(CachedShoppingListItemsCompanion(listId: Value(syncedListId)));
      await remapPendingSyncEntityId(
        householdId: householdId,
        entityType: 'shopping_list',
        fromEntityId: localListId,
        toEntityId: syncedListId,
      );
      final itemOps = await getPendingSyncOperations(
        householdId,
        entityType: 'shopping_list_item',
      );
      for (final op in itemOps) {
        final decoded = jsonDecode(op.payload);
        if (decoded is Map && decoded['list_id'] == localListId) {
          final updatedPayload = Map<String, dynamic>.from(decoded);
          updatedPayload['list_id'] = syncedListId;
          await (update(pendingSyncOperations)
                ..where((t) => t.id.equals(op.id)))
              .write(
                PendingSyncOperationsCompanion(
                  payload: Value(jsonEncode(updatedPayload)),
                ),
              );
        }
      }
    });
  }

  /// Replaces a locally generated shopping item ID with its synced server row.
  Future<void> replaceShoppingItemId({
    required String localItemId,
    required CachedShoppingListItemsCompanion syncedItem,
  }) {
    return transaction(() async {
      await (delete(
        cachedShoppingListItems,
      )..where((t) => t.id.equals(localItemId))).go();
      await into(cachedShoppingListItems).insertOnConflictUpdate(syncedItem);
    });
  }

  /// Deletes a cached shopping list and its child items scoped by [householdId].
  Future<void> deleteShoppingList({
    required String householdId,
    required String listId,
  }) {
    return transaction(() async {
      await (delete(cachedShoppingListItems)..where(
            (t) =>
                t.householdId.equals(householdId) & t.listId.equals(listId),
          ))
          .go();
      await (delete(cachedShoppingLists)..where(
            (t) => t.householdId.equals(householdId) & t.id.equals(listId),
          ))
          .go();
    });
  }

  /// Deletes a single cached shopping list item scoped by [householdId].
  Future<int> deleteShoppingListItem({
    required String householdId,
    required String itemId,
  }) {
    return (delete(cachedShoppingListItems)..where(
          (t) => t.householdId.equals(householdId) & t.id.equals(itemId),
        ))
        .go();
  }

  /// Deletes queued sync operations for [listId] and all of its child items.
  Future<void> deletePendingSyncOperationsForShoppingList({
    required String householdId,
    required String listId,
    Iterable<String> itemIds = const [],
  }) {
    return transaction(() async {
      final cachedChildRows =
          await (select(cachedShoppingListItems)..where(
                (t) =>
                    t.householdId.equals(householdId) &
                    t.listId.equals(listId),
              ))
              .get();
      final childItemIds = <String>{
        ...itemIds,
        for (final row in cachedChildRows) row.id,
      };
      await deletePendingSyncOperationsForEntity(
        householdId: householdId,
        entityType: 'shopping_list',
        entityId: listId,
      );
      final itemOps = await getPendingSyncOperations(
        householdId,
        entityType: 'shopping_list_item',
      );
      for (final op in itemOps) {
        var belongsToList = childItemIds.contains(op.entityId);
        if (!belongsToList) {
          try {
            final decoded = jsonDecode(op.payload);
            belongsToList = decoded is Map && decoded['list_id'] == listId;
          } catch (_) {
            belongsToList = false;
          }
        }
        if (belongsToList) {
          await deletePendingSyncOperation(op.id);
        }
      }
    });
  }

  /// Replaces cached inventory items and categories for [householdId].
  Future<void> replaceInventoryDataForHousehold({
    required String householdId,
    required List<CachedInventoryItemsCompanion> items,
    required List<CachedInventoryCategoriesCompanion> categories,
  }) {
    return transaction(() async {
      await (delete(
        cachedInventoryItems,
      )..where((t) => t.householdId.equals(householdId))).go();
      await (delete(
        cachedInventoryCategories,
      )..where((t) => t.householdId.equals(householdId))).go();
      await batch((b) {
        if (categories.isNotEmpty) {
          b.insertAll(cachedInventoryCategories, categories);
        }
        if (items.isNotEmpty) b.insertAll(cachedInventoryItems, items);
      });
    });
  }

  /// Inserts or updates a single inventory item in the local cache.
  Future<void> upsertInventoryItem(CachedInventoryItemsCompanion item) {
    return into(cachedInventoryItems).insertOnConflictUpdate(item);
  }

  /// Inserts or updates a single inventory category in the local cache.
  Future<void> upsertInventoryCategory(
    CachedInventoryCategoriesCompanion category,
  ) {
    return into(cachedInventoryCategories).insertOnConflictUpdate(category);
  }

  /// Returns cached inventory items for [householdId] sorted by name.
  Future<List<CachedInventoryItem>> getInventoryItemsForHousehold(
    String householdId,
  ) {
    return (select(cachedInventoryItems)
          ..where((t) => t.householdId.equals(householdId))
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
  }

  /// Returns cached inventory categories for [householdId] sorted by name.
  Future<List<CachedInventoryCategory>> getInventoryCategoriesForHousehold(
    String householdId,
  ) {
    return (select(cachedInventoryCategories)
          ..where((t) => t.householdId.equals(householdId))
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
  }

  /// Replaces a locally generated inventory item ID with its synced row.
  Future<void> replaceInventoryItemId({
    required String localId,
    required CachedInventoryItemsCompanion syncedItem,
  }) {
    return transaction(() async {
      await (delete(cachedInventoryItems)..where((t) => t.id.equals(localId)))
          .go();
      await into(cachedInventoryItems).insertOnConflictUpdate(syncedItem);
    });
  }

  /// Deletes a single cached inventory item scoped by [householdId].
  Future<int> deleteInventoryItem({
    required String householdId,
    required String itemId,
  }) {
    return (delete(cachedInventoryItems)..where(
          (t) => t.householdId.equals(householdId) & t.id.equals(itemId),
        ))
        .go();
  }

  /// Replaces cached maintenance assets and logs for [householdId].
  Future<void> replaceMaintenanceDataForHousehold({
    required String householdId,
    required List<CachedAssetsCompanion> assets,
    required List<CachedMaintenanceLogsCompanion> logs,
  }) {
    return transaction(() async {
      await (delete(
        cachedMaintenanceLogs,
      )..where((t) => t.householdId.equals(householdId))).go();
      await (delete(
        cachedAssets,
      )..where((t) => t.householdId.equals(householdId))).go();
      await batch((b) {
        if (assets.isNotEmpty) b.insertAll(cachedAssets, assets);
        if (logs.isNotEmpty) b.insertAll(cachedMaintenanceLogs, logs);
      });
    });
  }

  /// Inserts or updates a single maintenance asset in the local cache.
  Future<void> upsertAsset(CachedAssetsCompanion asset) {
    return into(cachedAssets).insertOnConflictUpdate(asset);
  }

  /// Inserts or updates a single maintenance log in the local cache.
  Future<void> upsertMaintenanceLog(CachedMaintenanceLogsCompanion log) {
    return into(cachedMaintenanceLogs).insertOnConflictUpdate(log);
  }

  /// Returns cached maintenance assets for [householdId] sorted by name.
  Future<List<CachedAsset>> getAssetsForHousehold(String householdId) {
    return (select(cachedAssets)
          ..where((t) => t.householdId.equals(householdId))
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
  }

  /// Returns cached maintenance logs for [householdId], most recent first.
  Future<List<CachedMaintenanceLog>> getMaintenanceLogsForHousehold(
    String householdId,
  ) {
    return (select(cachedMaintenanceLogs)
          ..where((t) => t.householdId.equals(householdId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.serviceDate),
            (t) => OrderingTerm.desc(t.createdAt),
          ]))
        .get();
  }

  /// Replaces a local asset ID and updates child logs and queued sync ops.
  Future<void> replaceAssetId({
    required String householdId,
    required String localAssetId,
    required CachedAssetsCompanion syncedAsset,
  }) {
    final syncedAssetId = syncedAsset.id.value;
    return transaction(() async {
      await (delete(cachedAssets)..where((t) => t.id.equals(localAssetId)))
          .go();
      await into(cachedAssets).insertOnConflictUpdate(syncedAsset);
      await (update(cachedMaintenanceLogs)..where(
            (t) =>
                t.householdId.equals(householdId) &
                t.assetId.equals(localAssetId),
          ))
          .write(CachedMaintenanceLogsCompanion(assetId: Value(syncedAssetId)));
      await remapPendingSyncEntityId(
        householdId: householdId,
        entityType: 'maintenance_asset',
        fromEntityId: localAssetId,
        toEntityId: syncedAssetId,
      );
      final logOps = await getPendingSyncOperations(
        householdId,
        entityType: 'maintenance_log',
      );
      for (final op in logOps) {
        final decoded = jsonDecode(op.payload);
        if (decoded is Map && decoded['asset_id'] == localAssetId) {
          final updatedPayload = Map<String, dynamic>.from(decoded);
          updatedPayload['asset_id'] = syncedAssetId;
          await (update(pendingSyncOperations)
                ..where((t) => t.id.equals(op.id)))
              .write(
                PendingSyncOperationsCompanion(
                  payload: Value(jsonEncode(updatedPayload)),
                ),
              );
        }
      }
    });
  }

  /// Deletes a cached asset and its child logs scoped by [householdId].
  Future<void> deleteAsset({
    required String householdId,
    required String assetId,
  }) {
    return transaction(() async {
      await (delete(cachedMaintenanceLogs)..where(
            (t) =>
                t.householdId.equals(householdId) & t.assetId.equals(assetId),
          ))
          .go();
      await (delete(cachedAssets)..where(
            (t) => t.householdId.equals(householdId) & t.id.equals(assetId),
          ))
          .go();
    });
  }

  /// Deletes queued sync operations for [assetId] and all of its child logs.
  Future<void> deletePendingSyncOperationsForAsset({
    required String householdId,
    required String assetId,
    Iterable<String> logIds = const [],
  }) {
    return transaction(() async {
      final cachedChildRows =
          await (select(cachedMaintenanceLogs)..where(
                (t) =>
                    t.householdId.equals(householdId) &
                    t.assetId.equals(assetId),
              ))
              .get();
      final childLogIds = <String>{
        ...logIds,
        for (final row in cachedChildRows) row.id,
      };
      await deletePendingSyncOperationsForEntity(
        householdId: householdId,
        entityType: 'maintenance_asset',
        entityId: assetId,
      );
      final logOps = await getPendingSyncOperations(
        householdId,
        entityType: 'maintenance_log',
      );
      for (final op in logOps) {
        var belongsToAsset = childLogIds.contains(op.entityId);
        if (!belongsToAsset) {
          try {
            final decoded = jsonDecode(op.payload);
            belongsToAsset = decoded is Map && decoded['asset_id'] == assetId;
          } catch (_) {
            belongsToAsset = false;
          }
        }
        if (belongsToAsset) {
          await deletePendingSyncOperation(op.id);
        }
      }
    });
  }

  /// Replaces a locally generated maintenance log ID with its synced row.
  Future<void> replaceMaintenanceLogId({
    required String localId,
    required CachedMaintenanceLogsCompanion syncedLog,
  }) {
    return transaction(() async {
      await (delete(
        cachedMaintenanceLogs,
      )..where((t) => t.id.equals(localId))).go();
      await into(cachedMaintenanceLogs).insertOnConflictUpdate(syncedLog);
    });
  }

  /// Deletes a single cached maintenance log scoped by [householdId].
  Future<int> deleteMaintenanceLog({
    required String householdId,
    required String logId,
  }) {
    return (delete(cachedMaintenanceLogs)..where(
          (t) => t.householdId.equals(householdId) & t.id.equals(logId),
        ))
        .go();
  }

  /// Replaces all cached documents for [householdId].
  Future<void> replaceDocumentsForHousehold(
    String householdId,
    List<CachedDocumentsCompanion> rows,
  ) {
    return transaction(() async {
      await (delete(
        cachedDocuments,
      )..where((t) => t.householdId.equals(householdId))).go();
      if (rows.isNotEmpty) {
        await batch((batch) => batch.insertAll(cachedDocuments, rows));
      }
    });
  }

  /// Inserts or updates a single cached document.
  Future<int> upsertDocument(CachedDocumentsCompanion document) {
    return into(cachedDocuments).insertOnConflictUpdate(document);
  }

  /// Returns cached documents for [householdId], sorted newest first.
  Future<List<CachedDocument>> getDocumentsForHousehold(String householdId) {
    return (select(cachedDocuments)
          ..where((t) => t.householdId.equals(householdId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.createdAt),
            (t) => OrderingTerm.asc(t.title),
          ]))
        .get();
  }

  /// Deletes a single cached document scoped by [householdId].
  Future<int> deleteDocument({
    required String householdId,
    required String documentId,
  }) {
    return (delete(cachedDocuments)..where(
          (t) => t.householdId.equals(householdId) & t.id.equals(documentId),
        ))
        .go();
  }
}
