import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';

/// State of members for the active household.
class MembersState {
  const MembersState({
    this.members = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  final List<HouseholdMemberDetails> members;
  final bool isLoading;
  final String? errorMessage;
}

/// Loads and manages members for the active household.
class MembersController extends Notifier<MembersState> {
  @override
  MembersState build() {
    final householdId = ref.watch(
      householdControllerProvider.select((s) => s.activeHousehold?.household.id),
    );
    if (householdId == null) {
      return const MembersState();
    }

    var disposed = false;
    ref.onDispose(() => disposed = true);

    Future.microtask(() async {
      try {
        final members = await ref
            .read(householdGatewayProvider)
            .getHouseholdMembers(householdId);
        if (!disposed) {
          state = MembersState(members: members, isLoading: false);
        }
      } on HouseholdFailure catch (error) {
        if (!disposed) {
          state = MembersState(isLoading: false, errorMessage: error.message);
        }
      } catch (_) {
        if (!disposed) {
          state = const MembersState(
            isLoading: false,
            errorMessage: 'Error al cargar los miembros.',
          );
        }
      }
    });

    return const MembersState(isLoading: true);
  }

  /// Updates a non-owner member's role between admin and member.
  Future<void> updateRole({
    required String userId,
    required HouseholdRole newRole,
  }) async {
    final householdId =
        ref.read(householdControllerProvider).activeHousehold?.household.id;
    if (householdId == null || newRole == HouseholdRole.owner) {
      return;
    }

    await ref.read(householdGatewayProvider).updateMemberRole(
          householdId: householdId,
          userId: userId,
          newRole: newRole,
        );

    state = MembersState(
      members: [
        for (final member in state.members)
          if (member.userId == userId)
            member.copyWith(role: newRole)
          else
            member,
      ],
      isLoading: false,
    );
  }

  /// Removes a non-owner member from the active household.
  Future<void> removeMember(String userId) async {
    final householdId =
        ref.read(householdControllerProvider).activeHousehold?.household.id;
    if (householdId == null) return;

    await ref.read(householdGatewayProvider).removeMember(
          householdId: householdId,
          userId: userId,
        );

    state = MembersState(
      members: [
        for (final member in state.members)
          if (member.userId != userId) member,
      ],
      isLoading: false,
    );
  }

  /// Updates the cached avatar URL for a household member in memory.
  void updateMemberAvatar(String userId, String? avatarUrl) {
    state = MembersState(
      members: [
        for (final member in state.members)
          if (member.userId == userId)
            member.copyWith(
              avatarUrl: avatarUrl,
              clearAvatarUrl: avatarUrl == null,
            )
          else
            member,
      ],
      isLoading: state.isLoading,
      errorMessage: state.errorMessage,
    );
  }
}

final membersControllerProvider =
    NotifierProvider<MembersController, MembersState>(MembersController.new);
