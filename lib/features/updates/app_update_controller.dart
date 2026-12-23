import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/updates/app_update_gateway.dart';

const Object _unset = Object();

/// Outcome reported by a user-initiated update check from Settings.
enum ManualUpdateCheckStatus {
  updateAvailable,
  upToDate,
  offline,
  error,
  busy,
  unsupported,
}

/// Result returned by [AppUpdateController.checkForUpdatesManually].
class ManualUpdateCheckResult {
  const ManualUpdateCheckResult({required this.status, this.release});

  final ManualUpdateCheckStatus status;
  final AppReleaseInfo? release;
}

/// Immutable state for the in-app Android update alert banner.
class AppUpdateState {
  const AppUpdateState({
    this.availableRelease,
    this.isChecking = false,
    this.isDownloading = false,
    this.downloadProgress,
    this.errorMessage,
    this.needsInstallPermission = false,
    this.dismissedVersion,
    this.installedVersion,
  });

  final AppReleaseInfo? availableRelease;
  final bool isChecking;
  final bool isDownloading;
  final double? downloadProgress;
  final String? errorMessage;
  final bool needsInstallPermission;
  final String? dismissedVersion;
  final String? installedVersion;

  AppUpdateState copyWith({
    Object? availableRelease = _unset,
    bool? isChecking,
    bool? isDownloading,
    Object? downloadProgress = _unset,
    Object? errorMessage = _unset,
    bool? needsInstallPermission,
    Object? dismissedVersion = _unset,
    Object? installedVersion = _unset,
  }) {
    return AppUpdateState(
      availableRelease: identical(availableRelease, _unset)
          ? this.availableRelease
          : availableRelease as AppReleaseInfo?,
      isChecking: isChecking ?? this.isChecking,
      isDownloading: isDownloading ?? this.isDownloading,
      downloadProgress: identical(downloadProgress, _unset)
          ? this.downloadProgress
          : downloadProgress as double?,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      needsInstallPermission:
          needsInstallPermission ?? this.needsInstallPermission,
      dismissedVersion: identical(dismissedVersion, _unset)
          ? this.dismissedVersion
          : dismissedVersion as String?,
      installedVersion: identical(installedVersion, _unset)
          ? this.installedVersion
          : installedVersion as String?,
    );
  }
}

String? _normalizeInstalledVersion(String? raw) {
  final parsed = SemanticVersion.tryParse(raw);
  if (parsed != null) return parsed.normalized;
  final trimmed = raw?.trim();
  return (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
}

/// Checks GitHub Releases on Android, downloads/verifies APKs, and manages dismissal persistence.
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
    if (_disposed || state.isChecking || state.isDownloading) return;

    final gateway = ref.read(appUpdateGatewayProvider);
    if (!gateway.isAndroid) return;

    try {
      final installedRaw = await gateway.getInstalledVersion();
      if (_disposed) return;
      final normalizedInstalled = _normalizeInstalledVersion(installedRaw);
      final installed = SemanticVersion.tryParse(installedRaw);
      state = state.copyWith(installedVersion: normalizedInstalled);

      final online = await ref.read(connectivityMonitorProvider).isOnline();
      if (!online || _disposed) return;

      if (installed == null) {
        state = state.copyWith(isChecking: false, availableRelease: null);
        return;
      }

      state = state.copyWith(isChecking: true);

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

  /// Runs a user-initiated update check, bypassing any previously dismissed version.
  Future<ManualUpdateCheckResult> checkForUpdatesManually() async {
    final gateway = ref.read(appUpdateGatewayProvider);
    if (!gateway.isAndroid) {
      return const ManualUpdateCheckResult(
        status: ManualUpdateCheckStatus.unsupported,
      );
    }
    if (_disposed || state.isChecking || state.isDownloading) {
      return const ManualUpdateCheckResult(
        status: ManualUpdateCheckStatus.busy,
      );
    }

    try {
      final installedRaw = await gateway.getInstalledVersion();
      if (_disposed) {
        return const ManualUpdateCheckResult(
          status: ManualUpdateCheckStatus.error,
        );
      }
      final normalizedInstalled = _normalizeInstalledVersion(installedRaw);
      final installed = SemanticVersion.tryParse(installedRaw);
      state = state.copyWith(installedVersion: normalizedInstalled);

      final online = await ref.read(connectivityMonitorProvider).isOnline();
      if (_disposed) {
        return const ManualUpdateCheckResult(
          status: ManualUpdateCheckStatus.error,
        );
      }
      if (!online) {
        return const ManualUpdateCheckResult(
          status: ManualUpdateCheckStatus.offline,
        );
      }
      if (installed == null) {
        return const ManualUpdateCheckResult(
          status: ManualUpdateCheckStatus.error,
        );
      }

      state = state.copyWith(isChecking: true);
      final latest = await gateway.fetchLatestRelease();
      if (_disposed) {
        return const ManualUpdateCheckResult(
          status: ManualUpdateCheckStatus.error,
        );
      }
      state = state.copyWith(isChecking: false);

      if (latest == null) {
        return const ManualUpdateCheckResult(
          status: ManualUpdateCheckStatus.error,
        );
      }
      if (latest.version > installed) {
        return ManualUpdateCheckResult(
          status: ManualUpdateCheckStatus.updateAvailable,
          release: latest,
        );
      }
      return const ManualUpdateCheckResult(
        status: ManualUpdateCheckStatus.upToDate,
      );
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(isChecking: false);
      }
      return const ManualUpdateCheckResult(
        status: ManualUpdateCheckStatus.error,
      );
    }
  }

  /// Activates a manually discovered [release] in the update banner and starts installing it.
  Future<void> confirmAndStartUpdate(AppReleaseInfo release) async {
    if (_disposed || state.isDownloading) return;
    state = state.copyWith(
      availableRelease: release,
      errorMessage: null,
      needsInstallPermission: false,
    );
    await startUpdate();
  }

  /// Verifies permission, downloads & verifies the APK, and launches the Android installer.
  Future<void> startUpdate() async {
    final release = state.availableRelease;
    if (release == null || _disposed || state.isDownloading) return;

    final gateway = ref.read(appUpdateGatewayProvider);
    if (!gateway.isAndroid) return;

    try {
      final allowed = await gateway.canRequestPackageInstalls();
      if (_disposed) return;
      if (!allowed) {
        await gateway.openUnknownSourcesSettings();
        if (!_disposed) {
          state = state.copyWith(
            needsInstallPermission: true,
            errorMessage:
                'Habilitá "Instalar apps desconocidas" para HomeOS y volvé a presionar Actualizar.',
          );
        }
        return;
      }

      final online = await ref.read(connectivityMonitorProvider).isOnline();
      if (_disposed) return;
      if (!online) {
        state = state.copyWith(
          needsInstallPermission: false,
          errorMessage: 'Sin conexión a internet. Intentá nuevamente.',
        );
        return;
      }

      state = state.copyWith(
        isDownloading: true,
        downloadProgress: 0.0,
        needsInstallPermission: false,
        errorMessage: null,
      );

      final apkPath = await gateway.downloadAndVerifyApk(
        release: release,
        onProgress: (progress) {
          if (!_disposed) {
            state = state.copyWith(downloadProgress: progress);
          }
        },
      );
      if (_disposed) return;

      await gateway.installApk(apkPath);
      if (!_disposed) {
        state = state.copyWith(
          isDownloading: false,
          downloadProgress: null,
          errorMessage: null,
          needsInstallPermission: false,
        );
      }
    } on AppUpdateFailure catch (error) {
      if (!_disposed) {
        state = state.copyWith(
          isDownloading: false,
          downloadProgress: null,
          errorMessage: error.message,
        );
      }
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(
          isDownloading: false,
          downloadProgress: null,
          errorMessage: 'No se pudo completar la actualización.',
        );
      }
    }
  }

  /// Dismisses the currently shown update version and remembers it locally.
  Future<void> dismissUpdate() async {
    final release = state.availableRelease;
    if (release == null || state.isDownloading) return;

    final version = release.version.normalized;
    await ref.read(appUpdateStoreProvider).setDismissedVersion(version);
    if (!_disposed) {
      state = state.copyWith(
        availableRelease: null,
        isDownloading: false,
        downloadProgress: null,
        errorMessage: null,
        needsInstallPermission: false,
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
