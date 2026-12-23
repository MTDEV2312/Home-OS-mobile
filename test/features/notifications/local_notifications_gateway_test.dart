import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:home_os_mobile/features/realtime/household_realtime_gateway.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'persists deliveredOsIds backwards-compatibly in notifications store, generates stable positive notification IDs, and maps realtime modules to localized OS payloads respecting notification preferences',
    () async {
      // Legacy JSON without deliveredOsIds deserializes cleanly
      final legacy = StoredNotificationsData.fromJson(const {
        'items': <Object?>[],
        'readIds': ['r-1'],
        'dismissedIds': ['d-1'],
      });
      expect(legacy.readIds, {'r-1'});
      expect(legacy.dismissedIds, {'d-1'});
      expect(legacy.deliveredOsIds, isEmpty);

      // InMemoryNotificationsStore clones and persists deliveredOsIds
      final memoryStore = InMemoryNotificationsStore();
      await memoryStore.save(
        'u-1',
        'hh-1',
        const StoredNotificationsData(
          readIds: {'r-1'},
          dismissedIds: {'d-1'},
          deliveredOsIds: {'task_overdue_t-1'},
        ),
      );
      final fromMemory = await memoryStore.read('u-1', 'hh-1');
      expect(fromMemory.deliveredOsIds, {'task_overdue_t-1'});

      // SharedPreferencesNotificationsStore round-trips deliveredOsIds
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final prefsStore = SharedPreferencesNotificationsStore(prefs);
      await prefsStore.save(
        'u-1',
        'hh-1',
        const StoredNotificationsData(
          deliveredOsIds: {'task_overdue_t-1', 'budget_warning_2026-06'},
        ),
      );
      final fromPrefs = await prefsStore.read('u-1', 'hh-1');
      expect(fromPrefs.deliveredOsIds, {
        'task_overdue_t-1',
        'budget_warning_2026-06',
      });

      // Stable positive 31-bit notification IDs
      final taskId1 = stableOsNotificationId('task_overdue_t-1');
      final taskId2 = stableOsNotificationId('task_overdue_t-1');
      final budgetId = stableOsNotificationId('budget_warning_2026-06');
      final emptyId = stableOsNotificationId('');
      final longId = stableOsNotificationId('x' * 500);
      expect(taskId1, taskId2);
      expect(taskId1, isNot(budgetId));
      for (final id in [taskId1, budgetId, emptyId, longId]) {
        expect(id, greaterThan(0));
        expect(id, lessThanOrEqualTo(0x7FFFFFFF));
      }

      // Payload encode/decode
      const fullPayload = NotificationTapPayload(
        route: '/tasks',
        notificationId: 'task_overdue_t-1',
      );
      final decodedFull = NotificationTapPayload.decode(fullPayload.encode());
      expect(decodedFull?.route, '/tasks');
      expect(decodedFull?.notificationId, 'task_overdue_t-1');

      const routeOnlyPayload = NotificationTapPayload(route: '/expenses');
      final decodedRouteOnly = NotificationTapPayload.decode(
        routeOnlyPayload.encode(),
      );
      expect(decodedRouteOnly?.route, '/expenses');
      expect(decodedRouteOnly?.notificationId, isNull);

      expect(NotificationTapPayload.decode(null), isNull);
      expect(NotificationTapPayload.decode(''), isNull);
      expect(NotificationTapPayload.decode('not-json'), isNull);
      expect(NotificationTapPayload.decode('{"notificationId":"a"}'), isNull);

      // Realtime OS notification mapping respecting preferences
      const defaultPrefs = NotificationPreferences();
      const allEnabledPrefs = NotificationPreferences(
        tasks: true,
        expenses: true,
        maintenance: true,
        shopping: true,
      );

      expect(
        buildRealtimeOsNotification(
          householdId: 'hh-1',
          modules: const {
            RealtimeModule.dashboard,
            RealtimeModule.reports,
            RealtimeModule.inventory,
            RealtimeModule.documents,
          },
          preferences: allEnabledPrefs,
        ),
        isNull,
      );
      expect(
        buildRealtimeOsNotification(
          householdId: 'hh-1',
          modules: const {RealtimeModule.shopping},
          preferences: defaultPrefs,
        ),
        isNull,
      );

      final tasksNotif = buildRealtimeOsNotification(
        householdId: 'hh-1',
        modules: const {RealtimeModule.tasks, RealtimeModule.dashboard},
        preferences: defaultPrefs,
      );
      expect(tasksNotif?.title, 'Cambios en tareas');
      expect(tasksNotif?.payload.route, '/tasks');

      final shoppingNotif = buildRealtimeOsNotification(
        householdId: 'hh-1',
        modules: const {RealtimeModule.shopping},
        preferences: allEnabledPrefs,
      );
      expect(shoppingNotif?.title, 'Cambios en compras');
      expect(shoppingNotif?.payload.route, '/shopping');

      final expensesNotif = buildRealtimeOsNotification(
        householdId: 'hh-1',
        modules: const {RealtimeModule.expenses},
        preferences: defaultPrefs,
      );
      expect(expensesNotif?.title, 'Cambios en gastos');
      expect(expensesNotif?.payload.route, '/expenses');

      final maintenanceNotif = buildRealtimeOsNotification(
        householdId: 'hh-1',
        modules: const {RealtimeModule.maintenance},
        preferences: defaultPrefs,
      );
      expect(maintenanceNotif?.title, 'Cambios en mantenimiento');
      expect(maintenanceNotif?.payload.route, '/maintenance');

      final multiNotif = buildRealtimeOsNotification(
        householdId: 'hh-1',
        modules: const {RealtimeModule.tasks, RealtimeModule.expenses},
        preferences: defaultPrefs,
      );
      expect(multiNotif?.title, 'Actualización en tu hogar');
      expect(multiNotif?.body, contains('Tareas'));
      expect(multiNotif?.body, contains('Gastos'));
      expect(multiNotif?.payload.route, '/');
    },
  );
}
