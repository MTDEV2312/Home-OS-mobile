import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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
  _FakeLocalNotificationsGateway({this.permissionGranted = true});

  bool permissionGranted;
  final List<OsNotificationRequest> shown = [];
  final List<ScheduledOsNotificationRequest> scheduled = [];
  final List<int> cancelled = [];
  final _tapController = StreamController<NotificationTapPayload>.broadcast();

  @override
  Future<bool> initialize() async => permissionGranted;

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

class _DelayedSettingsPreferencesStore implements SettingsPreferencesStore {
  _DelayedSettingsPreferencesStore({required this.initialReadCompleter});

  final Completer<NotificationPreferences?> initialReadCompleter;
  bool _initialReadUsed = false;
  AppThemePreference _theme = AppThemePreference.system;
  final Map<String, NotificationPreferences> _notifsByUser = {};

  @override
  Future<AppThemePreference> readThemePreference() async => _theme;

  @override
  Future<void> saveThemePreference(AppThemePreference preference) async {
    _theme = preference;
  }

  @override
  Future<NotificationPreferences?> readNotificationPreferences(
    String userId,
  ) async {
    if (!_initialReadUsed) {
      _initialReadUsed = true;
      return initialReadCompleter.future;
    }
    return _notifsByUser[userId];
  }

  @override
  Future<void> saveNotificationPreferences(
    String userId,
    NotificationPreferences preferences,
  ) async {
    _notifsByUser[userId] = preferences;
  }
}

class _FakeDashboardGateway implements DashboardGateway {
  _FakeDashboardGateway({required this.taskGateway});

  final _FakeTaskGateway taskGateway;

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    final tasks = await taskGateway.getTasks(householdId);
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
    'cancels pending scheduled overdue task and maintenance reminders when their Settings toggles are turned off and reschedules them when re-enabled',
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
      await db.upsertAsset(
        CachedAssetsCompanion.insert(
          id: 'a-1',
          householdId: 'hh-1',
          name: 'Caldera',
          category: 'Climatización',
        ),
      );
      await db.upsertMaintenanceLog(
        CachedMaintenanceLogsCompanion.insert(
          id: 'l-1',
          householdId: 'hh-1',
          assetId: 'a-1',
          taskName: 'Revisión anual',
          serviceDate: const Value('2026-05-01'),
          nextServiceDate: const Value('2026-06-12'),
        ),
      );

      final notificationsStore = InMemoryNotificationsStore();
      await notificationsStore.save(
        'user-1',
        'hh-1',
        StoredNotificationsData(
          scheduledReminders: {
            'task_overdue_t-1': ScheduledReminderRecord(
              osId: 999,
              scheduledAt: DateTime(2026, 6, 11, 9, 0),
              title: 'Tarea vencida: Pagar luz',
              dueDate: '2026-06-10',
            ),
          },
        ),
      );

      final initialSettingsCompleter = Completer<NotificationPreferences?>();
      final settingsStore = _DelayedSettingsPreferencesStore(
        initialReadCompleter: initialSettingsCompleter,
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
      final taskGateway = _FakeTaskGateway(
        initialTasks: const [
          HouseholdTask(
            id: 't-1',
            householdId: 'hh-1',
            title: 'Pagar luz',
            priority: 'HIGH',
            status: 'PENDING',
            dueDate: '2026-06-10',
          ),
        ],
      );
      final dashboardGateway = _FakeDashboardGateway(taskGateway: taskGateway);
      final connectivity = _FakeConnectivityMonitor(online: true);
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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Phase A: while initial settings are still loading, existing reminders must not be cancelled.
      expect(localGateway.cancelled, isEmpty);

      initialSettingsCompleter.complete(
        const NotificationPreferences(tasks: true, maintenance: true),
      );
      await tester.pumpAndSettle();

      // Phase B: both overdue reminders are scheduled once settings load.
      final taskReminder = localGateway.scheduled.firstWhere(
        (r) => r.payload.notificationId == 'task_overdue_t-1',
      );
      final maintenanceReminder = localGateway.scheduled.firstWhere(
        (r) => r.payload.notificationId == 'maintenance_overdue_a-1_2026-06-12',
      );
      final t1OsId = taskReminder.id;
      final m1OsId = maintenanceReminder.id;
      final cancelledBeforeToggle = List<int>.of(localGateway.cancelled);

      // Navigate to Settings and disable Tasks.
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/settings');
      await tester.pumpAndSettle();

      final tasksToggle = find.byKey(const Key('settings_notif_tasks'));
      await tester.ensureVisible(tasksToggle);
      await tester.tap(tasksToggle);
      await tester.pumpAndSettle();

      final cancelledAfterTasksOff = localGateway.cancelled.sublist(
        cancelledBeforeToggle.length,
      );
      expect(cancelledAfterTasksOff, [t1OsId]);
      expect(cancelledAfterTasksOff, isNot(contains(m1OsId)));

      // Creating a new pending task while Tasks is OFF must not schedule a reminder.
      final scheduledCountWhileTasksOff = localGateway.scheduled.length;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeOsApp)),
      );
      final createFuture = container
          .read(tasksControllerProvider.notifier)
          .createTask(
            const CreateTaskInput(
              title: 'Sacar basura',
              dueDate: '2026-06-14',
            ),
          );
      await tester.pumpAndSettle();
      await createFuture;
      await tester.pumpAndSettle();

      expect(localGateway.scheduled, hasLength(scheduledCountWhileTasksOff));

      // Disable Maintenance -> cancels maintenance reminder only.
      final cancelledBeforeMaintOff = localGateway.cancelled.length;
      final maintenanceToggle = find.byKey(
        const Key('settings_notif_maintenance'),
      );
      await tester.ensureVisible(maintenanceToggle);
      await tester.tap(maintenanceToggle);
      await tester.pumpAndSettle();

      expect(
        localGateway.cancelled.sublist(cancelledBeforeMaintOff),
        [m1OsId],
      );

      // Re-enable both Tasks and Maintenance -> reschedules pending reminders.
      final scheduledBeforeReenable = localGateway.scheduled.length;
      await tester.ensureVisible(tasksToggle);
      await tester.tap(tasksToggle);
      await tester.pumpAndSettle();

      await tester.ensureVisible(maintenanceToggle);
      await tester.tap(maintenanceToggle);
      await tester.pumpAndSettle();

      final rescheduledIds = localGateway.scheduled
          .sublist(scheduledBeforeReenable)
          .map((r) => r.payload.notificationId)
          .toSet();
      expect(rescheduledIds, contains('task_overdue_t-1'));
      expect(rescheduledIds, contains('task_overdue_srv-1'));
      expect(
        rescheduledIds,
        contains('maintenance_overdue_a-1_2026-06-12'),
      );
    },
  );
}
