import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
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
    _currentUser = AuthUser(id: 'user-1', email: email);
    _controller.add(_currentUser);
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
  int createCalls = 0;

  @override
  Future<List<UserHousehold>> getUserHouseholds(String userId) async {
    return List.of(_households);
  }

  @override
  Future<UserHousehold> createHousehold({
    required String name,
    required String userId,
  }) async {
    createCalls += 1;
    final created = UserHousehold(
      household: Household(
        id: 'hh-${_households.length + 1}',
        name: name,
        inviteCode: 'CODE000${_households.length + 1}',
        ownerId: userId,
      ),
      role: HouseholdRole.owner,
    );
    _households.add(created);
    return created;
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

void main() {
  testWidgets(
    'shows household setup when authenticated user belongs to no households',
    (tester) async {
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(households: const []);
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);
      expect(find.text('Tu hogar'), findsOneWidget);
      expect(find.byKey(const Key('household_name_field')), findsOneWidget);
      expect(find.byKey(const Key('household_create_button')), findsOneWidget);
      expect(find.byKey(const Key('auth_home_screen')), findsNothing);
    },
  );

  testWidgets(
    'validates empty or short household name before creating',
    (tester) async {
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(households: const []);
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('household_create_button')));
      await tester.pumpAndSettle();

      expect(find.text('El nombre es requerido'), findsOneWidget);
      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('household_name_field')),
        'A',
      );
      await tester.tap(find.byKey(const Key('household_create_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('El nombre debe tener al menos 2 caracteres'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);
    },
  );

  testWidgets(
    'creates first household, persists active selection, and opens authenticated home',
    (tester) async {
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(households: const []);
      final store = InMemoryActiveHouseholdStore();
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(store),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('household_name_field')),
        'Casa Terán',
      );
      await tester.tap(find.byKey(const Key('household_create_button')));
      await tester.pumpAndSettle();

      expect(householdGateway.createCalls, 1);
      expect(await store.readActiveHouseholdId(), 'hh-1');
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(find.byKey(const Key('household_setup_screen')), findsNothing);
    },
  );

  testWidgets(
    'shows active household name and role on startup, restoring last selected household',
    (tester) async {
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
          UserHousehold(
            household: Household(
              id: 'hh-2',
              name: 'Depto Centro',
              inviteCode: 'CENTRO99',
              ownerId: 'user-2',
            ),
            role: HouseholdRole.admin,
          ),
        ],
      );
      final store = InMemoryActiveHouseholdStore('hh-2');
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(store),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(find.byKey(const Key('active_household_name')), findsOneWidget);
      expect(find.text('Depto Centro'), findsOneWidget);
      expect(find.byKey(const Key('active_household_role')), findsOneWidget);
      expect(find.text('Administrador'), findsOneWidget);
      expect(find.text('Casa Norte'), findsNothing);
    },
  );

  testWidgets(
    'switches active household from selector and persists new choice',
    (tester) async {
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
          UserHousehold(
            household: Household(
              id: 'hh-2',
              name: 'Depto Centro',
              inviteCode: 'CENTRO99',
              ownerId: 'user-2',
            ),
            role: HouseholdRole.admin,
          ),
        ],
      );
      final store = InMemoryActiveHouseholdStore('hh-1');
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(store),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Casa Norte'), findsOneWidget);
      expect(find.text('Propietario'), findsOneWidget);

      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('household_option_hh-2')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('active_household_name')), findsOneWidget);
      expect(find.text('Depto Centro'), findsOneWidget);
      expect(find.byKey(const Key('active_household_role')), findsOneWidget);
      expect(find.text('Administrador'), findsOneWidget);
      expect(await store.readActiveHouseholdId(), 'hh-2');
    },
  );

  testWidgets(
    'creates an additional household from selector and switches to it',
    (tester) async {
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
      final store = InMemoryActiveHouseholdStore('hh-1');
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(store),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Casa Norte'), findsOneWidget);

      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('create_additional_household_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('household_name_field')),
        'Quinta Sur',
      );
      await tester.tap(find.byKey(const Key('household_create_button')));
      await tester.pumpAndSettle();

      expect(householdGateway.createCalls, 1);
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(find.text('Quinta Sur'), findsOneWidget);
      expect(find.text('Propietario'), findsOneWidget);
      expect(await store.readActiveHouseholdId(), 'hh-2');
    },
  );
}
