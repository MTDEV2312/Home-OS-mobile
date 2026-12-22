import 'dart:convert';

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

/// Remote user-settings contract decoupled from Supabase SDK details.
abstract interface class SettingsGateway {
  Future<NotificationPreferences?> readCloudNotificationPreferences();

  Future<void> saveCloudNotificationPreferences(
    NotificationPreferences preferences,
  );

  Future<void> updateDisplayName(String name);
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
}

/// Provides the active [SettingsPreferencesStore] implementation.
final settingsPreferencesStoreProvider = Provider<SettingsPreferencesStore>(
  (ref) => InMemorySettingsPreferencesStore(),
);

/// Provides the active [SettingsGateway] implementation.
final settingsGatewayProvider = Provider<SettingsGateway>(
  (ref) => const EmptySettingsGateway(),
);
