import 'package:home_os_mobile/features/households/household_gateway.dart';

/// Shared configurable [HouseholdGateway] fake for widget flow tests.
class FakeHouseholdGateway implements HouseholdGateway {
  FakeHouseholdGateway({
    List<UserHousehold> households = const [],
    Map<String, List<HouseholdMemberDetails>> membersByHousehold = const {},
    List<HouseholdMemberDetails> members = const [],
    Map<String, Household> joinableByInviteCode = const {},
    this.shouldFail = false,
  }) : _households = List.of(households),
       _membersByHousehold = {
         for (final entry in membersByHousehold.entries)
           entry.key: List.of(entry.value),
       },
       _defaultMembers = List.of(members),
       _joinableByInviteCode = {
         for (final entry in joinableByInviteCode.entries)
           entry.key.trim().toUpperCase(): entry.value,
       };

  final List<UserHousehold> _households;
  final Map<String, List<HouseholdMemberDetails>> _membersByHousehold;
  final List<HouseholdMemberDetails> _defaultMembers;
  final Map<String, Household> _joinableByInviteCode;
  final bool shouldFail;
  HouseholdFailure? joinError;
  int createCalls = 0;
  int updateRoleCalls = 0;
  int removeMemberCalls = 0;
  final List<String> joinCalls = [];

  @override
  Future<List<UserHousehold>> getUserHouseholds(String userId) async {
    if (shouldFail) {
      throw Exception('No internet');
    }
    return List.of(_households);
  }

  @override
  Future<UserHousehold> createHousehold({
    required String name,
    required String userId,
  }) async {
    createCalls += 1;
    final created = UserHousehold(
      household: Household(
        id: 'hh-${_households.length + 1}',
        name: name,
        inviteCode: 'CODE000${_households.length + 1}',
        ownerId: userId,
      ),
      role: HouseholdRole.owner,
    );
    _households.add(created);
    return created;
  }

  @override
  Future<UserHousehold> joinHouseholdByInviteCode(String inviteCode) async {
    final normalized = inviteCode.trim().toUpperCase();
    joinCalls.add(normalized);
    if (joinError != null) {
      throw joinError!;
    }
    if (_households.any(
      (h) => h.household.inviteCode.toUpperCase() == normalized,
    )) {
      throw const HouseholdFailure('Ya eres miembro de este hogar.');
    }
    final found = _joinableByInviteCode[normalized];
    if (found == null) {
      throw const HouseholdFailure(
        'Código de invitación no válido o hogar no encontrado.',
      );
    }
    final joined = UserHousehold(
      household: found,
      role: HouseholdRole.member,
    );
    _households.add(joined);
    return joined;
  }

  @override
  Future<List<HouseholdMemberDetails>> getHouseholdMembers(
    String householdId,
  ) async {
    final scoped = _membersByHousehold[householdId];
    if (scoped != null) {
      return List.of(scoped);
    }
    return List.of(_defaultMembers);
  }

  @override
  Future<void> updateMemberRole({
    required String householdId,
    required String userId,
    required HouseholdRole newRole,
  }) async {
    updateRoleCalls += 1;
    final list = _membersByHousehold[householdId];
    if (list == null) return;
    _membersByHousehold[householdId] = [
      for (final m in list)
        if (m.userId == userId)
          HouseholdMemberDetails(
            memberId: m.memberId,
            userId: m.userId,
            role: newRole,
            name: m.name,
            email: m.email,
            joinedAt: m.joinedAt,
            avatarUrl: m.avatarUrl,
          )
        else
          m,
    ];
  }

  @override
  Future<void> removeMember({
    required String householdId,
    required String userId,
  }) async {
    removeMemberCalls += 1;
    final list = _membersByHousehold[householdId];
    if (list == null) return;
    _membersByHousehold[householdId] = [
      for (final m in list)
        if (m.userId != userId) m,
    ];
  }
}
