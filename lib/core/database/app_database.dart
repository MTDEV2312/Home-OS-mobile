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
    PendingSyncOperations,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'homeos_cache'));

  /// In-memory SQLite database for automated tests.
  AppDatabase.inMemory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 5;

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
}
