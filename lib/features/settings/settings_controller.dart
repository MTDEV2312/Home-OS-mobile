import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/members/members_controller.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';

/// Holds and persists the active application theme preference.
class ThemeModeController extends Notifier<AppThemePreference> {
  bool _disposed = false;
  bool _userSelected = false;

  @override
  AppThemePreference build() {
    _disposed = false;
    _userSelected = false;
    ref.onDispose(() => _disposed = true);
    Future.microtask(_load);
    return AppThemePreference.system;
  }

  Future<void> _load() async {
    final saved = await ref
        .read(settingsPreferencesStoreProvider)
        .readThemePreference();
    if (_disposed || _userSelected) return;
    state = saved;
  }

  /// Updates the active theme immediately and saves it locally.
  Future<void> setTheme(AppThemePreference preference) async {
    _userSelected = true;
    state = preference;
    await ref
        .read(settingsPreferencesStoreProvider)
        .saveThemePreference(preference);
  }
}

final themePreferenceProvider =
    NotifierProvider<ThemeModeController, AppThemePreference>(
      ThemeModeController.new,
    );

/// State of user notification preferences and connectivity status.
class SettingsState {
  const SettingsState({
    this.notifications = const NotificationPreferences(),
    this.displayName = '',
    this.email = '',
    this.avatarUrl,
    this.avatarKey,
    this.avatarPreviewBytes,
    this.avatarCleared = false,
    this.isLoading = false,
    this.isOffline = false,
  });

  final NotificationPreferences notifications;
  final String displayName;
  final String email;
  final String? avatarUrl;
  final String? avatarKey;
  final Uint8List? avatarPreviewBytes;
  final bool avatarCleared;
  final bool isLoading;
  final bool isOffline;

  SettingsState copyWith({
    NotificationPreferences? notifications,
    String? displayName,
    String? email,
    String? avatarUrl,
    String? avatarKey,
    Uint8List? avatarPreviewBytes,
    bool clearAvatar = false,
    bool? isLoading,
    bool? isOffline,
  }) {
    return SettingsState(
      notifications: notifications ?? this.notifications,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
      avatarKey: clearAvatar ? null : (avatarKey ?? this.avatarKey),
      avatarPreviewBytes: clearAvatar
          ? null
          : (avatarPreviewBytes ?? this.avatarPreviewBytes),
      avatarCleared: clearAvatar
          ? true
          : ((avatarUrl != null || avatarPreviewBytes != null)
                ? false
                : avatarCleared),
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
    );
  }
}

/// Manages local and cloud-synced user notification preferences and profile.
class SettingsController extends Notifier<SettingsState> {
  bool _disposed = false;
  bool _userMutatedNotifs = false;

  @override
  SettingsState build() {
    final user = ref.watch(currentAuthUserProvider);
    final avatar = ref.read(settingsGatewayProvider).readCurrentAvatar();
    _disposed = false;
    _userMutatedNotifs = false;
    ref.onDispose(() => _disposed = true);

    Future.microtask(() => _load(user?.id ?? 'guest'));
    return SettingsState(
      displayName: user?.name ?? '',
      email: user?.email ?? '',
      avatarUrl: avatar.avatarUrl,
      avatarKey: avatar.avatarKey,
      isLoading: true,
    );
  }

  Future<void> _load(String userId) async {
    final store = ref.read(settingsPreferencesStoreProvider);
    final local = await store.readNotificationPreferences(userId);
    if (_disposed || _userMutatedNotifs) return;

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (_disposed || _userMutatedNotifs) return;

    NotificationPreferences? cloud;
    if (online) {
      try {
        cloud = await ref
            .read(settingsGatewayProvider)
            .readCloudNotificationPreferences();
      } catch (_) {
        cloud = null;
      }
      if (_disposed || _userMutatedNotifs) return;
    }

    final merged = cloud ?? local ?? const NotificationPreferences();
    if (cloud != null) {
      await store.saveNotificationPreferences(userId, merged);
      if (_disposed || _userMutatedNotifs) return;
    }

    state = state.copyWith(
      notifications: merged,
      isLoading: false,
      isOffline: !online,
    );
  }

  /// Updates a notification toggle locally and syncs to backend when online.
  Future<void> toggleNotification({
    bool? tasks,
    bool? expenses,
    bool? maintenance,
    bool? shopping,
  }) async {
    _userMutatedNotifs = true;
    final updated = state.notifications.copyWith(
      tasks: tasks,
      expenses: expenses,
      maintenance: maintenance,
      shopping: shopping,
    );
    state = state.copyWith(notifications: updated, isLoading: false);

    final userId = ref.read(currentAuthUserProvider)?.id ?? 'guest';
    await ref
        .read(settingsPreferencesStoreProvider)
        .saveNotificationPreferences(userId, updated);

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (_disposed) return;
    state = state.copyWith(isOffline: !online);

    if (online) {
      try {
        await ref
            .read(settingsGatewayProvider)
            .saveCloudNotificationPreferences(updated);
      } catch (_) {
        // Keep local preference saved even if cloud sync fails transiently.
      }
    }
  }

  /// Validates and updates the authenticated user's display name online.
  Future<void> updateDisplayName(String rawName) async {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) {
      throw const SettingsFailure('El nombre es obligatorio.');
    }

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      state = state.copyWith(isOffline: true);
      throw const SettingsFailure(
        'Se requiere conexión a internet para actualizar tu perfil.',
      );
    }

    await ref.read(settingsGatewayProvider).updateDisplayName(trimmed);
    if (_disposed) return;
    state = state.copyWith(displayName: trimmed, isOffline: false);
  }

  /// Validates inputs and connectivity, then updates the user's password.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    if (currentPassword.isEmpty) {
      throw const SettingsFailure('Ingresa tu contraseña actual.');
    }
    if (newPassword.length < 6) {
      throw const SettingsFailure(
        'La nueva contraseña debe tener al menos 6 caracteres.',
      );
    }
    if (newPassword != confirmPassword) {
      throw const SettingsFailure('Las contraseñas no coinciden.');
    }

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      state = state.copyWith(isOffline: true);
      throw const SettingsFailure(
        'Se requiere conexión a internet para cambiar tu contraseña.',
      );
    }

    await ref
        .read(settingsGatewayProvider)
        .changePassword(
          currentPassword: currentPassword,
          newPassword: newPassword,
        );
  }

  /// Validates image/size/path and uploads a new profile avatar online.
  Future<void> uploadAvatar(PickedAvatarFile file) async {
    final userId = ref.read(currentAuthUserProvider)?.id;
    if (userId == null || userId.isEmpty) {
      throw const SettingsFailure('No hay sesión activa.');
    }

    buildSafeAvatarStoragePath(userId: userId, file: file, timestampMs: 0);

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      state = state.copyWith(isOffline: true);
      throw const SettingsFailure(
        'Se requiere conexión a internet para cambiar tu foto de perfil.',
      );
    }

    final previousKey =
        state.avatarKey ?? extractKeyFromAvatarUrl(state.avatarUrl);
    final uploaded = await ref
        .read(settingsGatewayProvider)
        .uploadAvatar(userId: userId, file: file, previousKey: previousKey);
    if (_disposed) return;

    state = state.copyWith(
      avatarUrl: uploaded.avatarUrl,
      avatarKey: uploaded.avatarKey,
      avatarPreviewBytes: file.bytes,
      isOffline: false,
    );
    if (ref.read(membersControllerProvider.exists)) {
      ref
          .read(membersControllerProvider.notifier)
          .updateMemberAvatar(userId, uploaded.avatarUrl);
    }
  }

  /// Deletes the authenticated user's profile avatar online.
  Future<void> deleteAvatar() async {
    final userId = ref.read(currentAuthUserProvider)?.id;
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      state = state.copyWith(isOffline: true);
      throw const SettingsFailure(
        'Se requiere conexión a internet para eliminar tu foto de perfil.',
      );
    }

    final key = state.avatarKey ?? extractKeyFromAvatarUrl(state.avatarUrl);
    await ref.read(settingsGatewayProvider).deleteAvatar(avatarKey: key);
    if (_disposed) return;

    state = state.copyWith(clearAvatar: true, isOffline: false);
    if (userId != null &&
        userId.isNotEmpty &&
        ref.read(membersControllerProvider.exists)) {
      ref
          .read(membersControllerProvider.notifier)
          .updateMemberAvatar(userId, null);
    }
  }
}

final settingsControllerProvider =
    NotifierProvider<SettingsController, SettingsState>(SettingsController.new);
