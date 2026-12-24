import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';

/// Watches cached household tasks and reconciles scheduled overdue OS reminders.
class TaskReminderCoordinator extends Notifier<void> {
  bool _disposed = false;
  int _activationToken = 0;
  StreamSubscription<List<CachedTask>>? _tasksSub;
  Future<void> _reconcileChain = Future.value();

  @override
  void build() {
    final user = ref.watch(currentAuthUserProvider);
    final householdId = ref.watch(
      householdControllerProvider.select(
        (s) => s.activeHousehold?.household.id,
      ),
    );
    final db = ref.watch(appDatabaseProvider);
    final clock = ref.watch(clockProvider);

    _disposed = false;
    final token = ++_activationToken;

    ref.onDispose(() {
      _disposed = true;
      _tasksSub?.cancel();
      _tasksSub = null;
    });

    if (user == null || householdId == null || db == null) {
      return;
    }

    final userId = user.id;
    _tasksSub = db.watchTasksForHousehold(householdId).listen((tasks) {
      _reconcileChain = _reconcileChain.then(
        (_) => _reconcile(
          token: token,
          userId: userId,
          householdId: householdId,
          tasks: tasks,
          now: clock(),
        ),
      );
    });
  }

  Future<void> _reconcile({
    required int token,
    required String userId,
    required String householdId,
    required List<CachedTask> tasks,
    required DateTime now,
  }) async {
    if (_disposed || token != _activationToken) return;

    final store = ref.read(notificationsStoreProvider);
    final gateway = ref.read(localNotificationsGatewayProvider);
    final stored = await store.read(userId, householdId);
    if (_disposed || token != _activationToken) return;

    final desired = _buildDesiredReminders(householdId, tasks, now);
    final pendingNotifIds = {
      for (final task in tasks)
        if (task.status.toUpperCase() != 'COMPLETED')
          'task_overdue_${task.id}',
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
        if (pendingNotifIds.contains(entry.key) &&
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
    DateTime now,
  ) {
    final desired =
        <String, (String dueDate, ScheduledOsNotificationRequest req)>{};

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

/// Provides the lifecycle-scoped overdue task reminder coordinator.
final taskReminderCoordinatorProvider =
    NotifierProvider<TaskReminderCoordinator, void>(
      TaskReminderCoordinator.new,
    );
