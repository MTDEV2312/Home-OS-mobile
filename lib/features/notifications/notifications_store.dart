import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Visual severity for an in-app notification item.
enum AppNotificationType {
  info,
  success,
  warning,
  alert;

  static AppNotificationType fromName(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final value in AppNotificationType.values) {
      if (value.name == normalized) return value;
    }
    return AppNotificationType.info;
  }
}

/// Functional category used to filter notifications by user preferences.
enum AppNotificationCategory {
  tasks,
  expenses,
  maintenance,
  shopping,
  general;

  static AppNotificationCategory fromName(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final value in AppNotificationCategory.values) {
      if (value.name == normalized) return value;
    }
    return AppNotificationCategory.general;
  }
}

/// Single in-app notification entry displayed in the dashboard panel.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.description,
    required this.timestamp,
    this.read = false,
    this.type = AppNotificationType.info,
    this.category = AppNotificationCategory.general,
    this.link,
  });

  final String id;
  final String title;
  final String description;
  final DateTime timestamp;
  final bool read;
  final AppNotificationType type;
  final AppNotificationCategory category;
  final String? link;

  AppNotification copyWith({bool? read}) {
    return AppNotification(
      id: id,
      title: title,
      description: description,
      timestamp: timestamp,
      read: read ?? this.read,
      type: type,
      category: category,
      link: link,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'timestamp': timestamp.toIso8601String(),
    'read': read,
    'type': type.name,
    'category': category.name,
    if (link != null) 'link': link,
  };

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawTime = json['timestamp'] as String?;
    return AppNotification(
      id: (json['id'] ?? '') as String,
      title: (json['title'] ?? '') as String,
      description: (json['description'] ?? '') as String,
      timestamp:
          (rawTime != null ? DateTime.tryParse(rawTime) : null) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      read: json['read'] is bool ? json['read'] as bool : false,
      type: AppNotificationType.fromName(json['type'] as String?),
      category: AppNotificationCategory.fromName(json['category'] as String?),
      link: json['link'] as String?,
    );
  }
}

/// Metadata for an OS notification scheduled for future delivery.
class ScheduledReminderRecord {
  const ScheduledReminderRecord({
    required this.osId,
    required this.scheduledAt,
    required this.title,
    required this.dueDate,
  });

  final int osId;
  final DateTime scheduledAt;
  final String title;
  final String dueDate;

  bool matches({
    required int osId,
    required DateTime scheduledAt,
    required String title,
    required String dueDate,
  }) {
    return this.osId == osId &&
        this.scheduledAt == scheduledAt &&
        this.title == title &&
        this.dueDate == dueDate;
  }

  Map<String, dynamic> toJson() => {
    'osId': osId,
    'scheduledAt': scheduledAt.toIso8601String(),
    'title': title,
    'dueDate': dueDate,
  };

  static ScheduledReminderRecord? fromJson(Map<String, dynamic> json) {
    final osId = json['osId'];
    final rawTime = json['scheduledAt'];
    final title = json['title'];
    final dueDate = json['dueDate'];
    if (osId is! int ||
        rawTime is! String ||
        title is! String ||
        dueDate is! String) {
      return null;
    }
    final parsed = DateTime.tryParse(rawTime);
    if (parsed == null) return null;
    return ScheduledReminderRecord(
      osId: osId,
      scheduledAt: parsed,
      title: title,
      dueDate: dueDate,
    );
  }
}

/// Persisted per-user, per-household notification state.
class StoredNotificationsData {
  const StoredNotificationsData({
    this.items = const [],
    this.readIds = const {},
    this.dismissedIds = const {},
    this.deliveredOsIds = const {},
    this.scheduledReminders = const {},
  });

  final List<AppNotification> items;
  final Set<String> readIds;
  final Set<String> dismissedIds;
  final Set<String> deliveredOsIds;
  final Map<String, ScheduledReminderRecord> scheduledReminders;

  StoredNotificationsData copyWith({
    List<AppNotification>? items,
    Set<String>? readIds,
    Set<String>? dismissedIds,
    Set<String>? deliveredOsIds,
    Map<String, ScheduledReminderRecord>? scheduledReminders,
  }) {
    return StoredNotificationsData(
      items: items ?? this.items,
      readIds: readIds ?? this.readIds,
      dismissedIds: dismissedIds ?? this.dismissedIds,
      deliveredOsIds: deliveredOsIds ?? this.deliveredOsIds,
      scheduledReminders: scheduledReminders ?? this.scheduledReminders,
    );
  }

  Map<String, dynamic> toJson() => {
    'items': [for (final item in items) item.toJson()],
    'readIds': readIds.toList(),
    'dismissedIds': dismissedIds.toList(),
    'deliveredOsIds': deliveredOsIds.toList(),
    'scheduledReminders': {
      for (final entry in scheduledReminders.entries)
        entry.key: entry.value.toJson(),
    },
  };

  factory StoredNotificationsData.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = <AppNotification>[];
    if (rawItems is List) {
      for (final raw in rawItems) {
        if (raw is Map<String, dynamic>) {
          items.add(AppNotification.fromJson(raw));
        } else if (raw is Map) {
          items.add(
            AppNotification.fromJson(Map<String, dynamic>.from(raw)),
          );
        }
      }
    }

    final rawRead = json['readIds'];
    final readIds = <String>{
      if (rawRead is List)
        for (final id in rawRead)
          if (id is String && id.isNotEmpty) id,
    };

    final rawDismissed = json['dismissedIds'];
    final dismissedIds = <String>{
      if (rawDismissed is List)
        for (final id in rawDismissed)
          if (id is String && id.isNotEmpty) id,
    };

    final rawDeliveredOs = json['deliveredOsIds'];
    final deliveredOsIds = <String>{
      if (rawDeliveredOs is List)
        for (final id in rawDeliveredOs)
          if (id is String && id.isNotEmpty) id,
    };

    final rawScheduled = json['scheduledReminders'];
    final scheduledReminders = <String, ScheduledReminderRecord>{};
    if (rawScheduled is Map) {
      for (final entry in rawScheduled.entries) {
        final key = entry.key;
        final val = entry.value;
        if (key is! String || key.isEmpty) continue;
        final map = val is Map<String, dynamic>
            ? val
            : (val is Map ? Map<String, dynamic>.from(val) : null);
        if (map == null) continue;
        final record = ScheduledReminderRecord.fromJson(map);
        if (record != null) {
          scheduledReminders[key] = record;
        }
      }
    }

    return StoredNotificationsData(
      items: items,
      readIds: readIds,
      dismissedIds: dismissedIds,
      deliveredOsIds: deliveredOsIds,
      scheduledReminders: scheduledReminders,
    );
  }
}

/// Minimal maintenance schedule info needed to derive overdue service alerts.
class MaintenanceAlertInput {
  const MaintenanceAlertInput({
    required this.assetId,
    required this.assetName,
    required this.nextServiceDate,
  });

  final String assetId;
  final String assetName;
  final String nextServiceDate;
}

/// Local persistence contract for notifications scoped by user and household.
abstract interface class NotificationsStore {
  Future<StoredNotificationsData> read(String userId, String householdId);
  Future<void> save(
    String userId,
    String householdId,
    StoredNotificationsData data,
  );
  Future<List<String>> listHouseholdIds(String userId);
}

/// In-memory [NotificationsStore] used as default and in tests.
class InMemoryNotificationsStore implements NotificationsStore {
  final Map<String, StoredNotificationsData> _data = {};

  static String _key(String userId, String householdId) =>
      '$userId::$householdId';

  @override
  Future<StoredNotificationsData> read(
    String userId,
    String householdId,
  ) async {
    return _data[_key(userId, householdId)] ?? const StoredNotificationsData();
  }

  @override
  Future<void> save(
    String userId,
    String householdId,
    StoredNotificationsData data,
  ) async {
    _data[_key(userId, householdId)] = StoredNotificationsData(
      items: List.of(data.items),
      readIds: Set.of(data.readIds),
      dismissedIds: Set.of(data.dismissedIds),
      deliveredOsIds: Set.of(data.deliveredOsIds),
      scheduledReminders: Map.of(data.scheduledReminders),
    );
  }

  @override
  Future<List<String>> listHouseholdIds(String userId) async {
    final prefix = '$userId::';
    return [
      for (final key in _data.keys)
        if (key.startsWith(prefix)) key.substring(prefix.length),
    ];
  }
}

/// `SharedPreferences`-backed [NotificationsStore].
class SharedPreferencesNotificationsStore implements NotificationsStore {
  const SharedPreferencesNotificationsStore(this._prefs);

  final SharedPreferences _prefs;

  static String _key(String userId, String householdId) =>
      'homeos_notifications_v1_${userId}_$householdId';

  @override
  Future<StoredNotificationsData> read(
    String userId,
    String householdId,
  ) async {
    final raw = _prefs.getString(_key(userId, householdId));
    if (raw == null || raw.isEmpty) {
      return const StoredNotificationsData();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return StoredNotificationsData.fromJson(decoded);
      }
      if (decoded is Map) {
        return StoredNotificationsData.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
      return const StoredNotificationsData();
    } catch (_) {
      return const StoredNotificationsData();
    }
  }

  @override
  Future<void> save(
    String userId,
    String householdId,
    StoredNotificationsData data,
  ) async {
    await _prefs.setString(
      _key(userId, householdId),
      jsonEncode(data.toJson()),
    );
  }

  @override
  Future<List<String>> listHouseholdIds(String userId) async {
    final prefix = 'homeos_notifications_v1_${userId}_';
    return [
      for (final key in _prefs.getKeys())
        if (key.startsWith(prefix)) key.substring(prefix.length),
    ];
  }
}

/// Provides the active [NotificationsStore] implementation.
final notificationsStoreProvider = Provider<NotificationsStore>(
  (ref) => InMemoryNotificationsStore(),
);

/// Extracts one active overdue/scheduled [MaintenanceAlertInput] per asset.
///
/// A `nextServiceDate` is active only when no log for the same asset has a
/// `serviceDate` on or after that date.
List<MaintenanceAlertInput> extractActiveMaintenanceAlerts({
  required Iterable<({String id, String name})> assets,
  required Iterable<
    ({String assetId, String? serviceDate, String? nextServiceDate})
  >
  logs,
}) {
  final logsByAsset =
      <String, List<({String? serviceDate, String? nextServiceDate})>>{};
  for (final log in logs) {
    final serviceOnly = _normalizeDateOnly(log.serviceDate);
    final nextOnly = _normalizeDateOnly(log.nextServiceDate);
    logsByAsset.putIfAbsent(log.assetId, () => []).add((
      serviceDate: serviceOnly,
      nextServiceDate: nextOnly,
    ));
  }

  final result = <MaintenanceAlertInput>[];
  for (final asset in assets) {
    final assetLogs = logsByAsset[asset.id];
    if (assetLogs == null || assetLogs.isEmpty) continue;

    final activeNextDates = <String>[];
    for (final log in assetLogs) {
      final targetNext = log.nextServiceDate;
      if (targetNext == null) continue;
      final isCovered = assetLogs.any(
        (other) =>
            other.serviceDate != null &&
            other.serviceDate!.compareTo(targetNext) >= 0,
      );
      if (!isCovered) {
        activeNextDates.add(targetNext);
      }
    }
    if (activeNextDates.isEmpty) continue;
    activeNextDates.sort();
    result.add(
      MaintenanceAlertInput(
        assetId: asset.id,
        assetName: asset.name,
        nextServiceDate: activeNextDates.first,
      ),
    );
  }
  return result;
}

String? _normalizeDateOnly(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final dateOnly = trimmed.split('T').first;
  return dateOnly.isEmpty ? null : dateOnly;
}

/// Moves scheduled reminders whose trigger time has passed into `deliveredOsIds`.
({StoredNotificationsData data, bool changed}) promoteDueScheduledReminders(
  StoredNotificationsData data,
  DateTime now,
) {
  if (data.scheduledReminders.isEmpty) {
    return (data: data, changed: false);
  }

  final nextScheduled = <String, ScheduledReminderRecord>{};
  final nextDelivered = Set<String>.of(data.deliveredOsIds);
  var changed = false;

  for (final entry in data.scheduledReminders.entries) {
    if (!entry.value.scheduledAt.isAfter(now)) {
      nextDelivered.add(entry.key);
      changed = true;
    } else {
      nextScheduled[entry.key] = entry.value;
    }
  }

  if (!changed) {
    return (data: data, changed: false);
  }
  return (
    data: data.copyWith(
      deliveredOsIds: nextDelivered,
      scheduledReminders: nextScheduled,
    ),
    changed: true,
  );
}

/// Returns whether a [category] is enabled under [preferences].
bool isNotificationCategoryEnabled(
  AppNotificationCategory category,
  NotificationPreferences preferences,
) {
  return switch (category) {
    AppNotificationCategory.tasks => preferences.tasks,
    AppNotificationCategory.expenses => preferences.expenses,
    AppNotificationCategory.maintenance => preferences.maintenance,
    AppNotificationCategory.shopping => preferences.shopping,
    AppNotificationCategory.general => true,
  };
}

String _isoDateOnly(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

String _isoMonth(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  return '$y-$m';
}

/// Derives active in-app alerts for a household filtered by [preferences].
List<AppNotification> buildHouseholdAlerts({
  required List<DashboardTask> tasks,
  required double monthlySpent,
  required double monthlyBudget,
  required List<MaintenanceAlertInput> maintenanceAlerts,
  required NotificationPreferences preferences,
  required DateTime now,
}) {
  final alerts = <AppNotification>[];
  final todayIso = _isoDateOnly(now);
  final monthIso = _isoMonth(now);

  if (preferences.tasks) {
    for (final task in tasks) {
      if (task.isCompleted) continue;
      final rawDue = task.dueDate?.trim();
      if (rawDue == null || rawDue.isEmpty) continue;
      final dueOnly = rawDue.split('T').first;
      if (dueOnly.compareTo(todayIso) < 0) {
        alerts.add(
          AppNotification(
            id: 'task_overdue_${task.id}',
            title: 'Tarea vencida: ${task.title}',
            description: 'Venció el $dueOnly.',
            timestamp: now,
            type: AppNotificationType.warning,
            category: AppNotificationCategory.tasks,
            link: '/tasks',
          ),
        );
      }
    }
  }

  if (preferences.expenses && monthlyBudget > 0) {
    final ratio = monthlySpent / monthlyBudget;
    if (ratio >= 1.0) {
      final percent = (ratio * 100).round();
      alerts.add(
        AppNotification(
          id: 'budget_exceeded_$monthIso',
          title: 'Presupuesto superado',
          description: 'Llevas $percent% del presupuesto mensual gastado.',
          timestamp: now,
          type: AppNotificationType.alert,
          category: AppNotificationCategory.expenses,
          link: '/expenses',
        ),
      );
    } else if (ratio >= 0.8) {
      final percent = (ratio * 100).round();
      alerts.add(
        AppNotification(
          id: 'budget_warning_$monthIso',
          title: 'Presupuesto cerca del límite',
          description: 'Llevas $percent% del presupuesto mensual gastado.',
          timestamp: now,
          type: AppNotificationType.warning,
          category: AppNotificationCategory.expenses,
          link: '/expenses',
        ),
      );
    }
  }

  if (preferences.maintenance) {
    for (final item in maintenanceAlerts) {
      final dateOnly = item.nextServiceDate.trim().split('T').first;
      if (dateOnly.isEmpty) continue;
      if (dateOnly.compareTo(todayIso) < 0) {
        alerts.add(
          AppNotification(
            id: 'maintenance_overdue_${item.assetId}_$dateOnly',
            title: 'Mantenimiento vencido: ${item.assetName}',
            description: 'Servicio pendiente desde $dateOnly.',
            timestamp: now,
            type: AppNotificationType.alert,
            category: AppNotificationCategory.maintenance,
            link: '/maintenance',
          ),
        );
      }
    }
  }

  return alerts;
}
