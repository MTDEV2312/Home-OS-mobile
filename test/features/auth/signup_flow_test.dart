import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

class _EmptyHouseholdGateway implements HouseholdGateway {
  @override
  Future<List<UserHousehold>> getUserHouseholds(String userId) async {
    return const [];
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

class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({
    AuthUser? initialUser,
    this.requireEmailVerificationOnSignUp = true,
  }) : _currentUser = initialUser;

  final bool requireEmailVerificationOnSignUp;
  AuthFailure? signUpError;
  AuthFailure? resendError;
  AuthUser? _currentUser;
  int signInCalls = 0;
  final List<({String name, String email, String password})> signUpCalls = [];
  final List<String> resendVerificationEmails = [];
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
    _currentUser = AuthUser(id: 'user-1', email: email);
    _controller.add(_currentUser);
  }

  @override
  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    signUpCalls.add((name: name, email: email, password: password));
    if (signUpError != null) {
      throw signUpError!;
    }
    if (!requireEmailVerificationOnSignUp) {
      _currentUser = AuthUser(id: 'user-1', email: email, name: name);
      _controller.add(_currentUser);
    }
    return SignUpResult(
      requiresEmailVerification: requireEmailVerificationOnSignUp,
    );
  }

  @override
  Future<void> resendVerificationEmail({required String email}) async {
    resendVerificationEmails.add(email);
    if (resendError != null) {
      throw resendError!;
    }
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

void main() {
  testWidgets(
    'navigates from login to signup screen and validates name, email, password length, password match, visibility toggles, and terms acceptance without calling auth',
    (tester) async {
      final fakeGateway = FakeAuthGateway();
      addTearDown(fakeGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(fakeGateway),
            householdGatewayProvider.overrideWithValue(
              _EmptyHouseholdGateway(),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('login_go_to_signup_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('signup_screen')), findsOneWidget);
      expect(find.text('HomeOS'), findsOneWidget);

      EditableText editableFor(String fieldKey) => tester.widget<EditableText>(
            find.descendant(
              of: find.byKey(Key(fieldKey)),
              matching: find.byType(EditableText),
            ),
          );

      // Password visibility toggle
      expect(editableFor('signup_password_field').obscureText, isTrue);
      await tester.tap(
        find.byKey(const Key('signup_toggle_password_visibility')),
      );
      await tester.pump();
      expect(editableFor('signup_password_field').obscureText, isFalse);
      await tester.tap(
        find.byKey(const Key('signup_toggle_password_visibility')),
      );
      await tester.pump();
      expect(editableFor('signup_password_field').obscureText, isTrue);

      // Confirm password visibility toggle
      expect(editableFor('signup_confirm_password_field').obscureText, isTrue);
      await tester.tap(
        find.byKey(const Key('signup_toggle_confirm_password_visibility')),
      );
      await tester.pump();
      expect(editableFor('signup_confirm_password_field').obscureText, isFalse);
      await tester.tap(
        find.byKey(const Key('signup_toggle_confirm_password_visibility')),
      );
      await tester.pump();
      expect(editableFor('signup_confirm_password_field').obscureText, isTrue);

      // Submit empty form
      await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('El nombre es requerido'), findsOneWidget);
      expect(find.text('El correo es requerido'), findsOneWidget);
      expect(find.text('La contraseña es requerida'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('signup_terms_error'))).data,
        'Debes aceptar los términos y condiciones.',
      );

      // Invalid email, short password, mismatched confirmation
      await tester.enterText(
        find.byKey(const Key('signup_email_field')),
        'correo-invalido',
      );
      await tester.enterText(
        find.byKey(const Key('signup_password_field')),
        '12345',
      );
      await tester.enterText(
        find.byKey(const Key('signup_confirm_password_field')),
        '123456',
      );
      await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Correo electrónico inválido'), findsOneWidget);
      expect(
        find.text('La contraseña debe tener al menos 6 caracteres'),
        findsOneWidget,
      );
      expect(find.text('Las contraseñas no coinciden'), findsOneWidget);

      // Valid fields, unchecked terms
      await tester.enterText(
        find.byKey(const Key('signup_name_field')),
        'Ana Terán',
      );
      await tester.enterText(
        find.byKey(const Key('signup_email_field')),
        'ana@test.invalid',
      );
      await tester.enterText(
        find.byKey(const Key('signup_password_field')),
        'clave123',
      );
      await tester.enterText(
        find.byKey(const Key('signup_confirm_password_field')),
        'clave123',
      );
      await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('signup_terms_error'))).data,
        'Debes aceptar los términos y condiciones.',
      );
      expect(find.byKey(const Key('signup_screen')), findsOneWidget);
      expect(fakeGateway.signInCalls, 0);

      // Navigate back to login
      await tester.ensureVisible(
        find.byKey(const Key('signup_go_to_login_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_go_to_login_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login_email_field')), findsOneWidget);
      expect(find.byKey(const Key('signup_screen')), findsNothing);
    },
  );

  testWidgets(
    'registers account requiring email verification, shows check-email state, resends verification link, and returns to login',
    (tester) async {
      final fakeGateway = FakeAuthGateway(
        requireEmailVerificationOnSignUp: true,
      );
      addTearDown(fakeGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(fakeGateway),
            householdGatewayProvider.overrideWithValue(
              _EmptyHouseholdGateway(),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('login_go_to_signup_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('signup_name_field')),
        'Ana Terán',
      );
      await tester.enterText(
        find.byKey(const Key('signup_email_field')),
        'ana@test.invalid',
      );
      await tester.enterText(
        find.byKey(const Key('signup_password_field')),
        'clave123',
      );
      await tester.enterText(
        find.byKey(const Key('signup_confirm_password_field')),
        'clave123',
      );
      await tester.ensureVisible(
        find.byKey(const Key('signup_terms_checkbox')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_terms_checkbox')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();

      expect(fakeGateway.signUpCalls, [
        (name: 'Ana Terán', email: 'ana@test.invalid', password: 'clave123'),
      ]);
      expect(
        find.byKey(const Key('signup_verification_sent_view')),
        findsOneWidget,
      );
      expect(find.text('Revisa tu correo'), findsOneWidget);
      expect(find.textContaining('ana@test.invalid'), findsOneWidget);
      expect(find.byKey(const Key('signup_name_field')), findsNothing);

      await tester.ensureVisible(
        find.byKey(const Key('signup_resend_verification_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('signup_resend_verification_button')),
      );
      await tester.pumpAndSettle();

      expect(fakeGateway.resendVerificationEmails, ['ana@test.invalid']);
      expect(find.text('Enlace reenviado. Revisa tu casilla.'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('signup_back_to_login_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_back_to_login_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login_email_field')), findsOneWidget);
      expect(find.byKey(const Key('signup_screen')), findsNothing);
    },
  );

  testWidgets(
    'registers account with immediate session and redirects straight to household setup',
    (tester) async {
      final fakeGateway = FakeAuthGateway(
        requireEmailVerificationOnSignUp: false,
      );
      addTearDown(fakeGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(fakeGateway),
            householdGatewayProvider.overrideWithValue(
              _EmptyHouseholdGateway(),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('login_go_to_signup_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('signup_name_field')),
        'Ana Terán',
      );
      await tester.enterText(
        find.byKey(const Key('signup_email_field')),
        'ana@test.invalid',
      );
      await tester.enterText(
        find.byKey(const Key('signup_password_field')),
        'clave123',
      );
      await tester.enterText(
        find.byKey(const Key('signup_confirm_password_field')),
        'clave123',
      );
      await tester.ensureVisible(
        find.byKey(const Key('signup_terms_checkbox')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_terms_checkbox')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();

      expect(fakeGateway.signUpCalls, [
        (name: 'Ana Terán', email: 'ana@test.invalid', password: 'clave123'),
      ]);
      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);
      expect(find.byKey(const Key('signup_screen')), findsNothing);
      expect(
        find.byKey(const Key('signup_verification_sent_view')),
        findsNothing,
      );
      expect(find.text('Cuenta creada con éxito.'), findsOneWidget);
    },
  );

  testWidgets(
    'shows Spanish error banner on server error or offline state during signup and resend while preserving form input',
    (tester) async {
      final connectivity = FakeConnectivityMonitor(online: false);
      final fakeGateway = FakeAuthGateway(
        requireEmailVerificationOnSignUp: true,
      );
      addTearDown(connectivity.dispose);
      addTearDown(fakeGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(fakeGateway),
            householdGatewayProvider.overrideWithValue(
              _EmptyHouseholdGateway(),
            ),
            connectivityMonitorProvider.overrideWithValue(connectivity),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('login_go_to_signup_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('signup_name_field')),
        'Ana Terán',
      );
      await tester.enterText(
        find.byKey(const Key('signup_email_field')),
        'ana@test.invalid',
      );
      await tester.enterText(
        find.byKey(const Key('signup_password_field')),
        'clave123',
      );
      await tester.enterText(
        find.byKey(const Key('signup_confirm_password_field')),
        'clave123',
      );
      await tester.ensureVisible(
        find.byKey(const Key('signup_terms_checkbox')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_terms_checkbox')));
      await tester.pumpAndSettle();

      // Offline signup guard
      await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('signup_error_banner')), findsOneWidget);
      expect(
        find.text('Se requiere conexión a internet para crear una cuenta.'),
        findsOneWidget,
      );
      expect(fakeGateway.signUpCalls, isEmpty);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('signup_name_field')))
            .controller
            ?.text,
        'Ana Terán',
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('signup_email_field')))
            .controller
            ?.text,
        'ana@test.invalid',
      );

      // Server error on signup
      connectivity.setOnline(true);
      fakeGateway.signUpError = const AuthFailure(
        'Ya existe una cuenta registrada con ese correo.',
      );
      await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('signup_error_banner')), findsOneWidget);
      expect(
        find.text('Ya existe una cuenta registrada con ese correo.'),
        findsOneWidget,
      );
      expect(fakeGateway.signUpCalls, hasLength(1));
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('signup_name_field')))
            .controller
            ?.text,
        'Ana Terán',
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('signup_email_field')))
            .controller
            ?.text,
        'ana@test.invalid',
      );

      // Retry signup succeeds
      fakeGateway.signUpError = null;
      await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signup_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('signup_verification_sent_view')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('signup_error_banner')), findsNothing);

      // Offline resend guard
      connectivity.setOnline(false);
      await tester.ensureVisible(
        find.byKey(const Key('signup_resend_verification_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('signup_resend_verification_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('signup_error_banner')), findsOneWidget);
      expect(
        find.text('Se requiere conexión a internet para reenviar el enlace.'),
        findsOneWidget,
      );
      expect(fakeGateway.resendVerificationEmails, isEmpty);

      // Server error on resend
      connectivity.setOnline(true);
      fakeGateway.resendError = const AuthFailure(
        'Demasiados intentos. Espera unos minutos e intenta de nuevo.',
      );
      await tester.ensureVisible(
        find.byKey(const Key('signup_resend_verification_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('signup_resend_verification_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('signup_error_banner')), findsOneWidget);
      expect(
        find.text(
          'Demasiados intentos. Espera unos minutos e intenta de nuevo.',
        ),
        findsOneWidget,
      );
      expect(fakeGateway.resendVerificationEmails, ['ana@test.invalid']);
    },
  );
}
