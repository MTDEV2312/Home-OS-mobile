import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
import 'package:home_os_mobile/features/notifications/remote_push_gateway.dart';

/// [RemotePushGateway] backed by Firebase Cloud Messaging (Spark free tier).
class FirebaseRemotePushGateway implements RemotePushGateway {
  FirebaseRemotePushGateway();

  Future<bool>? _initFuture;
  bool _initialized = false;
  StreamSubscription<String>? _refreshSub;
  StreamSubscription<RemoteMessage>? _openedSub;
  final _tokenRefreshController = StreamController<String>.broadcast();
  final _messageOpenedController =
      StreamController<NotificationTapPayload>.broadcast();

  @override
  String get platform {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => 'ios',
      _ => 'android',
    };
  }

  @override
  Stream<String> get onTokenRefresh => _tokenRefreshController.stream;

  @override
  Stream<NotificationTapPayload> get onMessageOpenedApp =>
      _messageOpenedController.stream;

  @override
  Future<bool> initialize() {
    return _initFuture ??= _initializeInternal();
  }

  Future<bool> _initializeInternal() async {
    if (kIsWeb) return false;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final permitted =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      _initialized = true;

      // Uses FCM registration tokens for HTTP v1 `message.token` compatibility.
      // ignore: deprecated_member_use
      _refreshSub ??= messaging.onTokenRefresh.listen((token) {
        if (!_tokenRefreshController.isClosed) {
          _tokenRefreshController.add(token);
        }
      });
      _openedSub ??= FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final payload = _extractPayload(message);
        if (payload != null && !_messageOpenedController.isClosed) {
          _messageOpenedController.add(payload);
        }
      });

      return permitted;
    } catch (_) {
      // Missing Firebase config or unsupported hosts must not crash startup.
      return false;
    }
  }

  @override
  Future<String?> getToken() async {
    if (!_initialized) return null;
    try {
      // Uses FCM registration tokens for HTTP v1 `message.token` compatibility.
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> deleteToken() async {
    if (kIsWeb || (!_initialized && Firebase.apps.isEmpty)) return;
    try {
      // Uses FCM registration tokens for HTTP v1 `message.token` compatibility.
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {
      // Token deletion errors must not block sign-out.
    }
  }

  @override
  Future<NotificationTapPayload?> getInitialTapPayload() async {
    if (kIsWeb) return null;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      final message = await FirebaseMessaging.instance.getInitialMessage();
      if (message == null) return null;
      return _extractPayload(message);
    } catch (_) {
      return null;
    }
  }

  static NotificationTapPayload? _extractPayload(RemoteMessage message) {
    final rawRoute = message.data['route'];
    final route = rawRoute is String && rawRoute.trim().isNotEmpty
        ? rawRoute.trim()
        : null;
    if (route == null) return null;
    final rawId = message.data['notificationId'];
    final notificationId = rawId is String && rawId.trim().isNotEmpty
        ? rawId.trim()
        : null;
    return NotificationTapPayload(route: route, notificationId: notificationId);
  }

  Future<void> dispose() async {
    await _refreshSub?.cancel();
    await _openedSub?.cancel();
    await _tokenRefreshController.close();
    await _messageOpenedController.close();
  }
}
