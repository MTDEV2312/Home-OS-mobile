import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Role a member holds inside a household.
enum HouseholdRole {
  owner('Propietario'),
  admin('Administrador'),
  member('Miembro');

  const HouseholdRole(this.label);

  final String label;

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

/// Contract for household queries and mutations.
abstract class HouseholdGateway {
  Future<List<UserHousehold>> getUserHouseholds(String userId);
}

/// Provides the active [HouseholdGateway] implementation.
final householdGatewayProvider = Provider<HouseholdGateway>(
  (ref) =>
      throw UnimplementedError('householdGatewayProvider must be overridden'),
);
