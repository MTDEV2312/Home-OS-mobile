import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/updates/app_update_gateway.dart';

const Object _unset = Object();

/// Immutable state for the in-app Android update alert banner.
class AppUpdateState {
  const AppUpdateState({
    this.availableRelease,
    this.isChecking = false,
    this.dismissedVersion,
  });

  final AppReleaseInfo? availableRelease;
  final bool isChecking;
  final String? dismissedVersion;

  AppUpdateState copyWith({
    Object? availableRelease = _unset,
    bool? isChecking,
    Object? dismissedVersion = _unset,
  }) {
    return AppUpdateState(
      availableRelease: identical(availableRelease, _unset)
          ? this.availableRelease
          : availableRelease as AppReleaseInfo?,
      isChecking: isChecking ?? this.isChecking,
      dismissedVersion: identical(dismissedVersion, _unset)
          ? this.dismissedVersion
          : dismissedVersion as String?,
    );
  }
}

/// Checks GitHub Releases on Android and manages dismissal persistence.
class AppUpdateController extends Notifier<AppUpdateState> {
  bool _disposed = false;

  @override
  AppUpdateState build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);

    final store = ref.watch(appUpdateStoreProvider);
    final gateway = ref.watch(appUpdateGatewayProvider);
    final dismissed = store.getDismissedVersion();

    if (gateway.isAndroid) {
      Future.microtask(checkForUpdates);
    }

    return AppUpdateState(dismissedVersion: dismissed);
  }

  /// Checks whether a newer published APK release is available on Android.
  Future<void> checkForUpdates() async {
    if (_disposed || state.isChecking) return;

    final gateway = ref.read(appUpdateGatewayProvider);
    if (!gateway.isAndroid) return;

    try {
      final online = await ref.read(connectivityMonitorProvider).isOnline();
      if (!online || _disposed) return;

      state = state.copyWith(isChecking: true);

      final installedRaw = await gateway.getInstalledVersion();
      final installed = SemanticVersion.tryParse(installedRaw);
      if (installed == null || _disposed) {
        if (!_disposed) {
          state = state.copyWith(isChecking: false, availableRelease: null);
        }
        return;
      }

      final latest = await gateway.fetchLatestRelease();
      if (_disposed) return;

      final dismissed = SemanticVersion.tryParse(state.dismissedVersion);
      final shouldNotify =
          latest != null &&
          latest.version > installed &&
          (dismissed == null || latest.version > dismissed);

      state = state.copyWith(
        isChecking: false,
        availableRelease: shouldNotify ? latest : null,
      );
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(isChecking: false);
      }
    }
  }

  /// Dismisses the currently shown update version and remembers it locally.
  Future<void> dismissUpdate() async {
    final release = state.availableRelease;
    if (release == null) return;

    final version = release.version.normalized;
    await ref.read(appUpdateStoreProvider).setDismissedVersion(version);
    if (!_disposed) {
      state = state.copyWith(
        availableRelease: null,
        dismissedVersion: version,
      );
    }
  }
}

/// Provides the [AppUpdateController] state and actions.
final appUpdateControllerProvider =
    NotifierProvider<AppUpdateController, AppUpdateState>(
      AppUpdateController.new,
    );
