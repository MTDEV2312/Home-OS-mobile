import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_controller.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/documents/documents_controller.dart';
import 'package:home_os_mobile/features/expenses/expenses_controller.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/inventory/inventory_controller.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_controller.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
import 'package:home_os_mobile/features/notifications/notifications_controller.dart';
import 'package:home_os_mobile/features/realtime/household_realtime_gateway.dart';
import 'package:home_os_mobile/features/reports/reports_controller.dart';
import 'package:home_os_mobile/features/settings/settings_controller.dart';
import 'package:home_os_mobile/features/shopping/shopping_controller.dart';
import 'package:home_os_mobile/features/tasks/tasks_controller.dart';

/// Maintains a single active realtime subscription for the current household.
class HouseholdRealtimeCoordinator extends Notifier<String?> {
  bool _disposed = false;
  int _activationToken = 0;
  String? _subscribedHouseholdId;
  StreamSubscription<HouseholdRealtimeEvent>? _realtimeSub;
  StreamSubscription<bool>? _connectivitySub;
  RealtimeBurstDebouncer? _debouncer;

  @override
  String? build() {
    final user = ref.watch(currentAuthUserProvider);
    final householdId = ref.watch(
      householdControllerProvider.select(
        (s) => s.activeHousehold?.household.id,
      ),
    );
    final debounceDelay = ref.watch(realtimeDebounceDurationProvider);

    _disposed = false;
    _subscribedHouseholdId = null;
    final token = ++_activationToken;

    ref.onDispose(() {
      _disposed = true;
      _teardown();
    });

    if (user == null || householdId == null) {
      return null;
    }

    _debouncer = RealtimeBurstDebouncer(
      delay: debounceDelay,
      onFlush: (modules) => unawaited(_refreshModules(token, householdId, modules)),
    );

    _connectivitySub = ref
        .read(connectivityMonitorProvider)
        .onStatusChange
        .listen((online) {
          if (_disposed || token != _activationToken) return;
          if (online) {
            _ensureSubscribed(token, householdId);
          } else {
            _pauseSubscription();
          }
        });

    Future.microtask(() async {
      final online = await ref.read(connectivityMonitorProvider).isOnline();
      if (_disposed || token != _activationToken) return;
      if (online) {
        _ensureSubscribed(token, householdId);
      } else {
        _pauseSubscription();
      }
    });

    return null;
  }

  void _ensureSubscribed(int token, String householdId) {
    if (_disposed || token != _activationToken) return;
    if (_realtimeSub != null && _subscribedHouseholdId == householdId) return;

    _pauseSubscription();
    _subscribedHouseholdId = householdId;
    state = householdId;

    _realtimeSub = ref
        .read(householdRealtimeGatewayProvider)
        .watchHousehold(householdId)
        .listen((event) {
          if (_disposed || token != _activationToken) return;
          if (event.householdId != householdId) return;
          _debouncer?.addTable(event.table);
        });
  }

  void _pauseSubscription() {
    _debouncer?.clear();
    _realtimeSub?.cancel();
    _realtimeSub = null;
    _subscribedHouseholdId = null;
    if (!_disposed && state != null) {
      state = null;
    }
  }

  void _teardown() {
    _debouncer?.dispose();
    _debouncer = null;
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _realtimeSub?.cancel();
    _realtimeSub = null;
    _subscribedHouseholdId = null;
  }

  Future<void> _refreshModules(
    int token,
    String householdId,
    Set<RealtimeModule> modules,
  ) async {
    if (_disposed || token != _activationToken) return;
    final activeId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (activeId != householdId) return;

    final shouldRefreshNotifications =
        modules.contains(RealtimeModule.notifications) &&
        ref.read(notificationsControllerProvider.exists);
    final shouldRefreshMaintenance =
        (ref.read(maintenanceControllerProvider.exists) &&
            modules.contains(RealtimeModule.maintenance)) ||
        shouldRefreshNotifications;

    final refreshes = <Future<void>>[];

    if (modules.contains(RealtimeModule.dashboard) &&
        ref.read(dashboardControllerProvider.exists)) {
      refreshes.add(ref.read(dashboardControllerProvider.notifier).refresh());
    }
    if (modules.contains(RealtimeModule.tasks) &&
        ref.read(tasksControllerProvider.exists)) {
      refreshes.add(ref.read(tasksControllerProvider.notifier).refresh());
    }
    if (modules.contains(RealtimeModule.shopping) &&
        ref.read(shoppingControllerProvider.exists)) {
      refreshes.add(ref.read(shoppingControllerProvider.notifier).refresh());
    }
    if (modules.contains(RealtimeModule.expenses) &&
        ref.read(expensesControllerProvider.exists)) {
      refreshes.add(ref.read(expensesControllerProvider.notifier).refresh());
    }
    if (modules.contains(RealtimeModule.inventory) &&
        ref.read(inventoryControllerProvider.exists)) {
      refreshes.add(ref.read(inventoryControllerProvider.notifier).refresh());
    }
    if (shouldRefreshMaintenance) {
      refreshes.add(ref.read(maintenanceControllerProvider.notifier).refresh());
    }
    if (modules.contains(RealtimeModule.documents) &&
        ref.read(documentsControllerProvider.exists)) {
      refreshes.add(ref.read(documentsControllerProvider.notifier).refresh());
    }
    if (modules.contains(RealtimeModule.reports) &&
        ref.read(reportsControllerProvider.exists)) {
      refreshes.add(ref.read(reportsControllerProvider.notifier).refresh());
    }

    if (refreshes.isNotEmpty) {
      await Future.wait(refreshes);
    }

    if (shouldRefreshNotifications &&
        !_disposed &&
        token == _activationToken &&
        ref.read(notificationsControllerProvider.exists)) {
      await ref.read(notificationsControllerProvider.notifier).refresh();
    }

    if (_disposed || token != _activationToken) return;
    final osRequest = buildRealtimeOsNotification(
      householdId: householdId,
      modules: modules,
      preferences: ref.read(settingsControllerProvider).notifications,
    );
    if (osRequest != null) {
      try {
        final localGateway = ref.read(localNotificationsGatewayProvider);
        final permitted = await localGateway.initialize();
        if (!_disposed && token == _activationToken && permitted) {
          await localGateway.show(osRequest);
        }
      } catch (_) {
        // OS notification errors must not break realtime refreshes.
      }
    }
  }
}

/// Provides the currently subscribed household ID for live realtime updates.
final householdRealtimeCoordinatorProvider =
    NotifierProvider<HouseholdRealtimeCoordinator, String?>(
      HouseholdRealtimeCoordinator.new,
    );
