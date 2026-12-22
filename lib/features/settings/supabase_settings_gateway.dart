import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [SettingsGateway].
class SupabaseSettingsGateway implements SettingsGateway {
  const SupabaseSettingsGateway(this._auth);

  final sb.GoTrueClient _auth;

  @override
  Future<NotificationPreferences?> readCloudNotificationPreferences() async {
    final raw = _auth.currentUser?.userMetadata?['notification_preferences'];
    if (raw is Map<String, dynamic>) {
      return NotificationPreferences.fromJson(raw);
    }
    if (raw is Map) {
      return NotificationPreferences.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  @override
  Future<void> saveCloudNotificationPreferences(
    NotificationPreferences preferences,
  ) async {
    try {
      await _auth.updateUser(
        sb.UserAttributes(
          data: {'notification_preferences': preferences.toJson()},
        ),
      );
    } on sb.AuthException catch (error) {
      throw SettingsFailure(
        error.message.isNotEmpty
            ? error.message
            : 'No se pudo guardar las preferencias en tu cuenta.',
      );
    }
  }

  @override
  Future<void> updateDisplayName(String name) async {
    try {
      await _auth.updateUser(sb.UserAttributes(data: {'name': name}));
    } on sb.AuthException catch (error) {
      throw SettingsFailure(
        error.message.isNotEmpty
            ? error.message
            : 'No se pudo actualizar tu perfil.',
      );
    }
  }
}
