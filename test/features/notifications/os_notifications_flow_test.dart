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
import 'package:home_os_mobile/features/realtime/household_realtime_gateway.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

class FakeLocalNotificationsGateway implements LocalNotificationsGateway {
  FakeLocalNotificationsGateway({this.permissionGranted = true});

  bool permissionGranted;
  int initializeCalls = 0;
  final List<OsNotificationRequest> shown = [];
  final _tapController = StreamController<NotificationTapPayload>.broadcast();

  @override
  Future<bool> initialize() async {
    initializeCalls++;
    return permissionGranted;
  }

  @override
  Future<void> show(OsNotificationRequest request) async {
    shown.add(request);
  }

  @override
  Future<void> schedule(ScheduledOsNotificationRequest request) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Stream<NotificationTapPayload> get onNotificationTap => _tapController.stream;

  void simulateTap(NotificationTapPayload payload) {
    _tapController.add(payload);
  }

  void dispose() {
    _tapController.close();
  }
}

class FakeDashboardGateway implements DashboardGateway {
  FakeDashboardGateway({Map<String, DashboardSnapshot> snapshots = const {}})
    : _snapshots = Map.of(snapshots);

  final Map<String, DashboardSnapshot> _snapshots;

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    return _snapshots[householdId] ?? const DashboardSnapshot();
  }
}

class _FakeRealtimeGateway implements HouseholdRealtimeGateway {
  final _controller = StreamController<HouseholdRealtimeEvent>.broadcast();

  @override
  Stream<HouseholdRealtimeEvent> watchHousehold(String householdId) =>
      _controller.stream;

  void emit(String householdId, String table) {
    _controller.add(
      HouseholdRealtimeEvent(householdId: householdId, table: table),
    );
  }

  void dispose() {
    _controller.close();
  }
}

void main() {
  testWidgets(
    'dispatches OS heads-up notifications once for new unread household alerts without re-firing across cold restarts, and skips notifications when permission is denied or category toggle is off',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await db.replaceMaintenanceDataForHousehold(
        householdId: 'hh-1',
        assets: [
          CachedAssetsCompanion.insert(
            id: 'a-1',
            householdId: 'hh-1',
            name: 'Caldera',
            category: 'HVAC',
          ),
        ],
        logs: [
          CachedMaintenanceLogsCompanion.insert(
            id: 'log-1',
            assetId: 'a-1',
            householdId: 'hh-1',
            taskName: 'Revisión',
            serviceDate: const Value('2026-01-01'),
            nextServiceDate: const Value('2026-06-01'),
          ),
        ],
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
      final dashboardGateway = FakeDashboardGateway(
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
            expenses: [
              DashboardExpense(
                id: 'e-1',
                householdId: 'hh-1',
                description: 'Mercado',
                amount: 900,
                date: '2026-06-12',
              ),
            ],
            budgets: [
              DashboardBudget(
                id: 'b-1',
                householdId: 'hh-1',
                amount: 1000,
                period: 'MONTHLY',
                startDate: '2026-06-01',
              ),
            ],
          ),
        },
      );
      final notificationsStore = InMemoryNotificationsStore();
      final settingsStore = InMemorySettingsPreferencesStore();
      await settingsStore.saveNotificationPreferences(
        'user-1',
        const NotificationPreferences(
          tasks: true,
          expenses: false,
          maintenance: true,
          shopping: false,
        ),
      );
      final localGateway = FakeLocalNotificationsGateway(
        permissionGranted: true,
      );
      addTearDown(authGateway.dispose);
      addTearDown(localGateway.dispose);

      Widget buildApp({
        required LocalNotificationsGateway gateway,
        required NotificationsStore store,
      }) {
        return ProviderScope(
          key: UniqueKey(),
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 6, 15)),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            notificationsStoreProvider.overrideWithValue(store),
            settingsPreferencesStoreProvider.overrideWithValue(settingsStore),
            localNotificationsGatewayProvider.overrideWithValue(gateway),
          ],
          child: const HomeOsApp(),
        );
      }

      // Part 1: Permission granted -> dispatches only enabled categories (tasks + maintenance)
      await tester.pumpWidget(
        buildApp(gateway: localGateway, store: notificationsStore),
      );
      await tester.pumpAndSettle();

      expect(localGateway.shown, hasLength(2));
      expect(
        localGateway.shown.map((r) => r.title),
        containsAll([
          'Tarea vencida: Pagar luz',
          'Mantenimiento vencido: Caldera',
        ]),
      );
      expect(
        localGateway.shown.map((r) => r.payload.route),
        containsAll(['/tasks', '/maintenance']),
      );
      expect(
        localGateway.shown.map((r) => r.payload.notificationId),
        containsAll(['task_overdue_t-1', 'maintenance_overdue_a-1_2026-06-01']),
      );

      // Part 2: Cold restart does not re-fire already delivered notifications
      await tester.pumpWidget(
        buildApp(gateway: localGateway, store: notificationsStore),
      );
      await tester.pumpAndSettle();
      expect(localGateway.shown, hasLength(2));

      // Part 3: Enabling expenses toggle delivers the newly visible budget warning
      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();
      final expensesToggle = find.byKey(const Key('settings_notif_expenses'));
      await tester.ensureVisible(expensesToggle);
      await tester.tap(expensesToggle);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(localGateway.shown, hasLength(3));
      expect(
        localGateway.shown.last.title,
        'Presupuesto cerca del límite',
      );
      expect(localGateway.shown.last.payload.route, '/expenses');
      expect(
        localGateway.shown.last.payload.notificationId,
        'budget_warning_2026-06',
      );

      // Part 4: Permission denied -> no OS pop-ups, but in-app badge still shows 3
      final deniedGateway = FakeLocalNotificationsGateway(
        permissionGranted: false,
      );
      addTearDown(deniedGateway.dispose);
      final freshStore = InMemoryNotificationsStore();

      await tester.pumpWidget(
        buildApp(gateway: deniedGateway, store: freshStore),
      );
      await tester.pumpAndSettle();

      expect(deniedGateway.shown, isEmpty);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '3',
      );
    },
  );

  testWidgets(
    'dispatches debounced OS notifications on live Supabase Realtime household updates respecting Settings preferences and navigates to the target module marking in-app alert as read when tapped',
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
      final dashboardGateway = FakeDashboardGateway(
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
      await settingsStore.saveNotificationPreferences(
        'user-1',
        const NotificationPreferences(
          tasks: true,
          expenses: true,
          maintenance: true,
          shopping: false,
        ),
      );
      final localGateway = FakeLocalNotificationsGateway(
        permissionGranted: true,
      );
      final realtimeGateway = _FakeRealtimeGateway();
      addTearDown(authGateway.dispose);
      addTearDown(localGateway.dispose);
      addTearDown(realtimeGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 6, 15)),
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
            householdRealtimeGatewayProvider.overrideWithValue(realtimeGateway),
            realtimeDebounceDurationProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Startup delivered the single overdue task notification.
      expect(localGateway.shown, hasLength(1));
      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '1',
      );
      localGateway.shown.clear();

      // Disabled shopping toggle emits no OS notification.
      realtimeGateway.emit('hh-1', 'shopping_list_items');
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();
      expect(localGateway.shown, isEmpty);

      // Rapid burst across tasks + expenses emits a single summary banner.
      realtimeGateway.emit('hh-1', 'tasks');
      realtimeGateway.emit('hh-1', 'expenses');
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();
      expect(localGateway.shown, hasLength(1));
      expect(localGateway.shown.single.title, 'Actualización en tu hogar');
      expect(localGateway.shown.single.payload.route, '/');

      // Single enabled expenses event emits a targeted expenses banner.
      realtimeGateway.emit('hh-1', 'expenses');
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();
      expect(localGateway.shown, hasLength(2));
      expect(localGateway.shown.last.title, 'Cambios en gastos');
      expect(localGateway.shown.last.payload.route, '/expenses');

      // Tapping notification with notificationId navigates and marks it read.
      localGateway.simulateTap(
        const NotificationTapPayload(
          route: '/tasks',
          notificationId: 'task_overdue_t-1',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tasks_screen')), findsOneWidget);

      await tester.tap(find.byKey(const Key('nav_tab_home')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notifications_unread_badge')), findsNothing);

      // Tapping notification without notificationId navigates to target module.
      localGateway.simulateTap(
        const NotificationTapPayload(route: '/expenses'),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('expenses_screen')), findsOneWidget);
    },
  );
}
