import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_controller.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_gateway.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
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
  final List<OsNotificationRequest> shown = [];
  final List<ScheduledOsNotificationRequest> scheduled = [];
  final List<int> cancelled = [];
  final _tapController = StreamController<NotificationTapPayload>.broadcast();

  @override
  Future<bool> initialize() async {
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
  _FakeDashboardGateway({Map<String, DashboardSnapshot> snapshots = const {}})
    : _snapshots = Map.of(snapshots);

  final Map<String, DashboardSnapshot> _snapshots;

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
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

class _FakeMaintenanceGateway implements MaintenanceGateway {
  _FakeMaintenanceGateway({
    List<AssetModel> initialAssets = const [],
    List<MaintenanceLogModel> initialLogs = const [],
  }) : _assets = List.of(initialAssets),
       _logs = List.of(initialLogs);

  final List<AssetModel> _assets;
  final List<MaintenanceLogModel> _logs;
  int _seq = 1;

  @override
  Future<MaintenanceData> getMaintenanceData(String householdId) async {
    return MaintenanceData(
      assets: _assets.where((a) => a.householdId == householdId).toList(),
      logs: _logs.where((l) => l.householdId == householdId).toList(),
    );
  }

  @override
  Future<AssetModel> createAsset({
    required String householdId,
    required CreateAssetInput input,
  }) async {
    final asset = AssetModel(
      id: 'asset-srv-${_seq++}',
      householdId: householdId,
      name: input.name,
      category: input.category,
      modelNumber: input.modelNumber,
      serialNumber: input.serialNumber,
      purchaseDate: input.purchaseDate,
      warrantyExpiry: input.warrantyExpiry,
      location: input.location,
      createdBy: input.createdBy,
    );
    _assets.add(asset);
    return asset;
  }

  @override
  Future<void> deleteAsset({
    required String householdId,
    required String assetId,
  }) async {
    _assets.removeWhere((a) => a.householdId == householdId && a.id == assetId);
    _logs.removeWhere(
      (l) => l.householdId == householdId && l.assetId == assetId,
    );
  }

  @override
  Future<MaintenanceLogModel> createMaintenanceLog({
    required String householdId,
    required CreateMaintenanceLogInput input,
  }) async {
    final log = MaintenanceLogModel(
      id: 'log-srv-${_seq++}',
      assetId: input.assetId,
      householdId: householdId,
      taskName: input.taskName,
      performedBy: input.performedBy,
      serviceDate: input.serviceDate,
      cost: input.cost,
      notes: input.notes,
      nextServiceDate: input.nextServiceDate,
      createdBy: input.createdBy,
    );
    _logs.add(log);
    return log;
  }

  @override
  Future<MaintenanceLogModel> updateMaintenanceLog({
    required String householdId,
    required String logId,
    required CreateMaintenanceLogInput input,
  }) async {
    final idx = _logs.indexWhere(
      (l) => l.householdId == householdId && l.id == logId,
    );
    final updated = _logs[idx].copyWith(
      taskName: input.taskName,
      performedBy: input.performedBy,
      serviceDate: input.serviceDate,
      cost: input.cost,
      notes: input.notes,
      nextServiceDate: input.nextServiceDate,
    );
    _logs[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteMaintenanceLog({
    required String householdId,
    required String logId,
  }) async {
    _logs.removeWhere((l) => l.householdId == householdId && l.id == logId);
  }
}

void main() {
  testWidgets(
    'schedules overdue maintenance reminder at 09:00 local time the day after active nextServiceDate in the active household without interfering with task reminders',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      // Seed another household asset and log to verify household isolation.
      await db.upsertAsset(
        CachedAssetsCompanion.insert(
          id: 'a-other',
          householdId: 'hh-2',
          name: 'Bomba otro hogar',
          category: 'PLUMBING',
        ),
      );
      await db.upsertMaintenanceLog(
        CachedMaintenanceLogsCompanion.insert(
          id: 'log-other',
          assetId: 'a-other',
          householdId: 'hh-2',
          taskName: 'Service',
          serviceDate: const Value('2026-01-01'),
          nextServiceDate: const Value('2026-06-10'),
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
            ],
          ),
        },
      );
      final maintenanceGateway = _FakeMaintenanceGateway(
        initialAssets: const [
          AssetModel(
            id: 'a-1',
            householdId: 'hh-1',
            name: 'Caldera',
            category: AssetCategory.hvac,
          ),
          AssetModel(
            id: 'a-2',
            householdId: 'hh-1',
            name: 'Heladera',
            category: AssetCategory.appliance,
          ),
        ],
        initialLogs: const [
          MaintenanceLogModel(
            id: 'log-1',
            assetId: 'a-1',
            householdId: 'hh-1',
            taskName: 'Revisión anual',
            serviceDate: '2026-01-01',
            nextServiceDate: '2026-06-10',
          ),
        ],
      );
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
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            notificationsStoreProvider.overrideWithValue(notificationsStore),
            settingsPreferencesStoreProvider.overrideWithValue(settingsStore),
            localNotificationsGatewayProvider.overrideWithValue(localGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeOsApp)),
      );
      container.read(maintenanceControllerProvider);
      await tester.pumpAndSettle();

      expect(localGateway.scheduled, hasLength(2));
      final taskReq = localGateway.scheduled.singleWhere(
        (r) => r.payload.notificationId == 'task_overdue_t-1',
      );
      expect(taskReq.title, 'Tarea vencida: Pagar luz');
      expect(taskReq.scheduledAt, DateTime(2026, 6, 11, 9, 0));
      expect(taskReq.payload.route, '/tasks');

      final maintReq = localGateway.scheduled.singleWhere(
        (r) => r.payload.notificationId == 'maintenance_overdue_a-1_2026-06-10',
      );
      expect(maintReq.title, 'Mantenimiento vencido: Caldera');
      expect(maintReq.body, 'Servicio pendiente desde 2026-06-10.');
      expect(maintReq.scheduledAt, DateTime(2026, 6, 11, 9, 0));
      expect(maintReq.payload.route, '/maintenance');
      expect(localGateway.shown, isEmpty);
      expect(localGateway.cancelled, isEmpty);

      // Logging a future maintenance service offline schedules its reminder from local cache.
      connectivity.online = false;
      final createFuture = container
          .read(maintenanceControllerProvider.notifier)
          .createLog(
            const CreateMaintenanceLogInput(
              assetId: 'a-2',
              taskName: 'Limpiar bobinas',
              serviceDate: '2026-06-10',
              nextServiceDate: '2026-06-12',
            ),
          );
      await tester.pumpAndSettle();
      await createFuture;
      await tester.pumpAndSettle();

      expect(localGateway.scheduled, hasLength(3));
      final secondMaint = localGateway.scheduled.last;
      expect(secondMaint.title, 'Mantenimiento vencido: Heladera');
      expect(secondMaint.body, 'Servicio pendiente desde 2026-06-12.');
      expect(secondMaint.scheduledAt, DateTime(2026, 6, 13, 9, 0));
      expect(secondMaint.payload.route, '/maintenance');
      expect(
        secondMaint.payload.notificationId,
        'maintenance_overdue_a-2_2026-06-12',
      );
    },
  );

  testWidgets(
    'cancels or reschedules maintenance reminders when a covering service is logged, nextServiceDate changes or is cleared, or the log or asset is deleted online or offline',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      const initialAsset = AssetModel(
        id: 'a-1',
        householdId: 'hh-1',
        name: 'Caldera',
        category: AssetCategory.hvac,
      );
      const initialLog = MaintenanceLogModel(
        id: 'log-1',
        assetId: 'a-1',
        householdId: 'hh-1',
        taskName: 'Revisión anual',
        serviceDate: '2026-01-01',
        nextServiceDate: '2026-06-10',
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
            ],
          ),
        },
      );
      final maintenanceGateway = _FakeMaintenanceGateway(
        initialAssets: const [initialAsset],
        initialLogs: const [initialLog],
      );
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
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            notificationsStoreProvider.overrideWithValue(notificationsStore),
            settingsPreferencesStoreProvider.overrideWithValue(settingsStore),
            localNotificationsGatewayProvider.overrideWithValue(localGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeOsApp)),
      );
      final maintNotifier = container.read(
        maintenanceControllerProvider.notifier,
      );
      await tester.pumpAndSettle();

      final taskOsId = localGateway.scheduled
          .singleWhere((r) => r.payload.notificationId == 'task_overdue_t-1')
          .id;
      final osId1 = localGateway.scheduled
          .singleWhere(
            (r) =>
                r.payload.notificationId == 'maintenance_overdue_a-1_2026-06-10',
          )
          .id;

      Future<void> settle(Future<void> op) async {
        await tester.pumpAndSettle();
        await op;
        await tester.pumpAndSettle();
      }

      // 1. Edit log online -> cancels osId1 and schedules osId2 for 2026-06-16 09:00.
      await settle(
        maintNotifier.updateLog(
          initialLog,
          const CreateMaintenanceLogInput(
            assetId: 'a-1',
            taskName: 'Revisión anual',
            serviceDate: '2026-01-01',
            nextServiceDate: '2026-06-15',
          ),
        ),
      );
      expect(localGateway.cancelled, [osId1]);
      final osId2 = localGateway.scheduled.last.id;
      expect(
        localGateway.scheduled.last.scheduledAt,
        DateTime(2026, 6, 16, 9, 0),
      );

      // 2. Log a covering service offline -> cancels osId2 with no new reminder.
      connectivity.online = false;
      final scheduledBeforeCover = localGateway.scheduled.length;
      await settle(
        maintNotifier.createLog(
          const CreateMaintenanceLogInput(
            assetId: 'a-1',
            taskName: 'Service realizado',
            serviceDate: '2026-06-15',
          ),
        ),
      );
      expect(localGateway.cancelled, [osId1, osId2]);
      expect(localGateway.scheduled, hasLength(scheduledBeforeCover));

      // 3. Create log offline with nextServiceDate 2026-06-20, then clear it offline.
      await settle(
        maintNotifier.createLog(
          const CreateMaintenanceLogInput(
            assetId: 'a-1',
            taskName: 'Control verano',
            serviceDate: '2026-06-15',
            nextServiceDate: '2026-06-20',
          ),
        ),
      );
      final osId3 = localGateway.scheduled.last.id;
      expect(
        localGateway.scheduled.last.scheduledAt,
        DateTime(2026, 6, 21, 9, 0),
      );
      final log3 = container
          .read(maintenanceControllerProvider)
          .logs
          .firstWhere((l) => l.taskName == 'Control verano');
      await settle(
        maintNotifier.updateLog(
          log3,
          const CreateMaintenanceLogInput(
            assetId: 'a-1',
            taskName: 'Control verano',
            serviceDate: '2026-06-15',
            nextServiceDate: null,
          ),
        ),
      );
      expect(localGateway.cancelled, [osId1, osId2, osId3]);

      // 4. Create log offline with nextServiceDate 2026-06-22, then delete that log offline.
      await settle(
        maintNotifier.createLog(
          const CreateMaintenanceLogInput(
            assetId: 'a-1',
            taskName: 'Cambio filtro',
            serviceDate: '2026-06-15',
            nextServiceDate: '2026-06-22',
          ),
        ),
      );
      final osId4 = localGateway.scheduled.last.id;
      final log4 = container
          .read(maintenanceControllerProvider)
          .logs
          .firstWhere((l) => l.taskName == 'Cambio filtro');
      await settle(maintNotifier.deleteLog(log4));
      expect(localGateway.cancelled, [osId1, osId2, osId3, osId4]);

      // 5. Create log offline with nextServiceDate 2026-06-25, then delete the asset offline.
      await settle(
        maintNotifier.createLog(
          const CreateMaintenanceLogInput(
            assetId: 'a-1',
            taskName: 'Inspección final',
            serviceDate: '2026-06-15',
            nextServiceDate: '2026-06-25',
          ),
        ),
      );
      final osId5 = localGateway.scheduled.last.id;
      await settle(maintNotifier.deleteAsset(initialAsset));
      expect(localGateway.cancelled, [osId1, osId2, osId3, osId4, osId5]);

      // Task reminder must never have been cancelled.
      expect(localGateway.cancelled, isNot(contains(taskOsId)));
    },
  );

  testWidgets(
    'does not fire a duplicate immediate OS alert on app open for an overdue maintenance service whose scheduled reminder already became due',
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
      final maintenanceGateway = _FakeMaintenanceGateway(
        initialAssets: const [
          AssetModel(
            id: 'a-1',
            householdId: 'hh-1',
            name: 'Caldera',
            category: AssetCategory.hvac,
          ),
        ],
        initialLogs: const [
          MaintenanceLogModel(
            id: 'log-1',
            assetId: 'a-1',
            householdId: 'hh-1',
            taskName: 'Revisión anual',
            serviceDate: '2026-01-01',
            nextServiceDate: '2026-06-10',
          ),
        ],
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
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            notificationsStoreProvider.overrideWithValue(notificationsStore),
            settingsPreferencesStoreProvider.overrideWithValue(settingsStore),
            localNotificationsGatewayProvider.overrideWithValue(localGateway),
          ],
          child: const HomeOsApp(),
        );
      }

      // Day 1: load maintenance and schedule overdue reminder for 2026-06-11 09:00.
      await tester.pumpWidget(buildApp(DateTime(2026, 6, 10, 10, 0)));
      await tester.pumpAndSettle();
      ProviderScope.containerOf(
        tester.element(find.byType(HomeOsApp)),
      ).read(maintenanceControllerProvider);
      await tester.pumpAndSettle();

      expect(localGateway.scheduled, hasLength(1));
      expect(
        localGateway.scheduled.single.scheduledAt,
        DateTime(2026, 6, 11, 9, 0),
      );
      expect(localGateway.shown, isEmpty);

      // Day 2 after 09:00: cold restart promotes reminder without cancelling or re-firing.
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
    'navigates directly to the Maintenance screen and marks the alert read when the app cold-launches from tapping a closed-app maintenance notification',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await db.upsertAsset(
        CachedAssetsCompanion.insert(
          id: 'a-1',
          householdId: 'hh-1',
          name: 'Caldera',
          category: 'HVAC',
        ),
      );
      await db.upsertMaintenanceLog(
        CachedMaintenanceLogsCompanion.insert(
          id: 'log-1',
          assetId: 'a-1',
          householdId: 'hh-1',
          taskName: 'Revisión anual',
          serviceDate: const Value('2026-01-01'),
          nextServiceDate: const Value('2026-06-10'),
        ),
      );

      final notificationsStore = InMemoryNotificationsStore();
      await notificationsStore.save(
        'user-1',
        'hh-1',
        StoredNotificationsData(
          scheduledReminders: {
            'maintenance_overdue_a-1_2026-06-10': ScheduledReminderRecord(
              osId: 54321,
              scheduledAt: DateTime(2026, 6, 11, 9, 0),
              title: 'Mantenimiento vencido: Caldera',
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
      final maintenanceGateway = _FakeMaintenanceGateway(
        initialAssets: const [
          AssetModel(
            id: 'a-1',
            householdId: 'hh-1',
            name: 'Caldera',
            category: AssetCategory.hvac,
          ),
        ],
        initialLogs: const [
          MaintenanceLogModel(
            id: 'log-1',
            assetId: 'a-1',
            householdId: 'hh-1',
            taskName: 'Revisión anual',
            serviceDate: '2026-01-01',
            nextServiceDate: '2026-06-10',
          ),
        ],
      );
      final settingsStore = InMemorySettingsPreferencesStore();
      final localGateway = _FakeLocalNotificationsGateway(
        permissionGranted: true,
        launchPayload: const NotificationTapPayload(
          route: '/maintenance',
          notificationId: 'maintenance_overdue_a-1_2026-06-10',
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
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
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

      expect(find.byKey(const Key('maintenance_screen')), findsOneWidget);
      expect(localGateway.shown, isEmpty);

      await tester.tap(find.byKey(const Key('nav_tab_home')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notifications_unread_badge')), findsNothing);
    },
  );
}
