import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/features/realtime/household_realtime_gateway.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';

/// Encoded payload delivered with an OS notification to route user taps.
class NotificationTapPayload {
  const NotificationTapPayload({
    required this.route,
    this.notificationId,
  });

  final String route;
  final String? notificationId;

  String encode() => jsonEncode({
    'route': route,
    if (notificationId != null) 'notificationId': notificationId,
  });

  static NotificationTapPayload? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final route = decoded['route'];
      if (route is! String || route.trim().isEmpty) return null;
      final notifId = decoded['notificationId'];
      return NotificationTapPayload(
        route: route.trim(),
        notificationId: notifId is String && notifId.isNotEmpty ? notifId : null,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Request payload passed to [LocalNotificationsGateway.show].
class OsNotificationRequest {
  const OsNotificationRequest({
    required this.id,
    required this.title,
    required this.body,
    required this.payload,
  });

  final int id;
  final String title;
  final String body;
  final NotificationTapPayload payload;
}

/// Request payload passed to [LocalNotificationsGateway.schedule].
class ScheduledOsNotificationRequest {
  const ScheduledOsNotificationRequest({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledAt,
    required this.payload,
  });

  final int id;
  final String title;
  final String body;
  final DateTime scheduledAt;
  final NotificationTapPayload payload;
}

/// Produces a deterministic positive 31-bit integer notification ID from [key].
int stableOsNotificationId(String key) {
  var hash = 0x811c9dc5;
  for (final codeUnit in key.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0x7FFFFFFF;
  }
  hash &= 0x7FFFFFFF;
  return hash == 0 ? 1 : hash;
}

/// Maps a debounced batch of realtime modules to a localized OS heads-up request.
///
/// Returns `null` when no user-facing enabled module changed.
OsNotificationRequest? buildRealtimeOsNotification({
  required String householdId,
  required Set<RealtimeModule> modules,
  required NotificationPreferences preferences,
}) {
  final enabled = <(String label, String route, String key)>[];

  if (modules.contains(RealtimeModule.tasks) && preferences.tasks) {
    enabled.add(('Tareas', '/tasks', 'tasks'));
  }
  if (modules.contains(RealtimeModule.shopping) && preferences.shopping) {
    enabled.add(('Compras', '/shopping', 'shopping'));
  }
  if (modules.contains(RealtimeModule.expenses) && preferences.expenses) {
    enabled.add(('Gastos', '/expenses', 'expenses'));
  }
  if (modules.contains(RealtimeModule.maintenance) && preferences.maintenance) {
    enabled.add(('Mantenimiento', '/maintenance', 'maintenance'));
  }

  if (enabled.isEmpty) return null;

  if (enabled.length == 1) {
    final (label, route, key) = enabled.first;
    final lower = label.toLowerCase();
    return OsNotificationRequest(
      id: stableOsNotificationId('realtime_${householdId}_$key'),
      title: 'Cambios en $lower',
      body: 'Se actualizaron datos de $lower en tu hogar.',
      payload: NotificationTapPayload(route: route),
    );
  }

  final labels = enabled.map((entry) => entry.$1).join(', ');
  final keys = enabled.map((entry) => entry.$3).join('_');
  return OsNotificationRequest(
    id: stableOsNotificationId('realtime_${householdId}_$keys'),
    title: 'Actualización en tu hogar',
    body: 'Hubo cambios en: $labels.',
    payload: const NotificationTapPayload(route: '/'),
  );
}

/// Injectable port for OS-level local notifications (status bar and heads-up).
abstract interface class LocalNotificationsGateway {
  /// Initializes the underlying plugin and returns whether notifications are permitted.
  Future<bool> initialize();

  /// Shows a high-priority local notification banner/status-bar entry.
  Future<void> show(OsNotificationRequest request);

  /// Schedules a high-priority local notification for [request.scheduledAt].
  Future<void> schedule(ScheduledOsNotificationRequest request);

  /// Cancels any pending or displayed local notification with [id].
  Future<void> cancel(int id);

  /// Stream of tap payloads emitted when the user taps an OS notification.
  Stream<NotificationTapPayload> get onNotificationTap;
}

/// No-op [LocalNotificationsGateway] used as the default in tests and unsupported hosts.
class EmptyLocalNotificationsGateway implements LocalNotificationsGateway {
  const EmptyLocalNotificationsGateway();

  @override
  Future<bool> initialize() async => false;

  @override
  Future<void> show(OsNotificationRequest request) async {}

  @override
  Future<void> schedule(ScheduledOsNotificationRequest request) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Stream<NotificationTapPayload> get onNotificationTap => const Stream.empty();
}

/// Provides the active [LocalNotificationsGateway] implementation.
final localNotificationsGatewayProvider = Provider<LocalNotificationsGateway>(
  (ref) => const EmptyLocalNotificationsGateway(),
);
