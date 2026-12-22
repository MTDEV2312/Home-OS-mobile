import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({AuthUser? initialUser}) : _currentUser = initialUser;

  AuthUser? _currentUser;
  final _controller = StreamController<AuthUser?>.broadcast();

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Stream<AuthUser?> get onAuthStateChange => _controller.stream;

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
  }
}

class FakeHouseholdGateway implements HouseholdGateway {
  FakeHouseholdGateway({List<UserHousehold> households = const []})
    : _households = List.of(households);

  final List<UserHousehold> _households;

  @override
  Future<List<UserHousehold>> getUserHouseholds(String userId) async {
    return List.of(_households);
  }

  @override
  Future<UserHousehold> createHousehold({
    required String name,
    required String userId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<List<HouseholdMemberDetails>> getHouseholdMembers(
    String householdId,
  ) async {
    return const [];
  }

  @override
  Future<void> updateMemberRole({
    required String householdId,
    required String userId,
    required HouseholdRole newRole,
  }) async {}

  @override
  Future<void> removeMember({
    required String householdId,
    required String userId,
  }) async {}
}

class FakeDashboardGateway implements DashboardGateway {
  const FakeDashboardGateway();

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    return const DashboardSnapshot();
  }
}

class FakeConnectivityMonitor implements ConnectivityMonitor {
  FakeConnectivityMonitor({this.online = true});

  bool online;
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  void setOnline(bool value) {
    online = value;
    _controller.add(value);
  }

  void dispose() {
    _controller.close();
  }
}

class FakeSettingsGateway implements SettingsGateway {
  NotificationPreferences? cloudNotifications;
  int cloudSaveCalls = 0;
  final List<String> updatedNames = [];

  @override
  Future<NotificationPreferences?> readCloudNotificationPreferences() async {
    return cloudNotifications;
  }

  @override
  Future<void> saveCloudNotificationPreferences(
    NotificationPreferences preferences,
  ) async {
    cloudSaveCalls++;
    cloudNotifications = preferences;
  }

  @override
  Future<void> updateDisplayName(String name) async {
    updatedNames.add(name);
  }
}

void main() {
  testWidgets(
    'navigates to settings screen, changes theme mode live between light, dark, and system, and persists across rebuilds even offline',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);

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
      final store = InMemorySettingsPreferencesStore();
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      Widget buildApp() {
        return ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            settingsPreferencesStoreProvider.overrideWithValue(store),
          ],
          child: const HomeOsApp(),
        );
      }

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );

      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settings_screen')), findsOneWidget);

      await tester.tap(find.byKey(const Key('settings_theme_dark')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      expect(await store.readThemePreference(), AppThemePreference.dark);

      await tester.tap(find.byKey(const Key('settings_theme_light')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );
      expect(await store.readThemePreference(), AppThemePreference.light);

      // Cold restart with fresh ProviderScope container reading persisted store
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );

      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_theme_system')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );
      expect(await store.readThemePreference(), AppThemePreference.system);
    },
  );

  testWidgets(
    'toggles notification preferences persisting locally offline and syncing to backend profile when online',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);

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
      final store = InMemorySettingsPreferencesStore();
      final settingsGateway = FakeSettingsGateway();
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      Widget buildApp() {
        return ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            settingsPreferencesStoreProvider.overrideWithValue(store),
            settingsGatewayProvider.overrideWithValue(settingsGateway),
          ],
          child: const HomeOsApp(),
        );
      }

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('settings_notifications_section')),
      );
      await tester.pumpAndSettle();

      bool switchValue(String key) =>
          tester.widget<SwitchListTile>(find.byKey(Key(key))).value;

      expect(switchValue('settings_notif_tasks'), isTrue);
      expect(switchValue('settings_notif_expenses'), isTrue);
      expect(switchValue('settings_notif_maintenance'), isTrue);
      expect(switchValue('settings_notif_shopping'), isFalse);

      // Toggle offline
      await tester.ensureVisible(
        find.byKey(const Key('settings_notif_shopping')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_notif_shopping')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('settings_notif_tasks')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_notif_tasks')));
      await tester.pumpAndSettle();

      expect(find.text('Preferencia guardada.'), findsOneWidget);
      expect(
        await store.readNotificationPreferences('user-1'),
        const NotificationPreferences(
          tasks: false,
          expenses: true,
          maintenance: true,
          shopping: true,
        ),
      );
      expect(settingsGateway.cloudSaveCalls, 0);

      // Toggle online -> syncs to backend profile
      connectivity.setOnline(true);
      await tester.ensureVisible(
        find.byKey(const Key('settings_notif_maintenance')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_notif_maintenance')));
      await tester.pumpAndSettle();

      expect(settingsGateway.cloudSaveCalls, 1);
      expect(
        settingsGateway.cloudNotifications,
        const NotificationPreferences(
          tasks: false,
          expenses: true,
          maintenance: false,
          shopping: true,
        ),
      );
      expect(
        await store.readNotificationPreferences('user-1'),
        const NotificationPreferences(
          tasks: false,
          expenses: true,
          maintenance: false,
          shopping: true,
        ),
      );

      // Cold restart preserves persisted values
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('settings_notifications_section')),
      );
      await tester.pumpAndSettle();

      expect(switchValue('settings_notif_tasks'), isFalse);
      expect(switchValue('settings_notif_expenses'), isTrue);
      expect(switchValue('settings_notif_maintenance'), isFalse);
      expect(switchValue('settings_notif_shopping'), isTrue);
    },
  );

  testWidgets(
    'updates user display name online with required validation, keeps email read-only, and blocks profile save when offline',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);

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
      final store = InMemorySettingsPreferencesStore();
      final settingsGateway = FakeSettingsGateway();
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            settingsPreferencesStoreProvider.overrideWithValue(store),
            settingsGatewayProvider.overrideWithValue(settingsGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settings_profile_section')), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('settings_profile_section')),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('settings_profile_display_name')))
            .data,
        'Ana Terán',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('settings_name_input')))
            .controller
            ?.text,
        'Ana Terán',
      );
      final emailField = tester.widget<TextField>(
        find.byKey(const Key('settings_email_input')),
      );
      expect(emailField.enabled, isFalse);
      expect(emailField.controller?.text, 'ana@test.invalid');

      // Empty name validation
      await tester.enterText(find.byKey(const Key('settings_name_input')), '');
      await tester.ensureVisible(
        find.byKey(const Key('settings_save_profile_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_save_profile_button')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('settings_profile_error')))
            .data,
        'El nombre es obligatorio.',
      );
      expect(settingsGateway.updatedNames, isEmpty);

      // Online update
      await tester.enterText(
        find.byKey(const Key('settings_name_input')),
        'Ana María Terán',
      );
      await tester.ensureVisible(
        find.byKey(const Key('settings_save_profile_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_save_profile_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settings_profile_error')), findsNothing);
      expect(find.text('Perfil actualizado.'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('settings_profile_display_name')))
            .data,
        'Ana María Terán',
      );
      expect(settingsGateway.updatedNames, ['Ana María Terán']);

      // Offline save guard
      connectivity.setOnline(false);
      await tester.enterText(
        find.byKey(const Key('settings_name_input')),
        'Sin Conexión',
      );
      await tester.ensureVisible(
        find.byKey(const Key('settings_save_profile_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_save_profile_button')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('settings_profile_error')))
            .data,
        'Se requiere conexión a internet para actualizar tu perfil.',
      );
      expect(settingsGateway.updatedNames, ['Ana María Terán']);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('settings_profile_display_name')))
            .data,
        'Ana María Terán',
      );
    },
  );
}
