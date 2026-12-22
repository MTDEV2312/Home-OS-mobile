import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [AuthGateway].
class SupabaseAuthGateway implements AuthGateway {
  const SupabaseAuthGateway(this._auth);

  final sb.GoTrueClient _auth;

  @override
  AuthUser? get currentUser => _mapUser(_auth.currentUser);

  @override
  Stream<AuthUser?> get onAuthStateChange =>
      _auth.onAuthStateChange.map((data) => _mapUser(data.session?.user));

  @override
  Stream<void> get onPasswordRecovery => _auth.onAuthStateChange
      .where((data) => data.event == sb.AuthChangeEvent.passwordRecovery)
      .map((_) {});

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    try {
      await _auth.signInWithPassword(email: email, password: password);
    } on sb.AuthException catch (error) {
      throw AuthFailure(_mapErrorMessage(error.message));
    }
  }

  @override
  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final resolvedName =
        name.trim().isNotEmpty ? name.trim() : email.split('@').first;
    try {
      final response = await _auth.signUp(
        email: email,
        password: password,
        data: {'name': resolvedName},
      );
      return SignUpResult(requiresEmailVerification: response.session == null);
    } on sb.AuthException catch (error) {
      throw AuthFailure(
        _mapErrorMessage(error.message, fallback: 'No se pudo crear la cuenta.'),
      );
    }
  }

  @override
  Future<void> resendVerificationEmail({required String email}) async {
    try {
      await _auth.resend(type: sb.OtpType.signup, email: email);
    } on sb.AuthException catch (error) {
      throw AuthFailure(
        _mapErrorMessage(
          error.message,
          fallback: 'No se pudo reenviar el enlace de verificación.',
        ),
      );
    }
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    try {
      await _auth.resetPasswordForEmail(
        email,
        redirectTo: passwordRecoveryRedirectUrl,
      );
    } on sb.AuthException catch (error) {
      throw AuthFailure(
        _mapErrorMessage(
          error.message,
          fallback: 'No se pudo enviar el correo de recuperación.',
        ),
      );
    }
  }

  @override
  Future<void> completePasswordReset({required String newPassword}) async {
    try {
      await _auth.updateUser(sb.UserAttributes(password: newPassword));
    } on sb.AuthException catch (error) {
      throw AuthFailure(
        _mapErrorMessage(
          error.message,
          fallback:
              'No se pudo restablecer la contraseña. El enlace puede haber expirado.',
        ),
      );
    }
    try {
      await _auth.signOut(scope: sb.SignOutScope.global);
    } catch (_) {
      try {
        await _auth.signOut();
      } catch (_) {}
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  static AuthUser? _mapUser(sb.User? user) {
    if (user == null) return null;
    return AuthUser(
      id: user.id,
      email: user.email ?? '',
      name: user.userMetadata?['name'] as String?,
    );
  }

  static String _mapErrorMessage(
    String message, {
    String fallback = 'Error al iniciar sesión. Verificá tus credenciales.',
  }) {
    final lower = message.toLowerCase();
    if (message.contains('Invalid login credentials')) {
      return 'Email o contraseña incorrectos.';
    }
    if (message.contains('Email not confirmed')) {
      return 'Confirmá tu correo antes de iniciar sesión.';
    }
    if (lower.contains('user already registered') ||
        lower.contains('already exists')) {
      return 'Ya existe una cuenta registrada con ese correo.';
    }
    if (lower.contains('password should be at least')) {
      return 'La contraseña debe tener al menos 6 caracteres.';
    }
    if (lower.contains('rate limit') || lower.contains('too many requests')) {
      return 'Demasiados intentos. Espera unos minutos e intenta de nuevo.';
    }
    return message.isNotEmpty ? message : fallback;
  }
}
