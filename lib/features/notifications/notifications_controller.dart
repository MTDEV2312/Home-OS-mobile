import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_controller.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:home_os_mobile/features/settings/settings_controller.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';

/// UI state for in-app notifications scoped to the active user and household.
class NotificationsState {
  const NotificationsState({
    this.items = const [],
    this.isLoading = false,
  });

  final List<AppNotification> items;
  final bool isLoading;

  int get unreadCount => items.where((item) => !item.read).length;
}

/// Derives, merges, and persists in-app notifications for the active household.
class NotificationsController extends Notifier<NotificationsState> {
  bool _disposed = false;
  int _loadToken = 0;
  String _userId = 'guest';
  String? _householdId;
  StoredNotificationsData _stored = const StoredNotificationsData();

  @override
  NotificationsState build() {
    final user = ref.watch(currentAuthUserProvider);
    final householdId = ref.watch(
      householdControllerProvider.select(
        (s) => s.activeHousehold?.household.id,
      ),
    );
    final dashboardState = ref.watch(dashboardControllerProvider);
    final preferences = ref.watch(
      settingsControllerProvider.select((s) => s.notifications),
    );
    final now = ref.watch(clockProvider)();

    _disposed = false;
    _userId = user?.id ?? 'guest';
    _householdId = householdId;
    final token = ++_loadToken;
    ref.onDispose(() => _disposed = true);

    if (householdId == null) {
      _stored = const StoredNotificationsData();
      return const NotificationsState();
    }

    Future.microtask(
      () => _load(
        token: token,
        userId: _userId,
        householdId: householdId,
        dashboardState: dashboardState,
        preferences: preferences,
        now: now,
      ),
    );

    return const NotificationsState(isLoading: true);
  }

  /// Reloads notifications for the active household from current dashboard and cache state.
  Future<void> refresh() async {
    final householdId = _householdId;
    if (householdId == null || _disposed) return;

    final token = ++_loadToken;
    await _load(
      token: token,
      userId: _userId,
      householdId: householdId,
      dashboardState: ref.read(dashboardControllerProvider),
      preferences: ref.read(settingsControllerProvider).notifications,
      now: ref.read(clockProvider)(),
    );
  }

  Future<void> _load({
    required int token,
    required String userId,
    required String householdId,
    required DashboardState dashboardState,
    required NotificationPreferences preferences,
    required DateTime now,
  }) async {
    final store = ref.read(notificationsStoreProvider);
    final stored = await store.read(userId, householdId);
    if (_disposed || token != _loadToken) return;

    final db = ref.read(appDatabaseProvider);
    final maintenanceAlerts = db != null
        ? await _loadMaintenanceAlerts(db, householdId)
        : const <MaintenanceAlertInput>[];
    if (_disposed || token != _loadToken) return;

    _stored = stored;

    final derived = buildHouseholdAlerts(
      tasks: dashboardState.tasks,
      monthlySpent: dashboardState.monthlySpent,
      monthlyBudget: dashboardState.monthlyBudget,
      maintenanceAlerts: maintenanceAlerts,
      preferences: preferences,
      now: now,
    );

    final merged = <AppNotification>[];
    final seenIds = <String>{};

    for (final item in stored.items) {
      if (stored.dismissedIds.contains(item.id)) continue;
      if (!isNotificationCategoryEnabled(item.category, preferences)) continue;
      seenIds.add(item.id);
      merged.add(
        item.copyWith(read: item.read || stored.readIds.contains(item.id)),
      );
    }

    for (final alert in derived) {
      if (stored.dismissedIds.contains(alert.id)) continue;
      if (seenIds.contains(alert.id)) continue;
      seenIds.add(alert.id);
      merged.add(
        alert.copyWith(read: stored.readIds.contains(alert.id)),
      );
    }

    state = NotificationsState(items: merged, isLoading: false);
  }

  Future<List<MaintenanceAlertInput>> _loadMaintenanceAlerts(
    AppDatabase db,
    String householdId,
  ) async {
    final assets = await db.getAssetsForHousehold(householdId);
    if (assets.isEmpty) return const [];
    final logs = await db.getMaintenanceLogsForHousehold(householdId);
    final latestNextByAsset = <String, String>{};
    for (final log in logs) {
      if (latestNextByAsset.containsKey(log.assetId)) continue;
      final nextDate = log.nextServiceDate?.trim();
      if (nextDate != null && nextDate.isNotEmpty) {
        latestNextByAsset[log.assetId] = nextDate;
      }
    }

    final result = <MaintenanceAlertInput>[];
    for (final asset in assets) {
      final nextDate = latestNextByAsset[asset.id];
      if (nextDate != null && nextDate.isNotEmpty) {
        result.add(
          MaintenanceAlertInput(
            assetId: asset.id,
            assetName: asset.name,
            nextServiceDate: nextDate,
          ),
        );
      }
    }
    return result;
  }

  /// Marks a single notification as read and persists the updated state.
  Future<void> markAsRead(String id) async {
    final householdId = _householdId;
    if (householdId == null) return;

    final updatedReadIds = {..._stored.readIds, id};
    final updatedStoredItems = [
      for (final item in _stored.items)
        item.id == id ? item.copyWith(read: true) : item,
    ];
    _stored = StoredNotificationsData(
      items: updatedStoredItems,
      readIds: updatedReadIds,
      dismissedIds: _stored.dismissedIds,
    );

    final updatedItems = [
      for (final item in state.items)
        item.id == id ? item.copyWith(read: true) : item,
    ];
    state = NotificationsState(items: updatedItems, isLoading: false);

    await ref
        .read(notificationsStoreProvider)
        .save(_userId, householdId, _stored);
  }

  /// Marks all visible notifications as read and persists the updated state.
  Future<void> markAllAsRead() async {
    final householdId = _householdId;
    if (householdId == null || state.items.isEmpty) return;

    final updatedReadIds = {
      ..._stored.readIds,
      for (final item in state.items) item.id,
    };
    final updatedStoredItems = [
      for (final item in _stored.items) item.copyWith(read: true),
    ];
    _stored = StoredNotificationsData(
      items: updatedStoredItems,
      readIds: updatedReadIds,
      dismissedIds: _stored.dismissedIds,
    );

    final updatedItems = [
      for (final item in state.items) item.copyWith(read: true),
    ];
    state = NotificationsState(items: updatedItems, isLoading: false);

    await ref
        .read(notificationsStoreProvider)
        .save(_userId, householdId, _stored);
  }

  /// Deletes a single notification and records it as dismissed so derived alerts do not return.
  Future<void> deleteNotification(String id) async {
    final householdId = _householdId;
    if (householdId == null) return;

    final updatedReadIds = Set.of(_stored.readIds)..remove(id);
    final updatedDismissedIds = {..._stored.dismissedIds, id};
    final updatedStoredItems = [
      for (final item in _stored.items)
        if (item.id != id) item,
    ];
    _stored = StoredNotificationsData(
      items: updatedStoredItems,
      readIds: updatedReadIds,
      dismissedIds: updatedDismissedIds,
    );

    final updatedItems = [
      for (final item in state.items)
        if (item.id != id) item,
    ];
    state = NotificationsState(items: updatedItems, isLoading: false);

    await ref
        .read(notificationsStoreProvider)
        .save(_userId, householdId, _stored);
  }

  /// Clears all notifications and marks them dismissed so derived alerts do not resurrect.
  Future<void> clearAll() async {
    final householdId = _householdId;
    if (householdId == null) return;

    final updatedDismissedIds = {
      ..._stored.dismissedIds,
      for (final item in state.items) item.id,
      for (final item in _stored.items) item.id,
    };
    _stored = StoredNotificationsData(
      items: const [],
      readIds: const {},
      dismissedIds: updatedDismissedIds,
    );
    state = const NotificationsState(items: [], isLoading: false);

    await ref
        .read(notificationsStoreProvider)
        .save(_userId, householdId, _stored);
  }
}

final notificationsControllerProvider =
    NotifierProvider<NotificationsController, NotificationsState>(
      NotificationsController.new,
    );
