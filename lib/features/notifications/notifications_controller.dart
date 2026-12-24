import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_controller.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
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
  final Set<String> _pendingReadIds = {};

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
    final settingsLoading = ref.watch(
      settingsControllerProvider.select((s) => s.isLoading),
    );
    final now = ref.watch(clockProvider)();

    final nextUserId = user?.id ?? 'guest';
    if (nextUserId != _userId || householdId != _householdId) {
      _pendingReadIds.clear();
    }

    _disposed = false;
    _userId = nextUserId;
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
        settingsLoading: settingsLoading,
        now: now,
      ),
    );

    return const NotificationsState(isLoading: true);
  }

  /// Reloads notifications for the active household from current dashboard and cache state.
  Future<void> refresh() async {
    final householdId = _householdId;
    if (householdId == null || _disposed) return;

    final settingsState = ref.read(settingsControllerProvider);
    final token = ++_loadToken;
    await _load(
      token: token,
      userId: _userId,
      householdId: householdId,
      dashboardState: ref.read(dashboardControllerProvider),
      preferences: settingsState.notifications,
      settingsLoading: settingsState.isLoading,
      now: ref.read(clockProvider)(),
    );
  }

  Future<void> _load({
    required int token,
    required String userId,
    required String householdId,
    required DashboardState dashboardState,
    required NotificationPreferences preferences,
    required bool settingsLoading,
    required DateTime now,
  }) async {
    final store = ref.read(notificationsStoreProvider);
    final rawStored = await store.read(userId, householdId);
    if (_disposed || token != _loadToken) return;

    final promoted = promoteDueScheduledReminders(rawStored, now);
    var stored = promoted.data;
    var shouldSave = promoted.changed;

    final pendingReads = Set<String>.of(_pendingReadIds);
    if (pendingReads.isNotEmpty) {
      final mergedReadIds = {...stored.readIds, ...pendingReads};
      final updatedStoredItems = [
        for (final item in stored.items)
          pendingReads.contains(item.id) ? item.copyWith(read: true) : item,
      ];
      final addedNew = mergedReadIds.length != stored.readIds.length;
      stored = stored.copyWith(
        items: updatedStoredItems,
        readIds: mergedReadIds,
      );
      if (addedNew) {
        shouldSave = true;
      }
    }

    if (shouldSave) {
      await store.save(userId, householdId, stored);
      if (_disposed || token != _loadToken) return;
    }
    if (pendingReads.isNotEmpty) {
      _pendingReadIds.removeAll(pendingReads);
    }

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

    if (dashboardState.isLoading || settingsLoading) return;

    final pendingOs = [
      for (final item in merged)
        if (!item.read &&
            !stored.deliveredOsIds.contains(item.id) &&
            !stored.scheduledReminders.containsKey(item.id))
          item,
    ];
    if (pendingOs.isEmpty) return;

    try {
      final gateway = ref.read(localNotificationsGatewayProvider);
      final permitted = await gateway.initialize();
      if (_disposed || token != _loadToken || !permitted) return;

      final nextDelivered = Set<String>.of(_stored.deliveredOsIds);
      for (final item in pendingOs) {
        await gateway.show(
          OsNotificationRequest(
            id: stableOsNotificationId('${householdId}_${item.id}'),
            title: item.title,
            body: item.description,
            payload: NotificationTapPayload(
              route: item.link ?? '/',
              notificationId: item.id,
            ),
          ),
        );
        if (_disposed || token != _loadToken) return;
        nextDelivered.add(item.id);
      }

      _stored = _stored.copyWith(deliveredOsIds: nextDelivered);
      await store.save(userId, householdId, _stored);
    } catch (_) {
      // OS notification errors must not break in-app notification state.
    }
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

    _pendingReadIds.add(id);
    if (state.isLoading) return;

    final updatedReadIds = {..._stored.readIds, id};
    final updatedStoredItems = [
      for (final item in _stored.items)
        item.id == id ? item.copyWith(read: true) : item,
    ];
    _stored = _stored.copyWith(
      items: updatedStoredItems,
      readIds: updatedReadIds,
    );

    final updatedItems = [
      for (final item in state.items)
        item.id == id ? item.copyWith(read: true) : item,
    ];
    state = NotificationsState(items: updatedItems, isLoading: false);

    await ref
        .read(notificationsStoreProvider)
        .save(_userId, householdId, _stored);
    _pendingReadIds.remove(id);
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
    _stored = _stored.copyWith(
      items: updatedStoredItems,
      readIds: updatedReadIds,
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
    _stored = _stored.copyWith(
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
    _stored = _stored.copyWith(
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
