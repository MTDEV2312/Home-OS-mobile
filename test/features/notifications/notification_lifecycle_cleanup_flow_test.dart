import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:home_os_mobile/features/notifications/remote_push_gateway.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_household_gateway.dart';

class _RecordingAuthGateway implements AuthGateway {
  _RecordingAuthGateway({
    AuthUser? initialUser,
    required this.eventLog,
  }) : _currentUser = initialUser;

  final List<String> eventLog;
  AuthUser? _currentUser;
  AuthUser? nextSignInUser;
  final _controller = StreamController<AuthUser?>.broadcast();
  final _recoveryController = StreamController<void>.broadcast();

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Stream<AuthUser?> get onAuthStateChange => _controller.stream;

  @override
  Stream<void> get onPasswordRecovery => _recoveryController.stream;

  void expireSessionExternally() {
    eventLog.add('external_expire');
    _currentUser = null;
    _controller.add(null);
  }

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    _currentUser =
        nextSignInUser ?? AuthUser(id: 'user-1', email: email, name: 'Ana');
    eventLog.add('sign_in(${_currentUser!.id})');
    _controller.add(_currentUser);
  }

  @override
  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
  }) async => const SignUpResult(requiresEmailVerification: false);

  @override
  Future<void> resendVerificationEmail({required String email}) async {}

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {}

  @override
  Future<void> completePasswordReset({required String newPassword}) async {}

  @override
  Future<void> signOut() async {
    eventLog.add('sign_out');
    _currentUser = null;
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
    _recoveryController.close();
  }
}

class _FakeRemotePushGateway implements RemotePushGateway {
  _FakeRemotePushGateway({
    required this.currentToken,
    required this.eventLog,
    this.rotatedTokens = const [],
  });

  String? currentToken;
  final List<String> eventLog;
  final List<String> rotatedTokens;
  int _rotationIndex = 0;
  int deleteTokenCalls = 0;
  final _refreshController = StreamController<String>.broadcast();
  final _openedController =
      StreamController<NotificationTapPayload>.broadcast();

  @override
  String get platform => 'android';

  @override
  Future<bool> initialize() async => true;

  @override
  Future<String?> getToken() async => currentToken;

  @override
  Stream<String> get onTokenRefresh => _refreshController.stream;

  @override
  Future<NotificationTapPayload?> getInitialTapPayload() async => null;

  @override
  Stream<NotificationTapPayload> get onMessageOpenedApp =>
      _openedController.stream;

  @override
  Future<void> deleteToken() async {
    deleteTokenCalls += 1;
    eventLog.add('delete_local_token');
    if (_rotationIndex < rotatedTokens.length) {
      currentToken = rotatedTokens[_rotationIndex++];
    } else {
      currentToken = null;
    }
  }

  void dispose() {
    _refreshController.close();
    _openedController.close();
  }
}

class _FakeDeviceTokenGateway implements DeviceTokenGateway {
  _FakeDeviceTokenGateway({
    required this.authGateway,
    required this.eventLog,
  });

  final _RecordingAuthGateway authGateway;
  final List<String> eventLog;
  bool throwOnDelete = false;
  final List<({String userId, String token, String platform})> upserts = [];
  final List<({String userId, String token})> deleted = [];

  @override
  Future<void> upsertToken({
    required String userId,
    required String token,
    required String platform,
  }) async {
    upserts.add((userId: userId, token: token, platform: platform));
  }

  @override
  Future<void> deleteToken({
    required String userId,
    required String token,
  }) async {
    final isAuthed = authGateway.currentUser != null;
    eventLog.add(
      'delete_backend_token(user=$userId,token=$token,auth=$isAuthed)',
    );
    if (throwOnDelete) {
      throw Exception('Offline');
    }
    deleted.add((userId: userId, token: token));
  }
}

class _FakeLocalNotificationsGateway implements LocalNotificationsGateway {
  final List<OsNotificationRequest> shown = [];
  final List<ScheduledOsNotificationRequest> scheduled = [];
  final List<int> cancelled = [];
  final _tapController = StreamController<NotificationTapPayload>.broadcast();

  @override
  Future<bool> initialize() async => true;

  @override
  Future<void> show(OsNotificationRequest request) async => shown.add(request);

  @override
  Future<void> schedule(ScheduledOsNotificationRequest request) async =>
      scheduled.add(request);

  @override
  Future<void> cancel(int id) async => cancelled.add(id);

  @override
  Stream<NotificationTapPayload> get onNotificationTap => _tapController.stream;

  void dispose() {
    _tapController.close();
  }
}

class _FakeDashboardGateway implements DashboardGateway {
  _FakeDashboardGateway({this.snapshots = const {}});

  final Map<String, DashboardSnapshot> snapshots;

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async =>
      snapshots[householdId] ?? const DashboardSnapshot();
}

class _FakeConnectivityMonitor implements ConnectivityMonitor {
  _FakeConnectivityMonitor({this.online = true});

  bool online;
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  void dispose() {
    _controller.close();
  }
}

void main() {
  testWidgets(
    'unregisters the remote push token while still authenticated, resets the local FCM token, and cancels all scheduled reminders on sign-out without blocking when offline',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 't-1',
          householdId: 'hh-1',
          title: 'Pagar luz',
          priority: 'HIGH',
          status: 'PENDING',
          dueDate: const Value('2026-06-10'),
        ),
      );

      final notificationsStore = InMemoryNotificationsStore();
      await notificationsStore.save(
        'user-1',
        'hh-2',
        StoredNotificationsData(
          scheduledReminders: {
            'task_overdue_t-other-hh': ScheduledReminderRecord(
              osId: 222,
              scheduledAt: DateTime(2026, 6, 12, 9, 0),
              title: 'Tarea vencida: Gas',
              dueDate: '2026-06-11',
            ),
          },
        ),
      );

      final eventLog = <String>[];
      final authGateway = _RecordingAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
        eventLog: eventLog,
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
          UserHousehold(
            household: Household(
              id: 'hh-2',
              name: 'Casa Sur',
              inviteCode: 'SUR456',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final dashboardGateway = _FakeDashboardGateway(
        snapshots: const {
          'hh-1': DashboardSnapshot(
            tasks: [
              DashboardTask(
                id: 't-1',
                householdId: 'hh-1',
                title: 'Pagar luz',
                priority: 'HIGH',
                status: 'PENDING',
                dueDate: '2026-06-10',
              ),
            ],
          ),
        },
      );
      final pushGateway = _FakeRemotePushGateway(
        currentToken: 'tok-1',
        rotatedTokens: const ['tok-2', 'tok-3'],
        eventLog: eventLog,
      );
      final tokenGateway = _FakeDeviceTokenGateway(
        authGateway: authGateway,
        eventLog: eventLog,
      );
      final connectivity = _FakeConnectivityMonitor(online: true);
      final localGateway = _FakeLocalNotificationsGateway();
      final settingsStore = InMemorySettingsPreferencesStore();

      addTearDown(authGateway.dispose);
      addTearDown(pushGateway.dispose);
      addTearDown(connectivity.dispose);
      addTearDown(localGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(
              () => DateTime(2026, 6, 10, 10, 0),
            ),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            notificationsStoreProvider.overrideWithValue(notificationsStore),
            settingsPreferencesStoreProvider.overrideWithValue(settingsStore),
            localNotificationsGatewayProvider.overrideWithValue(localGateway),
            remotePushGatewayProvider.overrideWithValue(pushGateway),
            deviceTokenGatewayProvider.overrideWithValue(tokenGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Scenario 1: online sign-out revokes backend token while authenticated, resets local token, cancels all households' reminders.
      expect(tokenGateway.upserts, hasLength(1));
      expect(tokenGateway.upserts.single.token, 'tok-1');
      final t1OsId = localGateway.scheduled
          .firstWhere((r) => r.payload.notificationId == 'task_overdue_t-1')
          .id;

      await tester.tap(find.byKey(const Key('logout_button')));
      await tester.pumpAndSettle();

      expect(authGateway.currentUser, isNull);
      final backendDeleteIndex = eventLog.indexOf(
        'delete_backend_token(user=user-1,token=tok-1,auth=true)',
      );
      final signOutIndex = eventLog.indexOf('sign_out');
      expect(backendDeleteIndex, greaterThanOrEqualTo(0));
      expect(signOutIndex, greaterThan(backendDeleteIndex));
      expect(pushGateway.deleteTokenCalls, 1);
      expect(localGateway.cancelled, containsAll([t1OsId, 222]));
      expect(
        (await notificationsStore.read('user-1', 'hh-1')).scheduledReminders,
        isEmpty,
      );
      expect(
        (await notificationsStore.read('user-1', 'hh-2')).scheduledReminders,
        isEmpty,
      );

      // Scenario 2: offline/failing backend token delete must not block sign-out.
      eventLog.clear();
      tokenGateway.throwOnDelete = true;
      connectivity.online = false;
      await authGateway.signIn(email: 'ana@test.invalid', password: 'secret');
      await tester.pumpAndSettle();

      final t1OsId2 = localGateway.scheduled.last.id;
      final cancelsBeforeOfflineLogout = localGateway.cancelled.length;
      final deleteCallsBeforeOfflineLogout = pushGateway.deleteTokenCalls;

      await tester.tap(find.byKey(const Key('logout_button')));
      await tester.pumpAndSettle();

      expect(authGateway.currentUser, isNull);
      expect(
        pushGateway.deleteTokenCalls,
        deleteCallsBeforeOfflineLogout + 1,
      );
      expect(
        localGateway.cancelled.sublist(cancelsBeforeOfflineLogout),
        contains(t1OsId2),
      );

      // Scenario 3: external session expiration still cleans up local token and reminders.
      eventLog.clear();
      tokenGateway.throwOnDelete = false;
      connectivity.online = true;
      await authGateway.signIn(email: 'ana@test.invalid', password: 'secret');
      await tester.pumpAndSettle();

      final t1OsId3 = localGateway.scheduled.last.id;
      final cancelsBeforeExpire = localGateway.cancelled.length;
      final deleteCallsBeforeExpire = pushGateway.deleteTokenCalls;

      authGateway.expireSessionExternally();
      await tester.pumpAndSettle();

      expect(pushGateway.deleteTokenCalls, deleteCallsBeforeExpire + 1);
      expect(
        localGateway.cancelled.sublist(cancelsBeforeExpire),
        contains(t1OsId3),
      );
    },
  );

  testWidgets(
    'cancels scheduled closed-app reminders for a household when leaving or deleting it while keeping notifications active for remaining households',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 't-1',
          householdId: 'hh-1',
          title: 'Pagar luz',
          priority: 'HIGH',
          status: 'PENDING',
          dueDate: const Value('2026-06-10'),
        ),
      );
      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 't-2',
          householdId: 'hh-2',
          title: 'Pagar agua',
          priority: 'MEDIUM',
          status: 'PENDING',
          dueDate: const Value('2026-06-12'),
        ),
      );

      final eventLog = <String>[];
      final authGateway = _RecordingAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
        eventLog: eventLog,
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'other-owner',
            ),
            role: HouseholdRole.member,
          ),
          UserHousehold(
            household: Household(
              id: 'hh-2',
              name: 'Casa Sur',
              inviteCode: 'SUR456',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final dashboardGateway = _FakeDashboardGateway(
        snapshots: const {
          'hh-1': DashboardSnapshot(
            tasks: [
              DashboardTask(
                id: 't-1',
                householdId: 'hh-1',
                title: 'Pagar luz',
                priority: 'HIGH',
                status: 'PENDING',
                dueDate: '2026-06-10',
              ),
            ],
          ),
          'hh-2': DashboardSnapshot(
            tasks: [
              DashboardTask(
                id: 't-2',
                householdId: 'hh-2',
                title: 'Pagar agua',
                priority: 'MEDIUM',
                status: 'PENDING',
                dueDate: '2026-06-12',
              ),
            ],
          ),
        },
      );
      final pushGateway = _FakeRemotePushGateway(
        currentToken: 'tok-1',
        eventLog: eventLog,
      );
      final tokenGateway = _FakeDeviceTokenGateway(
        authGateway: authGateway,
        eventLog: eventLog,
      );
      final connectivity = _FakeConnectivityMonitor(online: true);
      final localGateway = _FakeLocalNotificationsGateway();
      final notificationsStore = InMemoryNotificationsStore();
      final settingsStore = InMemorySettingsPreferencesStore();

      addTearDown(authGateway.dispose);
      addTearDown(pushGateway.dispose);
      addTearDown(connectivity.dispose);
      addTearDown(localGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(
              () => DateTime(2026, 6, 10, 10, 0),
            ),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            notificationsStoreProvider.overrideWithValue(notificationsStore),
            settingsPreferencesStoreProvider.overrideWithValue(settingsStore),
            localNotificationsGatewayProvider.overrideWithValue(localGateway),
            remotePushGatewayProvider.overrideWithValue(pushGateway),
            deviceTokenGatewayProvider.overrideWithValue(tokenGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      final t1OsId = localGateway.scheduled
          .firstWhere((r) => r.payload.notificationId == 'task_overdue_t-1')
          .id;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeOsApp)),
      );

      // Leave hh-1: cancels hh-1 reminder, keeps push registered, switches to hh-2 and schedules hh-2 reminder.
      final leaveFuture = container
          .read(householdControllerProvider.notifier)
          .leaveActiveHousehold();
      await tester.pumpAndSettle();
      await leaveFuture;
      await tester.pumpAndSettle();

      expect(localGateway.cancelled, contains(t1OsId));
      expect(
        (await notificationsStore.read('user-1', 'hh-1')).scheduledReminders,
        isEmpty,
      );
      expect(tokenGateway.deleted, isEmpty);
      expect(pushGateway.deleteTokenCalls, 0);

      final t2OsId = localGateway.scheduled
          .firstWhere((r) => r.payload.notificationId == 'task_overdue_t-2')
          .id;

      // Delete hh-2: cancels hh-2 reminder cleanly.
      final cancelsBeforeDelete = localGateway.cancelled.length;
      final deleteFuture = container
          .read(householdControllerProvider.notifier)
          .deleteActiveHousehold();
      await tester.pumpAndSettle();
      await deleteFuture;
      await tester.pumpAndSettle();

      expect(
        localGateway.cancelled.sublist(cancelsBeforeDelete),
        contains(t2OsId),
      );
      expect(
        (await notificationsStore.read('user-1', 'hh-2')).scheduledReminders,
        isEmpty,
      );
    },
  );

  testWidgets(
    'registers a fresh remote push token and schedules local reminders only for the new account when signing back in on the same device',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 'ta-1',
          householdId: 'hh-a',
          title: 'Tarea de Ana',
          priority: 'HIGH',
          status: 'PENDING',
          dueDate: const Value('2026-06-10'),
        ),
      );
      await db.upsertTask(
        CachedTasksCompanion.insert(
          id: 'tb-1',
          householdId: 'hh-b',
          title: 'Tarea de Bruno',
          priority: 'MEDIUM',
          status: 'PENDING',
          dueDate: const Value('2026-06-12'),
        ),
      );

      final eventLog = <String>[];
      final authGateway = _RecordingAuthGateway(
        initialUser: const AuthUser(
          id: 'user-a',
          email: 'ana@test.invalid',
          name: 'Ana',
        ),
        eventLog: eventLog,
      );
      final householdGateway = _MultiUserHouseholdGateway({
        'user-a': const [
          UserHousehold(
            household: Household(
              id: 'hh-a',
              name: 'Casa Ana',
              inviteCode: 'ANA12345',
              ownerId: 'user-a',
            ),
            role: HouseholdRole.owner,
          ),
        ],
        'user-b': const [
          UserHousehold(
            household: Household(
              id: 'hh-b',
              name: 'Casa Bruno',
              inviteCode: 'BRUNO678',
              ownerId: 'user-b',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      });
      final dashboardGateway = _FakeDashboardGateway(
        snapshots: const {
          'hh-a': DashboardSnapshot(
            tasks: [
              DashboardTask(
                id: 'ta-1',
                householdId: 'hh-a',
                title: 'Tarea de Ana',
                priority: 'HIGH',
                status: 'PENDING',
                dueDate: '2026-06-10',
              ),
            ],
          ),
          'hh-b': DashboardSnapshot(
            tasks: [
              DashboardTask(
                id: 'tb-1',
                householdId: 'hh-b',
                title: 'Tarea de Bruno',
                priority: 'MEDIUM',
                status: 'PENDING',
                dueDate: '2026-06-12',
              ),
            ],
          ),
        },
      );
      final pushGateway = _FakeRemotePushGateway(
        currentToken: 'tok-a',
        rotatedTokens: const ['tok-b'],
        eventLog: eventLog,
      );
      final tokenGateway = _FakeDeviceTokenGateway(
        authGateway: authGateway,
        eventLog: eventLog,
      );
      final connectivity = _FakeConnectivityMonitor(online: true);
      final localGateway = _FakeLocalNotificationsGateway();
      final notificationsStore = InMemoryNotificationsStore();
      final settingsStore = InMemorySettingsPreferencesStore();

      addTearDown(authGateway.dispose);
      addTearDown(pushGateway.dispose);
      addTearDown(connectivity.dispose);
      addTearDown(localGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(
              () => DateTime(2026, 6, 10, 10, 0),
            ),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-a'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            notificationsStoreProvider.overrideWithValue(notificationsStore),
            settingsPreferencesStoreProvider.overrideWithValue(settingsStore),
            localNotificationsGatewayProvider.overrideWithValue(localGateway),
            remotePushGatewayProvider.overrideWithValue(pushGateway),
            deviceTokenGatewayProvider.overrideWithValue(tokenGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tokenGateway.upserts,
        [(userId: 'user-a', token: 'tok-a', platform: 'android')],
      );
      final ta1OsId = localGateway.scheduled
          .firstWhere((r) => r.payload.notificationId == 'task_overdue_ta-1')
          .id;

      // Sign out user-a.
      await tester.tap(find.byKey(const Key('logout_button')));
      await tester.pumpAndSettle();

      expect(tokenGateway.deleted, [(userId: 'user-a', token: 'tok-a')]);
      expect(pushGateway.deleteTokenCalls, 1);
      expect(localGateway.cancelled, contains(ta1OsId));

      // Sign in as user-b on the same device while hh-a task remains cached locally.
      final scheduledBeforeUserB = localGateway.scheduled.length;
      authGateway.nextSignInUser = const AuthUser(
        id: 'user-b',
        email: 'bruno@test.invalid',
        name: 'Bruno',
      );
      await authGateway.signIn(email: 'bruno@test.invalid', password: 'secret');
      await tester.pumpAndSettle();

      expect(
        tokenGateway.upserts.last,
        (userId: 'user-b', token: 'tok-b', platform: 'android'),
      );
      expect(
        tokenGateway.upserts.where(
          (u) => u.userId == 'user-b' && u.token == 'tok-a',
        ),
        isEmpty,
      );

      final userBScheduledIds = localGateway.scheduled
          .sublist(scheduledBeforeUserB)
          .map((r) => r.payload.notificationId)
          .toList();
      expect(userBScheduledIds, ['task_overdue_tb-1']);
      expect(userBScheduledIds, isNot(contains('task_overdue_ta-1')));
    },
  );
}

class _MultiUserHouseholdGateway extends FakeHouseholdGateway {
  _MultiUserHouseholdGateway(this._byUser);

  final Map<String, List<UserHousehold>> _byUser;

  @override
  Future<List<UserHousehold>> getUserHouseholds(String userId) async {
    return List.of(_byUser[userId] ?? const []);
  }
}
