import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';
import 'package:home_os_mobile/features/tasks/tasks_controller.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

class _FakeLocalNotificationsGateway implements LocalNotificationsGateway {
  _FakeLocalNotificationsGateway({
    this.permissionGranted = true,
    this.launchPayload,
  });

  bool permissionGranted;
  final NotificationTapPayload? launchPayload;
  bool _launchEmitted = false;
  int initializeCalls = 0;
  final List<OsNotificationRequest> shown = [];
  final List<ScheduledOsNotificationRequest> scheduled = [];
  final List<int> cancelled = [];
  final _tapController = StreamController<NotificationTapPayload>.broadcast();

  @override
  Future<bool> initialize() async {
    initializeCalls++;
    if (!_launchEmitted && launchPayload != null) {
      _launchEmitted = true;
      _tapController.add(launchPayload!);
    }
    return permissionGranted;
  }

  @override
  Future<void> show(OsNotificationRequest request) async {
    shown.add(request);
  }

  @override
  Future<void> schedule(ScheduledOsNotificationRequest request) async {
    scheduled.add(request);
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
  }

  @override
  Stream<NotificationTapPayload> get onNotificationTap => _tapController.stream;

  void dispose() {
    _tapController.close();
  }
}

class _FakeDashboardGateway implements DashboardGateway {
  _FakeDashboardGateway({
    Map<String, DashboardSnapshot> snapshots = const {},
    this.taskGateway,
  }) : _snapshots = Map.of(snapshots);

  final Map<String, DashboardSnapshot> _snapshots;
  final _FakeTaskGateway? taskGateway;

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    if (taskGateway != null) {
      final tasks = await taskGateway!.getTasks(householdId);
      return DashboardSnapshot(
        tasks: [
          for (final t in tasks)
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
        ],
      );
    }
    return _snapshots[householdId] ?? const DashboardSnapshot();
  }
}

class _FakeConnectivityMonitor implements ConnectivityMonitor {
  _FakeConnectivityMonitor({this.online = true});

  bool online;
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  void dispose() {
    _controller.close();
  }
}

class _FakeTaskGateway implements TaskGateway {
  _FakeTaskGateway({List<HouseholdTask> initialTasks = const []})
    : _tasks = List.of(initialTasks);

  final List<HouseholdTask> _tasks;
  int _seq = 1;

  @override
  Future<List<HouseholdTask>> getTasks(String householdId) async {
    return _tasks.where((t) => t.householdId == householdId).toList();
  }

  @override
  Future<HouseholdTask> createTask({
    required String householdId,
    required String creatorId,
    required CreateTaskInput input,
  }) async {
    final task = HouseholdTask(
      id: 'srv-${_seq++}',
      householdId: householdId,
      title: input.title,
      description: input.description,
      priority: input.priority,
      status: 'PENDING',
      dueDate: input.dueDate,
      assignedTo: input.assignedTo,
      isRecurring: input.isRecurring,
      recurrenceRule: input.recurrenceRule,
    );
    _tasks.add(task);
    return task;
  }

  @override
  Future<HouseholdTask> updateTask({
    required String householdId,
    required String taskId,
    required CreateTaskInput input,
  }) async {
    final idx = _tasks.indexWhere(
      (t) => t.householdId == householdId && t.id == taskId,
    );
    final updated = _tasks[idx].copyWith(
      title: input.title,
      description: input.description,
      priority: input.priority,
      dueDate: input.dueDate,
      assignedTo: input.assignedTo,
      isRecurring: input.isRecurring,
      recurrenceRule: input.recurrenceRule,
    );
    _tasks[idx] = updated;
    return updated;
  }

  @override
  Future<HouseholdTask> updateTaskStatus({
    required String householdId,
    required String taskId,
    required String status,
  }) async {
    final idx = _tasks.indexWhere(
      (t) => t.householdId == householdId && t.id == taskId,
    );
    final updated = _tasks[idx].copyWith(status: status);
    _tasks[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteTask({
    required String householdId,
    required String taskId,
  }) async {
    _tasks.removeWhere((t) => t.householdId == householdId && t.id == taskId);
  }
}

void main() {
  testWidgets(
    'schedules overdue reminder at 09:00 local time the day after dueDate for pending tasks in the active household and ignores completed or undated tasks',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      // Seed another household task in cache to verify household isolation.
      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 't-other',
          householdId: 'hh-2',
          title: 'Tarea otro hogar',
          priority: 'MEDIUM',
          status: 'PENDING',
          dueDate: const Value('2026-06-10'),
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
      final dashboardGateway = _FakeDashboardGateway(
        snapshots: const {
          'hh-1': DashboardSnapshot(
            tasks: [
              DashboardTask(
                id: 't-1',
                householdId: 'hh-1',
                title: 'Pagar luz',
                priority: 'HIGH',
                status: 'PENDING',
                dueDate: '2026-06-10',
              ),
              DashboardTask(
                id: 't-2',
                householdId: 'hh-1',
                title: 'Ya completada',
                priority: 'LOW',
                status: 'COMPLETED',
                dueDate: '2026-06-10',
              ),
              DashboardTask(
                id: 't-3',
                householdId: 'hh-1',
                title: 'Sin fecha',
                priority: 'MEDIUM',
                status: 'PENDING',
                dueDate: null,
              ),
            ],
          ),
        },
      );
      final connectivity = _FakeConnectivityMonitor(online: true);
      final taskGateway = _FakeTaskGateway();
      final notificationsStore = InMemoryNotificationsStore();
      final settingsStore = InMemorySettingsPreferencesStore();
      final localGateway = _FakeLocalNotificationsGateway(
        permissionGranted: true,
      );
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);
      addTearDown(localGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(
              () => DateTime(2026, 6, 10, 10, 0),
            ),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            notificationsStoreProvider.overrideWithValue(notificationsStore),
            settingsPreferencesStoreProvider.overrideWithValue(settingsStore),
            localNotificationsGatewayProvider.overrideWithValue(localGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(localGateway.scheduled, hasLength(1));
      final first = localGateway.scheduled.single;
      expect(first.title, 'Tarea vencida: Pagar luz');
      expect(first.body, 'Venció el 2026-06-10.');
      expect(first.scheduledAt, DateTime(2026, 6, 11, 9, 0));
      expect(first.payload.route, '/tasks');
      expect(first.payload.notificationId, 'task_overdue_t-1');
      expect(localGateway.shown, isEmpty);

      // Creating a task offline also schedules its overdue reminder from local cache.
      connectivity.online = false;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeOsApp)),
      );
      final createFuture = container
          .read(tasksControllerProvider.notifier)
          .createTask(
            const CreateTaskInput(
              title: 'Sacar basura',
              dueDate: '2026-06-12',
            ),
          );
      await tester.pumpAndSettle();
      await createFuture;
      await tester.pumpAndSettle();

      expect(localGateway.scheduled, hasLength(2));
      final second = localGateway.scheduled.last;
      expect(second.title, 'Tarea vencida: Sacar basura');
      expect(second.body, 'Venció el 2026-06-12.');
      expect(second.scheduledAt, DateTime(2026, 6, 13, 9, 0));
      expect(second.payload.route, '/tasks');
      expect(second.payload.notificationId, startsWith('task_overdue_local-'));
    },
  );

  testWidgets(
    'cancels or reschedules the OS reminder when a task is completed, deleted, or its due date changes online or offline',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      const initialTask = HouseholdTask(
        id: 't-1',
        householdId: 'hh-1',
        title: 'Pagar luz',
        priority: 'HIGH',
        status: 'PENDING',
        dueDate: '2026-06-10',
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
      final taskGateway = _FakeTaskGateway(initialTasks: const [initialTask]);
      final dashboardGateway = _FakeDashboardGateway(taskGateway: taskGateway);
      final connectivity = _FakeConnectivityMonitor(online: true);
      final notificationsStore = InMemoryNotificationsStore();
      final settingsStore = InMemorySettingsPreferencesStore();
      final localGateway = _FakeLocalNotificationsGateway(
        permissionGranted: true,
      );
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);
      addTearDown(localGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(
              () => DateTime(2026, 6, 10, 10, 0),
            ),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            notificationsStoreProvider.overrideWithValue(notificationsStore),
            settingsPreferencesStoreProvider.overrideWithValue(settingsStore),
            localNotificationsGatewayProvider.overrideWithValue(localGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(localGateway.scheduled, hasLength(1));
      final t1OsId = localGateway.scheduled.single.id;
      expect(localGateway.scheduled.single.scheduledAt, DateTime(2026, 6, 11, 9, 0));

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeOsApp)),
      );
      final tasksNotifier = container.read(tasksControllerProvider.notifier);
      await tester.pumpAndSettle();

      // Update due date online -> cancels old reminder and reschedules new date.
      final updateFuture = tasksNotifier.updateTask(
        initialTask,
        const CreateTaskInput(
          title: 'Pagar luz',
          priority: 'HIGH',
          dueDate: '2026-06-14',
        ),
      );
      await tester.pumpAndSettle();
      await updateFuture;
      await tester.pumpAndSettle();

      expect(localGateway.cancelled, [t1OsId]);
      expect(localGateway.scheduled, hasLength(2));
      expect(localGateway.scheduled.last.id, t1OsId);
      expect(localGateway.scheduled.last.scheduledAt, DateTime(2026, 6, 15, 9, 0));

      // Complete task offline -> cancels scheduled reminder.
      connectivity.online = false;
      final updatedTask = container.read(tasksControllerProvider).tasks.single;
      final toggleFuture = tasksNotifier.toggleTaskStatus(updatedTask);
      await tester.pumpAndSettle();
      await toggleFuture;
      await tester.pumpAndSettle();

      expect(localGateway.cancelled, [t1OsId, t1OsId]);
      expect(localGateway.scheduled, hasLength(2));

      // Create a task offline, then delete it offline -> schedules then cancels.
      final createFuture = tasksNotifier.createTask(
        const CreateTaskInput(
          title: 'Comprar filtros',
          dueDate: '2026-06-12',
        ),
      );
      await tester.pumpAndSettle();
      await createFuture;
      await tester.pumpAndSettle();

      expect(localGateway.scheduled, hasLength(3));
      final t2 = container
          .read(tasksControllerProvider)
          .tasks
          .firstWhere((t) => t.title == 'Comprar filtros');
      final t2OsId = localGateway.scheduled.last.id;
      expect(localGateway.scheduled.last.scheduledAt, DateTime(2026, 6, 13, 9, 0));

      final deleteFuture = tasksNotifier.deleteTask(t2);
      await tester.pumpAndSettle();
      await deleteFuture;
      await tester.pumpAndSettle();

      expect(localGateway.cancelled, [t1OsId, t1OsId, t2OsId]);
      expect(localGateway.scheduled, hasLength(3));
    },
  );

  testWidgets(
    'does not fire a duplicate immediate OS alert on app open for an overdue task whose scheduled reminder already became due',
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
      final dashboardGateway = _FakeDashboardGateway(
        snapshots: const {
          'hh-1': DashboardSnapshot(
            tasks: [
              DashboardTask(
                id: 't-1',
                householdId: 'hh-1',
                title: 'Pagar luz',
                priority: 'HIGH',
                status: 'PENDING',
                dueDate: '2026-06-10',
              ),
            ],
          ),
        },
      );
      final notificationsStore = InMemoryNotificationsStore();
      final settingsStore = InMemorySettingsPreferencesStore();
      final localGateway = _FakeLocalNotificationsGateway(
        permissionGranted: true,
      );
      addTearDown(authGateway.dispose);
      addTearDown(localGateway.dispose);

      Widget buildApp(DateTime now) {
        return ProviderScope(
          key: UniqueKey(),
          overrides: [
            clockProvider.overrideWithValue(() => now),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            notificationsStoreProvider.overrideWithValue(notificationsStore),
            settingsPreferencesStoreProvider.overrideWithValue(settingsStore),
            localNotificationsGatewayProvider.overrideWithValue(localGateway),
          ],
          child: const HomeOsApp(),
        );
      }

      // Day 1: schedules reminder for next day at 09:00, no immediate alert.
      await tester.pumpWidget(buildApp(DateTime(2026, 6, 10, 10, 0)));
      await tester.pumpAndSettle();

      expect(localGateway.scheduled, hasLength(1));
      expect(localGateway.scheduled.single.scheduledAt, DateTime(2026, 6, 11, 9, 0));
      expect(localGateway.shown, isEmpty);

      // Day 2 after 09:00: cold restart must not duplicate OS alert or cancel delivered reminder.
      await tester.pumpWidget(buildApp(DateTime(2026, 6, 11, 10, 0)));
      await tester.pumpAndSettle();

      expect(localGateway.shown, isEmpty);
      expect(localGateway.cancelled, isEmpty);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '1',
      );
    },
  );

  testWidgets(
    'navigates directly to the Tasks screen and marks the alert read when the app cold-launches from tapping a closed-app task notification',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 't-1',
          householdId: 'hh-1',
          title: 'Pagar luz',
          priority: 'HIGH',
          status: 'PENDING',
          dueDate: const Value('2026-06-10'),
        ),
      );

      final notificationsStore = InMemoryNotificationsStore();
      await notificationsStore.save(
        'user-1',
        'hh-1',
        StoredNotificationsData(
          scheduledReminders: {
            'task_overdue_t-1': ScheduledReminderRecord(
              osId: 12345,
              scheduledAt: DateTime(2026, 6, 11, 9, 0),
              title: 'Tarea vencida: Pagar luz',
              dueDate: '2026-06-10',
            ),
          },
        ),
      );

      final authGateway = FakeAuthGateway(
        initialUser: null,
        signedInUser: const AuthUser(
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
      final dashboardGateway = _FakeDashboardGateway(
        snapshots: const {
          'hh-1': DashboardSnapshot(
            tasks: [
              DashboardTask(
                id: 't-1',
                householdId: 'hh-1',
                title: 'Pagar luz',
                priority: 'HIGH',
                status: 'PENDING',
                dueDate: '2026-06-10',
              ),
            ],
          ),
        },
      );
      final settingsStore = InMemorySettingsPreferencesStore();
      final localGateway = _FakeLocalNotificationsGateway(
        permissionGranted: true,
        launchPayload: const NotificationTapPayload(
          route: '/tasks',
          notificationId: 'task_overdue_t-1',
        ),
      );
      addTearDown(authGateway.dispose);
      addTearDown(localGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(
              () => DateTime(2026, 6, 11, 10, 0),
            ),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            notificationsStoreProvider.overrideWithValue(notificationsStore),
            settingsPreferencesStoreProvider.overrideWithValue(settingsStore),
            localNotificationsGatewayProvider.overrideWithValue(localGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pump();

      // Simulate async session restore completing after launch payload fired.
      await authGateway.signIn(email: 'ana@test.invalid', password: 'secret');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tasks_screen')), findsOneWidget);
      expect(localGateway.shown, isEmpty);

      await tester.tap(find.byKey(const Key('nav_tab_home')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notifications_unread_badge')), findsNothing);
    },
  );
}
