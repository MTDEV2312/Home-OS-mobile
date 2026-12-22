import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted theme appearance choices matching HomeOS web.
enum AppThemePreference {
  light('light', 'Claro', ThemeMode.light),
  dark('dark', 'Oscuro', ThemeMode.dark),
  system('system', 'Sistema', ThemeMode.system);

  const AppThemePreference(this.storageKey, this.label, this.themeMode);

  final String storageKey;
  final String label;
  final ThemeMode themeMode;

  static AppThemePreference fromStorage(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final value in AppThemePreference.values) {
      if (value.storageKey == normalized) return value;
    }
    return AppThemePreference.system;
  }
}

/// Per-user notification toggle preferences matching HomeOS web.
class NotificationPreferences {
  const NotificationPreferences({
    this.tasks = true,
    this.expenses = true,
    this.maintenance = true,
    this.shopping = false,
  });

  final bool tasks;
  final bool expenses;
  final bool maintenance;
  final bool shopping;

  factory NotificationPreferences.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const NotificationPreferences();
    return NotificationPreferences(
      tasks: json['tasks'] is bool ? json['tasks'] as bool : true,
      expenses: json['expenses'] is bool ? json['expenses'] as bool : true,
      maintenance: json['maintenance'] is bool
          ? json['maintenance'] as bool
          : true,
      shopping: json['shopping'] is bool ? json['shopping'] as bool : false,
    );
  }

  Map<String, bool> toJson() => {
    'tasks': tasks,
    'expenses': expenses,
    'maintenance': maintenance,
    'shopping': shopping,
  };

  NotificationPreferences copyWith({
    bool? tasks,
    bool? expenses,
    bool? maintenance,
    bool? shopping,
  }) {
    return NotificationPreferences(
      tasks: tasks ?? this.tasks,
      expenses: expenses ?? this.expenses,
      maintenance: maintenance ?? this.maintenance,
      shopping: shopping ?? this.shopping,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotificationPreferences &&
          runtimeType == other.runtimeType &&
          tasks == other.tasks &&
          expenses == other.expenses &&
          maintenance == other.maintenance &&
          shopping == other.shopping;

  @override
  int get hashCode => Object.hash(tasks, expenses, maintenance, shopping);
}

/// Local storage contract for theme and notification preferences.
abstract interface class SettingsPreferencesStore {
  Future<AppThemePreference> readThemePreference();
  Future<void> saveThemePreference(AppThemePreference preference);
  Future<NotificationPreferences?> readNotificationPreferences(String userId);
  Future<void> saveNotificationPreferences(
    String userId,
    NotificationPreferences preferences,
  );
}

/// In-memory [SettingsPreferencesStore] used as default and in tests.
class InMemorySettingsPreferencesStore implements SettingsPreferencesStore {
  InMemorySettingsPreferencesStore({
    AppThemePreference initialTheme = AppThemePreference.system,
  }) : _theme = initialTheme;

  AppThemePreference _theme;
  final Map<String, NotificationPreferences> _notifsByUser = {};

  @override
  Future<AppThemePreference> readThemePreference() async => _theme;

  @override
  Future<void> saveThemePreference(AppThemePreference preference) async {
    _theme = preference;
  }

  @override
  Future<NotificationPreferences?> readNotificationPreferences(
    String userId,
  ) async {
    return _notifsByUser[userId];
  }

  @override
  Future<void> saveNotificationPreferences(
    String userId,
    NotificationPreferences preferences,
  ) async {
    _notifsByUser[userId] = preferences;
  }
}

/// `SharedPreferences`-backed implementation of [SettingsPreferencesStore].
class SharedPreferencesSettingsStore implements SettingsPreferencesStore {
  const SharedPreferencesSettingsStore(this._prefs);

  static const _themeKey = 'homeos_theme_mode';
  static String _notifKey(String userId) => 'homeos_notif_prefs_$userId';

  final SharedPreferences _prefs;

  @override
  Future<AppThemePreference> readThemePreference() async {
    return AppThemePreference.fromStorage(_prefs.getString(_themeKey));
  }

  @override
  Future<void> saveThemePreference(AppThemePreference preference) async {
    await _prefs.setString(_themeKey, preference.storageKey);
  }

  @override
  Future<NotificationPreferences?> readNotificationPreferences(
    String userId,
  ) async {
    final raw = _prefs.getString(_notifKey(userId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return NotificationPreferences.fromJson(decoded);
      }
      if (decoded is Map) {
        return NotificationPreferences.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveNotificationPreferences(
    String userId,
    NotificationPreferences preferences,
  ) async {
    await _prefs.setString(
      _notifKey(userId),
      jsonEncode(preferences.toJson()),
    );
  }
}

/// User-facing error raised by settings operations.
class SettingsFailure implements Exception {
  const SettingsFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Current profile avatar metadata stored in Supabase user metadata.
class UserAvatarInfo {
  const UserAvatarInfo({this.avatarUrl, this.avatarKey});

  final String? avatarUrl;
  final String? avatarKey;

  bool get hasAvatar =>
      (avatarUrl != null && avatarUrl!.trim().isNotEmpty) ||
      (avatarKey != null && avatarKey!.trim().isNotEmpty);
}

/// Remote user-settings contract decoupled from Supabase SDK details.
abstract interface class SettingsGateway {
  Future<NotificationPreferences?> readCloudNotificationPreferences();

  Future<void> saveCloudNotificationPreferences(
    NotificationPreferences preferences,
  );

  Future<void> updateDisplayName(String name);

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  UserAvatarInfo readCurrentAvatar();

  Future<UserAvatarInfo> uploadAvatar({
    required String userId,
    required PickedAvatarFile file,
    String? previousKey,
  });

  Future<void> deleteAvatar({String? avatarKey});
}

/// Safe empty default for unrelated widget tests.
class EmptySettingsGateway implements SettingsGateway {
  const EmptySettingsGateway();

  @override
  Future<NotificationPreferences?> readCloudNotificationPreferences() async {
    return null;
  }

  @override
  Future<void> saveCloudNotificationPreferences(
    NotificationPreferences preferences,
  ) async {}

  @override
  Future<void> updateDisplayName(String name) async {}

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {}

  @override
  UserAvatarInfo readCurrentAvatar() => const UserAvatarInfo();

  @override
  Future<UserAvatarInfo> uploadAvatar({
    required String userId,
    required PickedAvatarFile file,
    String? previousKey,
  }) async {
    return const UserAvatarInfo();
  }

  @override
  Future<void> deleteAvatar({String? avatarKey}) async {}
}

/// Maximum allowed avatar image size (5 MB).
const maxAvatarSizeBytes = 5 * 1024 * 1024;

/// Selected avatar image payload returned by [AvatarFilePicker].
class PickedAvatarFile {
  const PickedAvatarFile({
    required this.name,
    required this.bytes,
    required this.contentType,
  });

  final String name;
  final Uint8List bytes;
  final String contentType;
}

/// Validates image type, size, and traversal safety, returning storage path.
String buildSafeAvatarStoragePath({
  required String userId,
  required PickedAvatarFile file,
  required int timestampMs,
}) {
  if (!file.contentType.trim().toLowerCase().startsWith('image/')) {
    throw const SettingsFailure('Por favor selecciona una imagen válida.');
  }
  if (file.bytes.isEmpty) {
    throw const SettingsFailure('No se pudo leer la imagen seleccionada.');
  }
  if (file.bytes.length > maxAvatarSizeBytes) {
    throw const SettingsFailure('La imagen debe pesar menos de 5MB.');
  }

  final safeUserId = userId.trim();
  final safeName = file.name.trim();
  if (safeUserId.isEmpty ||
      safeUserId.contains('..') ||
      safeUserId.contains('/') ||
      safeUserId.contains('\\') ||
      safeName.isEmpty ||
      safeName.contains('..') ||
      safeName.contains('/') ||
      safeName.contains('\\')) {
    throw const SettingsFailure('Ruta de archivo inválida.');
  }

  final dotIndex = safeName.lastIndexOf('.');
  var ext = 'jpg';
  if (dotIndex >= 0 && dotIndex < safeName.length - 1) {
    final candidate = safeName.substring(dotIndex + 1).toLowerCase();
    if (candidate.length <= 10 && RegExp(r'^[a-z0-9]+$').hasMatch(candidate)) {
      ext = candidate;
    }
  }

  final path = '$safeUserId/avatar_$timestampMs.$ext';
  if (path.contains('..')) {
    throw const SettingsFailure('Ruta de archivo inválida.');
  }
  return path;
}

/// Extracts a Supabase Storage key from a public or legacy avatar URL.
String? extractKeyFromAvatarUrl(String? url) {
  if (url == null || url.trim().isEmpty) return null;
  final raw = url.trim();
  if (raw.contains('..')) return null;

  final parsed = Uri.tryParse(raw);
  final candidate = parsed != null && parsed.path.isNotEmpty
      ? Uri.decodeComponent(parsed.path)
      : Uri.decodeComponent(raw.split('?').first);
  if (candidate.contains('..')) return null;

  final publicMatch = RegExp(r'/object/public/avatars/(.+)$').firstMatch(
    candidate,
  );
  if (publicMatch != null) {
    final key = publicMatch.group(1)?.trim();
    if (key != null && key.isNotEmpty && !key.contains('..')) return key;
  }

  final legacyMatch = RegExp(r'/objects/(.+)$').firstMatch(candidate);
  if (legacyMatch != null) {
    final key = legacyMatch.group(1)?.trim();
    if (key != null && key.isNotEmpty && !key.contains('..')) return key;
  }

  return null;
}

/// Injectable port for selecting a profile avatar image.
abstract interface class AvatarFilePicker {
  Future<PickedAvatarFile?> pickAvatar();
}

/// Default [AvatarFilePicker] backed by `package:file_picker` (`FileType.image`).
class FilePickerAvatarFilePicker implements AvatarFilePicker {
  const FilePickerAvatarFilePicker();

  @override
  Future<PickedAvatarFile?> pickAvatar() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return null;

    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const SettingsFailure('No se pudo leer la imagen seleccionada.');
    }

    return PickedAvatarFile(
      name: file.name,
      bytes: bytes,
      contentType: _avatarMimeType(file.name),
    );
  }

  String _avatarMimeType(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex < 0 || dotIndex == fileName.length - 1) {
      return 'application/octet-stream';
    }
    return switch (fileName.substring(dotIndex + 1).toLowerCase()) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => 'application/octet-stream',
    };
  }
}

/// Provides the active [SettingsPreferencesStore] implementation.
final settingsPreferencesStoreProvider = Provider<SettingsPreferencesStore>(
  (ref) => InMemorySettingsPreferencesStore(),
);

/// Provides the active [SettingsGateway] implementation.
final settingsGatewayProvider = Provider<SettingsGateway>(
  (ref) => const EmptySettingsGateway(),
);

/// Provides the active [AvatarFilePicker] implementation.
final avatarFilePickerProvider = Provider<AvatarFilePicker>(
  (ref) => const FilePickerAvatarFilePicker(),
);
