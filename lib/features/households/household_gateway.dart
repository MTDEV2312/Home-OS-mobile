import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Household operation error with a user-facing message.
class HouseholdFailure implements Exception {
  const HouseholdFailure(this.message);

  final String message;
}

/// Role a member holds inside a household.
enum HouseholdRole {
  owner('Propietario', 'OWNER'),
  admin('Administrador', 'ADMIN'),
  member('Miembro', 'MEMBER');

  const HouseholdRole(this.label, this.dbValue);

  final String label;
  final String dbValue;

  /// Parses database role string (`OWNER`, `ADMIN`, `MEMBER`).
  static HouseholdRole fromString(String value) {
    switch (value.toUpperCase()) {
      case 'OWNER':
        return HouseholdRole.owner;
      case 'ADMIN':
        return HouseholdRole.admin;
      default:
        return HouseholdRole.member;
    }
  }
}

/// Household entity mirrored from Supabase `households` table.
class Household {
  const Household({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.ownerId,
    this.createdAt,
  });

  final String id;
  final String name;
  final String inviteCode;
  final String ownerId;
  final DateTime? createdAt;
}

/// Membership pairing a [Household] with the user's [HouseholdRole].
class UserHousehold {
  const UserHousehold({
    required this.household,
    required this.role,
  });

  final Household household;
  final HouseholdRole role;
}

/// Detailed household member profile returned by `get_household_members_details`.
class HouseholdMemberDetails {
  const HouseholdMemberDetails({
    required this.memberId,
    required this.userId,
    required this.role,
    required this.name,
    required this.email,
    this.joinedAt,
    this.avatarUrl,
  });

  final String memberId;
  final String userId;
  final HouseholdRole role;
  final String name;
  final String email;
  final DateTime? joinedAt;
  final String? avatarUrl;

  HouseholdMemberDetails copyWith({
    HouseholdRole? role,
    String? avatarUrl,
    bool clearAvatarUrl = false,
  }) {
    return HouseholdMemberDetails(
      memberId: memberId,
      userId: userId,
      role: role ?? this.role,
      name: name,
      email: email,
      joinedAt: joinedAt,
      avatarUrl: clearAvatarUrl ? null : (avatarUrl ?? this.avatarUrl),
    );
  }
}

/// Contract for household queries and mutations.
abstract class HouseholdGateway {
  Future<List<UserHousehold>> getUserHouseholds(String userId);
  Future<UserHousehold> createHousehold({
    required String name,
    required String userId,
  });
  Future<UserHousehold> joinHouseholdByInviteCode(String inviteCode);
  Future<Household> renameHousehold({
    required String householdId,
    required String name,
  });
  Future<String> regenerateInviteCode(String householdId);
  Future<void> leaveHousehold({
    required String householdId,
    required String userId,
  });
  Future<void> deleteHousehold(String householdId);
  Future<List<HouseholdMemberDetails>> getHouseholdMembers(String householdId);
  Future<void> updateMemberRole({
    required String householdId,
    required String userId,
    required HouseholdRole newRole,
  });
  Future<void> removeMember({
    required String householdId,
    required String userId,
  });
}

/// Local persistence contract for the active household selection.
abstract class ActiveHouseholdStore {
  Future<String?> readActiveHouseholdId();
  Future<void> saveActiveHouseholdId(String? householdId);
}

/// In-memory [ActiveHouseholdStore] used as default and in tests.
class InMemoryActiveHouseholdStore implements ActiveHouseholdStore {
  InMemoryActiveHouseholdStore([this._id]);

  String? _id;

  @override
  Future<String?> readActiveHouseholdId() async => _id;

  @override
  Future<void> saveActiveHouseholdId(String? householdId) async {
    _id = householdId;
  }
}

/// Provides the active [HouseholdGateway] implementation.
final householdGatewayProvider = Provider<HouseholdGateway>(
  (ref) =>
      throw UnimplementedError('householdGatewayProvider must be overridden'),
);

/// Provides the active [ActiveHouseholdStore] implementation.
final activeHouseholdStoreProvider = Provider<ActiveHouseholdStore>(
  (ref) => InMemoryActiveHouseholdStore(),
);

final _inviteCodePattern = RegExp(r'^[A-Za-z0-9_-]{3,32}$');

/// Extracts and normalizes an invite code from manual input or a QR payload.
String? extractInviteCode(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.contains('..')) return null;

  if (trimmed.contains('://') || trimmed.contains('/')) {
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final inviteIndex = segments.indexWhere((s) => s.toLowerCase() == 'invite');
    if (inviteIndex < 0 || inviteIndex + 1 >= segments.length) return null;
    final candidate = segments[inviteIndex + 1].trim();
    if (!_inviteCodePattern.hasMatch(candidate)) return null;
    return candidate.toUpperCase();
  }

  if (!_inviteCodePattern.hasMatch(trimmed)) return null;
  return trimmed.toUpperCase();
}
