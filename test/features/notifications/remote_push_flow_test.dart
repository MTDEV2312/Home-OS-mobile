import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:home_os_mobile/features/notifications/remote_push_gateway.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

class _FakeRemotePushGateway implements RemotePushGateway {
  _FakeRemotePushGateway({
    this.permissionGranted = true,
    this.initialToken,
    this.initialTapPayload,
    this.platform = 'android',
  });

  bool permissionGranted;
  String? initialToken;
  NotificationTapPayload? initialTapPayload;
  @override
  final String platform;

  final _tokenRefreshController = StreamController<String>.broadcast();
  final _messageOpenedController =
      StreamController<NotificationTapPayload>.broadcast();

  @override
  Future<bool> initialize() async => permissionGranted;

  @override
  Future<String?> getToken() async => initialToken;

  @override
  Stream<String> get onTokenRefresh => _tokenRefreshController.stream;

  @override
  Future<NotificationTapPayload?> getInitialTapPayload() async {
    final payload = initialTapPayload;
    initialTapPayload = null;
    return payload;
  }

  @override
  Stream<NotificationTapPayload> get onMessageOpenedApp =>
      _messageOpenedController.stream;

  void emitTokenRefresh(String token) {
    _tokenRefreshController.add(token);
  }

  void emitMessageOpenedApp(NotificationTapPayload payload) {
    _messageOpenedController.add(payload);
  }

  void dispose() {
    _tokenRefreshController.close();
    _messageOpenedController.close();
  }
}

class _FakeTaskGateway implements TaskGateway {
  _FakeTaskGateway({List<HouseholdTask> initialTasks = const []})
    : _tasks = List.of(initialTasks);

  final List<HouseholdTask> _tasks;

  void addRemoteTask(HouseholdTask task) {
    _tasks.add(task);
  }

  @override
  Future<List<HouseholdTask>> getTasks(String householdId) async {
    return _tasks.where((t) => t.householdId == householdId).toList();
  }

  @override
  Future<HouseholdTask> createTask({
    required String householdId,
    required String creatorId,
    required CreateTaskInput input,
  }) => throw UnimplementedError();

  @override
  Future<HouseholdTask> updateTask({
    required String householdId,
    required String taskId,
    required CreateTaskInput input,
  }) => throw UnimplementedError();

  @override
  Future<HouseholdTask> updateTaskStatus({
    required String householdId,
    required String taskId,
    required String status,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteTask({
    required String householdId,
    required String taskId,
  }) => throw UnimplementedError();
}

class _FakeDeviceTokenGateway implements DeviceTokenGateway {
  final List<({String userId, String token, String platform})> upserts = [];

  @override
  Future<void> upsertToken({
    required String userId,
    required String token,
    required String platform,
  }) async {
    upserts.add((userId: userId, token: token, platform: platform));
  }
}

void main() {
  testWidgets(
    'registers the device push token for the signed-in user once notification permission is granted and updates it on token refresh without re-registering unchanged tokens',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final pushGateway = _FakeRemotePushGateway(
        permissionGranted: true,
        initialToken: 'fcm-token-1',
        platform: 'android',
      );
      final tokenGateway = _FakeDeviceTokenGateway();
      addTearDown(authGateway.dispose);
      addTearDown(pushGateway.dispose);

      Widget buildApp({
        required RemotePushGateway remotePush,
        required DeviceTokenGateway deviceTokens,
      }) {
        return ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            notificationsStoreProvider.overrideWithValue(
              InMemoryNotificationsStore(),
            ),
            settingsPreferencesStoreProvider.overrideWithValue(
              InMemorySettingsPreferencesStore(),
            ),
            remotePushGatewayProvider.overrideWithValue(remotePush),
            deviceTokenGatewayProvider.overrideWithValue(deviceTokens),
          ],
          child: const HomeOsApp(),
        );
      }

      await tester.pumpWidget(
        buildApp(remotePush: pushGateway, deviceTokens: tokenGateway),
      );
      await tester.pumpAndSettle();

      expect(tokenGateway.upserts, [
        (userId: 'user-1', token: 'fcm-token-1', platform: 'android'),
      ]);

      // Same token emitted again must not trigger duplicate upsert.
      pushGateway.emitTokenRefresh('fcm-token-1');
      await tester.pumpAndSettle();
      expect(tokenGateway.upserts, hasLength(1));

      // New refreshed token triggers upsert.
      pushGateway.emitTokenRefresh('fcm-token-2');
      await tester.pumpAndSettle();
      expect(tokenGateway.upserts, [
        (userId: 'user-1', token: 'fcm-token-1', platform: 'android'),
        (userId: 'user-1', token: 'fcm-token-2', platform: 'android'),
      ]);

      // Denied permission registers no token.
      final deniedPush = _FakeRemotePushGateway(
        permissionGranted: false,
        initialToken: 'fcm-denied',
        platform: 'android',
      );
      final deniedTokens = _FakeDeviceTokenGateway();
      addTearDown(deniedPush.dispose);

      await tester.pumpWidget(
        buildApp(remotePush: deniedPush, deviceTokens: deniedTokens),
      );
      await tester.pumpAndSettle();
      expect(deniedTokens.upserts, isEmpty);
    },
  );

  testWidgets(
    'navigates directly to the Tasks screen and refreshes household tasks when the app cold-launches or resumes from tapping a remote task push notification',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final authGateway = FakeAuthGateway(
        initialUser: null,
        signedInUser: const AuthUser(
          id: 'user-b',
          email: 'bruno@test.invalid',
          name: 'Bruno Paz',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-b',
            ),
            role: HouseholdRole.member,
          ),
        ],
      );
      final taskGateway = _FakeTaskGateway(
        initialTasks: const [
          HouseholdTask(
            id: 't-1',
            householdId: 'hh-1',
            title: 'Comprar lámpara',
            priority: 'MEDIUM',
            status: 'PENDING',
          ),
        ],
      );
      final pushGateway = _FakeRemotePushGateway(
        permissionGranted: true,
        initialToken: 'fcm-user-b',
        initialTapPayload: const NotificationTapPayload(route: '/tasks'),
      );
      final tokenGateway = _FakeDeviceTokenGateway();
      addTearDown(authGateway.dispose);
      addTearDown(pushGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            taskGatewayProvider.overrideWithValue(taskGateway),
            notificationsStoreProvider.overrideWithValue(
              InMemoryNotificationsStore(),
            ),
            settingsPreferencesStoreProvider.overrideWithValue(
              InMemorySettingsPreferencesStore(),
            ),
            remotePushGatewayProvider.overrideWithValue(pushGateway),
            deviceTokenGatewayProvider.overrideWithValue(tokenGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pump();

      // Part A: Cold launch tap waits for async session restore then opens /tasks.
      await authGateway.signIn(email: 'bruno@test.invalid', password: 'secret');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tasks_screen')), findsOneWidget);
      expect(find.text('Comprar lámpara'), findsOneWidget);

      // Part B: Resume from background tap navigates to /tasks and refreshes remote tasks.
      await tester.tap(find.byKey(const Key('nav_tab_home')));
      await tester.pumpAndSettle();

      taskGateway.addRemoteTask(
        const HouseholdTask(
          id: 't-2',
          householdId: 'hh-1',
          title: 'Arreglar canilla',
          priority: 'HIGH',
          status: 'PENDING',
        ),
      );
      pushGateway.emitMessageOpenedApp(
        const NotificationTapPayload(route: '/tasks'),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tasks_screen')), findsOneWidget);
      expect(find.text('Arreglar canilla'), findsOneWidget);
    },
  );
}
