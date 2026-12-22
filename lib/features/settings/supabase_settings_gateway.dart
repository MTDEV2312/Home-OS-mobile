import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [SettingsGateway].
class SupabaseSettingsGateway implements SettingsGateway {
  const SupabaseSettingsGateway(this._client);

  static const _avatarBucket = 'avatars';

  final sb.SupabaseClient _client;

  sb.GoTrueClient get _auth => _client.auth;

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

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final email = _auth.currentUser?.email;
    if (email == null || email.isEmpty) {
      throw const SettingsFailure('No hay sesión activa.');
    }

    try {
      await _auth.signInWithPassword(email: email, password: currentPassword);
    } on sb.AuthException {
      throw const SettingsFailure('La contraseña actual es incorrecta.');
    }

    try {
      await _auth.updateUser(sb.UserAttributes(password: newPassword));
    } on sb.AuthException catch (error) {
      throw SettingsFailure(
        error.message.isNotEmpty
            ? error.message
            : 'No se pudo actualizar la contraseña.',
      );
    }
  }

  @override
  UserAvatarInfo readCurrentAvatar() {
    final metadata = _auth.currentUser?.userMetadata;
    return UserAvatarInfo(
      avatarUrl: metadata?['avatar_url'] as String?,
      avatarKey: metadata?['avatar_key'] as String?,
    );
  }

  @override
  Future<UserAvatarInfo> uploadAvatar({
    required String userId,
    required PickedAvatarFile file,
    String? previousKey,
  }) async {
    final filePath = buildSafeAvatarStoragePath(
      userId: userId,
      file: file,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
    );

    await _client.storage
        .from(_avatarBucket)
        .uploadBinary(
          filePath,
          file.bytes,
          fileOptions: sb.FileOptions(
            contentType: file.contentType,
            upsert: true,
          ),
        );

    final publicUrl = _client.storage.from(_avatarBucket).getPublicUrl(filePath);

    try {
      await _auth.updateUser(
        sb.UserAttributes(
          data: {'avatar_url': publicUrl, 'avatar_key': filePath},
        ),
      );
    } on sb.AuthException catch (error) {
      throw SettingsFailure(
        error.message.isNotEmpty
            ? error.message
            : 'No se pudo actualizar tu foto de perfil.',
      );
    }

    // Best-effort cleanup of older avatar files for this user.
    try {
      final keysToDelete = <String>{};
      if (previousKey != null &&
          previousKey.isNotEmpty &&
          previousKey != filePath &&
          !previousKey.contains('..')) {
        keysToDelete.add(previousKey);
      }
      final existing = await _client.storage
          .from(_avatarBucket)
          .list(path: userId);
      for (final obj in existing) {
        final key = '$userId/${obj.name}';
        if (key != filePath && !key.contains('..')) {
          keysToDelete.add(key);
        }
      }
      if (keysToDelete.isNotEmpty) {
        await _client.storage
            .from(_avatarBucket)
            .remove(keysToDelete.toList());
      }
    } catch (_) {
      // Non-fatal cleanup error; the new avatar is already active.
    }

    return UserAvatarInfo(avatarUrl: publicUrl, avatarKey: filePath);
  }

  @override
  Future<void> deleteAvatar({String? avatarKey}) async {
    final trimmedKey = avatarKey?.trim();
    if (trimmedKey != null &&
        trimmedKey.isNotEmpty &&
        !trimmedKey.contains('..')) {
      try {
        await _client.storage.from(_avatarBucket).remove([trimmedKey]);
      } catch (_) {
        // Non-fatal storage cleanup error; still clear profile metadata.
      }
    }

    try {
      await _auth.updateUser(
        sb.UserAttributes(data: {'avatar_url': null, 'avatar_key': null}),
      );
    } on sb.AuthException catch (error) {
      throw SettingsFailure(
        error.message.isNotEmpty
            ? error.message
            : 'No se pudo eliminar tu foto de perfil.',
      );
    }
  }
}
