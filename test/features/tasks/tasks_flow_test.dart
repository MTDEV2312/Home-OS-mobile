import 'dart:async';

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

class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({AuthUser? initialUser}) : _currentUser = initialUser;

  AuthUser? _currentUser;
  final _controller = StreamController<AuthUser?>.broadcast();

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Stream<AuthUser?> get onAuthStateChange => _controller.stream;

  @override
  Future<void> signIn({required String email, required String password}) async {
    _currentUser = AuthUser(id: 'user-1', email: email);
    _controller.add(_currentUser);
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
  }
}

class FakeHouseholdGateway implements HouseholdGateway {
  FakeHouseholdGateway({List<UserHousehold> households = const []})
    : _households = List.of(households);

  final List<UserHousehold> _households;

  @override
  Future<List<UserHousehold>> getUserHouseholds(String userId) async {
    return List.of(_households);
  }

  @override
  Future<UserHousehold> createHousehold({
    required String name,
    required String userId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<List<HouseholdMemberDetails>> getHouseholdMembers(
    String householdId,
  ) async {
    return const [];
  }

  @override
  Future<void> updateMemberRole({
    required String householdId,
    required String userId,
    required HouseholdRole newRole,
  }) async {}

  @override
  Future<void> removeMember({
    required String householdId,
    required String userId,
  }) async {}
}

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
                priority: t.priority,
                status: t.status,
                dueDate: t.dueDate,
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
    );
    _tasksByHousehold.putIfAbsent(householdId, () => []).add(task);
    return task;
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

      await tester.tap(find.byKey(const Key('open_tasks_button')));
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

      await tester.tap(find.byKey(const Key('open_tasks_button')));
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
      await tester.enterText(
        find.byKey(const Key('task_due_date_field')),
        '2026-12-17',
      );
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

      await tester.tap(find.byKey(const Key('open_tasks_button')));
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

      await tester.tap(find.byKey(const Key('open_tasks_button')));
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

      await tester.tap(find.byKey(const Key('open_tasks_button')));
      await tester.pumpAndSettle();

      expect(find.text('Lavar ropa'), findsOneWidget);
      expect(find.byKey(const Key('tasks_pending_sync_banner')), findsNothing);

      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Comprar pan',
      );
      await tester.enterText(
        find.byKey(const Key('task_due_date_field')),
        '2026-12-17',
      );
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

      await tester.tap(find.byKey(const Key('open_tasks_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Comprar pan',
      );
      await tester.enterText(
        find.byKey(const Key('task_due_date_field')),
        '2026-12-17',
      );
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
}
