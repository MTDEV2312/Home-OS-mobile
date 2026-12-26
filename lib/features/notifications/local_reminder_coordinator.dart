import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:home_os_mobile/features/settings/settings_controller.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';

/// Watches cached household tasks and maintenance records to reconcile scheduled overdue OS reminders.
class LocalReminderCoordinator extends Notifier<void> {
  bool _disposed = false;
  int _activationToken = 0;
  StreamSubscription<
    ({
      List<CachedTask> tasks,
      List<CachedAsset> assets,
      List<CachedMaintenanceLog> maintenanceLogs,
    })
  >?
  _snapshotSub;
  Future<void> _reconcileChain = Future.value();
  String? _lastUserId;
  String? _lastHouseholdId;
  Set<String> _lastHouseholdIds = const {};

  @override
  void build() {
    final user = ref.watch(currentAuthUserProvider);
    final householdsState = ref.watch(
      householdControllerProvider.select(
        (s) => (
          isLoading: s.isLoading,
          activeId: s.activeHousehold?.household.id,
          idsKey: ([for (final h in s.households) h.household.id]..sort())
              .join(','),
        ),
      ),
    );
    final householdId = householdsState.activeId;
    final currentHouseholdIds = householdsState.idsKey.isEmpty
        ? const <String>{}
        : householdsState.idsKey.split(',').toSet();
    final db = ref.watch(appDatabaseProvider);
    final clock = ref.watch(clockProvider);
    final preferences = ref.watch(
      settingsControllerProvider.select((s) => s.notifications),
    );
    final settingsLoading = ref.watch(
      settingsControllerProvider.select((s) => s.isLoading),
    );

    _disposed = false;
    final token = ++_activationToken;

    ref.onDispose(() {
      _disposed = true;
      _snapshotSub?.cancel();
      _snapshotSub = null;
    });

    if (user == null) {
      final prevUserId = _lastUserId;
      _lastUserId = null;
      _lastHouseholdId = null;
      _lastHouseholdIds = const {};
      if (prevUserId != null) {
        unawaited(
          cancelAllScheduledForUser(prevUserId).catchError((_) {}),
        );
      }
      return;
    }

    if (_lastUserId == user.id &&
        !householdsState.isLoading &&
        _lastHouseholdIds.isNotEmpty) {
      final removedIds = _lastHouseholdIds.difference(currentHouseholdIds);
      for (final removedId in removedIds) {
        unawaited(
          cancelScheduledForHousehold(
            userId: user.id,
            householdId: removedId,
          ).catchError((_) {}),
        );
      }
    }

    if (_lastUserId != user.id) {
      _lastHouseholdIds = const {};
    }
    _lastUserId = user.id;
    _lastHouseholdId = householdId;
    if (!householdsState.isLoading) {
      _lastHouseholdIds = currentHouseholdIds;
    }

    if (householdId == null || db == null || settingsLoading) {
      return;
    }

    final userId = user.id;
    _snapshotSub = db.watchLocalReminderSnapshot(householdId).listen((
      snapshot,
    ) {
      _reconcileChain = _reconcileChain.then(
        (_) => _reconcile(
          token: token,
          userId: userId,
          householdId: householdId,
          tasks: snapshot.tasks,
          assets: snapshot.assets,
          maintenanceLogs: snapshot.maintenanceLogs,
          preferences: preferences,
          now: clock(),
        ),
      );
    });
  }

  /// Cancels all stored scheduled OS reminders for a specific user household.
  Future<void> cancelScheduledForHousehold({
    required String userId,
    required String householdId,
  }) {
    final store = ref.read(notificationsStoreProvider);
    final gateway = ref.read(localNotificationsGatewayProvider);
    final future = _reconcileChain.then((_) async {
      final stored = await store.read(userId, householdId);
      if (stored.scheduledReminders.isEmpty) return;

      try {
        await gateway.initialize();
      } catch (_) {}

      for (final record in stored.scheduledReminders.values) {
        try {
          await gateway.cancel(record.osId);
        } catch (_) {}
      }

      final latest = await store.read(userId, householdId);
      await store.save(
        userId,
        householdId,
        latest.copyWith(scheduledReminders: const {}),
      );
    });
    _reconcileChain = future.catchError((_) {});
    return future;
  }

  /// Cancels all stored scheduled OS reminders across every household for [userId].
  Future<void> cancelAllScheduledForUser(String userId) async {
    final store = ref.read(notificationsStoreProvider);
    final householdIds = <String>{
      ...await store.listHouseholdIds(userId),
      if (_lastUserId == userId && _lastHouseholdId != null) _lastHouseholdId!,
    };
    for (final householdId in householdIds) {
      await cancelScheduledForHousehold(
        userId: userId,
        householdId: householdId,
      );
    }
  }

  Future<void> _reconcile({
    required int token,
    required String userId,
    required String householdId,
    required List<CachedTask> tasks,
    required List<CachedAsset> assets,
    required List<CachedMaintenanceLog> maintenanceLogs,
    required NotificationPreferences preferences,
    required DateTime now,
  }) async {
    if (_disposed || token != _activationToken) return;

    final store = ref.read(notificationsStoreProvider);
    final gateway = ref.read(localNotificationsGatewayProvider);
    final stored = await store.read(userId, householdId);
    if (_disposed || token != _activationToken) return;

    final activeMaintenance = extractActiveMaintenanceAlerts(
      assets: [for (final asset in assets) (id: asset.id, name: asset.name)],
      logs: [
        for (final log in maintenanceLogs)
          (
            assetId: log.assetId,
            serviceDate: log.serviceDate,
            nextServiceDate: log.nextServiceDate,
          ),
      ],
    );
    final desired = _buildDesiredReminders(
      householdId,
      tasks,
      activeMaintenance,
      preferences,
      now,
    );
    final activeNotifIds = {
      for (final task in tasks)
        if (task.status.toUpperCase() != 'COMPLETED')
          'task_overdue_${task.id}',
      for (final alert in activeMaintenance)
        'maintenance_overdue_${alert.assetId}_${alert.nextServiceDate}',
    };
    final nextScheduled = Map<String, ScheduledReminderRecord>.of(
      stored.scheduledReminders,
    );
    final promotedIds = <String>{};

    final toCancel = <(String notifId, int osId)>[];
    final toSchedule =
        <(
          String notifId,
          String dueDate,
          ScheduledOsNotificationRequest req,
          int? replaceOsId,
        )>[];

    for (final entry in stored.scheduledReminders.entries) {
      if (!desired.containsKey(entry.key)) {
        if (activeNotifIds.contains(entry.key) &&
            !entry.value.scheduledAt.isAfter(now)) {
          promotedIds.add(entry.key);
          nextScheduled.remove(entry.key);
        } else {
          toCancel.add((entry.key, entry.value.osId));
        }
      }
    }

    for (final entry in desired.entries) {
      final (dueDate, req) = entry.value;
      final existing = stored.scheduledReminders[entry.key];
      if (existing == null) {
        toSchedule.add((entry.key, dueDate, req, null));
      } else if (!existing.matches(
        osId: req.id,
        scheduledAt: req.scheduledAt,
        title: req.title,
        dueDate: dueDate,
      )) {
        toSchedule.add((entry.key, dueDate, req, existing.osId));
      }
    }

    if (promotedIds.isEmpty && toCancel.isEmpty && toSchedule.isEmpty) return;

    if (toCancel.isNotEmpty || toSchedule.isNotEmpty) {
      final permitted = await gateway.initialize();
      if (_disposed || token != _activationToken) return;

      for (final (notifId, osId) in toCancel) {
        await gateway.cancel(osId);
        if (_disposed || token != _activationToken) return;
        nextScheduled.remove(notifId);
      }

      if (permitted) {
        for (final (notifId, dueDate, req, replaceOsId) in toSchedule) {
          if (replaceOsId != null) {
            await gateway.cancel(replaceOsId);
            if (_disposed || token != _activationToken) return;
          }
          await gateway.schedule(req);
          if (_disposed || token != _activationToken) return;
          nextScheduled[notifId] = ScheduledReminderRecord(
            osId: req.id,
            scheduledAt: req.scheduledAt,
            title: req.title,
            dueDate: dueDate,
          );
        }
      }
    }

    final latest = await store.read(userId, householdId);
    if (_disposed || token != _activationToken) return;
    await store.save(
      userId,
      householdId,
      latest.copyWith(
        deliveredOsIds: promotedIds.isEmpty
            ? latest.deliveredOsIds
            : {...latest.deliveredOsIds, ...promotedIds},
        scheduledReminders: nextScheduled,
      ),
    );
  }

  Map<String, (String dueDate, ScheduledOsNotificationRequest req)>
  _buildDesiredReminders(
    String householdId,
    List<CachedTask> tasks,
    List<MaintenanceAlertInput> activeMaintenance,
    NotificationPreferences preferences,
    DateTime now,
  ) {
    final desired =
        <String, (String dueDate, ScheduledOsNotificationRequest req)>{};

    if (preferences.tasks) {
      for (final task in tasks) {
        if (task.status.toUpperCase() == 'COMPLETED') continue;
        final rawDue = task.dueDate?.trim();
        if (rawDue == null || rawDue.isEmpty) continue;
        final dueOnly = rawDue.split('T').first;
        final scheduledAt = _parseNextDayNineAm(dueOnly);
        if (scheduledAt == null || !scheduledAt.isAfter(now)) continue;

        final notifId = 'task_overdue_${task.id}';
        final req = ScheduledOsNotificationRequest(
          id: stableOsNotificationId('${householdId}_$notifId'),
          title: 'Tarea vencida: ${task.title}',
          body: 'Venció el $dueOnly.',
          scheduledAt: scheduledAt,
          payload: NotificationTapPayload(
            route: '/tasks',
            notificationId: notifId,
          ),
        );
        desired[notifId] = (dueOnly, req);
      }
    }

    if (preferences.maintenance) {
      for (final alert in activeMaintenance) {
        final dateOnly = alert.nextServiceDate;
        final scheduledAt = _parseNextDayNineAm(dateOnly);
        if (scheduledAt == null || !scheduledAt.isAfter(now)) continue;

        final notifId = 'maintenance_overdue_${alert.assetId}_$dateOnly';
        final req = ScheduledOsNotificationRequest(
          id: stableOsNotificationId('${householdId}_$notifId'),
          title: 'Mantenimiento vencido: ${alert.assetName}',
          body: 'Servicio pendiente desde $dateOnly.',
          scheduledAt: scheduledAt,
          payload: NotificationTapPayload(
            route: '/maintenance',
            notificationId: notifId,
          ),
        );
        desired[notifId] = (dateOnly, req);
      }
    }

    return desired;
  }

  DateTime? _parseNextDayNineAm(String dueOnly) {
    final parts = dueOnly.split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    return DateTime(year, month, day + 1, 9, 0);
  }
}

/// Provides the lifecycle-scoped local overdue reminder coordinator.
final localReminderCoordinatorProvider =
    NotifierProvider<LocalReminderCoordinator, void>(
      LocalReminderCoordinator.new,
    );
