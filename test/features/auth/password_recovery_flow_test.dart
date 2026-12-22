import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';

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

void main() {
  testWidgets(
    'navigates from login to forgot password, validates email and offline/server errors, sends reset link, and allows trying another email or returning to login',
    (tester) async {
      final connectivity = FakeConnectivityMonitor(online: true);
      final fakeGateway = FakeAuthGateway();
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

      await tester.tap(find.byKey(const Key('login_forgot_password_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('forgot_password_screen')), findsOneWidget);
      expect(find.text('¿Olvidaste tu contraseña?'), findsOneWidget);

      // Empty email validation
      await tester.tap(find.byKey(const Key('forgot_password_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('El correo es requerido'), findsOneWidget);
      expect(fakeGateway.sendPasswordResetEmails, isEmpty);

      // Invalid email validation
      await tester.enterText(
        find.byKey(const Key('forgot_password_email_field')),
        'correo-invalido',
      );
      await tester.tap(find.byKey(const Key('forgot_password_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Correo electrónico inválido'), findsOneWidget);
      expect(fakeGateway.sendPasswordResetEmails, isEmpty);

      // Offline guard
      await tester.enterText(
        find.byKey(const Key('forgot_password_email_field')),
        'ana@test.invalid',
      );
      connectivity.setOnline(false);
      await tester.tap(find.byKey(const Key('forgot_password_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('forgot_password_error_banner')),
        findsOneWidget,
      );
      expect(
        find.text(
          'Se requiere conexión a internet para recuperar tu contraseña.',
        ),
        findsOneWidget,
      );
      expect(fakeGateway.sendPasswordResetEmails, isEmpty);

      // Server error preserves input
      connectivity.setOnline(true);
      fakeGateway.resetEmailError = const AuthFailure(
        'Demasiados intentos. Espera unos minutos e intenta de nuevo.',
      );
      await tester.tap(find.byKey(const Key('forgot_password_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('forgot_password_error_banner')),
        findsOneWidget,
      );
      expect(
        find.text(
          'Demasiados intentos. Espera unos minutos e intenta de nuevo.',
        ),
        findsOneWidget,
      );
      expect(fakeGateway.sendPasswordResetEmails, ['ana@test.invalid']);
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('forgot_password_email_field')),
            )
            .controller
            ?.text,
        'ana@test.invalid',
      );

      // Success shows check-email state
      fakeGateway.resetEmailError = null;
      await tester.tap(find.byKey(const Key('forgot_password_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('forgot_password_sent_view')),
        findsOneWidget,
      );
      expect(find.text('Revisa tu correo'), findsOneWidget);
      expect(find.textContaining('ana@test.invalid'), findsOneWidget);
      expect(
        find.text('Enlace de recuperación enviado a tu casilla.'),
        findsOneWidget,
      );
      expect(fakeGateway.sendPasswordResetEmails, [
        'ana@test.invalid',
        'ana@test.invalid',
      ]);

      // Try another email returns to form
      await tester.tap(
        find.byKey(const Key('forgot_password_try_another_email_button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('forgot_password_email_field')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('forgot_password_sent_view')), findsNothing);

      // Back to login
      await tester.tap(
        find.byKey(const Key('forgot_password_back_to_login_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login_email_field')), findsOneWidget);
      expect(find.byKey(const Key('forgot_password_screen')), findsNothing);
    },
  );

  testWidgets(
    'redirects to reset password screen on password recovery event, validates min 8 chars, match, and visibility toggles, updates password, signs out, and returns to login',
    (tester) async {
      final connectivity = FakeConnectivityMonitor(online: true);
      final fakeGateway = FakeAuthGateway();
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

      expect(find.byKey(const Key('login_email_field')), findsOneWidget);

      fakeGateway.triggerPasswordRecovery();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reset_password_screen')), findsOneWidget);
      expect(find.text('Nueva contraseña'), findsWidgets);

      EditableText editableFor(String fieldKey) => tester.widget<EditableText>(
            find.descendant(
              of: find.byKey(Key(fieldKey)),
              matching: find.byType(EditableText),
            ),
          );

      // Visibility toggles
      expect(editableFor('reset_password_field').obscureText, isTrue);
      await tester.tap(
        find.byKey(const Key('reset_toggle_password_visibility')),
      );
      await tester.pump();
      expect(editableFor('reset_password_field').obscureText, isFalse);
      await tester.tap(
        find.byKey(const Key('reset_toggle_password_visibility')),
      );
      await tester.pump();
      expect(editableFor('reset_password_field').obscureText, isTrue);

      expect(editableFor('reset_confirm_password_field').obscureText, isTrue);
      await tester.tap(
        find.byKey(const Key('reset_toggle_confirm_password_visibility')),
      );
      await tester.pump();
      expect(editableFor('reset_confirm_password_field').obscureText, isFalse);
      await tester.tap(
        find.byKey(const Key('reset_toggle_confirm_password_visibility')),
      );
      await tester.pump();
      expect(editableFor('reset_confirm_password_field').obscureText, isTrue);

      // Empty submit
      await tester.ensureVisible(
        find.byKey(const Key('reset_password_submit_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reset_password_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Ingresa una nueva contraseña.'), findsOneWidget);
      expect(fakeGateway.completedPasswordResets, isEmpty);

      // Short password (7 chars)
      await tester.enterText(
        find.byKey(const Key('reset_password_field')),
        '1234567',
      );
      await tester.enterText(
        find.byKey(const Key('reset_confirm_password_field')),
        '1234567',
      );
      await tester.tap(find.byKey(const Key('reset_password_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('La contraseña debe tener al menos 8 caracteres.'),
        findsOneWidget,
      );
      expect(fakeGateway.completedPasswordResets, isEmpty);

      // Mismatch confirmation
      await tester.enterText(
        find.byKey(const Key('reset_password_field')),
        'nuevaClave8',
      );
      await tester.enterText(
        find.byKey(const Key('reset_confirm_password_field')),
        'otraClave8',
      );
      await tester.tap(find.byKey(const Key('reset_password_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
      expect(fakeGateway.completedPasswordResets, isEmpty);

      // Valid reset updates password and signs out
      await tester.enterText(
        find.byKey(const Key('reset_confirm_password_field')),
        'nuevaClave8',
      );
      await tester.tap(find.byKey(const Key('reset_password_submit_button')));
      await tester.pumpAndSettle();

      expect(fakeGateway.completedPasswordResets, ['nuevaClave8']);
      expect(fakeGateway.signOutCalls, 1);
      expect(fakeGateway.currentUser, isNull);
      expect(
        find.byKey(const Key('reset_password_success_view')),
        findsOneWidget,
      );
      expect(find.text('Contraseña actualizada'), findsOneWidget);
      expect(find.text('Contraseña restablecida con éxito.'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('reset_password_go_to_login_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login_email_field')), findsOneWidget);
      expect(find.byKey(const Key('reset_password_screen')), findsNothing);
    },
  );

  testWidgets(
    'shows invalid-or-expired state without active recovery session and shows Spanish error banner on offline or server failure during password reset',
    (tester) async {
      final connectivity = FakeConnectivityMonitor(online: true);
      final fakeGateway = FakeAuthGateway();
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

      // Navigate directly without an active recovery event
      ProviderScope.containerOf(
        tester.element(find.byType(HomeOsApp)),
      ).read(appRouterProvider).go('/reset-password');
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('reset_password_invalid_view')),
        findsOneWidget,
      );
      expect(find.text('Enlace inválido o expirado'), findsOneWidget);
      expect(find.byKey(const Key('reset_password_field')), findsNothing);

      // Request new link goes to forgot password screen
      await tester.tap(
        find.byKey(const Key('reset_password_request_new_link_button')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('forgot_password_screen')), findsOneWidget);

      // Trigger valid recovery link
      fakeGateway.triggerPasswordRecovery();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reset_password_field')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('reset_password_field')),
        'nuevaClave8',
      );
      await tester.enterText(
        find.byKey(const Key('reset_confirm_password_field')),
        'nuevaClave8',
      );

      // Offline guard
      connectivity.setOnline(false);
      await tester.tap(find.byKey(const Key('reset_password_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('reset_password_error_banner')),
        findsOneWidget,
      );
      expect(
        find.text(
          'Se requiere conexión a internet para restablecer tu contraseña.',
        ),
        findsOneWidget,
      );
      expect(fakeGateway.completedPasswordResets, isEmpty);
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('reset_password_field')),
            )
            .controller
            ?.text,
        'nuevaClave8',
      );

      // Server error preserves form
      connectivity.setOnline(true);
      fakeGateway.completePasswordResetError = const AuthFailure(
        'El enlace de recuperación expiró. Solicita uno nuevo.',
      );
      await tester.tap(find.byKey(const Key('reset_password_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('reset_password_error_banner')),
        findsOneWidget,
      );
      expect(
        find.text('El enlace de recuperación expiró. Solicita uno nuevo.'),
        findsOneWidget,
      );
      expect(fakeGateway.completedPasswordResets, ['nuevaClave8']);
      expect(find.byKey(const Key('reset_password_success_view')), findsNothing);

      // Retry succeeds
      fakeGateway.completePasswordResetError = null;
      await tester.tap(find.byKey(const Key('reset_password_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('reset_password_success_view')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('reset_password_error_banner')), findsNothing);
    },
  );
}
