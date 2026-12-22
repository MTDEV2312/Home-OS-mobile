import 'dart:async';
import 'dart:typed_data';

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
  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> resendVerificationEmail({required String email}) async {}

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

final _sampleAvatarPngBytes = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class FakeAvatarFilePicker implements AvatarFilePicker {
  FakeAvatarFilePicker([List<PickedAvatarFile?> responses = const []])
    : _responses = List.of(responses);

  final List<PickedAvatarFile?> _responses;

  @override
  Future<PickedAvatarFile?> pickAvatar() async {
    if (_responses.isEmpty) return null;
    return _responses.removeAt(0);
  }
}

class FakeSettingsGateway implements SettingsGateway {
  NotificationPreferences? cloudNotifications;
  int cloudSaveCalls = 0;
  final List<String> updatedNames = [];
  String expectedCurrentPassword = 'oldSecret1';
  final List<({String current, String next})> passwordChanges = [];
  UserAvatarInfo currentAvatar = const UserAvatarInfo();
  int uploadAvatarCalls = 0;
  String? lastPreviousAvatarKey;
  int deleteAvatarCalls = 0;
  final List<String?> deletedAvatarKeys = [];

  @override
  UserAvatarInfo readCurrentAvatar() => currentAvatar;

  @override
  Future<UserAvatarInfo> uploadAvatar({
    required String userId,
    required PickedAvatarFile file,
    String? previousKey,
  }) async {
    uploadAvatarCalls++;
    lastPreviousAvatarKey = previousKey;
    currentAvatar = UserAvatarInfo(
      avatarUrl:
          'https://cdn.example/storage/v1/object/public/avatars/$userId/avatar_$uploadAvatarCalls.png',
      avatarKey: '$userId/avatar_$uploadAvatarCalls.png',
    );
    return currentAvatar;
  }

  @override
  Future<void> deleteAvatar({String? avatarKey}) async {
    deleteAvatarCalls++;
    deletedAvatarKeys.add(avatarKey);
    currentAvatar = const UserAvatarInfo();
  }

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

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (currentPassword != expectedCurrentPassword) {
      throw const SettingsFailure('La contraseña actual es incorrecta.');
    }
    passwordChanges.add((current: currentPassword, next: newPassword));
    expectedCurrentPassword = newPassword;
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

  testWidgets(
    'changes password online with validation, visibility toggles, wrong current password error, and offline guard',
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

      await tester.ensureVisible(
        find.byKey(const Key('settings_security_section')),
      );
      await tester.pumpAndSettle();

      bool isObscured(String key) =>
          tester.widget<TextField>(find.byKey(Key(key))).obscureText;

      expect(isObscured('settings_current_password_input'), isTrue);
      expect(isObscured('settings_new_password_input'), isTrue);
      expect(isObscured('settings_confirm_password_input'), isTrue);

      await tester.ensureVisible(
        find.byKey(const Key('settings_toggle_current_password')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('settings_toggle_current_password')),
      );
      await tester.pumpAndSettle();
      expect(isObscured('settings_current_password_input'), isFalse);

      await tester.ensureVisible(
        find.byKey(const Key('settings_toggle_new_password')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_toggle_new_password')));
      await tester.pumpAndSettle();
      expect(isObscured('settings_new_password_input'), isFalse);

      await tester.ensureVisible(
        find.byKey(const Key('settings_toggle_confirm_password')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('settings_toggle_confirm_password')),
      );
      await tester.pumpAndSettle();
      expect(isObscured('settings_confirm_password_input'), isFalse);

      Future<void> submit() async {
        await tester.ensureVisible(
          find.byKey(const Key('settings_save_password_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('settings_save_password_button')),
        );
        await tester.pumpAndSettle();
      }

      String? errorText() => tester
          .widget<Text>(find.byKey(const Key('settings_password_error')))
          .data;

      // Empty current password
      await submit();
      expect(errorText(), 'Ingresa tu contraseña actual.');
      expect(settingsGateway.passwordChanges, isEmpty);

      // Too short new password
      await tester.enterText(
        find.byKey(const Key('settings_current_password_input')),
        'oldSecret1',
      );
      await tester.enterText(
        find.byKey(const Key('settings_new_password_input')),
        '123',
      );
      await tester.enterText(
        find.byKey(const Key('settings_confirm_password_input')),
        '123',
      );
      await submit();
      expect(
        errorText(),
        'La nueva contraseña debe tener al menos 6 caracteres.',
      );
      expect(settingsGateway.passwordChanges, isEmpty);

      // Mismatch confirmation
      await tester.enterText(
        find.byKey(const Key('settings_new_password_input')),
        'newSecret2',
      );
      await tester.enterText(
        find.byKey(const Key('settings_confirm_password_input')),
        'otherSecret',
      );
      await submit();
      expect(errorText(), 'Las contraseñas no coinciden.');
      expect(settingsGateway.passwordChanges, isEmpty);

      // Wrong current password
      await tester.enterText(
        find.byKey(const Key('settings_current_password_input')),
        'wrongPass',
      );
      await tester.enterText(
        find.byKey(const Key('settings_confirm_password_input')),
        'newSecret2',
      );
      await submit();
      expect(errorText(), 'La contraseña actual es incorrecta.');
      expect(settingsGateway.passwordChanges, isEmpty);

      // Valid change online
      await tester.enterText(
        find.byKey(const Key('settings_current_password_input')),
        'oldSecret1',
      );
      await submit();

      expect(find.byKey(const Key('settings_password_error')), findsNothing);
      expect(find.text('Contraseña actualizada.'), findsOneWidget);
      expect(settingsGateway.passwordChanges, [
        (current: 'oldSecret1', next: 'newSecret2'),
      ]);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const Key('settings_current_password_input')),
            )
            .controller
            ?.text,
        '',
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const Key('settings_new_password_input')),
            )
            .controller
            ?.text,
        '',
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const Key('settings_confirm_password_input')),
            )
            .controller
            ?.text,
        '',
      );
      expect(isObscured('settings_current_password_input'), isTrue);
      expect(isObscured('settings_new_password_input'), isTrue);
      expect(isObscured('settings_confirm_password_input'), isTrue);

      // Offline guard
      connectivity.setOnline(false);
      await tester.enterText(
        find.byKey(const Key('settings_current_password_input')),
        'newSecret2',
      );
      await tester.enterText(
        find.byKey(const Key('settings_new_password_input')),
        'thirdSecret3',
      );
      await tester.enterText(
        find.byKey(const Key('settings_confirm_password_input')),
        'thirdSecret3',
      );
      await submit();
      expect(
        errorText(),
        'Se requiere conexión a internet para cambiar tu contraseña.',
      );
      expect(settingsGateway.passwordChanges, hasLength(1));
    },
  );

  testWidgets(
    'uploads profile avatar online with image and size validation, updates profile preview, and blocks upload offline',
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
      final avatarPicker = FakeAvatarFilePicker([
        PickedAvatarFile(
          name: 'archivo.pdf',
          bytes: Uint8List.fromList([1, 2, 3]),
          contentType: 'application/pdf',
        ),
        PickedAvatarFile(
          name: 'grande.jpg',
          bytes: Uint8List(maxAvatarSizeBytes + 1),
          contentType: 'image/jpeg',
        ),
        PickedAvatarFile(
          name: 'foto.png',
          bytes: _sampleAvatarPngBytes,
          contentType: 'image/png',
        ),
        PickedAvatarFile(
          name: 'offline.png',
          bytes: _sampleAvatarPngBytes,
          contentType: 'image/png',
        ),
      ]);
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
            avatarFilePickerProvider.overrideWithValue(avatarPicker),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('settings_profile_section')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('settings_avatar_initials')),
        findsOneWidget,
      );
      expect(find.text('AT'), findsOneWidget);

      Future<void> tapUpload() async {
        await tester.ensureVisible(
          find.byKey(const Key('settings_upload_avatar_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('settings_upload_avatar_button')),
        );
        await tester.pumpAndSettle();
      }

      // Invalid MIME type
      await tapUpload();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('settings_profile_error')))
            .data,
        'Por favor selecciona una imagen válida.',
      );
      expect(settingsGateway.uploadAvatarCalls, 0);

      // Oversized file (> 5MB)
      await tapUpload();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('settings_profile_error')))
            .data,
        'La imagen debe pesar menos de 5MB.',
      );
      expect(settingsGateway.uploadAvatarCalls, 0);

      // Valid upload online
      await tapUpload();
      expect(find.byKey(const Key('settings_profile_error')), findsNothing);
      expect(find.text('Foto de perfil actualizada.'), findsOneWidget);
      expect(settingsGateway.uploadAvatarCalls, 1);
      expect(find.byKey(const Key('settings_avatar_image')), findsOneWidget);
      expect(find.byKey(const Key('settings_avatar_initials')), findsNothing);

      // Offline upload guard
      connectivity.setOnline(false);
      await tapUpload();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('settings_profile_error')))
            .data,
        'Se requiere conexión a internet para cambiar tu foto de perfil.',
      );
      expect(settingsGateway.uploadAvatarCalls, 1);
    },
  );

  testWidgets(
    'deletes profile avatar online restoring initials and blocks avatar deletion when offline',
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
      final avatarPicker = FakeAvatarFilePicker([
        PickedAvatarFile(
          name: 'foto.png',
          bytes: _sampleAvatarPngBytes,
          contentType: 'image/png',
        ),
      ]);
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
            avatarFilePickerProvider.overrideWithValue(avatarPicker),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('settings_profile_section')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('settings_delete_avatar_button')),
        findsNothing,
      );

      await tester.ensureVisible(
        find.byKey(const Key('settings_upload_avatar_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_upload_avatar_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settings_avatar_image')), findsOneWidget);
      expect(
        find.byKey(const Key('settings_delete_avatar_button')),
        findsOneWidget,
      );

      // Offline delete guard
      connectivity.setOnline(false);
      await tester.ensureVisible(
        find.byKey(const Key('settings_delete_avatar_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_delete_avatar_button')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('settings_profile_error')))
            .data,
        'Se requiere conexión a internet para eliminar tu foto de perfil.',
      );
      expect(settingsGateway.deleteAvatarCalls, 0);
      expect(find.byKey(const Key('settings_avatar_image')), findsOneWidget);

      // Online delete
      connectivity.setOnline(true);
      await tester.ensureVisible(
        find.byKey(const Key('settings_delete_avatar_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_delete_avatar_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settings_profile_error')), findsNothing);
      expect(find.text('Foto de perfil eliminada.'), findsOneWidget);
      expect(settingsGateway.deleteAvatarCalls, 1);
      expect(settingsGateway.deletedAvatarKeys, ['user-1/avatar_1.png']);
      expect(find.byKey(const Key('settings_avatar_image')), findsNothing);
      expect(
        find.byKey(const Key('settings_delete_avatar_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('settings_avatar_initials')),
        findsOneWidget,
      );
      expect(find.text('AT'), findsOneWidget);
    },
  );
}
