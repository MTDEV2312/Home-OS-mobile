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
  Future<void> signOut() => _auth.signOut();

  static AuthUser? _mapUser(sb.User? user) {
    if (user == null) return null;
    return AuthUser(
      id: user.id,
      email: user.email ?? '',
      name: user.userMetadata?['name'] as String?,
    );
  }

  static String _mapErrorMessage(String message) {
    if (message.contains('Invalid login credentials')) {
      return 'Email o contraseña incorrectos.';
    }
    if (message.contains('Email not confirmed')) {
      return 'Confirmá tu correo antes de iniciar sesión.';
    }
    return message.isNotEmpty
        ? message
        : 'Error al iniciar sesión. Verificá tus credenciales.';
  }
}
