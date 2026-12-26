import 'package:home_os_mobile/features/notifications/remote_push_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [DeviceTokenGateway].
class SupabaseDeviceTokenGateway implements DeviceTokenGateway {
  const SupabaseDeviceTokenGateway(this._client);

  final sb.SupabaseClient _client;

  @override
  Future<void> upsertToken({
    required String userId,
    required String token,
    required String platform,
  }) async {
    await _client.from('device_tokens').upsert(
      {
        'user_id': userId,
        'token': token,
        'platform': platform,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id,token',
    );
  }

  @override
  Future<void> deleteToken({
    required String userId,
    required String token,
  }) async {
    await _client
        .from('device_tokens')
        .delete()
        .eq('user_id', userId)
        .eq('token', token);
  }
}
