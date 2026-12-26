import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';

/// Injectable port for remote push messaging (FCM).
abstract interface class RemotePushGateway {
  /// Initializes remote push and returns whether notifications are permitted.
  Future<bool> initialize();

  /// Returns the current device push registration token, or `null` if unavailable.
  Future<String?> getToken();

  /// Emits refreshed registration tokens while the app runs.
  Stream<String> get onTokenRefresh;

  /// Returns the notification tap payload that cold-launched the app, if any.
  Future<NotificationTapPayload?> getInitialTapPayload();

  /// Emits notification tap payloads when the app resumes from background.
  Stream<NotificationTapPayload> get onMessageOpenedApp;

  /// Deletes the current device push registration token on this device.
  Future<void> deleteToken();

  /// Normalized platform identifier stored alongside the device token.
  String get platform;
}

/// No-op [RemotePushGateway] used as the default in tests and unsupported hosts.
class EmptyRemotePushGateway implements RemotePushGateway {
  const EmptyRemotePushGateway();

  @override
  Future<bool> initialize() async => false;

  @override
  Future<String?> getToken() async => null;

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  Future<NotificationTapPayload?> getInitialTapPayload() async => null;

  @override
  Stream<NotificationTapPayload> get onMessageOpenedApp => const Stream.empty();

  @override
  Future<void> deleteToken() async {}

  @override
  String get platform => 'android';
}

/// Contract for persisting a signed-in user's device push token in the backend.
abstract interface class DeviceTokenGateway {
  Future<void> upsertToken({
    required String userId,
    required String token,
    required String platform,
  });

  Future<void> deleteToken({
    required String userId,
    required String token,
  });
}

/// No-op [DeviceTokenGateway] used as the default in tests.
class EmptyDeviceTokenGateway implements DeviceTokenGateway {
  const EmptyDeviceTokenGateway();

  @override
  Future<void> upsertToken({
    required String userId,
    required String token,
    required String platform,
  }) async {}

  @override
  Future<void> deleteToken({
    required String userId,
    required String token,
  }) async {}
}

/// Provides the active [RemotePushGateway] implementation.
final remotePushGatewayProvider = Provider<RemotePushGateway>(
  (ref) => const EmptyRemotePushGateway(),
);

/// Provides the active [DeviceTokenGateway] implementation.
final deviceTokenGatewayProvider = Provider<DeviceTokenGateway>(
  (ref) => const EmptyDeviceTokenGateway(),
);
