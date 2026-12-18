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
}
