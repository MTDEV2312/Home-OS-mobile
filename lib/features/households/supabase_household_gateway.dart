import 'dart:math';

import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [HouseholdGateway].
class SupabaseHouseholdGateway implements HouseholdGateway {
  const SupabaseHouseholdGateway(this._client);

  final sb.SupabaseClient _client;

  static const _inviteAlphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

  @override
  Future<List<UserHousehold>> getUserHouseholds(String userId) async {
    try {
      final rows = await _client
          .from('household_members')
          .select('household_id, role, households(*)')
          .eq('user_id', userId);

      final result = <UserHousehold>[];
      for (final raw in rows) {
        final row = Map<String, dynamic>.from(raw as Map);
        final nested = row['households'];
        Map<String, dynamic>? householdMap;
        if (nested is Map) {
          householdMap = Map<String, dynamic>.from(nested);
        } else if (nested is List && nested.isNotEmpty && nested.first is Map) {
          householdMap = Map<String, dynamic>.from(nested.first as Map);
        }
        if (householdMap == null) continue;

        result.add(
          UserHousehold(
            household: _parseHousehold(householdMap),
            role: HouseholdRole.fromString((row['role'] ?? 'MEMBER') as String),
          ),
        );
      }
      return result;
    } on sb.PostgrestException catch (error) {
      throw HouseholdFailure(
        error.message.isNotEmpty
            ? error.message
            : 'Error al cargar los hogares.',
      );
    }
  }

  @override
  Future<UserHousehold> createHousehold({
    required String name,
    required String userId,
  }) async {
    try {
      final inviteCode = _generateInviteCode();
      final householdRow = await _client
          .from('households')
          .insert({
            'name': name,
            'invite_code': inviteCode,
            'owner_id': userId,
          })
          .select()
          .single();

      final household = _parseHousehold(Map<String, dynamic>.from(householdRow));

      await _client.from('household_members').insert({
        'household_id': household.id,
        'user_id': userId,
        'role': 'OWNER',
      });

      return UserHousehold(
        household: household,
        role: HouseholdRole.owner,
      );
    } on sb.PostgrestException catch (error) {
      throw HouseholdFailure(
        error.message.isNotEmpty ? error.message : 'Error al crear el hogar.',
      );
    }
  }

  @override
  Future<UserHousehold> joinHouseholdByInviteCode(String inviteCode) async {
    final normalized = inviteCode.trim().toUpperCase();
    try {
      final raw = await _client.rpc<dynamic>(
        'join_household_by_invite_code',
        params: {'code': normalized},
      );
      Map<String, dynamic>? map;
      if (raw is Map) {
        map = Map<String, dynamic>.from(raw);
      } else if (raw is List && raw.isNotEmpty && raw.first is Map) {
        map = Map<String, dynamic>.from(raw.first as Map);
      }
      if (map == null) {
        throw const HouseholdFailure(
          'Código de invitación no válido o hogar no encontrado.',
        );
      }
      return UserHousehold(
        household: _parseHousehold(map),
        role: HouseholdRole.member,
      );
    } on sb.PostgrestException catch (error) {
      final lower = error.message.toLowerCase();
      if (lower.contains('ya sos miembro') ||
          lower.contains('ya eres miembro')) {
        throw const HouseholdFailure('Ya eres miembro de este hogar.');
      }
      if (lower.contains('no válido') || lower.contains('not found')) {
        throw const HouseholdFailure(
          'Código de invitación no válido o hogar no encontrado.',
        );
      }
      throw HouseholdFailure(
        error.message.isNotEmpty
            ? error.message
            : 'No se pudo unir al hogar. Verifica el código.',
      );
    }
  }

  @override
  Future<Household> renameHousehold({
    required String householdId,
    required String name,
  }) async {
    try {
      final row = await _client
          .from('households')
          .update({'name': name})
          .eq('id', householdId)
          .select()
          .single();
      return _parseHousehold(Map<String, dynamic>.from(row));
    } on sb.PostgrestException catch (error) {
      throw HouseholdFailure(
        error.message.isNotEmpty
            ? error.message
            : 'No se pudo actualizar el nombre del hogar.',
      );
    }
  }

  @override
  Future<String> regenerateInviteCode(String householdId) async {
    final newCode = _generateInviteCode();
    try {
      await _client
          .from('households')
          .update({'invite_code': newCode})
          .eq('id', householdId);
      return newCode;
    } on sb.PostgrestException catch (error) {
      throw HouseholdFailure(
        error.message.isNotEmpty
            ? error.message
            : 'No se pudo regenerar el código de invitación.',
      );
    }
  }

  @override
  Future<void> leaveHousehold({
    required String householdId,
    required String userId,
  }) async {
    try {
      final membership = await _client
          .from('household_members')
          .select('role')
          .eq('household_id', householdId)
          .eq('user_id', userId)
          .single();
      if ((membership['role'] as String?)?.toUpperCase() == 'OWNER') {
        throw const HouseholdFailure(
          'El propietario no puede abandonar el hogar. Debes eliminar el hogar primero.',
        );
      }
      await _client
          .from('household_members')
          .delete()
          .eq('household_id', householdId)
          .eq('user_id', userId);
    } on HouseholdFailure {
      rethrow;
    } on sb.PostgrestException catch (error) {
      throw HouseholdFailure(
        error.message.isNotEmpty
            ? error.message
            : 'No se pudo abandonar el hogar.',
      );
    }
  }

  @override
  Future<void> deleteHousehold(String householdId) async {
    try {
      final members = await _client
          .from('household_members')
          .select('id')
          .eq('household_id', householdId);
      if (members.length > 1) {
        throw const HouseholdFailure(
          'No se puede eliminar el hogar porque aún tiene otros miembros. Debes expulsarlos primero.',
        );
      }
      await _client.from('households').delete().eq('id', householdId);
    } on HouseholdFailure {
      rethrow;
    } on sb.PostgrestException catch (error) {
      throw HouseholdFailure(
        error.message.isNotEmpty
            ? error.message
            : 'No se pudo eliminar el hogar.',
      );
    }
  }

  @override
  Future<List<HouseholdMemberDetails>> getHouseholdMembers(
    String householdId,
  ) async {
    try {
      final rows = await _client.rpc<List<dynamic>>(
        'get_household_members_details',
        params: {'h_id': householdId},
      );
      return rows.map((raw) {
        final map = Map<String, dynamic>.from(raw as Map);
        final joinedAtRaw = map['joined_at'] as String?;
        final rawAvatar = (map['avatar_url'] as String?)?.trim();
        final resolvedAvatar = _resolveAvatarUrl(rawAvatar);
        return HouseholdMemberDetails(
          memberId: (map['member_id'] ?? '') as String,
          userId: (map['user_id'] ?? '') as String,
          role: HouseholdRole.fromString((map['role'] ?? 'MEMBER') as String),
          name: (map['name'] ?? '') as String,
          email: (map['email'] ?? '') as String,
          joinedAt:
              joinedAtRaw != null ? DateTime.tryParse(joinedAtRaw) : null,
          avatarUrl: resolvedAvatar,
        );
      }).toList();
    } on sb.PostgrestException catch (error) {
      throw HouseholdFailure(
        error.message.isNotEmpty
            ? error.message
            : 'Error al cargar los miembros.',
      );
    }
  }

  @override
  Future<void> updateMemberRole({
    required String householdId,
    required String userId,
    required HouseholdRole newRole,
  }) async {
    try {
      await _client
          .from('household_members')
          .update({'role': newRole.dbValue})
          .eq('household_id', householdId)
          .eq('user_id', userId);
    } on sb.PostgrestException catch (error) {
      throw HouseholdFailure(
        error.message.isNotEmpty
            ? error.message
            : 'Error al actualizar el rol.',
      );
    }
  }

  @override
  Future<void> removeMember({
    required String householdId,
    required String userId,
  }) async {
    try {
      await _client
          .from('household_members')
          .delete()
          .eq('household_id', householdId)
          .eq('user_id', userId);
    } on sb.PostgrestException catch (error) {
      throw HouseholdFailure(
        error.message.isNotEmpty
            ? error.message
            : 'Error al expulsar al miembro.',
      );
    }
  }

  String? _resolveAvatarUrl(String? rawAvatar) {
    if (rawAvatar == null || rawAvatar.isEmpty) return null;
    final lower = rawAvatar.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      return rawAvatar;
    }
    if (rawAvatar.contains('..')) return null;
    final normalizedPath = rawAvatar.startsWith('avatars/')
        ? rawAvatar.substring('avatars/'.length)
        : rawAvatar;
    if (normalizedPath.isEmpty) return null;
    return _client.storage.from('avatars').getPublicUrl(normalizedPath);
  }

  static Household _parseHousehold(Map<String, dynamic> map) {
    final createdAtRaw = map['created_at'] as String?;
    return Household(
      id: map['id'] as String,
      name: (map['name'] ?? '') as String,
      inviteCode: (map['invite_code'] ?? '') as String,
      ownerId: (map['owner_id'] ?? '') as String,
      createdAt:
          createdAtRaw != null ? DateTime.tryParse(createdAtRaw) : null,
    );
  }

  static String _generateInviteCode() {
    final random = Random.secure();
    return List.generate(
      8,
      (_) => _inviteAlphabet[random.nextInt(_inviteAlphabet.length)],
    ).join();
  }
}

/// SharedPreferences-backed persistence for the active household ID.
class SharedPreferencesActiveHouseholdStore implements ActiveHouseholdStore {
  const SharedPreferencesActiveHouseholdStore(this._prefs);

  static const _storageKey = 'homeos-active-household';

  final SharedPreferences _prefs;

  @override
  Future<String?> readActiveHouseholdId() async {
    return _prefs.getString(_storageKey);
  }

  @override
  Future<void> saveActiveHouseholdId(String? householdId) async {
    if (householdId == null) {
      await _prefs.remove(_storageKey);
      return;
    }
    await _prefs.setString(_storageKey, householdId);
  }
}
