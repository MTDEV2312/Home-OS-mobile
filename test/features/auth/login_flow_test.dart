import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

class _SeededHouseholdGateway implements HouseholdGateway {
  @override
  Future<List<UserHousehold>> getUserHouseholds(String userId) async {
    return const [
      UserHousehold(
        household: Household(
          id: 'hh-1',
          name: 'Casa Test',
          inviteCode: 'TEST1234',
          ownerId: 'user-1',
        ),
        role: HouseholdRole.owner,
      ),
    ];
  }

  @override
  Future<UserHousehold> createHousehold({
    required String name,
    required String userId,
  }) async {
    return UserHousehold(
      household: Household(
        id: 'hh-1',
        name: name,
        inviteCode: 'TEST1234',
        ownerId: userId,
      ),
      role: HouseholdRole.owner,
    );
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

class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({AuthUser? initialUser, this.signInError, this.signedInUser})
      : _currentUser = initialUser;

  final AuthFailure? signInError;
  final AuthUser? signedInUser;
  AuthUser? _currentUser;
  int signInCalls = 0;
  int signOutCalls = 0;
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
    signInCalls += 1;
    if (signInError != null) {
      throw signInError!;
    }
    _currentUser = signedInUser ?? AuthUser(id: 'user-1', email: email);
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
    signOutCalls += 1;
    _currentUser = null;
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
  }
}

void main() {
  testWidgets('renders login screen when no active session exists', (
    tester,
  ) async {
    final fakeGateway = FakeAuthGateway();
    addTearDown(fakeGateway.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authGatewayProvider.overrideWithValue(fakeGateway),
          householdGatewayProvider.overrideWithValue(_SeededHouseholdGateway()),
        ],
        child: const HomeOsApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('HomeOS'), findsOneWidget);
    expect(find.text('Iniciar sesión'), findsWidgets);
    expect(find.byKey(const Key('login_email_field')), findsOneWidget);
    expect(find.byKey(const Key('login_password_field')), findsOneWidget);
    expect(find.byKey(const Key('login_submit_button')), findsOneWidget);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.system);
    expect(app.theme?.colorScheme.primary, const Color(0xFF9D9652));
    expect(app.darkTheme?.colorScheme.primary, const Color(0xFFB1A75D));
  });

  testWidgets(
    'shows validation errors for invalid email or empty password without calling auth',
    (tester) async {
      final fakeGateway = FakeAuthGateway();
      addTearDown(fakeGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(fakeGateway),
            householdGatewayProvider.overrideWithValue(
              _SeededHouseholdGateway(),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('El correo es requerido'), findsOneWidget);
      expect(find.text('La contraseña es requerida'), findsOneWidget);
      expect(fakeGateway.signInCalls, 0);

      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'correo-invalido',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Correo electrónico inválido'), findsOneWidget);
      expect(fakeGateway.signInCalls, 0);
    },
  );

  testWidgets('toggles password visibility on login screen', (tester) async {
    final fakeGateway = FakeAuthGateway();
    addTearDown(fakeGateway.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authGatewayProvider.overrideWithValue(fakeGateway),
          householdGatewayProvider.overrideWithValue(_SeededHouseholdGateway()),
        ],
        child: const HomeOsApp(),
      ),
    );
    await tester.pumpAndSettle();

    EditableText passwordEditable() => tester.widget<EditableText>(
          find.descendant(
            of: find.byKey(const Key('login_password_field')),
            matching: find.byType(EditableText),
          ),
        );

    expect(passwordEditable().obscureText, isTrue);

    await tester.tap(find.byKey(const Key('login_toggle_password_visibility')));
    await tester.pump();
    expect(passwordEditable().obscureText, isFalse);

    await tester.tap(find.byKey(const Key('login_toggle_password_visibility')));
    await tester.pump();
    expect(passwordEditable().obscureText, isTrue);
  });

  testWidgets(
    'shows error message and stays on login when credentials fail',
    (tester) async {
      final fakeGateway = FakeAuthGateway(
        signInError: const AuthFailure('Credenciales inválidas.'),
      );
      addTearDown(fakeGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(fakeGateway),
            householdGatewayProvider.overrideWithValue(
              _SeededHouseholdGateway(),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'usuario@test.invalid',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'clave123',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(fakeGateway.signInCalls, 1);
      expect(find.byKey(const Key('login_error_banner')), findsOneWidget);
      expect(find.text('Credenciales inválidas.'), findsOneWidget);
      expect(find.byKey(const Key('login_email_field')), findsOneWidget);
    },
  );

  testWidgets(
    'navigates to authenticated home showing user info on valid sign-in',
    (tester) async {
      final fakeGateway = FakeAuthGateway(
        signedInUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      addTearDown(fakeGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(fakeGateway),
            householdGatewayProvider.overrideWithValue(
              _SeededHouseholdGateway(),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'ana@test.invalid',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'clave123',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(find.text('Ana Terán'), findsOneWidget);
      expect(find.text('ana@test.invalid'), findsOneWidget);
      expect(find.byKey(const Key('login_email_field')), findsNothing);
    },
  );

  testWidgets(
    'opens directly on authenticated home with persisted session and returns to login on sign-out',
    (tester) async {
      final fakeGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      addTearDown(fakeGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(fakeGateway),
            householdGatewayProvider.overrideWithValue(
              _SeededHouseholdGateway(),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(find.text('Ana Terán'), findsOneWidget);
      expect(find.text('ana@test.invalid'), findsOneWidget);

      await tester.tap(find.byKey(const Key('logout_button')));
      await tester.pumpAndSettle();

      expect(fakeGateway.signOutCalls, 1);
      expect(find.byKey(const Key('login_email_field')), findsOneWidget);
      expect(find.byKey(const Key('auth_home_screen')), findsNothing);
    },
  );
}
