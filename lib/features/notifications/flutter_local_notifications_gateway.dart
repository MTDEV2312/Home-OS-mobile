import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// [LocalNotificationsGateway] backed by `flutter_local_notifications`.
class FlutterLocalNotificationsGateway implements LocalNotificationsGateway {
  FlutterLocalNotificationsGateway({
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const _channelId = 'homeos_alerts_high';
  static const _channelName = 'Alertas de HomeOS';
  static const _channelDescription =
      'Notificaciones importantes de tareas, gastos, mantenimiento y cambios en tu hogar.';

  static const _notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBanner: true,
      presentList: true,
      presentSound: true,
      presentBadge: true,
    ),
  );
  static bool _timeZonesInitialized = false;

  final FlutterLocalNotificationsPlugin _plugin;
  final StreamController<NotificationTapPayload> _tapController =
      StreamController<NotificationTapPayload>.broadcast();
  Future<bool>? _initFuture;
  bool _launchPayloadHandled = false;

  @override
  Stream<NotificationTapPayload> get onNotificationTap => _tapController.stream;

  @override
  Future<bool> initialize() {
    return _initFuture ??= _initializeInternal();
  }

  Future<bool> _initializeInternal() async {
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestSoundPermission: true,
      requestBadgePermission: true,
    );
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        _emitPayload(response.payload);
      },
    );

    var permitted = true;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        ),
      );
      permitted = await androidPlugin?.requestNotificationsPermission() ?? true;
    } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      final iosPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      permitted =
          await iosPlugin?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          true;
    }

    if (!_launchPayloadHandled) {
      _launchPayloadHandled = true;
      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        _emitPayload(launchDetails?.notificationResponse?.payload);
      }
    }

    return permitted;
  }

  @override
  Future<void> show(OsNotificationRequest request) async {
    await _plugin.show(
      id: request.id,
      title: request.title,
      body: request.body,
      notificationDetails: _notificationDetails,
      payload: request.payload.encode(),
    );
  }

  @override
  Future<void> schedule(ScheduledOsNotificationRequest request) async {
    if (!_timeZonesInitialized) {
      tz_data.initializeTimeZones();
      _timeZonesInitialized = true;
    }
    await _plugin.zonedSchedule(
      id: request.id,
      title: request.title,
      body: request.body,
      scheduledDate: tz.TZDateTime.from(request.scheduledAt.toUtc(), tz.UTC),
      notificationDetails: _notificationDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: request.payload.encode(),
    );
  }

  @override
  Future<void> cancel(int id) async {
    await _plugin.cancel(id: id);
  }

  void _emitPayload(String? raw) {
    final payload = NotificationTapPayload.decode(raw);
    if (payload != null && !_tapController.isClosed) {
      _tapController.add(payload);
    }
  }
}
