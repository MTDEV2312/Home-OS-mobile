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

/// Result of an account registration request.
class SignUpResult {
  const SignUpResult({required this.requiresEmailVerification});

  final bool requiresEmailVerification;
}

/// Deep link redirect URI used for password recovery emails on mobile.
const passwordRecoveryRedirectUrl = 'io.homeos.mobile://reset-password';

/// Authentication contract decoupling UI and routing from Supabase SDK details.
abstract class AuthGateway {
  AuthUser? get currentUser;
  Stream<AuthUser?> get onAuthStateChange;
  Stream<void> get onPasswordRecovery;
  Future<void> signIn({required String email, required String password});
  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
  });
  Future<void> resendVerificationEmail({required String email});
  Future<void> sendPasswordResetEmail({required String email});
  Future<void> completePasswordReset({required String newPassword});
  Future<void> signOut();
}

/// Provides the active [AuthGateway] implementation.
final authGatewayProvider = Provider<AuthGateway>(
  (ref) => throw UnimplementedError('authGatewayProvider must be overridden'),
);

/// Tracks whether a password recovery deep-link flow is currently active.
class PasswordRecoveryController extends Notifier<bool> {
  @override
  bool build() {
    final subscription = ref
        .watch(authGatewayProvider)
        .onPasswordRecovery
        .listen((_) => state = true);
    ref.onDispose(subscription.cancel);
    return false;
  }

  void clear() => state = false;
}

/// Provides reactive password recovery flow state for routing and reset UI.
final passwordRecoveryActiveProvider =
    NotifierProvider<PasswordRecoveryController, bool>(
      PasswordRecoveryController.new,
    );
