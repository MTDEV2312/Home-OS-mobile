import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/core/widgets/user_avatar.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/households/invite_household_dialog.dart';
import 'package:home_os_mobile/features/members/members_controller.dart';
import 'package:home_os_mobile/features/settings/settings_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Screen listing members of the active household.
class MembersScreen extends ConsumerWidget {
  const MembersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(membersControllerProvider);
    final settingsState = ref.watch(settingsControllerProvider);
    final activeHousehold = ref.watch(householdControllerProvider).activeHousehold;
    final currentUserId = ref.watch(currentAuthUserProvider)?.id;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canInvite = activeHousehold != null &&
        activeHousehold.household.inviteCode.isNotEmpty;
    final canManage = activeHousehold != null &&
        (activeHousehold.role == HouseholdRole.owner ||
            activeHousehold.role == HouseholdRole.admin);

    return Scaffold(
      key: const Key('members_screen'),
      appBar: AppBar(
        title: const Text('Miembros'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
        actions: [
          if (canInvite)
            TextButton.icon(
              key: const Key('invite_member_button'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => InviteHouseholdDialog(
                  household: activeHousehold.household,
                ),
              ),
              icon: const Icon(Icons.person_add_outlined),
              label: const Text('Invitar'),
            ),
        ],
      ),
      body: SafeArea(
        child: state.isLoading
            ? const Center(child: CircularProgressIndicator())
            : state.errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        state.errorMessage!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.error,
                        ),
                      ),
                    ),
                  )
                : state.members.isEmpty
                    ? const Center(
                        child: Text('No hay miembros registrados'),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(20),
                        itemCount: state.members.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final member = state.members[index];
                          final displayName = member.name.trim().isNotEmpty
                              ? member.name.trim()
                              : member.email.split('@').first;
                          final isCurrentUser = member.userId == currentUserId;
                          final effectivePreviewBytes = isCurrentUser
                              ? settingsState.avatarPreviewBytes
                              : null;
                          final effectiveAvatarUrl = isCurrentUser
                              ? (settingsState.avatarCleared
                                    ? null
                                    : (settingsState.avatarUrl ??
                                          member.avatarUrl))
                              : member.avatarUrl;
                          final canManageMember = canManage &&
                              member.role != HouseholdRole.owner &&
                              member.userId != currentUserId;

                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: colors.outlineVariant),
                            ),
                            child: Row(
                              children: [
                                UserAvatar(
                                  name: displayName,
                                  email: member.email,
                                  avatarUrl: effectiveAvatarUrl,
                                  previewBytes: effectivePreviewBytes,
                                  backgroundColor: colors.primaryContainer,
                                  foregroundColor: colors.onPrimaryContainer,
                                  imageKey: Key(
                                    'member_avatar_memory_${member.userId}',
                                  ),
                                  networkImageKey: Key(
                                    'member_avatar_network_${member.userId}',
                                  ),
                                  initialsKey: Key(
                                    'member_avatar_initials_${member.userId}',
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        displayName,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        member.email,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (canManageMember)
                                  PopupMenuButton<HouseholdRole>(
                                    key: Key(
                                      'member_role_selector_${member.userId}',
                                    ),
                                    initialValue: member.role,
                                    onSelected: (role) {
                                      if (role == member.role) return;
                                      ref
                                          .read(
                                            membersControllerProvider.notifier,
                                          )
                                          .updateRole(
                                            userId: member.userId,
                                            newRole: role,
                                          );
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: HouseholdRole.admin,
                                        child: Text('Administrador'),
                                      ),
                                      PopupMenuItem(
                                        value: HouseholdRole.member,
                                        child: Text('Miembro'),
                                      ),
                                    ],
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: colors.outlineVariant,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            member.role.label,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.expand_more,
                                            size: 16,
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                else
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.primaryContainer,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      member.role.label,
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: colors.onPrimaryContainer,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                if (canManageMember)
                                  IconButton(
                                    key: Key('remove_member_${member.userId}'),
                                    tooltip: 'Expulsar miembro',
                                    icon: Icon(
                                      Icons.person_remove_outlined,
                                      color: colors.error,
                                    ),
                                    onPressed: () => _confirmRemoveMember(
                                      context,
                                      ref,
                                      member,
                                      displayName,
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
      ),
    );
  }

  Future<void> _confirmRemoveMember(
    BuildContext context,
    WidgetRef ref,
    HouseholdMemberDetails member,
    String displayName,
  ) async {
    final colors = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          key: const Key('confirm_remove_member_dialog'),
          title: const Text('Expulsar miembro'),
          content: Text(
            '¿Seguro que querés expulsar a $displayName de este hogar?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('confirm_remove_member_button'),
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Expulsar'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await ref
          .read(membersControllerProvider.notifier)
          .removeMember(member.userId);
    }
  }
}
