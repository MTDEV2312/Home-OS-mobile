import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/notifications/local_reminder_coordinator.dart';
import 'package:home_os_mobile/features/notifications/remote_push_gateway.dart';

/// Registers and refreshes the signed-in user's device push token when permitted.
class RemotePushCoordinator extends Notifier<void> {
  bool _disposed = false;
  int _activationToken = 0;
  StreamSubscription<String>? _refreshSub;
  String? _lastUserId;
  String? _lastToken;
  bool _cleanedUpCurrentSession = false;

  @override
  void build() {
    final user = ref.watch(currentAuthUserProvider);
    final pushGateway = ref.watch(remotePushGatewayProvider);
    final tokenGateway = ref.watch(deviceTokenGatewayProvider);

    _disposed = false;
    final token = ++_activationToken;

    ref.onDispose(() {
      _disposed = true;
      _refreshSub?.cancel();
      _refreshSub = null;
    });

    if (user == null) {
      final hadActiveSession = _lastUserId != null;
      _lastUserId = null;
      _lastToken = null;
      if (hadActiveSession && !_cleanedUpCurrentSession) {
        _cleanedUpCurrentSession = true;
        unawaited(pushGateway.deleteToken().catchError((_) {}));
      }
      return;
    }

    _cleanedUpCurrentSession = false;
    final userId = user.id;
    Future.microtask(
      () => _start(
        activationToken: token,
        userId: userId,
        pushGateway: pushGateway,
        tokenGateway: tokenGateway,
      ),
    );
  }

  /// Unregisters the current device push token from the backend and resets the local FCM token.
  Future<void> unregisterCurrentDevice({String? userId}) async {
    _activationToken += 1;
    _refreshSub?.cancel();
    _refreshSub = null;
    _cleanedUpCurrentSession = true;

    final pushGateway = ref.read(remotePushGatewayProvider);
    final tokenGateway = ref.read(deviceTokenGatewayProvider);
    final targetUserId =
        userId ?? _lastUserId ?? ref.read(currentAuthUserProvider)?.id;
    final rawToken = _lastToken ?? await _safeGetToken(pushGateway);

    _lastUserId = null;
    _lastToken = null;

    final trimmedToken = rawToken?.trim();
    if (targetUserId != null &&
        targetUserId.isNotEmpty &&
        trimmedToken != null &&
        trimmedToken.isNotEmpty) {
      try {
        await tokenGateway.deleteToken(
          userId: targetUserId,
          token: trimmedToken,
        );
      } catch (_) {
        // Offline or transient errors must not block sign-out.
      }
    }

    try {
      await pushGateway.deleteToken();
    } catch (_) {
      // Local token reset errors must not block sign-out.
    }
  }

  Future<String?> _safeGetToken(RemotePushGateway pushGateway) async {
    try {
      return await pushGateway.getToken();
    } catch (_) {
      return null;
    }
  }

  Future<void> _start({
    required int activationToken,
    required String userId,
    required RemotePushGateway pushGateway,
    required DeviceTokenGateway tokenGateway,
  }) async {
    bool permitted;
    try {
      permitted = await pushGateway.initialize();
    } catch (_) {
      return;
    }
    if (_disposed || activationToken != _activationToken || !permitted) return;

    _refreshSub = pushGateway.onTokenRefresh.listen((refreshed) {
      if (_disposed || activationToken != _activationToken) return;
      unawaited(
        _registerIfChanged(
          activationToken: activationToken,
          userId: userId,
          token: refreshed,
          platform: pushGateway.platform,
          tokenGateway: tokenGateway,
        ),
      );
    });

    try {
      final initialToken = await pushGateway.getToken();
      if (_disposed || activationToken != _activationToken) return;
      if (initialToken != null && initialToken.isNotEmpty) {
        await _registerIfChanged(
          activationToken: activationToken,
          userId: userId,
          token: initialToken,
          platform: pushGateway.platform,
          tokenGateway: tokenGateway,
        );
      }
    } catch (_) {
      // Token retrieval failures must not break app startup.
    }
  }

  Future<void> _registerIfChanged({
    required int activationToken,
    required String userId,
    required String token,
    required String platform,
    required DeviceTokenGateway tokenGateway,
  }) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) return;
    if (_lastUserId == userId && _lastToken == trimmed) return;

    try {
      await tokenGateway.upsertToken(
        userId: userId,
        token: trimmed,
        platform: platform,
      );
      if (_disposed || activationToken != _activationToken) return;
      _lastUserId = userId;
      _lastToken = trimmed;
    } catch (_) {
      // Backend errors will retry on next refresh or restart.
    }
  }
}

/// Provides the lifecycle-scoped remote push registration coordinator.
final remotePushCoordinatorProvider =
    NotifierProvider<RemotePushCoordinator, void>(RemotePushCoordinator.new);

/// Runs best-effort push token and scheduled reminder cleanup before signing out.
final signOutActionProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    final userId =
        ref.read(currentAuthUserProvider)?.id ??
        ref.read(authGatewayProvider).currentUser?.id;
    try {
      await ref
          .read(remotePushCoordinatorProvider.notifier)
          .unregisterCurrentDevice(userId: userId);
    } catch (_) {}
    if (userId != null) {
      try {
        await ref
            .read(localReminderCoordinatorProvider.notifier)
            .cancelAllScheduledForUser(userId);
      } catch (_) {}
    }
    await ref.read(authGatewayProvider).signOut();
  };
});
