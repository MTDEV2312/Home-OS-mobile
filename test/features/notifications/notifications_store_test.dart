import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'persists and isolates notifications and dismissed ids by user and household in SharedPreferences, and builds alerts filtered by notification preferences',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = SharedPreferencesNotificationsStore(prefs);

      await store.save(
        'user-1',
        'hh-1',
        StoredNotificationsData(
          items: [
            AppNotification(
              id: 'n-1',
              title: 'Aviso 1',
              description: 'Detalle 1',
              timestamp: DateTime(2026, 6, 15, 9, 0),
              read: false,
              type: AppNotificationType.info,
              category: AppNotificationCategory.general,
              link: '/tasks',
            ),
          ],
          readIds: const {'r-1'},
          dismissedIds: const {'d-1'},
        ),
      );

      await store.save(
        'user-1',
        'hh-2',
        StoredNotificationsData(
          items: [
            AppNotification(
              id: 'n-2',
              title: 'Aviso 2',
              description: 'Detalle 2',
              timestamp: DateTime(2026, 6, 15, 10, 0),
              read: true,
              type: AppNotificationType.success,
              category: AppNotificationCategory.general,
            ),
          ],
          readIds: const {'r-2'},
          dismissedIds: const {'d-2'},
        ),
      );

      final u1h1 = await store.read('user-1', 'hh-1');
      expect(u1h1.items.map((e) => e.id).toList(), ['n-1']);
      expect(u1h1.readIds, {'r-1'});
      expect(u1h1.dismissedIds, {'d-1'});

      final u1h2 = await store.read('user-1', 'hh-2');
      expect(u1h2.items.map((e) => e.id).toList(), ['n-2']);
      expect(u1h2.dismissedIds, {'d-2'});

      final u2h1 = await store.read('user-2', 'hh-1');
      expect(u2h1.items, isEmpty);
      expect(u2h1.readIds, isEmpty);
      expect(u2h1.dismissedIds, isEmpty);

      final now = DateTime(2026, 6, 15);
      const tasks = [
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
          title: 'Ya hecha',
          priority: 'LOW',
          status: 'COMPLETED',
          dueDate: '2026-06-05',
        ),
        DashboardTask(
          id: 't-3',
          householdId: 'hh-1',
          title: 'Futura',
          priority: 'MEDIUM',
          status: 'PENDING',
          dueDate: '2026-06-20',
        ),
      ];
      const maintenance = [
        MaintenanceAlertInput(
          assetId: 'a-1',
          assetName: 'Caldera',
          nextServiceDate: '2026-06-01',
        ),
        MaintenanceAlertInput(
          assetId: 'a-2',
          assetName: 'Aire',
          nextServiceDate: '2026-07-01',
        ),
      ];

      final warningAlerts = buildHouseholdAlerts(
        tasks: tasks,
        monthlySpent: 850,
        monthlyBudget: 1000,
        maintenanceAlerts: maintenance,
        preferences: const NotificationPreferences(),
        now: now,
      );
      expect(warningAlerts.map((e) => e.id).toList(), [
        'task_overdue_t-1',
        'budget_warning_2026-06',
        'maintenance_overdue_a-1_2026-06-01',
      ]);
      expect(warningAlerts.map((e) => e.link).toList(), [
        '/tasks',
        '/expenses',
        '/maintenance',
      ]);
      expect(warningAlerts[1].type, AppNotificationType.warning);

      final exceededAlerts = buildHouseholdAlerts(
        tasks: tasks,
        monthlySpent: 1100,
        monthlyBudget: 1000,
        maintenanceAlerts: maintenance,
        preferences: const NotificationPreferences(),
        now: now,
      );
      expect(exceededAlerts[1].id, 'budget_exceeded_2026-06');
      expect(exceededAlerts[1].type, AppNotificationType.alert);

      final filteredAlerts = buildHouseholdAlerts(
        tasks: tasks,
        monthlySpent: 1100,
        monthlyBudget: 1000,
        maintenanceAlerts: maintenance,
        preferences: const NotificationPreferences(
          tasks: false,
          expenses: false,
          maintenance: true,
          shopping: false,
        ),
        now: now,
      );
      expect(filteredAlerts.map((e) => e.id).toList(), [
        'maintenance_overdue_a-1_2026-06-01',
      ]);
    },
  );
}
