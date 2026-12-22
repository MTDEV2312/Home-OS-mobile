import 'dart:async';

import 'package:home_os_mobile/features/auth/auth_gateway.dart';

/// Shared configurable [AuthGateway] fake for widget flow tests.
class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({
    AuthUser? initialUser,
    this.signInError,
    this.signedInUser,
    this.requireEmailVerificationOnSignUp = true,
  }) : _currentUser = initialUser;

  final AuthFailure? signInError;
  final AuthUser? signedInUser;
  final bool requireEmailVerificationOnSignUp;
  AuthFailure? signUpError;
  AuthFailure? resendError;
  AuthFailure? resetEmailError;
  AuthFailure? completePasswordResetError;
  AuthUser? _currentUser;
  int signInCalls = 0;
  int signOutCalls = 0;
  final List<({String name, String email, String password})> signUpCalls = [];
  final List<String> resendVerificationEmails = [];
  final List<String> sendPasswordResetEmails = [];
  final List<String> completedPasswordResets = [];
  final _controller = StreamController<AuthUser?>.broadcast();
  final _passwordRecoveryController = StreamController<void>.broadcast();

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Stream<AuthUser?> get onAuthStateChange => _controller.stream;

  @override
  Stream<void> get onPasswordRecovery => _passwordRecoveryController.stream;

  void triggerPasswordRecovery({AuthUser? user}) {
    _currentUser =
        user ?? const AuthUser(id: 'user-1', email: 'ana@test.invalid');
    _controller.add(_currentUser);
    _passwordRecoveryController.add(null);
  }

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
  Future<void> sendPasswordResetEmail({required String email}) async {
    sendPasswordResetEmails.add(email);
    if (resetEmailError != null) {
      throw resetEmailError!;
    }
  }

  @override
  Future<void> completePasswordReset({required String newPassword}) async {
    completedPasswordResets.add(newPassword);
    if (completePasswordResetError != null) {
      throw completePasswordResetError!;
    }
    await signOut();
  }

  @override
  Future<void> signOut() async {
    signOutCalls += 1;
    _currentUser = null;
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
    _passwordRecoveryController.close();
  }
}
