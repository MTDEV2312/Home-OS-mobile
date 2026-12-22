import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';

void main() {
  test('persists and isolates cached households, tasks, expenses, and budgets by household in local SQLite database', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await db.replaceHouseholds('user-1', [
      CachedHouseholdsCompanion.insert(
        userId: 'user-1',
        householdId: 'hh-1',
        name: 'Casa Norte',
        inviteCode: 'NORTE123',
        ownerId: 'user-1',
        role: 'OWNER',
      ),
      CachedHouseholdsCompanion.insert(
        userId: 'user-1',
        householdId: 'hh-2',
        name: 'Depto Centro',
        inviteCode: 'CENTRO99',
        ownerId: 'user-2',
        role: 'ADMIN',
      ),
    ]);
    await db.replaceHouseholds('user-2', [
      CachedHouseholdsCompanion.insert(
        userId: 'user-2',
        householdId: 'hh-3',
        name: 'Casa Sur',
        inviteCode: 'SUR12345',
        ownerId: 'user-2',
        role: 'OWNER',
      ),
    ]);

    final user1Households = await db.getHouseholdsForUser('user-1');
    final user2Households = await db.getHouseholdsForUser('user-2');
    expect(user1Households.map((h) => h.householdId), ['hh-1', 'hh-2']);
    expect(user2Households.map((h) => h.householdId), ['hh-3']);

    await db.replaceDashboardSnapshot(
      householdId: 'hh-1',
      tasks: [
        CachedTasksCompanion.insert(
          id: 'task-1',
          householdId: 'hh-1',
          title: 'Lavar ropa',
          priority: 'HIGH',
          status: 'PENDING',
          dueDate: const Value('2026-12-18'),
        ),
      ],
      expenses: [
        CachedExpensesCompanion.insert(
          id: 'exp-1',
          householdId: 'hh-1',
          description: 'Supermercado',
          amount: 120.5,
          date: '2026-12-16',
          categoryName: const Value('Comida'),
        ),
      ],
      budgets: [
        CachedBudgetsCompanion.insert(
          id: 'bud-1',
          householdId: 'hh-1',
          amount: 500.0,
          period: 'MONTHLY',
          startDate: '2026-12-01',
        ),
      ],
    );

    await db.replaceDashboardSnapshot(
      householdId: 'hh-2',
      tasks: [
        CachedTasksCompanion.insert(
          id: 'task-2',
          householdId: 'hh-2',
          title: 'Pagar luz',
          priority: 'MEDIUM',
          status: 'PENDING',
        ),
      ],
      expenses: [
        CachedExpensesCompanion.insert(
          id: 'exp-2',
          householdId: 'hh-2',
          description: 'Internet',
          amount: 45.0,
          date: '2026-12-15',
        ),
      ],
      budgets: [
        CachedBudgetsCompanion.insert(
          id: 'bud-2',
          householdId: 'hh-2',
          amount: 300.0,
          period: 'MONTHLY',
          startDate: '2026-12-01',
        ),
      ],
    );

    final hh1Tasks = await db.getTasksForHousehold('hh-1');
    final hh1Expenses = await db.getExpensesForHousehold('hh-1');
    final hh1Budgets = await db.getBudgetsForHousehold('hh-1');

    expect(hh1Tasks.map((t) => t.title), ['Lavar ropa']);
    expect(hh1Expenses.map((e) => e.description), ['Supermercado']);
    expect(hh1Expenses.first.amount, 120.5);
    expect(hh1Budgets.map((b) => b.amount), [500.0]);

    await db.replaceDashboardSnapshot(
      householdId: 'hh-1',
      tasks: [
        CachedTasksCompanion.insert(
          id: 'task-3',
          householdId: 'hh-1',
          title: 'Comprar pan',
          priority: 'LOW',
          status: 'PENDING',
        ),
      ],
      expenses: const [],
      budgets: const [],
    );

    expect((await db.getTasksForHousehold('hh-1')).map((t) => t.title), [
      'Comprar pan',
    ]);
    expect(await db.getExpensesForHousehold('hh-1'), isEmpty);
    expect(await db.getBudgetsForHousehold('hh-1'), isEmpty);

    expect((await db.getTasksForHousehold('hh-2')).map((t) => t.title), [
      'Pagar luz',
    ]);
    expect(
      (await db.getExpensesForHousehold('hh-2')).map((e) => e.description),
      ['Internet'],
    );
    expect((await db.getBudgetsForHousehold('hh-2')).map((b) => b.amount), [
      300.0,
    ]);
  });

  test('persists task details and generic pending sync operations isolated by household in SQLite', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await db.upsertTask(
      CachedTasksCompanion.insert(
        id: 'local-1',
        householdId: 'hh-1',
        title: 'Limpiar filtro',
        description: const Value('Usar agua tibia'),
        priority: 'HIGH',
        status: 'PENDING',
        isRecurring: const Value(true),
        recurrenceRule: const Value('Semanal'),
      ),
    );

    final cachedTasks = await db.getTasksForHousehold('hh-1');
    expect(cachedTasks.length, 1);
    expect(cachedTasks.first.description, 'Usar agua tibia');
    expect(cachedTasks.first.isRecurring, isTrue);
    expect(cachedTasks.first.recurrenceRule, 'Semanal');

    final firstOpId = await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'task',
        entityId: 'local-1',
        operation: 'CREATE',
        payload: '{"title":"Limpiar filtro"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'task',
        entityId: 'local-1',
        operation: 'UPDATE_STATUS',
        payload: '{"status":"COMPLETED"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-2',
        entityType: 'task',
        entityId: 'local-2',
        operation: 'CREATE',
        payload: '{"title":"Otro hogar"}',
      ),
    );

    final hh1Ops = await db.getPendingSyncOperations('hh-1');
    final hh2Ops = await db.getPendingSyncOperations('hh-2');
    expect(hh1Ops.map((o) => o.operation), ['CREATE', 'UPDATE_STATUS']);
    expect(hh2Ops.map((o) => o.operation), ['CREATE']);

    await db.replaceTaskId(
      localId: 'local-1',
      syncedTask: CachedTasksCompanion.insert(
        id: 'srv-1',
        householdId: 'hh-1',
        title: 'Limpiar filtro',
        description: const Value('Usar agua tibia'),
        priority: 'HIGH',
        status: 'PENDING',
        isRecurring: const Value(true),
        recurrenceRule: const Value('Semanal'),
      ),
    );
    await db.remapPendingSyncEntityId(
      householdId: 'hh-1',
      entityType: 'task',
      fromEntityId: 'local-1',
      toEntityId: 'srv-1',
    );
    await db.deletePendingSyncOperation(firstOpId);

    expect((await db.getTasksForHousehold('hh-1')).map((t) => t.id), ['srv-1']);
    final remainingHh1 = await db.getPendingSyncOperations('hh-1');
    expect(remainingHh1.length, 1);
    expect(remainingHh1.first.operation, 'UPDATE_STATUS');
    expect(remainingHh1.first.entityId, 'srv-1');
    expect((await db.getPendingSyncOperations('hh-2')).length, 1);
  });

  test('deletes cached task and removes pending sync operations for a local entity in SQLite', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await db.upsertTask(
      CachedTasksCompanion.insert(
        id: 'local-1',
        householdId: 'hh-1',
        title: 'Local borrada',
        priority: 'MEDIUM',
        status: 'PENDING',
      ),
    );
    await db.upsertTask(
      CachedTasksCompanion.insert(
        id: 'task-2',
        householdId: 'hh-1',
        title: 'Mantener',
        priority: 'HIGH',
        status: 'PENDING',
      ),
    );
    await db.upsertTask(
      CachedTasksCompanion.insert(
        id: 'task-hh2',
        householdId: 'hh-2',
        title: 'Otro hogar',
        priority: 'LOW',
        status: 'PENDING',
      ),
    );

    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'task',
        entityId: 'local-1',
        operation: 'CREATE',
        payload: '{"title":"Local borrada"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'task',
        entityId: 'local-1',
        operation: 'UPDATE',
        payload: '{"title":"Editada"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'task',
        entityId: 'task-2',
        operation: 'UPDATE_STATUS',
        payload: '{"status":"COMPLETED"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-2',
        entityType: 'task',
        entityId: 'local-1',
        operation: 'CREATE',
        payload: '{"title":"Otro hogar"}',
      ),
    );

    await db.deleteTask(householdId: 'hh-1', taskId: 'local-1');
    await db.deletePendingSyncOperationsForEntity(
      householdId: 'hh-1',
      entityType: 'task',
      entityId: 'local-1',
    );

    expect((await db.getTasksForHousehold('hh-1')).map((t) => t.id), [
      'task-2',
    ]);
    expect((await db.getTasksForHousehold('hh-2')).map((t) => t.id), [
      'task-hh2',
    ]);

    final hh1Ops = await db.getPendingSyncOperations(
      'hh-1',
      entityType: 'task',
    );
    expect(hh1Ops.length, 1);
    expect(hh1Ops.first.entityId, 'task-2');
    expect(hh1Ops.first.operation, 'UPDATE_STATUS');

    final hh2Ops = await db.getPendingSyncOperations(
      'hh-2',
      entityType: 'task',
    );
    expect(hh2Ops.length, 1);
    expect(hh2Ops.first.entityId, 'local-1');
  });

  test('persists shopping lists, items, and local list ID remapping isolated by household in SQLite', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await db.upsertShoppingList(
      CachedShoppingListsCompanion.insert(
        id: 'local-list-1',
        householdId: 'hh-1',
        name: 'Super',
      ),
    );
    await db.upsertShoppingList(
      CachedShoppingListsCompanion.insert(
        id: 'list-hh2',
        householdId: 'hh-2',
        name: 'Farmacia',
      ),
    );

    await db.upsertShoppingListItem(
      CachedShoppingListItemsCompanion.insert(
        id: 'local-item-1',
        listId: 'local-list-1',
        householdId: 'hh-1',
        addedBy: const Value('user-1'),
        itemName: 'Leche',
        quantity: const Value('2 litros'),
        category: const Value('Supermercado'),
        isPurchased: const Value(false),
      ),
    );
    await db.upsertShoppingListItem(
      CachedShoppingListItemsCompanion.insert(
        id: 'item-hh2',
        listId: 'list-hh2',
        householdId: 'hh-2',
        itemName: 'Jabón',
      ),
    );

    final op1Id = await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'shopping_list',
        entityId: 'local-list-1',
        operation: 'CREATE',
        payload: '{"name":"Super"}',
      ),
    );
    final op2Id = await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'shopping_list_item',
        entityId: 'local-item-1',
        operation: 'CREATE',
        payload: '{"list_id":"local-list-1","item_name":"Leche"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'shopping_list_item',
        entityId: 'local-item-1',
        operation: 'TOGGLE_PURCHASED',
        payload: '{"is_purchased":true}',
      ),
    );

    expect(
      (await db.getShoppingListsForHousehold('hh-1')).map((l) => l.id),
      ['local-list-1'],
    );
    expect(
      (await db.getShoppingListsForHousehold('hh-2')).map((l) => l.id),
      ['list-hh2'],
    );
    expect(
      (await db.getShoppingItemsForHousehold('hh-1')).map((i) => i.id),
      ['local-item-1'],
    );
    expect(
      (await db.getShoppingItemsForHousehold('hh-2')).map((i) => i.id),
      ['item-hh2'],
    );

    final initialOps = await db.getPendingSyncOperations(
      'hh-1',
      entityTypes: ['shopping_list', 'shopping_list_item'],
    );
    expect(initialOps.map((o) => o.operation), [
      'CREATE',
      'CREATE',
      'TOGGLE_PURCHASED',
    ]);

    await db.replaceShoppingListId(
      householdId: 'hh-1',
      localListId: 'local-list-1',
      syncedList: CachedShoppingListsCompanion.insert(
        id: 'srv-list-1',
        householdId: 'hh-1',
        name: 'Super',
      ),
    );
    await db.deletePendingSyncOperation(op1Id);

    expect(
      (await db.getShoppingListsForHousehold('hh-1')).map((l) => l.id),
      ['srv-list-1'],
    );
    expect(
      (await db.getShoppingItemsForHousehold('hh-1')).single.listId,
      'srv-list-1',
    );
    expect(
      (await db.getShoppingItemsForHousehold('hh-2')).single.listId,
      'list-hh2',
    );

    final afterListSync = await db.getPendingSyncOperations(
      'hh-1',
      entityTypes: ['shopping_list', 'shopping_list_item'],
    );
    expect(afterListSync.length, 2);
    expect(
      (jsonDecode(afterListSync.first.payload) as Map<String, dynamic>)['list_id'],
      'srv-list-1',
    );

    await db.replaceShoppingItemId(
      localItemId: 'local-item-1',
      syncedItem: CachedShoppingListItemsCompanion.insert(
        id: 'srv-item-1',
        listId: 'srv-list-1',
        householdId: 'hh-1',
        itemName: 'Leche',
        quantity: const Value('2 litros'),
        category: const Value('Supermercado'),
      ),
    );
    await db.remapPendingSyncEntityId(
      householdId: 'hh-1',
      entityType: 'shopping_list_item',
      fromEntityId: 'local-item-1',
      toEntityId: 'srv-item-1',
    );
    await db.deletePendingSyncOperation(op2Id);

    expect(
      (await db.getShoppingItemsForHousehold('hh-1')).single.id,
      'srv-item-1',
    );
    final remaining = await db.getPendingSyncOperations(
      'hh-1',
      entityTypes: ['shopping_list', 'shopping_list_item'],
    );
    expect(remaining.length, 1);
    expect(remaining.single.entityId, 'srv-item-1');
    expect(remaining.single.operation, 'TOGGLE_PURCHASED');
  });

  test('deletes cached shopping list with child items and cleans up queued sync operations in SQLite', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await db.upsertShoppingList(
      CachedShoppingListsCompanion.insert(
        id: 'local-list-1',
        householdId: 'hh-1',
        name: 'Borrar',
      ),
    );
    await db.upsertShoppingList(
      CachedShoppingListsCompanion.insert(
        id: 'list-keep',
        householdId: 'hh-1',
        name: 'Mantener',
      ),
    );
    await db.upsertShoppingList(
      CachedShoppingListsCompanion.insert(
        id: 'list-hh2',
        householdId: 'hh-2',
        name: 'Otro hogar',
      ),
    );

    await db.upsertShoppingListItem(
      CachedShoppingListItemsCompanion.insert(
        id: 'local-item-1',
        listId: 'local-list-1',
        householdId: 'hh-1',
        itemName: 'Leche',
      ),
    );
    await db.upsertShoppingListItem(
      CachedShoppingListItemsCompanion.insert(
        id: 'local-item-2',
        listId: 'local-list-1',
        householdId: 'hh-1',
        itemName: 'Pan',
      ),
    );
    await db.upsertShoppingListItem(
      CachedShoppingListItemsCompanion.insert(
        id: 'item-keep',
        listId: 'list-keep',
        householdId: 'hh-1',
        itemName: 'Café',
      ),
    );
    await db.upsertShoppingListItem(
      CachedShoppingListItemsCompanion.insert(
        id: 'item-hh2',
        listId: 'list-hh2',
        householdId: 'hh-2',
        itemName: 'Jabón',
      ),
    );

    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'shopping_list',
        entityId: 'local-list-1',
        operation: 'CREATE',
        payload: '{"name":"Borrar"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'shopping_list_item',
        entityId: 'local-item-1',
        operation: 'CREATE',
        payload: '{"list_id":"local-list-1","item_name":"Leche"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'shopping_list_item',
        entityId: 'local-item-1',
        operation: 'TOGGLE_PURCHASED',
        payload: '{"is_purchased":true}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'shopping_list_item',
        entityId: 'item-keep',
        operation: 'TOGGLE_PURCHASED',
        payload: '{"is_purchased":true}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-2',
        entityType: 'shopping_list',
        entityId: 'local-list-1',
        operation: 'CREATE',
        payload: '{"name":"Otro"}',
      ),
    );

    await db.deleteShoppingListItem(householdId: 'hh-1', itemId: 'local-item-2');
    expect(
      (await db.getShoppingItemsForHousehold('hh-1')).map((i) => i.id).toSet(),
      {'local-item-1', 'item-keep'},
    );

    await db.deletePendingSyncOperationsForShoppingList(
      householdId: 'hh-1',
      listId: 'local-list-1',
    );
    await db.deleteShoppingList(householdId: 'hh-1', listId: 'local-list-1');

    expect(
      (await db.getShoppingListsForHousehold('hh-1')).map((l) => l.id),
      ['list-keep'],
    );
    expect(
      (await db.getShoppingItemsForHousehold('hh-1')).map((i) => i.id),
      ['item-keep'],
    );
    expect(
      (await db.getShoppingListsForHousehold('hh-2')).map((l) => l.id),
      ['list-hh2'],
    );
    expect(
      (await db.getShoppingItemsForHousehold('hh-2')).map((i) => i.id),
      ['item-hh2'],
    );

    final hh1Ops = await db.getPendingSyncOperations(
      'hh-1',
      entityTypes: ['shopping_list', 'shopping_list_item'],
    );
    expect(hh1Ops.length, 1);
    expect(hh1Ops.single.entityId, 'item-keep');
    expect(hh1Ops.single.operation, 'TOGGLE_PURCHASED');

    final hh2Ops = await db.getPendingSyncOperations(
      'hh-2',
      entityTypes: ['shopping_list', 'shopping_list_item'],
    );
    expect(hh2Ops.length, 1);
    expect(hh2Ops.single.entityId, 'local-list-1');
  });

  test('persists expense details, categories, and local expense ID remapping isolated by household in SQLite', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await db.replaceExpenseCategoriesForHousehold('hh-1', [
      CachedExpenseCategoriesCompanion.insert(
        id: 'cat-2',
        householdId: 'hh-1',
        name: 'Servicios',
        icon: const Value('zap'),
        color: const Value('#BBD9DC'),
      ),
      CachedExpenseCategoriesCompanion.insert(
        id: 'cat-1',
        householdId: 'hh-1',
        name: 'Alimentación',
        icon: const Value('utensils'),
        color: const Value('#9D9652'),
      ),
    ]);
    await db.replaceExpenseCategoriesForHousehold('hh-2', [
      CachedExpenseCategoriesCompanion.insert(
        id: 'cat-hh2',
        householdId: 'hh-2',
        name: 'Vivienda',
      ),
    ]);

    final hh1Cats = await db.getExpenseCategoriesForHousehold('hh-1');
    final hh2Cats = await db.getExpenseCategoriesForHousehold('hh-2');
    expect(hh1Cats.map((c) => c.name), ['Alimentación', 'Servicios']);
    expect(hh1Cats.first.color, '#9D9652');
    expect(hh2Cats.map((c) => c.name), ['Vivienda']);

    await db.upsertExpense(
      CachedExpensesCompanion.insert(
        id: 'local-exp-1',
        householdId: 'hh-1',
        description: 'Supermercado',
        amount: 120.5,
        date: '2026-12-18T12:00:00.000Z',
        payerId: const Value('user-1'),
        categoryId: const Value('cat-1'),
        categoryName: const Value('Alimentación'),
      ),
    );
    await db.upsertExpense(
      CachedExpensesCompanion.insert(
        id: 'exp-hh2',
        householdId: 'hh-2',
        description: 'Otro hogar',
        amount: 50.0,
        date: '2026-12-19T12:00:00.000Z',
      ),
    );

    final firstOpId = await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'expense',
        entityId: 'local-exp-1',
        operation: 'CREATE',
        payload: '{"description":"Supermercado","amount":120.5}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'expense',
        entityId: 'local-exp-1',
        operation: 'UPDATE',
        payload: '{"description":"Super semanal"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-2',
        entityType: 'expense',
        entityId: 'exp-hh2',
        operation: 'CREATE',
        payload: '{"description":"Otro hogar"}',
      ),
    );

    final hh1Before = await db.getExpensesForHousehold('hh-1');
    expect(hh1Before.length, 1);
    expect(hh1Before.first.payerId, 'user-1');
    expect(hh1Before.first.categoryId, 'cat-1');
    expect(hh1Before.first.categoryName, 'Alimentación');
    expect((await db.getExpensesForHousehold('hh-2')).map((e) => e.id), [
      'exp-hh2',
    ]);

    await db.replaceExpenseId(
      localId: 'local-exp-1',
      syncedExpense: CachedExpensesCompanion.insert(
        id: 'srv-exp-1',
        householdId: 'hh-1',
        description: 'Supermercado',
        amount: 120.5,
        date: '2026-12-18T12:00:00.000Z',
        payerId: const Value('user-1'),
        categoryId: const Value('cat-1'),
        categoryName: const Value('Alimentación'),
      ),
    );
    await db.remapPendingSyncEntityId(
      householdId: 'hh-1',
      entityType: 'expense',
      fromEntityId: 'local-exp-1',
      toEntityId: 'srv-exp-1',
    );
    await db.deletePendingSyncOperation(firstOpId);

    expect((await db.getExpensesForHousehold('hh-1')).map((e) => e.id), [
      'srv-exp-1',
    ]);
    final remainingHh1 = await db.getPendingSyncOperations(
      'hh-1',
      entityType: 'expense',
    );
    expect(remainingHh1.length, 1);
    expect(remainingHh1.first.entityId, 'srv-exp-1');
    expect(remainingHh1.first.operation, 'UPDATE');
    expect((await db.getExpensesForHousehold('hh-2')).map((e) => e.id), [
      'exp-hh2',
    ]);
    expect(
      (await db.getPendingSyncOperations('hh-2', entityType: 'expense')).length,
      1,
    );

    final expOlder = CachedExpensesCompanion.insert(
      id: 'exp-older',
      householdId: 'hh-1',
      description: 'Luz',
      amount: 40.0,
      date: '2026-12-05T12:00:00.000Z',
      payerId: const Value('user-1'),
      categoryId: const Value('cat-2'),
      categoryName: const Value('Servicios'),
    );
    final expNewer = CachedExpensesCompanion.insert(
      id: 'exp-newer',
      householdId: 'hh-1',
      description: 'Mercado',
      amount: 95.0,
      date: '2026-12-20T12:00:00.000Z',
      payerId: const Value('user-2'),
      categoryId: const Value('cat-1'),
      categoryName: const Value('Alimentación'),
    );
    final bud1 = CachedBudgetsCompanion.insert(
      id: 'bud-1',
      householdId: 'hh-1',
      amount: 600.0,
      period: 'MONTHLY',
      startDate: '2026-12-01',
    );
    final cat1 = CachedExpenseCategoriesCompanion.insert(
      id: 'cat-1',
      householdId: 'hh-1',
      name: 'Alimentación',
      color: const Value('#9D9652'),
    );

    await db.replaceExpensesDataForHousehold(
      householdId: 'hh-1',
      expenses: [expOlder, expNewer],
      budgets: [bud1],
      categories: [cat1],
    );

    expect((await db.getExpensesForHousehold('hh-1')).map((e) => e.id), [
      'exp-newer',
      'exp-older',
    ]);
    expect((await db.getBudgetsForHousehold('hh-1')).map((b) => b.id), [
      'bud-1',
    ]);
    expect(
      (await db.getExpenseCategoriesForHousehold('hh-1')).map((c) => c.id),
      ['cat-1'],
    );
    expect((await db.getExpensesForHousehold('hh-2')).map((e) => e.id), [
      'exp-hh2',
    ]);
    expect(
      (await db.getExpenseCategoriesForHousehold('hh-2')).map((c) => c.id),
      ['cat-hh2'],
    );
  });

  test('deletes cached expense, upserts monthly budget, and cleans up queued sync operations in SQLite', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await db.upsertExpense(
      CachedExpensesCompanion.insert(
        id: 'local-exp-1',
        householdId: 'hh-1',
        description: 'Borrar',
        amount: 25.0,
        date: '2026-12-20T12:00:00.000Z',
      ),
    );
    await db.upsertExpense(
      CachedExpensesCompanion.insert(
        id: 'exp-keep',
        householdId: 'hh-1',
        description: 'Mantener',
        amount: 80.0,
        date: '2026-12-19T12:00:00.000Z',
      ),
    );
    await db.upsertExpense(
      CachedExpensesCompanion.insert(
        id: 'exp-hh2',
        householdId: 'hh-2',
        description: 'Otro hogar',
        amount: 40.0,
        date: '2026-12-18T12:00:00.000Z',
      ),
    );

    await db.replaceExpensesDataForHousehold(
      householdId: 'hh-1',
      expenses: [
        CachedExpensesCompanion.insert(
          id: 'local-exp-1',
          householdId: 'hh-1',
          description: 'Borrar',
          amount: 25.0,
          date: '2026-12-20T12:00:00.000Z',
        ),
        CachedExpensesCompanion.insert(
          id: 'exp-keep',
          householdId: 'hh-1',
          description: 'Mantener',
          amount: 80.0,
          date: '2026-12-19T12:00:00.000Z',
        ),
      ],
      budgets: [
        CachedBudgetsCompanion.insert(
          id: 'bud-1',
          householdId: 'hh-1',
          amount: 1000.0,
          period: 'MONTHLY',
          startDate: '2026-12-01',
        ),
      ],
      categories: const [],
    );
    await db.replaceExpensesDataForHousehold(
      householdId: 'hh-2',
      expenses: [
        CachedExpensesCompanion.insert(
          id: 'exp-hh2',
          householdId: 'hh-2',
          description: 'Otro hogar',
          amount: 40.0,
          date: '2026-12-18T12:00:00.000Z',
        ),
      ],
      budgets: [
        CachedBudgetsCompanion.insert(
          id: 'bud-hh2',
          householdId: 'hh-2',
          amount: 400.0,
          period: 'MONTHLY',
          startDate: '2026-12-01',
        ),
      ],
      categories: const [],
    );

    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'expense',
        entityId: 'local-exp-1',
        operation: 'CREATE',
        payload: '{"description":"Borrar"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'expense',
        entityId: 'local-exp-1',
        operation: 'UPDATE',
        payload: '{"description":"Editada"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'expense',
        entityId: 'exp-keep',
        operation: 'UPDATE',
        payload: '{"description":"Actualizada"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'budget',
        entityId: '2026-12',
        operation: 'SET_MONTHLY_BUDGET',
        payload: '{"year":2026,"month":12,"amount":1500}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-2',
        entityType: 'expense',
        entityId: 'local-exp-1',
        operation: 'CREATE',
        payload: '{"description":"Otro hogar"}',
      ),
    );

    await db.deleteExpense(householdId: 'hh-1', expenseId: 'local-exp-1');
    await db.deletePendingSyncOperationsForEntity(
      householdId: 'hh-1',
      entityType: 'expense',
      entityId: 'local-exp-1',
    );

    expect((await db.getExpensesForHousehold('hh-1')).map((e) => e.id), [
      'exp-keep',
    ]);
    expect((await db.getExpensesForHousehold('hh-2')).map((e) => e.id), [
      'exp-hh2',
    ]);

    final hh1Ops = await db.getPendingSyncOperations(
      'hh-1',
      entityTypes: ['expense', 'budget'],
    );
    expect(
      hh1Ops.map((o) => (o.entityType, o.entityId, o.operation)).toList(),
      [
        ('expense', 'exp-keep', 'UPDATE'),
        ('budget', '2026-12', 'SET_MONTHLY_BUDGET'),
      ],
    );
    expect(
      (await db.getPendingSyncOperations('hh-2', entityType: 'expense')).length,
      1,
    );

    await db.upsertBudget(
      CachedBudgetsCompanion.insert(
        id: 'bud-1',
        householdId: 'hh-1',
        amount: 1500.0,
        period: 'MONTHLY',
        startDate: '2026-12-01',
      ),
    );
    await db.upsertBudget(
      CachedBudgetsCompanion.insert(
        id: 'local-budget-2026-11',
        householdId: 'hh-1',
        amount: 800.0,
        period: 'MONTHLY',
        startDate: '2026-11-01',
      ),
    );

    final hh1Budgets = await db.getBudgetsForHousehold('hh-1');
    expect(hh1Budgets.length, 2);
    expect(hh1Budgets.firstWhere((b) => b.id == 'bud-1').amount, 1500.0);
    expect(
      hh1Budgets.firstWhere((b) => b.id == 'local-budget-2026-11').amount,
      800.0,
    );

    final hh2Budgets = await db.getBudgetsForHousehold('hh-2');
    expect(hh2Budgets.map((b) => b.id), ['bud-hh2']);
    expect(hh2Budgets.single.amount, 400.0);
  });

  test('persists inventory items, categories, and local item ID remapping isolated by household in SQLite', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await db.upsertInventoryCategory(
      CachedInventoryCategoriesCompanion.insert(
        id: 'cat-2',
        householdId: 'hh-1',
        name: 'Limpieza',
        icon: const Value('sparkles'),
      ),
    );
    await db.upsertInventoryCategory(
      CachedInventoryCategoriesCompanion.insert(
        id: 'cat-1',
        householdId: 'hh-1',
        name: 'Despensa',
        icon: const Value('package'),
      ),
    );
    await db.upsertInventoryCategory(
      CachedInventoryCategoriesCompanion.insert(
        id: 'cat-hh2',
        householdId: 'hh-2',
        name: 'Botiquín',
      ),
    );

    expect(
      (await db.getInventoryCategoriesForHousehold('hh-1')).map((c) => c.name),
      ['Despensa', 'Limpieza'],
    );
    expect(
      (await db.getInventoryCategoriesForHousehold('hh-2')).map((c) => c.name),
      ['Botiquín'],
    );

    await db.upsertInventoryItem(
      CachedInventoryItemsCompanion.insert(
        id: 'local-inv-1',
        householdId: 'hh-1',
        categoryId: const Value('cat-1'),
        categoryName: const Value('Despensa'),
        name: 'Arroz',
        brand: const Value('Gallo'),
        currentQuantity: 2.0,
        unit: 'kg',
        minimumThreshold: 1.0,
        expirationDate: const Value('2026-12-25'),
        location: const Value('Alacena'),
      ),
    );
    await db.upsertInventoryItem(
      CachedInventoryItemsCompanion.insert(
        id: 'inv-hh2',
        householdId: 'hh-2',
        name: 'Alcohol',
        currentQuantity: 1.0,
        unit: 'unidades',
        minimumThreshold: 1.0,
      ),
    );

    final firstOpId = await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'inventory_item',
        entityId: 'local-inv-1',
        operation: 'CREATE',
        payload: '{"name":"Arroz"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'inventory_item',
        entityId: 'local-inv-1',
        operation: 'UPDATE',
        payload: '{"current_quantity":3}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-2',
        entityType: 'inventory_item',
        entityId: 'inv-hh2',
        operation: 'CREATE',
        payload: '{"name":"Alcohol"}',
      ),
    );

    final hh1Before = await db.getInventoryItemsForHousehold('hh-1');
    expect(hh1Before.length, 1);
    expect(hh1Before.first.brand, 'Gallo');
    expect(hh1Before.first.currentQuantity, 2.0);
    expect(hh1Before.first.minimumThreshold, 1.0);
    expect(hh1Before.first.expirationDate, '2026-12-25');
    expect(hh1Before.first.location, 'Alacena');
    expect(hh1Before.first.categoryId, 'cat-1');
    expect(hh1Before.first.categoryName, 'Despensa');
    expect((await db.getInventoryItemsForHousehold('hh-2')).map((i) => i.id), [
      'inv-hh2',
    ]);

    await db.replaceInventoryItemId(
      localId: 'local-inv-1',
      syncedItem: CachedInventoryItemsCompanion.insert(
        id: 'srv-inv-1',
        householdId: 'hh-1',
        categoryId: const Value('cat-1'),
        categoryName: const Value('Despensa'),
        name: 'Arroz',
        brand: const Value('Gallo'),
        currentQuantity: 2.0,
        unit: 'kg',
        minimumThreshold: 1.0,
        expirationDate: const Value('2026-12-25'),
        location: const Value('Alacena'),
      ),
    );
    await db.remapPendingSyncEntityId(
      householdId: 'hh-1',
      entityType: 'inventory_item',
      fromEntityId: 'local-inv-1',
      toEntityId: 'srv-inv-1',
    );
    await db.deletePendingSyncOperation(firstOpId);

    expect((await db.getInventoryItemsForHousehold('hh-1')).map((i) => i.id), [
      'srv-inv-1',
    ]);
    final remainingHh1 = await db.getPendingSyncOperations(
      'hh-1',
      entityType: 'inventory_item',
    );
    expect(remainingHh1.length, 1);
    expect(remainingHh1.single.entityId, 'srv-inv-1');
    expect(remainingHh1.single.operation, 'UPDATE');
    expect(
      (await db.getPendingSyncOperations(
        'hh-2',
        entityType: 'inventory_item',
      )).length,
      1,
    );

    await db.replaceInventoryDataForHousehold(
      householdId: 'hh-1',
      items: [
        CachedInventoryItemsCompanion.insert(
          id: 'item-z',
          householdId: 'hh-1',
          name: 'Zanahoria',
          currentQuantity: 3.0,
          unit: 'kg',
          minimumThreshold: 1.0,
        ),
        CachedInventoryItemsCompanion.insert(
          id: 'item-a',
          householdId: 'hh-1',
          name: 'Aceite',
          currentQuantity: 1.0,
          unit: 'litros',
          minimumThreshold: 1.0,
        ),
      ],
      categories: [
        CachedInventoryCategoriesCompanion.insert(
          id: 'cat-1',
          householdId: 'hh-1',
          name: 'Despensa',
        ),
      ],
    );

    expect((await db.getInventoryItemsForHousehold('hh-1')).map((i) => i.id), [
      'item-a',
      'item-z',
    ]);
    expect(
      (await db.getInventoryCategoriesForHousehold('hh-1')).map((c) => c.id),
      ['cat-1'],
    );
    expect((await db.getInventoryItemsForHousehold('hh-2')).map((i) => i.id), [
      'inv-hh2',
    ]);
    expect(
      (await db.getInventoryCategoriesForHousehold('hh-2')).map((c) => c.id),
      ['cat-hh2'],
    );
  });

  test('deletes cached inventory item and cleans up queued sync operations in SQLite', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await db.upsertInventoryItem(
      CachedInventoryItemsCompanion.insert(
        id: 'local-inv-1',
        householdId: 'hh-1',
        name: 'Harina',
        currentQuantity: 1,
        unit: 'kg',
        minimumThreshold: 1,
      ),
    );
    await db.upsertInventoryItem(
      CachedInventoryItemsCompanion.insert(
        id: 'inv-keep',
        householdId: 'hh-1',
        name: 'Azúcar',
        currentQuantity: 2,
        unit: 'kg',
        minimumThreshold: 1,
      ),
    );
    await db.upsertInventoryItem(
      CachedInventoryItemsCompanion.insert(
        id: 'inv-hh2',
        householdId: 'hh-2',
        name: 'Sal',
        currentQuantity: 1,
        unit: 'kg',
        minimumThreshold: 1,
      ),
    );

    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'inventory_item',
        entityId: 'local-inv-1',
        operation: 'CREATE',
        payload: '{"name":"Harina"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'inventory_item',
        entityId: 'local-inv-1',
        operation: 'UPDATE',
        payload: '{"current_quantity":3}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'inventory_item',
        entityId: 'inv-keep',
        operation: 'UPDATE',
        payload: '{"current_quantity":4}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-2',
        entityType: 'inventory_item',
        entityId: 'local-inv-1',
        operation: 'CREATE',
        payload: '{"name":"Otro"}',
      ),
    );

    final deletedWrongHousehold = await db.deleteInventoryItem(
      householdId: 'hh-1',
      itemId: 'inv-hh2',
    );
    expect(deletedWrongHousehold, 0);

    await db.deleteInventoryItem(householdId: 'hh-1', itemId: 'local-inv-1');
    await db.deletePendingSyncOperationsForEntity(
      householdId: 'hh-1',
      entityType: 'inventory_item',
      entityId: 'local-inv-1',
    );

    expect((await db.getInventoryItemsForHousehold('hh-1')).map((i) => i.id), [
      'inv-keep',
    ]);
    expect((await db.getInventoryItemsForHousehold('hh-2')).map((i) => i.id), [
      'inv-hh2',
    ]);

    final remainingHh1 = await db.getPendingSyncOperations(
      'hh-1',
      entityType: 'inventory_item',
    );
    expect(remainingHh1, hasLength(1));
    expect(remainingHh1.single.entityId, 'inv-keep');

    final remainingHh2 = await db.getPendingSyncOperations(
      'hh-2',
      entityType: 'inventory_item',
    );
    expect(remainingHh2, hasLength(1));
    expect(remainingHh2.single.entityId, 'local-inv-1');
  });

  test('persists maintenance assets, logs, and local asset ID remapping isolated by household in SQLite', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await db.upsertAsset(
      CachedAssetsCompanion.insert(
        id: 'local-asset-1',
        householdId: 'hh-1',
        name: 'Aire acondicionado',
        category: 'HVAC',
        modelNumber: const Value('LG Dual'),
        location: const Value('Living'),
      ),
    );
    await db.upsertAsset(
      CachedAssetsCompanion.insert(
        id: 'asset-hh2',
        householdId: 'hh-2',
        name: 'Caldera',
        category: 'HVAC',
      ),
    );

    await db.upsertMaintenanceLog(
      CachedMaintenanceLogsCompanion.insert(
        id: 'local-log-1',
        assetId: 'local-asset-1',
        householdId: 'hh-1',
        taskName: 'Limpieza de filtros',
        serviceDate: const Value('2026-12-01'),
        nextServiceDate: const Value('2027-06-01'),
        cost: const Value(45.0),
      ),
    );
    await db.upsertMaintenanceLog(
      CachedMaintenanceLogsCompanion.insert(
        id: 'log-hh2',
        assetId: 'asset-hh2',
        householdId: 'hh-2',
        taskName: 'Revisión anual',
      ),
    );

    final opCreateAsset = await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'maintenance_asset',
        entityId: 'local-asset-1',
        operation: 'CREATE',
        payload: '{"name":"Aire acondicionado"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'maintenance_log',
        entityId: 'local-log-1',
        operation: 'CREATE',
        payload:
            '{"asset_id":"local-asset-1","task_name":"Limpieza de filtros"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-2',
        entityType: 'maintenance_asset',
        entityId: 'asset-hh2',
        operation: 'CREATE',
        payload: '{"name":"Caldera"}',
      ),
    );

    await db.replaceAssetId(
      householdId: 'hh-1',
      localAssetId: 'local-asset-1',
      syncedAsset: CachedAssetsCompanion.insert(
        id: 'srv-asset-1',
        householdId: 'hh-1',
        name: 'Aire acondicionado',
        category: 'HVAC',
        modelNumber: const Value('LG Dual'),
        location: const Value('Living'),
      ),
    );
    await db.deletePendingSyncOperation(opCreateAsset);

    expect((await db.getAssetsForHousehold('hh-1')).map((a) => a.id), [
      'srv-asset-1',
    ]);
    final hh1LogsAfterRemap = await db.getMaintenanceLogsForHousehold('hh-1');
    expect(hh1LogsAfterRemap, hasLength(1));
    expect(hh1LogsAfterRemap.single.assetId, 'srv-asset-1');

    final hh1LogOps = await db.getPendingSyncOperations(
      'hh-1',
      entityType: 'maintenance_log',
    );
    expect(hh1LogOps, hasLength(1));
    final remappedPayload =
        jsonDecode(hh1LogOps.single.payload) as Map<String, dynamic>;
    expect(remappedPayload['asset_id'], 'srv-asset-1');

    expect((await db.getAssetsForHousehold('hh-2')).map((a) => a.id), [
      'asset-hh2',
    ]);
    expect((await db.getMaintenanceLogsForHousehold('hh-2')).map((l) => l.id), [
      'log-hh2',
    ]);
    expect(
      (await db.getPendingSyncOperations(
        'hh-2',
        entityType: 'maintenance_asset',
      )).length,
      1,
    );

    // Delete asset + pending ops isolation
    await db.upsertAsset(
      CachedAssetsCompanion.insert(
        id: 'local-asset-del',
        householdId: 'hh-1',
        name: 'Ventilador',
        category: 'APPLIANCE',
      ),
    );
    await db.upsertMaintenanceLog(
      CachedMaintenanceLogsCompanion.insert(
        id: 'local-log-del',
        assetId: 'local-asset-del',
        householdId: 'hh-1',
        taskName: 'Engrase',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'maintenance_asset',
        entityId: 'local-asset-del',
        operation: 'CREATE',
        payload: '{"name":"Ventilador"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'maintenance_log',
        entityId: 'local-log-del',
        operation: 'CREATE',
        payload: '{"asset_id":"local-asset-del","task_name":"Engrase"}',
      ),
    );

    await db.deletePendingSyncOperationsForAsset(
      householdId: 'hh-1',
      assetId: 'local-asset-del',
    );
    await db.deleteAsset(householdId: 'hh-1', assetId: 'local-asset-del');
    await db.deleteAsset(householdId: 'hh-1', assetId: 'asset-hh2');

    expect((await db.getAssetsForHousehold('hh-1')).map((a) => a.id), [
      'srv-asset-1',
    ]);
    expect((await db.getMaintenanceLogsForHousehold('hh-1')).map((l) => l.id), [
      'local-log-1',
    ]);
    expect((await db.getAssetsForHousehold('hh-2')).map((a) => a.id), [
      'asset-hh2',
    ]);
    expect((await db.getMaintenanceLogsForHousehold('hh-2')).map((l) => l.id), [
      'log-hh2',
    ]);
    final remainingHh1Ops = await db.getPendingSyncOperations(
      'hh-1',
      entityTypes: ['maintenance_asset', 'maintenance_log'],
    );
    expect(remainingHh1Ops.map((o) => o.entityId), ['local-log-1']);

    // replaceMaintenanceDataForHousehold ordering & isolation
    await db.replaceMaintenanceDataForHousehold(
      householdId: 'hh-1',
      assets: [
        CachedAssetsCompanion.insert(
          id: 'asset-z',
          householdId: 'hh-1',
          name: 'Z-Bomba',
          category: 'PLUMBING',
        ),
        CachedAssetsCompanion.insert(
          id: 'asset-a',
          householdId: 'hh-1',
          name: 'A-Heladera',
          category: 'APPLIANCE',
        ),
      ],
      logs: [
        CachedMaintenanceLogsCompanion.insert(
          id: 'log-old',
          assetId: 'asset-a',
          householdId: 'hh-1',
          taskName: 'Limpieza previa',
          serviceDate: const Value('2026-10-01'),
        ),
        CachedMaintenanceLogsCompanion.insert(
          id: 'log-new',
          assetId: 'asset-a',
          householdId: 'hh-1',
          taskName: 'Service reciente',
          serviceDate: const Value('2026-12-15'),
        ),
      ],
    );

    expect((await db.getAssetsForHousehold('hh-1')).map((a) => a.id), [
      'asset-a',
      'asset-z',
    ]);
    expect(
      (await db.getMaintenanceLogsForHousehold('hh-1')).map(
        (l) => l.serviceDate,
      ),
      ['2026-12-15', '2026-10-01'],
    );
    expect((await db.getAssetsForHousehold('hh-2')).map((a) => a.id), [
      'asset-hh2',
    ]);
    expect((await db.getMaintenanceLogsForHousehold('hh-2')).map((l) => l.id), [
      'log-hh2',
    ]);
  });

  test('deletes cached maintenance log and replaces local log ID isolated by household in SQLite', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await db.upsertMaintenanceLog(
      CachedMaintenanceLogsCompanion.insert(
        id: 'local-log-1',
        assetId: 'asset-1',
        householdId: 'hh-1',
        taskName: 'Cambio de filtro',
        serviceDate: const Value('2026-12-20'),
      ),
    );
    await db.upsertMaintenanceLog(
      CachedMaintenanceLogsCompanion.insert(
        id: 'log-keep',
        assetId: 'asset-1',
        householdId: 'hh-1',
        taskName: 'Revisión previa',
        serviceDate: const Value('2026-06-01'),
      ),
    );
    await db.upsertMaintenanceLog(
      CachedMaintenanceLogsCompanion.insert(
        id: 'log-hh2',
        assetId: 'asset-2',
        householdId: 'hh-2',
        taskName: 'Otro hogar',
        serviceDate: const Value('2026-11-01'),
      ),
    );

    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'maintenance_log',
        entityId: 'local-log-1',
        operation: 'UPDATE',
        payload: '{"cost":120}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-2',
        entityType: 'maintenance_log',
        entityId: 'local-log-1',
        operation: 'CREATE',
        payload: '{"task_name":"Otro"}',
      ),
    );

    await db.replaceMaintenanceLogId(
      localId: 'local-log-1',
      syncedLog: CachedMaintenanceLogsCompanion.insert(
        id: 'srv-log-1',
        assetId: 'asset-1',
        householdId: 'hh-1',
        taskName: 'Cambio de filtro',
        serviceDate: const Value('2026-12-20'),
      ),
    );
    await db.remapPendingSyncEntityId(
      householdId: 'hh-1',
      entityType: 'maintenance_log',
      fromEntityId: 'local-log-1',
      toEntityId: 'srv-log-1',
    );

    expect((await db.getMaintenanceLogsForHousehold('hh-1')).map((l) => l.id), [
      'srv-log-1',
      'log-keep',
    ]);
    final hh1Ops = await db.getPendingSyncOperations(
      'hh-1',
      entityType: 'maintenance_log',
    );
    expect(hh1Ops, hasLength(1));
    expect(hh1Ops.single.entityId, 'srv-log-1');

    final hh2Ops = await db.getPendingSyncOperations(
      'hh-2',
      entityType: 'maintenance_log',
    );
    expect(hh2Ops, hasLength(1));
    expect(hh2Ops.single.entityId, 'local-log-1');

    final deletedWrongHousehold = await db.deleteMaintenanceLog(
      householdId: 'hh-1',
      logId: 'log-hh2',
    );
    expect(deletedWrongHousehold, 0);
    expect((await db.getMaintenanceLogsForHousehold('hh-2')).map((l) => l.id), [
      'log-hh2',
    ]);

    final deletedHh1 = await db.deleteMaintenanceLog(
      householdId: 'hh-1',
      logId: 'log-keep',
    );
    expect(deletedHh1, 1);
    expect((await db.getMaintenanceLogsForHousehold('hh-1')).map((l) => l.id), [
      'srv-log-1',
    ]);
  });

  test('persists and isolates cached household documents sorted newest first in SQLite', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    final oldCreatedAt = DateTime.utc(2026, 12, 10, 8, 0);
    final newCreatedAt = DateTime.utc(2026, 12, 18, 14, 30);
    final newestCreatedAt = DateTime.utc(2026, 12, 20, 9, 0);

    await db.replaceDocumentsForHousehold('hh-1', [
      CachedDocumentsCompanion.insert(
        id: 'doc-old',
        householdId: 'hh-1',
        title: 'Factura Luz',
        category: 'RECEIPT',
        fileUrl: 'https://cdn.example/hh-1/luz.pdf',
        fileKey: 'hh-1/luz.pdf',
        relatedType: const Value('EXPENSE'),
        relatedId: const Value('exp-1'),
        createdBy: const Value('user-1'),
        createdAt: Value(oldCreatedAt),
        updatedAt: Value(oldCreatedAt),
      ),
      CachedDocumentsCompanion.insert(
        id: 'doc-new',
        householdId: 'hh-1',
        title: 'Contrato Alquiler',
        category: 'CONTRACT',
        fileUrl: 'https://cdn.example/hh-1/contrato.pdf',
        fileKey: 'hh-1/contrato.pdf',
        createdBy: const Value('user-1'),
        createdAt: Value(newCreatedAt),
        updatedAt: Value(newCreatedAt),
      ),
    ]);

    await db.replaceDocumentsForHousehold('hh-2', [
      CachedDocumentsCompanion.insert(
        id: 'doc-hh2',
        householdId: 'hh-2',
        title: 'DNI Otro Hogar',
        category: 'IDENTITY',
        fileUrl: 'https://cdn.example/hh-2/dni.jpg',
        fileKey: 'hh-2/dni.jpg',
        createdAt: Value(DateTime.utc(2026, 12, 19, 10, 0)),
      ),
    ]);

    final hh1Docs = await db.getDocumentsForHousehold('hh-1');
    expect(hh1Docs.map((d) => d.id), ['doc-new', 'doc-old']);
    final oldDoc = hh1Docs.last;
    expect(oldDoc.category, 'RECEIPT');
    expect(oldDoc.fileKey, 'hh-1/luz.pdf');
    expect(oldDoc.relatedType, 'EXPENSE');
    expect(oldDoc.relatedId, 'exp-1');
    expect(oldDoc.createdBy, 'user-1');

    expect((await db.getDocumentsForHousehold('hh-2')).map((d) => d.id), [
      'doc-hh2',
    ]);

    await db.upsertDocument(
      CachedDocumentsCompanion.insert(
        id: 'doc-newest',
        householdId: 'hh-1',
        title: 'Garantía Heladera',
        category: 'WARRANTY',
        fileUrl: 'https://cdn.example/hh-1/garantia.pdf',
        fileKey: 'hh-1/garantia.pdf',
        createdAt: Value(newestCreatedAt),
      ),
    );
    await db.upsertDocument(
      CachedDocumentsCompanion.insert(
        id: 'doc-old',
        householdId: 'hh-1',
        title: 'Factura Luz Actualizada',
        category: 'RECEIPT',
        fileUrl: 'https://cdn.example/hh-1/luz.pdf',
        fileKey: 'hh-1/luz.pdf',
        relatedType: const Value('EXPENSE'),
        relatedId: const Value('exp-1'),
        createdBy: const Value('user-1'),
        createdAt: Value(oldCreatedAt),
        updatedAt: Value(newestCreatedAt),
      ),
    );

    final afterUpsert = await db.getDocumentsForHousehold('hh-1');
    expect(afterUpsert.map((d) => d.id), ['doc-newest', 'doc-new', 'doc-old']);
    expect(afterUpsert.last.title, 'Factura Luz Actualizada');
    expect((await db.getDocumentsForHousehold('hh-2')).map((d) => d.id), [
      'doc-hh2',
    ]);

    await db.replaceDocumentsForHousehold('hh-1', [
      CachedDocumentsCompanion.insert(
        id: 'doc-replaced',
        householdId: 'hh-1',
        title: 'Resumen Bancario',
        category: 'OTHER',
        fileUrl: 'https://cdn.example/hh-1/resumen.pdf',
        fileKey: 'hh-1/resumen.pdf',
      ),
    ]);

    expect((await db.getDocumentsForHousehold('hh-1')).map((d) => d.id), [
      'doc-replaced',
    ]);
    expect((await db.getDocumentsForHousehold('hh-2')).map((d) => d.id), [
      'doc-hh2',
    ]);
  });

  test('deletes cached document and cleans up queued sync operations isolated by household in SQLite', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await db.replaceDocumentsForHousehold('hh-1', [
      CachedDocumentsCompanion.insert(
        id: 'doc-del',
        householdId: 'hh-1',
        title: 'Borrador',
        category: 'OTHER',
        fileUrl: 'https://cdn.example/hh-1/borrador.pdf',
        fileKey: 'hh-1/borrador.pdf',
      ),
      CachedDocumentsCompanion.insert(
        id: 'doc-keep',
        householdId: 'hh-1',
        title: 'Conservar',
        category: 'CONTRACT',
        fileUrl: 'https://cdn.example/hh-1/conservar.pdf',
        fileKey: 'hh-1/conservar.pdf',
      ),
    ]);
    await db.replaceDocumentsForHousehold('hh-2', [
      CachedDocumentsCompanion.insert(
        id: 'doc-hh2',
        householdId: 'hh-2',
        title: 'Otro hogar',
        category: 'IDENTITY',
        fileUrl: 'https://cdn.example/hh-2/otro.pdf',
        fileKey: 'hh-2/otro.pdf',
      ),
    ]);

    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'document',
        entityId: 'doc-del',
        operation: 'UPDATE',
        payload: '{"title":"Editado"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-1',
        entityType: 'document',
        entityId: 'doc-keep',
        operation: 'UPDATE',
        payload: '{"title":"Mantener"}',
      ),
    );
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: 'hh-2',
        entityType: 'document',
        entityId: 'doc-del',
        operation: 'UPDATE',
        payload: '{"title":"Otro hogar"}',
      ),
    );

    final wrongHousehold = await db.deleteDocument(
      householdId: 'hh-1',
      documentId: 'doc-hh2',
    );
    expect(wrongHousehold, 0);
    expect((await db.getDocumentsForHousehold('hh-2')).map((d) => d.id), [
      'doc-hh2',
    ]);

    final deleted = await db.deleteDocument(
      householdId: 'hh-1',
      documentId: 'doc-del',
    );
    expect(deleted, 1);
    expect((await db.getDocumentsForHousehold('hh-1')).map((d) => d.id), [
      'doc-keep',
    ]);
    expect((await db.getDocumentsForHousehold('hh-2')).map((d) => d.id), [
      'doc-hh2',
    ]);

    await db.deletePendingSyncOperationsForEntity(
      householdId: 'hh-1',
      entityType: 'document',
      entityId: 'doc-del',
    );

    final hh1Ops = await db.getPendingSyncOperations(
      'hh-1',
      entityType: 'document',
    );
    expect(hh1Ops.map((o) => o.entityId), ['doc-keep']);

    final hh2Ops = await db.getPendingSyncOperations(
      'hh-2',
      entityType: 'document',
    );
    expect(hh2Ops.map((o) => o.entityId), ['doc-del']);
  });
}
