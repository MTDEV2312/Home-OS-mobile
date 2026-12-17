import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Minimal authenticated home view displaying active household and session details.
class AuthenticatedHomeScreen extends ConsumerWidget {
  const AuthenticatedHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final householdState = ref.watch(householdControllerProvider);
    if (householdState.isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final user = ref.watch(authGatewayProvider).currentUser;
    final activeHousehold = householdState.activeHousehold;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final displayName = user?.name?.trim();

    return Scaffold(
      key: const Key('auth_home_screen'),
      appBar: AppBar(
        title: const Text('HomeOS'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (activeHousehold != null) ...[
              Card(
                elevation: 0,
                color: colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Hogar activo',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        activeHousehold.household.name,
                        key: const Key('active_household_name'),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        activeHousehold.role.label,
                        key: const Key('active_household_role'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        key: const Key('household_switcher_button'),
                        onPressed: () =>
                            _showHouseholdSwitcher(context, ref, householdState),
                        icon: const Icon(Icons.swap_horiz),
                        label: const Text('Cambiar hogar'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('open_members_button'),
                        onPressed: () => context.go('/members'),
                        icon: const Icon(Icons.group_outlined),
                        label: const Text('Miembros'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Card(
              elevation: 0,
              color: colors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Sesión activa',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (displayName != null && displayName.isNotEmpty) ...[
                      Text(
                        displayName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    if (user != null)
                      Text(
                        user.email,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      key: const Key('logout_button'),
                      onPressed: () => ref.read(authGatewayProvider).signOut(),
                      icon: const Icon(Icons.logout),
                      label: const Text('Cerrar sesión'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showHouseholdSwitcher(
    BuildContext context,
    WidgetRef ref,
    HouseholdState householdState,
  ) {
    final activeId = householdState.activeHousehold?.household.id;

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Text(
                    'Tus hogares',
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ),
                for (final item in householdState.households)
                  ListTile(
                    key: Key('household_option_${item.household.id}'),
                    title: Text(item.household.name),
                    subtitle: Text(item.role.label),
                    trailing: item.household.id == activeId
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      ref
                          .read(householdControllerProvider.notifier)
                          .switchHousehold(item.household.id);
                    },
                  ),
                const Divider(),
                ListTile(
                  key: const Key('create_additional_household_button'),
                  leading: const Icon(Icons.add_home_outlined),
                  title: const Text('Crear nuevo hogar'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.go('/household-setup?new=1');
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
