import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

class FakeDashboardGateway implements DashboardGateway {
  FakeDashboardGateway({
    Map<String, DashboardSnapshot> snapshots = const {},
    this.throwOnFetch = false,
  }) : _snapshots = Map.of(snapshots);

  final Map<String, DashboardSnapshot> _snapshots;
  bool throwOnFetch;

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    if (throwOnFetch) {
      throw Exception('Network unavailable');
    }
    return _snapshots[householdId] ?? const DashboardSnapshot();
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

void main() {
  testWidgets(
    'shows unread badge on dashboard bell, lists overdue task, budget, and maintenance alerts in panel, and tapping an alert marks it read and navigates to its module',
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
      addTearDown(authGateway.dispose);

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
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('open_notifications_button')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '3',
      );

      await tester.tap(find.byKey(const Key('open_notifications_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('notifications_panel')), findsOneWidget);
      expect(
        find.byKey(const Key('notification_item_task_overdue_t-1')),
        findsOneWidget,
      );
      expect(find.text('Tarea vencida: Pagar luz'), findsOneWidget);
      expect(
        find.byKey(const Key('notification_item_budget_warning_2026-06')),
        findsOneWidget,
      );
      expect(find.text('Presupuesto cerca del límite'), findsOneWidget);
      expect(
        find.byKey(
          const Key('notification_item_maintenance_overdue_a-1_2026-06-01'),
        ),
        findsOneWidget,
      );
      expect(find.text('Mantenimiento vencido: Caldera'), findsOneWidget);

      // Tap overdue task notification -> marks read and navigates to /tasks
      await tester.tap(
        find.byKey(const Key('notification_item_task_overdue_t-1')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tasks_screen')), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '2',
      );

      await tester.tap(find.byKey(const Key('open_notifications_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('notification_unread_dot_task_overdue_t-1')),
        findsNothing,
      );
      expect(
        find.byKey(
          const Key('notification_unread_dot_budget_warning_2026-06'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'marks single or all notifications as read, deletes individual or clears all persisting across rebuilds without resurrecting dismissed alerts and showing empty state',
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
      addTearDown(authGateway.dispose);

      Widget buildApp() {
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
            notificationsStoreProvider.overrideWithValue(notificationsStore),
          ],
          child: const HomeOsApp(),
        );
      }

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_notifications_button')));
      await tester.pumpAndSettle();

      // Mark single notification as read
      await tester.tap(
        find.byKey(const Key('notification_mark_read_task_overdue_t-1')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notification_unread_dot_task_overdue_t-1')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('notification_mark_read_task_overdue_t-1')),
        findsNothing,
      );
      expect(
        find.byKey(
          const Key('notification_unread_dot_budget_warning_2026-06'),
        ),
        findsOneWidget,
      );

      // Mark all remaining notifications as read
      await tester.tap(
        find.byKey(const Key('notifications_mark_all_read_button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notifications_mark_all_read_button')),
        findsNothing,
      );
      expect(
        find.byKey(
          const Key('notification_unread_dot_budget_warning_2026-06'),
        ),
        findsNothing,
      );
      expect(
        find.byKey(
          const Key('notification_unread_dot_maintenance_overdue_a-1_2026-06-01'),
        ),
        findsNothing,
      );

      // Delete individual notification
      await tester.tap(
        find.byKey(const Key('notification_delete_budget_warning_2026-06')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notification_item_budget_warning_2026-06')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('notification_item_task_overdue_t-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const Key('notification_item_maintenance_overdue_a-1_2026-06-01'),
        ),
        findsOneWidget,
      );

      // Cold restart preserves read state and dismissed deletion
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notifications_unread_badge')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('open_notifications_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notification_item_budget_warning_2026-06')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('notification_item_task_overdue_t-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('notification_unread_dot_task_overdue_t-1')),
        findsNothing,
      );
      expect(
        find.byKey(
          const Key('notification_item_maintenance_overdue_a-1_2026-06-01'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const Key('notification_unread_dot_maintenance_overdue_a-1_2026-06-01'),
        ),
        findsNothing,
      );

      // Clear all notifications
      await tester.tap(find.byKey(const Key('notifications_clear_all_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notifications_empty_state')),
        findsOneWidget,
      );
      expect(
        find.text('No tienes notificaciones pendientes'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('notifications_clear_all_button')),
        findsNothing,
      );

      // Second cold restart does not resurrect dismissed alerts
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notifications_unread_badge')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('open_notifications_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notifications_empty_state')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'isolates notifications per active household, respects notification preference toggles from settings, and works offline from cached data',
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
          UserHousehold(
            household: Household(
              id: 'hh-2',
              name: 'Depto Sur',
              inviteCode: 'SUR456',
              ownerId: 'user-2',
            ),
            role: HouseholdRole.member,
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
          'hh-2': DashboardSnapshot(
            tasks: [
              DashboardTask(
                id: 't-2',
                householdId: 'hh-2',
                title: 'Lavar terraza',
                priority: 'MEDIUM',
                status: 'PENDING',
                dueDate: '2026-06-12',
              ),
            ],
            expenses: [
              DashboardExpense(
                id: 'e-2',
                householdId: 'hh-2',
                description: 'Pintura',
                amount: 1100,
                date: '2026-06-13',
              ),
            ],
            budgets: [
              DashboardBudget(
                id: 'b-2',
                householdId: 'hh-2',
                amount: 1000,
                period: 'MONTHLY',
                startDate: '2026-06-01',
              ),
            ],
          ),
        },
      );
      final notificationsStore = InMemoryNotificationsStore();
      await notificationsStore.save(
        'user-1',
        'hh-1',
        StoredNotificationsData(
          items: [
            AppNotification(
              id: 'shop_1',
              title: 'Lista actualizada',
              description: 'Se agregaron artículos.',
              timestamp: DateTime(2026, 6, 15),
              type: AppNotificationType.info,
              category: AppNotificationCategory.shopping,
              link: '/shopping',
            ),
          ],
        ),
      );
      final activeHouseholdStore = InMemoryActiveHouseholdStore('hh-1');
      final settingsPreferencesStore = InMemorySettingsPreferencesStore();
      await settingsPreferencesStore.saveNotificationPreferences(
        'user-1',
        const NotificationPreferences(
          tasks: true,
          expenses: true,
          maintenance: true,
          shopping: true,
        ),
      );
      final connectivityMonitor = FakeConnectivityMonitor(online: true);
      addTearDown(authGateway.dispose);
      addTearDown(connectivityMonitor.dispose);

      Widget buildApp() {
        return ProviderScope(
          key: UniqueKey(),
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 6, 15)),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              activeHouseholdStore,
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            connectivityMonitorProvider.overrideWithValue(connectivityMonitor),
            notificationsStoreProvider.overrideWithValue(notificationsStore),
            settingsPreferencesStoreProvider.overrideWithValue(
              settingsPreferencesStore,
            ),
          ],
          child: const HomeOsApp(),
        );
      }

      // Household isolation
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '4',
      );

      await tester.tap(find.byKey(const Key('open_notifications_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notification_item_task_overdue_t-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('notification_item_budget_warning_2026-06')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const Key('notification_item_maintenance_overdue_a-1_2026-06-01'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('notification_item_shop_1')), findsOneWidget);
      expect(
        find.byKey(const Key('notification_item_task_overdue_t-2')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('notification_item_budget_exceeded_2026-06')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const Key('notification_mark_read_task_overdue_t-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('notification_delete_budget_warning_2026-06')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '2',
      );

      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('household_option_hh-2')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '2',
      );

      await tester.tap(find.byKey(const Key('open_notifications_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notification_item_task_overdue_t-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('notification_item_budget_exceeded_2026-06')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('notification_item_task_overdue_t-1')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('notification_item_budget_warning_2026-06')),
        findsNothing,
      );
      expect(
        find.byKey(
          const Key('notification_item_maintenance_overdue_a-1_2026-06-01'),
        ),
        findsNothing,
      );
      expect(find.byKey(const Key('notification_item_shop_1')), findsNothing);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('household_option_hh-1')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '2',
      );

      // Settings preference toggles
      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();

      for (final keyName in [
        'settings_notif_tasks',
        'settings_notif_maintenance',
        'settings_notif_shopping',
      ]) {
        final toggle = find.byKey(Key(keyName));
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notifications_unread_badge')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('open_notifications_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('notifications_empty_state')),
        findsOneWidget,
      );
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();
      final tasksToggle = find.byKey(const Key('settings_notif_tasks'));
      await tester.ensureVisible(tasksToggle);
      await tester.tap(tasksToggle);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notifications_unread_badge')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('open_notifications_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('notification_item_task_overdue_t-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('notification_unread_dot_task_overdue_t-1')),
        findsNothing,
      );
      expect(
        find.byKey(
          const Key('notification_item_maintenance_overdue_a-1_2026-06-01'),
        ),
        findsNothing,
      );
      expect(find.byKey(const Key('notification_item_shop_1')), findsNothing);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      // Switch to hh-2 online so its snapshot is cached, then go offline
      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('household_option_hh-2')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '2',
      );

      connectivityMonitor.setOnline(false);
      dashboardGateway.throwOnFetch = true;

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('offline_banner')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '2',
      );

      await tester.tap(find.byKey(const Key('open_notifications_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notification_item_task_overdue_t-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('notification_item_budget_exceeded_2026-06')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('notification_mark_read_task_overdue_t-2')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '1',
      );

      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('household_option_hh-1')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notifications_unread_badge')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('open_notifications_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('notification_item_task_overdue_t-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('notification_unread_dot_task_overdue_t-1')),
        findsNothing,
      );
      expect(
        find.byKey(
          const Key('notification_item_maintenance_overdue_a-1_2026-06-01'),
        ),
        findsNothing,
      );
      expect(find.byKey(const Key('notification_item_shop_1')), findsNothing);
    },
  );
}
