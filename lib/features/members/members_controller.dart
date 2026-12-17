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
}

final membersControllerProvider =
    NotifierProvider<MembersController, MembersState>(MembersController.new);
