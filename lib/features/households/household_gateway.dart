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

  HouseholdMemberDetails copyWith({HouseholdRole? role}) {
    return HouseholdMemberDetails(
      memberId: memberId,
      userId: userId,
      role: role ?? this.role,
      name: name,
      email: email,
      joinedAt: joinedAt,
      avatarUrl: avatarUrl,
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
