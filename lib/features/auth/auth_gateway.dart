import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Authentication error with a user-facing message.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;
}

/// Minimal authenticated user model for session display.
class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    this.name,
  });

  final String id;
  final String email;
  final String? name;
}

/// Authentication contract decoupling UI and routing from Supabase SDK details.
abstract class AuthGateway {
  AuthUser? get currentUser;
  Stream<AuthUser?> get onAuthStateChange;
  Future<void> signIn({required String email, required String password});
  Future<void> signOut();
}

/// Provides the active [AuthGateway] implementation.
final authGatewayProvider = Provider<AuthGateway>(
  (ref) => throw UnimplementedError('authGatewayProvider must be overridden'),
);
