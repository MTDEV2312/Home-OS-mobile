import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

class FakeDashboardGateway implements DashboardGateway {
  FakeDashboardGateway({this.taskGateway});

  final FakeTaskGateway? taskGateway;

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    final tasks = taskGateway == null
        ? const <DashboardTask>[]
        : [
            for (final t in await taskGateway!.getTasks(householdId))
              DashboardTask(
                id: t.id,
                householdId: t.householdId,
                title: t.title,
                description: t.description,
                priority: t.priority,
                status: t.status,
                dueDate: t.dueDate,
                assignedTo: t.assignedTo,
                isRecurring: t.isRecurring,
                recurrenceRule: t.recurrenceRule,
              ),
          ];
    return DashboardSnapshot(tasks: tasks);
  }
}

class FakeConnectivityMonitor implements ConnectivityMonitor {
  FakeConnectivityMonitor({this.online = true});

  bool online;
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  void setOnline(bool value) {
    online = value;
    _controller.add(value);
  }

  void dispose() {
    _controller.close();
  }
}

class FakeTaskGateway implements TaskGateway {
  FakeTaskGateway({
    Map<String, List<HouseholdTask>> tasksByHousehold = const {},
  }) : _tasksByHousehold = {
         for (final e in tasksByHousehold.entries) e.key: List.of(e.value),
       };

  final Map<String, List<HouseholdTask>> _tasksByHousehold;
  int createCalls = 0;
  int updateStatusCalls = 0;
  int updateCalls = 0;
  int deleteCalls = 0;

  @override
  Future<List<HouseholdTask>> getTasks(String householdId) async {
    return List.of(_tasksByHousehold[householdId] ?? const []);
  }

  @override
  Future<HouseholdTask> createTask({
    required String householdId,
    required String creatorId,
    required CreateTaskInput input,
  }) async {
    createCalls++;
    final task = HouseholdTask(
      id: 'srv-$createCalls',
      householdId: householdId,
      title: input.title,
      description: input.description,
      priority: input.priority,
      status: 'PENDING',
      dueDate: input.dueDate,
      assignedTo: input.assignedTo,
      isRecurring: input.isRecurring,
      recurrenceRule: input.isRecurring ? input.recurrenceRule : null,
    );
    _tasksByHousehold.putIfAbsent(householdId, () => []).add(task);
    return task;
  }

  @override
  Future<HouseholdTask> updateTask({
    required String householdId,
    required String taskId,
    required CreateTaskInput input,
  }) async {
    updateCalls++;
    final list = _tasksByHousehold[householdId] ?? [];
    final index = list.indexWhere((t) => t.id == taskId);
    if (index == -1) {
      throw const TaskFailure('Tarea no encontrada');
    }
    final updated = list[index].copyWith(
      title: input.title,
      description: input.description,
      priority: input.priority,
      dueDate: input.dueDate,
      assignedTo: input.assignedTo,
      isRecurring: input.isRecurring,
      recurrenceRule: input.isRecurring ? input.recurrenceRule : null,
    );
    list[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteTask({
    required String householdId,
    required String taskId,
  }) async {
    deleteCalls++;
    _tasksByHousehold[householdId]?.removeWhere((t) => t.id == taskId);
  }

  @override
  Future<HouseholdTask> updateTaskStatus({
    required String householdId,
    required String taskId,
    required String status,
  }) async {
    updateStatusCalls++;
    final list = _tasksByHousehold[householdId] ?? [];
    final index = list.indexWhere((t) => t.id == taskId);
    if (index == -1) {
      throw const TaskFailure('Tarea no encontrada');
    }
    final updated = list[index].copyWith(status: status);
    list[index] = updated;
    return updated;
  }

  void removeTaskExternally(String householdId, String taskId) {
    _tasksByHousehold[householdId]?.removeWhere((t) => t.id == taskId);
  }

  void addTaskExternally(HouseholdTask task) {
    _tasksByHousehold.putIfAbsent(task.householdId, () => []).add(task);
  }
}

void main() {
  testWidgets(
    'navigates to tasks screen, lists household tasks, and filters by todas, hoy, proximas, and completadas',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final taskGateway = FakeTaskGateway(
        tasksByHousehold: const {
          'hh-1': [
            HouseholdTask(
              id: 'task-1',
              householdId: 'hh-1',
              title: 'Lavar ropa',
              priority: 'HIGH',
              status: 'PENDING',
              dueDate: '2026-12-17',
            ),
            HouseholdTask(
              id: 'task-2',
              householdId: 'hh-1',
              title: 'Pagar luz',
              priority: 'MEDIUM',
              status: 'PENDING',
              dueDate: '2026-12-20',
            ),
            HouseholdTask(
              id: 'task-3',
              householdId: 'hh-1',
              title: 'Sacar basura',
              priority: 'LOW',
              status: 'COMPLETED',
              dueDate: '2026-12-16',
            ),
          ],
        },
      );
      final dashboardGateway = FakeDashboardGateway(taskGateway: taskGateway);
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tasks_screen')), findsOneWidget);
      expect(find.text('Lavar ropa'), findsOneWidget);
      expect(find.text('Pagar luz'), findsOneWidget);
      expect(find.text('Sacar basura'), findsOneWidget);

      await tester.tap(find.byKey(const Key('task_filter_hoy')));
      await tester.pumpAndSettle();
      expect(find.text('Lavar ropa'), findsOneWidget);
      expect(find.text('Pagar luz'), findsNothing);
      expect(find.text('Sacar basura'), findsNothing);

      await tester.tap(find.byKey(const Key('task_filter_proximas')));
      await tester.pumpAndSettle();
      expect(find.text('Pagar luz'), findsOneWidget);
      expect(find.text('Lavar ropa'), findsNothing);
      expect(find.text('Sacar basura'), findsNothing);

      await tester.tap(find.byKey(const Key('task_filter_completadas')));
      await tester.pumpAndSettle();
      expect(find.text('Sacar basura'), findsOneWidget);
      expect(find.text('Lavar ropa'), findsNothing);
      expect(find.text('Pagar luz'), findsNothing);

      await tester.tap(find.byKey(const Key('task_filter_todas')));
      await tester.pumpAndSettle();
      expect(find.text('Lavar ropa'), findsOneWidget);
      expect(find.text('Pagar luz'), findsOneWidget);
      expect(find.text('Sacar basura'), findsOneWidget);
    },
  );

  testWidgets(
    'creates a new task online, validates required title, and updates tasks list and dashboard summary',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final taskGateway = FakeTaskGateway();
      final dashboardGateway = FakeDashboardGateway(taskGateway: taskGateway);
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      expect(find.text('El título es requerido'), findsOneWidget);
      expect(taskGateway.createCalls, 0);

      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Comprar café',
      );
      await tester.enterText(
        find.byKey(const Key('task_description_field')),
        'Tostado en grano',
      );
      await _pickTaskDueDate(tester, '17');
      await tester.tap(find.byKey(const Key('task_priority_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alta').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      expect(taskGateway.createCalls, 1);
      expect(find.text('Comprar café'), findsOneWidget);
      expect(find.text('Alta'), findsOneWidget);

      final cachedTasks = await db.getTasksForHousehold('hh-1');
      expect(cachedTasks.map((t) => t.title).toList(), ['Comprar café']);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(find.text('Comprar café'), findsOneWidget);
    },
  );

  testWidgets(
    'toggles task between completed and pending online and reflects change on dashboard',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final taskGateway = FakeTaskGateway(
        tasksByHousehold: const {
          'hh-1': [
            HouseholdTask(
              id: 'task-1',
              householdId: 'hh-1',
              title: 'Lavar ropa',
              priority: 'HIGH',
              status: 'PENDING',
              dueDate: '2026-12-17',
            ),
          ],
        },
      );
      final dashboardGateway = FakeDashboardGateway(taskGateway: taskGateway);
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Checkbox>(find.byKey(const Key('task_toggle_task-1')))
            .value,
        false,
      );

      await tester.tap(find.byKey(const Key('task_toggle_task-1')));
      await tester.pumpAndSettle();

      expect(taskGateway.updateStatusCalls, 1);
      expect(
        tester
            .widget<Checkbox>(find.byKey(const Key('task_toggle_task-1')))
            .value,
        true,
      );
      expect(
        (await db.getTasksForHousehold('hh-1')).single.status,
        'COMPLETED',
      );

      await tester.tap(find.byKey(const Key('task_filter_completadas')));
      await tester.pumpAndSettle();
      expect(find.text('Lavar ropa'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('task_toggle_task-1')));
      await tester.pumpAndSettle();

      expect(taskGateway.updateStatusCalls, 2);
      expect(find.text('Lavar ropa'), findsNothing);

      await tester.tap(find.byKey(const Key('task_filter_todas')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Checkbox>(find.byKey(const Key('task_toggle_task-1')))
            .value,
        false,
      );
      expect((await db.getTasksForHousehold('hh-1')).single.status, 'PENDING');

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'creates and toggles tasks offline, persists locally, and shows pending sync indicator',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);
      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 'task-1',
          householdId: 'hh-1',
          title: 'Lavar ropa',
          priority: 'HIGH',
          status: 'PENDING',
          dueDate: const Value('2026-12-17'),
        ),
      );
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final taskGateway = FakeTaskGateway();
      final dashboardGateway = FakeDashboardGateway(taskGateway: taskGateway);
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      expect(find.text('Lavar ropa'), findsOneWidget);
      expect(find.byKey(const Key('tasks_pending_sync_banner')), findsNothing);

      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Comprar pan',
      );
      await _pickTaskDueDate(tester, '17');
      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      expect(taskGateway.createCalls, 0);
      expect(find.text('Comprar pan'), findsOneWidget);
      expect(
        find.byKey(const Key('tasks_pending_sync_banner')),
        findsOneWidget,
      );
      expect(find.text('1 cambio pendiente de sincronizar'), findsOneWidget);

      await tester.tap(find.byKey(const Key('task_toggle_task-1')));
      await tester.pumpAndSettle();

      expect(taskGateway.updateStatusCalls, 0);
      expect(
        tester
            .widget<Checkbox>(find.byKey(const Key('task_toggle_task-1')))
            .value,
        true,
      );
      expect(find.text('2 cambios pendientes de sincronizar'), findsOneWidget);

      final cachedTasks = await db.getTasksForHousehold('hh-1');
      expect(cachedTasks.length, 2);
      expect(
        cachedTasks.firstWhere((t) => t.id == 'task-1').status,
        'COMPLETED',
      );
      final createdRow = cachedTasks.firstWhere(
        (t) => t.title == 'Comprar pan',
      );
      expect(createdRow.id.startsWith('local-task-'), true);
      expect(createdRow.status, 'PENDING');

      final pendingOps = await db.getPendingSyncOperations(
        'hh-1',
        entityType: 'task',
      );
      expect(pendingOps.map((op) => op.operation).toList(), [
        'CREATE',
        'UPDATE_STATUS',
      ]);
      expect(pendingOps[0].entityId, createdRow.id);
      expect(pendingOps[1].entityId, 'task-1');

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'syncs queued offline task creations and status changes automatically on reconnect without duplicating tasks',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);
      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 'task-1',
          householdId: 'hh-1',
          title: 'Lavar ropa',
          priority: 'HIGH',
          status: 'PENDING',
          dueDate: const Value('2026-12-17'),
        ),
      );

      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final taskGateway = FakeTaskGateway(
        tasksByHousehold: const {
          'hh-1': [
            HouseholdTask(
              id: 'task-1',
              householdId: 'hh-1',
              title: 'Lavar ropa',
              priority: 'HIGH',
              status: 'PENDING',
              dueDate: '2026-12-17',
            ),
          ],
        },
      );
      final dashboardGateway = FakeDashboardGateway(taskGateway: taskGateway);
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Comprar pan',
      );
      await _pickTaskDueDate(tester, '17');
      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      final localTaskId = (await db.getTasksForHousehold('hh-1'))
          .firstWhere((t) => t.title == 'Comprar pan')
          .id;

      await tester.tap(find.byKey(Key('task_toggle_$localTaskId')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('task_toggle_task-1')));
      await tester.pumpAndSettle();

      expect(taskGateway.createCalls, 0);
      expect(taskGateway.updateStatusCalls, 0);
      expect(find.text('3 cambios pendientes de sincronizar'), findsOneWidget);

      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(taskGateway.createCalls, 1);
      expect(taskGateway.updateStatusCalls, 2);
      expect(find.byKey(const Key('tasks_pending_sync_banner')), findsNothing);
      expect(
        await db.getPendingSyncOperations('hh-1', entityType: 'task'),
        isEmpty,
      );

      final remoteTasks = await taskGateway.getTasks('hh-1');
      expect(remoteTasks.length, 2);
      expect(
        remoteTasks.firstWhere((t) => t.id == 'task-1').status,
        'COMPLETED',
      );
      final syncedCreated = remoteTasks.firstWhere(
        (t) => t.title == 'Comprar pan',
      );
      expect(syncedCreated.id, 'srv-1');
      expect(syncedCreated.status, 'COMPLETED');

      final cachedTasks = await db.getTasksForHousehold('hh-1');
      expect(cachedTasks.map((t) => t.id).toSet(), {'task-1', 'srv-1'});
      expect(cachedTasks.every((t) => t.status == 'COMPLETED'), true);
      expect(find.text('Lavar ropa'), findsOneWidget);
      expect(find.text('Comprar pan'), findsOneWidget);

      connectivity.setOnline(true);
      await tester.pumpAndSettle();
      expect(taskGateway.createCalls, 1);
      expect(taskGateway.updateStatusCalls, 2);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'creates and edits a task online with assignee and recurrence, updating list and dashboard',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
        membersByHousehold: const {
          'hh-1': [
            HouseholdMemberDetails(
              memberId: 'm-1',
              userId: 'user-1',
              role: HouseholdRole.owner,
              name: 'Ana Terán',
              email: 'ana@test.invalid',
            ),
            HouseholdMemberDetails(
              memberId: 'm-2',
              userId: 'user-2',
              role: HouseholdRole.member,
              name: 'Luis Pérez',
              email: 'luis@test.invalid',
            ),
          ],
        },
      );
      final taskGateway = FakeTaskGateway();
      final dashboardGateway = FakeDashboardGateway(taskGateway: taskGateway);
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Limpiar filtro',
      );
      await _pickTaskDueDate(tester, '17');

      final assigneeField = find.byKey(const Key('task_assignee_field'));
      await tester.ensureVisible(assigneeField);
      await tester.pumpAndSettle();
      await tester.tap(assigneeField);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Luis Pérez').last);
      await tester.pumpAndSettle();

      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      final recurringSwitch = find.byKey(const Key('task_recurring_switch'));
      await tester.ensureVisible(recurringSwitch);
      await tester.pumpAndSettle();
      await tester.tap(recurringSwitch);
      await tester.pumpAndSettle();

      final ruleField = find.byKey(const Key('task_recurrence_rule_field'));
      await tester.ensureVisible(ruleField);
      await tester.pumpAndSettle();
      await tester.tap(ruleField);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mensual').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      expect(taskGateway.createCalls, 1);
      expect(find.text('Limpiar filtro'), findsOneWidget);
      expect(find.text('Luis Pérez'), findsOneWidget);
      expect(find.text('Mensual'), findsOneWidget);

      final createdRow = (await db.getTasksForHousehold('hh-1')).single;
      expect(createdRow.assignedTo, 'user-2');
      expect(createdRow.isRecurring, true);
      expect(createdRow.recurrenceRule, 'Mensual');

      await tester.tap(find.byKey(const Key('task_edit_srv-1')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Limpiar filtro cocina',
      );
      await tester.tap(find.byKey(const Key('task_priority_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Urgente').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(assigneeField);
      await tester.pumpAndSettle();
      await tester.tap(assigneeField);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sin asignar').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(recurringSwitch);
      await tester.pumpAndSettle();
      await tester.tap(recurringSwitch);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      expect(taskGateway.updateCalls, 1);
      expect(find.text('Limpiar filtro cocina'), findsOneWidget);
      expect(find.text('Urgente'), findsOneWidget);
      expect(find.text('Luis Pérez'), findsNothing);
      expect(find.text('Mensual'), findsNothing);

      final updatedRow = (await db.getTasksForHousehold('hh-1')).single;
      expect(updatedRow.title, 'Limpiar filtro cocina');
      expect(updatedRow.priority, 'URGENT');
      expect(updatedRow.assignedTo, isNull);
      expect(updatedRow.isRecurring, false);
      expect(updatedRow.recurrenceRule, isNull);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(find.text('Limpiar filtro cocina'), findsOneWidget);
    },
  );

  testWidgets(
    'deletes a task online after confirmation and removes it from list, cache, and dashboard',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final taskGateway = FakeTaskGateway(
        tasksByHousehold: const {
          'hh-1': [
            HouseholdTask(
              id: 'task-1',
              householdId: 'hh-1',
              title: 'Lavar ropa',
              priority: 'HIGH',
              status: 'PENDING',
              dueDate: '2026-12-17',
            ),
          ],
        },
      );
      final dashboardGateway = FakeDashboardGateway(taskGateway: taskGateway);
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();
      expect(find.text('Lavar ropa'), findsOneWidget);

      await tester.tap(find.byKey(const Key('task_delete_task-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cancel_delete_task_button')));
      await tester.pumpAndSettle();

      expect(taskGateway.deleteCalls, 0);
      expect(find.text('Lavar ropa'), findsOneWidget);

      await tester.tap(find.byKey(const Key('task_delete_task-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_task_button')));
      await tester.pumpAndSettle();

      expect(taskGateway.deleteCalls, 1);
      expect(find.text('Lavar ropa'), findsNothing);
      expect(await db.getTasksForHousehold('hh-1'), isEmpty);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(find.text('Lavar ropa'), findsNothing);
    },
  );

  testWidgets(
    'edits and deletes tasks offline, persists locally, and cancels queued ops for unsynced local tasks',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);
      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 'task-1',
          householdId: 'hh-1',
          title: 'Lavar ropa',
          priority: 'HIGH',
          status: 'PENDING',
          dueDate: const Value('2026-12-17'),
        ),
      );
      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 'task-2',
          householdId: 'hh-1',
          title: 'Pagar gas',
          priority: 'MEDIUM',
          status: 'PENDING',
          dueDate: const Value('2026-12-18'),
        ),
      );

      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final taskGateway = FakeTaskGateway();
      final dashboardGateway = FakeDashboardGateway(taskGateway: taskGateway);
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('task_edit_task-1')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Lavar ropa blanca',
      );
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      final recurringSwitch = find.byKey(const Key('task_recurring_switch'));
      await tester.ensureVisible(recurringSwitch);
      await tester.pumpAndSettle();
      await tester.tap(recurringSwitch);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      expect(taskGateway.updateCalls, 0);
      expect(find.text('Lavar ropa blanca'), findsOneWidget);
      expect(find.text('Semanal'), findsOneWidget);
      expect(find.text('1 cambio pendiente de sincronizar'), findsOneWidget);

      await tester.tap(find.byKey(const Key('task_delete_task-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_task_button')));
      await tester.pumpAndSettle();

      expect(taskGateway.deleteCalls, 0);
      expect(find.text('Pagar gas'), findsNothing);
      expect(find.text('2 cambios pendientes de sincronizar'), findsOneWidget);

      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Temporal',
      );
      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      expect(find.text('3 cambios pendientes de sincronizar'), findsOneWidget);

      final localId = (await db.getTasksForHousehold('hh-1'))
          .firstWhere((t) => t.title == 'Temporal')
          .id;
      await tester.tap(find.byKey(Key('task_delete_$localId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_task_button')));
      await tester.pumpAndSettle();

      expect(find.text('Temporal'), findsNothing);
      expect(taskGateway.createCalls, 0);
      expect(taskGateway.deleteCalls, 0);
      expect(find.text('2 cambios pendientes de sincronizar'), findsOneWidget);

      final cachedTasks = await db.getTasksForHousehold('hh-1');
      expect(cachedTasks.map((t) => t.id).toList(), ['task-1']);
      expect(cachedTasks.single.title, 'Lavar ropa blanca');
      expect(cachedTasks.single.isRecurring, true);
      expect(cachedTasks.single.recurrenceRule, 'Semanal');

      final pendingOps = await db.getPendingSyncOperations(
        'hh-1',
        entityType: 'task',
      );
      expect(
        pendingOps.map((o) => (o.entityId, o.operation)).toList(),
        [('task-1', 'UPDATE'), ('task-2', 'DELETE')],
      );

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(find.text('Lavar ropa blanca'), findsOneWidget);
    },
  );

  testWidgets(
    'syncs queued offline task edits and deletions automatically on reconnect without duplicating or resurrecting tasks',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);
      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 'task-1',
          householdId: 'hh-1',
          title: 'Lavar ropa',
          priority: 'HIGH',
          status: 'PENDING',
          dueDate: const Value('2026-12-17'),
        ),
      );
      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 'task-2',
          householdId: 'hh-1',
          title: 'Pagar gas',
          priority: 'MEDIUM',
          status: 'PENDING',
          dueDate: const Value('2026-12-18'),
        ),
      );

      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final taskGateway = FakeTaskGateway(
        tasksByHousehold: const {
          'hh-1': [
            HouseholdTask(
              id: 'task-1',
              householdId: 'hh-1',
              title: 'Lavar ropa',
              priority: 'HIGH',
              status: 'PENDING',
              dueDate: '2026-12-17',
            ),
            HouseholdTask(
              id: 'task-2',
              householdId: 'hh-1',
              title: 'Pagar gas',
              priority: 'MEDIUM',
              status: 'PENDING',
              dueDate: '2026-12-18',
            ),
          ],
        },
      );
      final dashboardGateway = FakeDashboardGateway(taskGateway: taskGateway);
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('task_edit_task-1')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Lavar ropa blanca',
      );
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      final recurringSwitch = find.byKey(const Key('task_recurring_switch'));
      await tester.ensureVisible(recurringSwitch);
      await tester.pumpAndSettle();
      await tester.tap(recurringSwitch);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('task_delete_task-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_task_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Comprar leche',
      );
      await _pickTaskDueDate(tester, '17');
      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      final localEditId = (await db.getTasksForHousehold('hh-1'))
          .firstWhere((t) => t.title == 'Comprar leche')
          .id;
      await tester.tap(find.byKey(Key('task_edit_$localEditId')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Comprar leche descremada',
      );
      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Descartable',
      );
      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      final localDeleteId = (await db.getTasksForHousehold('hh-1'))
          .firstWhere((t) => t.title == 'Descartable')
          .id;
      await tester.tap(find.byKey(Key('task_delete_$localDeleteId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_task_button')));
      await tester.pumpAndSettle();

      expect(taskGateway.createCalls, 0);
      expect(taskGateway.updateCalls, 0);
      expect(taskGateway.deleteCalls, 0);
      expect(find.text('4 cambios pendientes de sincronizar'), findsOneWidget);

      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(taskGateway.createCalls, 1);
      expect(taskGateway.updateCalls, 2);
      expect(taskGateway.deleteCalls, 1);
      expect(find.byKey(const Key('tasks_pending_sync_banner')), findsNothing);
      expect(
        await db.getPendingSyncOperations('hh-1', entityType: 'task'),
        isEmpty,
      );

      final remoteTasks = await taskGateway.getTasks('hh-1');
      expect(remoteTasks.length, 2);
      final remoteTask1 = remoteTasks.firstWhere((t) => t.id == 'task-1');
      expect(remoteTask1.title, 'Lavar ropa blanca');
      expect(remoteTask1.isRecurring, true);
      expect(remoteTask1.recurrenceRule, 'Semanal');
      expect(
        remoteTasks.firstWhere((t) => t.id == 'srv-1').title,
        'Comprar leche descremada',
      );

      final cachedTasks = await db.getTasksForHousehold('hh-1');
      expect(cachedTasks.map((t) => t.id).toSet(), {'task-1', 'srv-1'});
      expect(
        cachedTasks.firstWhere((t) => t.id == 'task-1').title,
        'Lavar ropa blanca',
      );
      expect(
        cachedTasks.firstWhere((t) => t.id == 'srv-1').title,
        'Comprar leche descremada',
      );

      expect(find.text('Lavar ropa blanca'), findsOneWidget);
      expect(find.text('Comprar leche descremada'), findsOneWidget);
      expect(find.text('Pagar gas'), findsNothing);
      expect(find.text('Descartable'), findsNothing);

      connectivity.setOnline(true);
      await tester.pumpAndSettle();
      expect(taskGateway.createCalls, 1);
      expect(taskGateway.updateCalls, 2);
      expect(taskGateway.deleteCalls, 1);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(find.text('Lavar ropa blanca'), findsOneWidget);
      expect(find.text('Comprar leche descremada'), findsOneWidget);
      expect(find.text('Pagar gas'), findsNothing);
    },
  );

  testWidgets(
    'refreshes tasks on manual refresh and re-entry when tasks are deleted externally',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final taskGateway = FakeTaskGateway(
        tasksByHousehold: const {
          'hh-1': [
            HouseholdTask(
              id: 'task-1',
              householdId: 'hh-1',
              title: 'Lavar ropa',
              priority: 'HIGH',
              status: 'PENDING',
              dueDate: '2026-12-17',
            ),
          ],
        },
      );
      final dashboardGateway = FakeDashboardGateway(taskGateway: taskGateway);
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();
      expect(find.text('Lavar ropa'), findsOneWidget);

      taskGateway.removeTaskExternally('hh-1', 'task-1');
      await tester.tap(find.byKey(const Key('tasks_refresh_button')));
      await tester.pumpAndSettle();

      expect(find.text('Lavar ropa'), findsNothing);
      expect(await db.getTasksForHousehold('hh-1'), isEmpty);

      taskGateway.addTaskExternally(
        const HouseholdTask(
          id: 'task-2',
          householdId: 'hh-1',
          title: 'Pagar luz',
          priority: 'MEDIUM',
          status: 'PENDING',
          dueDate: '2026-12-17',
        ),
      );
      await tester.tap(find.byKey(const Key('tasks_refresh_button')));
      await tester.pumpAndSettle();
      expect(find.text('Pagar luz'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      taskGateway.removeTaskExternally('hh-1', 'task-2');
      await tester.tap(find.byKey(const Key('dashboard_refresh_button')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      expect(find.text('Pagar luz'), findsNothing);
      expect(await db.getTasksForHousehold('hh-1'), isEmpty);
    },
  );

  testWidgets(
    'shows assignee avatar next to assignee name in task list items with initials fallback',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final pngBytes = <int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
        0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
        0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
        0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
      ];

      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
        membersByHousehold: const {
          'hh-1': [
            HouseholdMemberDetails(
              memberId: 'mem-1',
              userId: 'user-1',
              role: HouseholdRole.owner,
              name: 'Ana Terán',
              email: 'ana@test.invalid',
            ),
            HouseholdMemberDetails(
              memberId: 'mem-2',
              userId: 'user-2',
              role: HouseholdRole.member,
              name: 'Luis Gómez',
              email: 'luis@test.invalid',
              avatarUrl: 'https://cdn.example.invalid/luis.png',
            ),
          ],
        },
      );
      final taskGateway = FakeTaskGateway(
        tasksByHousehold: const {
          'hh-1': [
            HouseholdTask(
              id: 't-1',
              householdId: 'hh-1',
              title: 'Pagar luz',
              priority: 'HIGH',
              status: 'PENDING',
              dueDate: '2026-12-17',
              assignedTo: 'user-2',
            ),
            HouseholdTask(
              id: 't-2',
              householdId: 'hh-1',
              title: 'Sacar basura',
              priority: 'LOW',
              status: 'PENDING',
              dueDate: '2026-12-17',
              assignedTo: 'user-1',
            ),
            HouseholdTask(
              id: 't-3',
              householdId: 'hh-1',
              title: 'Revisar correo',
              priority: 'MEDIUM',
              status: 'PENDING',
              dueDate: '2026-12-17',
            ),
          ],
        },
      );
      addTearDown(authGateway.dispose);

      await HttpOverrides.runWithHttpOverrides(
        () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
                authGatewayProvider.overrideWithValue(authGateway),
                householdGatewayProvider.overrideWithValue(householdGateway),
                activeHouseholdStoreProvider.overrideWithValue(
                  InMemoryActiveHouseholdStore('hh-1'),
                ),
                appDatabaseProvider.overrideWithValue(db),
                dashboardGatewayProvider.overrideWithValue(
                  FakeDashboardGateway(taskGateway: taskGateway),
                ),
                taskGatewayProvider.overrideWithValue(taskGateway),
              ],
              child: const HomeOsApp(),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const Key('nav_tab_tasks')));
          await tester.pumpAndSettle();

          final luisImg = tester.widget<Image>(
            find.byKey(const Key('task_assignee_avatar_network_t-1')),
          );
          expect(
            (luisImg.image as NetworkImage).url,
            'https://cdn.example.invalid/luis.png',
          );
          expect(
            find.byKey(const Key('task_assignee_avatar_initials_t-1')),
            findsNothing,
          );
          expect(find.text('Luis Gómez'), findsOneWidget);

          expect(
            find.byKey(const Key('task_assignee_avatar_initials_t-2')),
            findsOneWidget,
          );
          expect(find.text('AT'), findsOneWidget);
          expect(find.text('Ana Terán'), findsOneWidget);

          expect(
            find.byKey(const Key('task_assignee_avatar_memory_t-3')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('task_assignee_avatar_network_t-3')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('task_assignee_avatar_initials_t-3')),
            findsNothing,
          );
        },
        _TasksFakeHttpOverrides(pngBytes),
      );
    },
  );

  testWidgets(
    'opens task detail sheet when tapping a task showing description, status, priority, due date, assignee with avatar, recurrence, and empty-field fallbacks',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final pngBytes = <int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
        0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
        0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
        0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
      ];

      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
        membersByHousehold: const {
          'hh-1': [
            HouseholdMemberDetails(
              memberId: 'mem-2',
              userId: 'user-2',
              role: HouseholdRole.member,
              name: 'Luis Gómez',
              email: 'luis@test.invalid',
              avatarUrl: 'https://cdn.example.invalid/luis.png',
            ),
          ],
        },
      );
      final taskGateway = FakeTaskGateway(
        tasksByHousehold: const {
          'hh-1': [
            HouseholdTask(
              id: 't-full',
              householdId: 'hh-1',
              title: 'Revisar bomba de agua',
              description:
                  'Cambiar sello de goma y verificar presión en el tanque principal.',
              priority: 'URGENT',
              status: 'PENDING',
              dueDate: '2026-12-20',
              assignedTo: 'user-2',
              isRecurring: true,
              recurrenceRule: 'Mensual',
            ),
            HouseholdTask(
              id: 't-empty',
              householdId: 'hh-1',
              title: 'Comprar pilas',
              priority: 'LOW',
              status: 'COMPLETED',
            ),
          ],
        },
      );
      addTearDown(authGateway.dispose);

      await HttpOverrides.runWithHttpOverrides(
        () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
                authGatewayProvider.overrideWithValue(authGateway),
                householdGatewayProvider.overrideWithValue(householdGateway),
                activeHouseholdStoreProvider.overrideWithValue(
                  InMemoryActiveHouseholdStore('hh-1'),
                ),
                appDatabaseProvider.overrideWithValue(db),
                dashboardGatewayProvider.overrideWithValue(
                  FakeDashboardGateway(taskGateway: taskGateway),
                ),
                taskGatewayProvider.overrideWithValue(taskGateway),
              ],
              child: const HomeOsApp(),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const Key('nav_tab_tasks')));
          await tester.pumpAndSettle();

          // Task with all fields populated
          await tester.tap(find.byKey(const Key('task_open_detail_t-full')));
          await tester.pumpAndSettle();

          expect(find.byKey(const Key('task_detail_sheet')), findsOneWidget);
          expect(
            tester
                .widget<Text>(find.byKey(const Key('task_detail_title')))
                .data,
            'Revisar bomba de agua',
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('task_detail_status')))
                .data,
            'Pendiente',
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('task_detail_priority')))
                .data,
            'Urgente',
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('task_detail_description')))
                .data,
            'Cambiar sello de goma y verificar presión en el tanque principal.',
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('task_detail_due_date')))
                .data,
            '2026-12-20',
          );
          expect(
            find.descendant(
              of: find.byKey(const Key('task_detail_assignee')),
              matching: find.text('Luis Gómez'),
            ),
            findsOneWidget,
          );
          final luisAvatar = tester.widget<Image>(
            find.byKey(const Key('task_detail_assignee_avatar_network')),
          );
          expect(
            (luisAvatar.image as NetworkImage).url,
            'https://cdn.example.invalid/luis.png',
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('task_detail_recurrence')))
                .data,
            'Mensual',
          );

          await tester.tap(find.byIcon(Icons.close));
          await tester.pumpAndSettle();

          // Task with empty/missing optional fields
          await tester.tap(find.byKey(const Key('task_open_detail_t-empty')));
          await tester.pumpAndSettle();

          expect(
            tester
                .widget<Text>(find.byKey(const Key('task_detail_title')))
                .data,
            'Comprar pilas',
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('task_detail_status')))
                .data,
            'Completada',
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('task_detail_priority')))
                .data,
            'Baja',
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('task_detail_description')))
                .data,
            'Sin descripción',
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('task_detail_due_date')))
                .data,
            'Sin fecha límite',
          );
          expect(
            find.descendant(
              of: find.byKey(const Key('task_detail_assignee')),
              matching: find.text('Sin asignar'),
            ),
            findsOneWidget,
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('task_detail_recurrence')))
                .data,
            'Única vez',
          );
        },
        _TasksFakeHttpOverrides(pngBytes),
      );
    },
  );

  testWidgets(
    'toggles status, edits, and deletes a task with confirmation directly from the task detail sheet updating list and dashboard',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final taskGateway = FakeTaskGateway(
        tasksByHousehold: const {
          'hh-1': [
            HouseholdTask(
              id: 't-1',
              householdId: 'hh-1',
              title: 'Arreglar grifo',
              description: 'Cambiar empaque',
              priority: 'MEDIUM',
              status: 'PENDING',
              dueDate: '2026-12-18',
            ),
          ],
        },
      );
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              FakeDashboardGateway(taskGateway: taskGateway),
            ),
            taskGatewayProvider.overrideWithValue(taskGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('task_open_detail_t-1')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('task_detail_status'))).data,
        'Pendiente',
      );

      final toggleButton = find.byKey(
        const Key('task_detail_toggle_status_button'),
      );
      await tester.ensureVisible(toggleButton);
      await tester.tap(toggleButton);
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('task_detail_status'))).data,
        'Completada',
      );
      expect(find.text('Marcar como pendiente'), findsOneWidget);

      await tester.tap(toggleButton);
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('task_detail_status'))).data,
        'Pendiente',
      );

      // Edit from detail sheet
      final editButton = find.byKey(const Key('task_detail_edit_button'));
      await tester.ensureVisible(editButton);
      await tester.tap(editButton);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Arreglar grifo cocina',
      );
      await tester.enterText(
        find.byKey(const Key('task_description_field')),
        'Cambiar empaque y teflón',
      );
      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('task_detail_title'))).data,
        'Arreglar grifo cocina',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('task_detail_description')))
            .data,
        'Cambiar empaque y teflón',
      );

      // Cancel delete keeps sheet open
      final deleteButton = find.byKey(const Key('task_detail_delete_button'));
      await tester.ensureVisible(deleteButton);
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cancel_delete_task_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('task_detail_sheet')), findsOneWidget);
      expect(find.text('Arreglar grifo cocina'), findsWidgets);

      // Confirm delete closes sheet and updates list & dashboard
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_task_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('task_detail_sheet')), findsNothing);
      expect(find.text('Arreglar grifo cocina'), findsNothing);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'does not overflow on narrow viewports when a task has a long assignee name',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
        membersByHousehold: const {
          'hh-1': [
            HouseholdMemberDetails(
              memberId: 'mem-2',
              userId: 'user-2',
              role: HouseholdRole.member,
              name: 'Usuario Ejemplo Con Nombre Muy Largo',
              email: 'usuario.ejemplo@test.invalid',
            ),
          ],
        },
      );
      final taskGateway = FakeTaskGateway(
        tasksByHousehold: const {
          'hh-1': [
            HouseholdTask(
              id: 't-long',
              householdId: 'hh-1',
              title: 'prueba de tarea',
              priority: 'HIGH',
              status: 'PENDING',
              dueDate: '2026-01-20',
              assignedTo: 'user-2',
            ),
          ],
        },
      );
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              FakeDashboardGateway(taskGateway: taskGateway),
            ),
            taskGatewayProvider.overrideWithValue(taskGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final assigneeText = tester.widget<Text>(
        find.text('Usuario Ejemplo Con Nombre Muy Largo'),
      );
      expect(assigneeText.maxLines, 1);
      expect(assigneeText.overflow, TextOverflow.ellipsis);
    },
  );

  testWidgets(
    'creates task with due date selected from Spanish calendar online and offline',
    (tester) async {
      final db = AppDatabase.inMemory();
      final connectivity = FakeConnectivityMonitor(online: true);
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final taskGateway = FakeTaskGateway();
      addTearDown(() async {
        connectivity.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            dashboardGatewayProvider.overrideWithValue(
              FakeDashboardGateway(taskGateway: taskGateway),
            ),
            taskGatewayProvider.overrideWithValue(taskGateway),
            appDatabaseProvider.overrideWithValue(db),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      // Online creation
      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('task_due_date_field')),
        '99/99/9999',
      );
      await tester.pumpAndSettle();
      expect(find.text('99/99/9999'), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('task_due_date_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('task_due_date_field')));
      await tester.pumpAndSettle();

      final calendarDialog = find.byType(DatePickerDialog);
      expect(calendarDialog, findsOneWidget);
      expect(
        find.descendant(
          of: calendarDialog,
          matching: find.textContaining(
            RegExp('diciembre', caseSensitive: false),
          ),
        ),
        findsWidgets,
      );
      expect(find.text('ACEPTAR'), findsOneWidget);
      expect(
        find.descendant(of: calendarDialog, matching: find.byIcon(Icons.edit)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: calendarDialog,
          matching: find.byIcon(Icons.edit_outlined),
        ),
        findsNothing,
      );

      await tester.tap(
        find.descendant(of: calendarDialog, matching: find.text('22')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();

      expect(find.text('2026-12-22'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Pagar luz',
      );
      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      expect(taskGateway.createCalls, 1);
      expect(find.text('Pagar luz'), findsOneWidget);
      expect(find.text('2026-12-22'), findsOneWidget);
      final onlineCached = (await db.getTasksForHousehold('hh-1')).firstWhere(
        (t) => t.title == 'Pagar luz',
      );
      expect(onlineCached.dueDate, '2026-12-22');

      // Offline creation and reconnect sync
      connectivity.setOnline(false);
      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Sacar basura',
      );
      await _pickTaskDueDate(tester, '25');
      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      expect(taskGateway.createCalls, 1);
      expect(
        find.byKey(const Key('tasks_pending_sync_banner')),
        findsOneWidget,
      );
      expect(find.text('Sacar basura'), findsOneWidget);
      expect(find.text('2026-12-25'), findsOneWidget);
      final offlineCached = (await db.getTasksForHousehold('hh-1')).firstWhere(
        (t) => t.title == 'Sacar basura',
      );
      expect(offlineCached.dueDate, '2026-12-25');

      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      final remoteTasks = await taskGateway.getTasks('hh-1');
      expect(
        remoteTasks.firstWhere((t) => t.title == 'Sacar basura').dueDate,
        '2026-12-25',
      );
    },
  );

  testWidgets(
    'edits task due date from calendar preselected on existing date and clears it to save without due date',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final taskGateway = FakeTaskGateway(
        tasksByHousehold: const {
          'hh-1': [
            HouseholdTask(
              id: 'task-1',
              householdId: 'hh-1',
              title: 'Revisar caldera',
              priority: 'MEDIUM',
              status: 'PENDING',
              dueDate: '2026-08-10',
            ),
          ],
        },
      );
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            dashboardGatewayProvider.overrideWithValue(
              FakeDashboardGateway(taskGateway: taskGateway),
            ),
            taskGatewayProvider.overrideWithValue(taskGateway),
            appDatabaseProvider.overrideWithValue(db),
            connectivityMonitorProvider.overrideWithValue(
              FakeConnectivityMonitor(online: true),
            ),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('task_edit_task-1')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('task_due_date_field')),
          matching: find.text('2026-08-10'),
        ),
        findsOneWidget,
      );

      final dueDateField = find.byKey(const Key('task_due_date_field'));
      await tester.ensureVisible(dueDateField);
      await tester.pumpAndSettle();
      await tester.tap(dueDateField);
      await tester.pumpAndSettle();

      final calendarDialog = find.byType(DatePickerDialog);
      expect(calendarDialog, findsOneWidget);
      expect(
        find.descendant(
          of: calendarDialog,
          matching: find.textContaining(
            RegExp('agosto', caseSensitive: false),
          ),
        ),
        findsWidgets,
      );

      await tester.tap(
        find.descendant(of: calendarDialog, matching: find.text('15')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      expect(find.text('2026-08-15'), findsOneWidget);
      expect((await taskGateway.getTasks('hh-1')).single.dueDate, '2026-08-15');
      expect((await db.getTasksForHousehold('hh-1')).single.dueDate, '2026-08-15');

      await tester.tap(find.byKey(const Key('task_edit_task-1')));
      await tester.pumpAndSettle();

      final clearButton = find.byKey(const Key('task_due_date_clear_button'));
      await tester.ensureVisible(clearButton);
      await tester.pumpAndSettle();
      await tester.tap(clearButton);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();

      expect(find.text('2026-08-15'), findsNothing);
      expect((await taskGateway.getTasks('hh-1')).single.dueDate, isNull);
      expect((await db.getTasksForHousehold('hh-1')).single.dueDate, isNull);

      await tester.tap(find.byKey(const Key('task_open_detail_task-1')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('task_detail_due_date')))
            .data,
        'Sin fecha límite',
      );
    },
  );
}

Future<void> _pickTaskDueDate(WidgetTester tester, String day) async {
  final field = find.byKey(const Key('task_due_date_field'));
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  final calendarDialog = find.byType(DatePickerDialog);
  await tester.tap(
    find.descendant(of: calendarDialog, matching: find.text(day)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('ACEPTAR'));
  await tester.pumpAndSettle();
}

class _TasksFakeHttpOverrides extends HttpOverrides {
  _TasksFakeHttpOverrides(this.bytes);

  final List<int> bytes;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _TasksFakeHttpClient(bytes);
}

class _TasksFakeHttpClient implements HttpClient {
  _TasksFakeHttpClient(this.bytes);

  final List<int> bytes;

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    final isBroken = url.path.endsWith('/broken.png');
    return _TasksFakeHttpClientRequest(
      statusCode: isBroken ? 404 : 200,
      bytes: isBroken ? const [] : bytes,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TasksFakeHttpClientRequest implements HttpClientRequest {
  _TasksFakeHttpClientRequest({required this.statusCode, required this.bytes});

  final int statusCode;
  final List<int> bytes;

  @override
  final HttpHeaders headers = _TasksFakeHttpHeaders();

  @override
  Future<HttpClientResponse> close() async =>
      _TasksFakeHttpClientResponse(statusCode: statusCode, bytes: bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TasksFakeHttpHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _TasksFakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _TasksFakeHttpClientResponse({required this.statusCode, required this.bytes});

  @override
  final int statusCode;
  final List<int> bytes;

  @override
  int get contentLength => bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(bytes).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
