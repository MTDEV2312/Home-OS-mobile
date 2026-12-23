import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/updates/app_update_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Maps an authenticated route [location] to its bottom navigation bar index.
int navIndexForLocation(String location) {
  return switch (location) {
    '/' => 0,
    '/tasks' => 1,
    '/shopping' => 2,
    '/expenses' => 3,
    _ => 4,
  };
}

/// Opens the grouped bottom sheet listing secondary HomeOS modules.
Future<void> showMoreNavigationSheet(
  BuildContext context, {
  required String currentLocation,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      final colors = theme.colorScheme;

      Widget buildTile({
        required String keyName,
        required IconData icon,
        required String label,
        required String route,
      }) {
        final selected = currentLocation == route;
        return ListTile(
          key: Key(keyName),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          tileColor: selected ? colors.primaryContainer : null,
          leading: Icon(
            icon,
            color: selected ? colors.primary : colors.onSurfaceVariant,
          ),
          title: Text(
            label,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: colors.onSurface,
            ),
          ),
          trailing: Icon(
            Icons.chevron_right,
            size: 18,
            color: colors.onSurfaceVariant,
          ),
          onTap: () {
            Navigator.of(sheetContext).pop();
            context.go(route);
          },
        );
      }

      return SafeArea(
        key: const Key('more_navigation_sheet'),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SizedBox(width: 4),
                  Text(
                    'Más módulos',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                child: Text(
                  'GESTIÓN DEL HOGAR',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              buildTile(
                keyName: 'open_inventory_button',
                icon: Icons.inventory_2_outlined,
                label: 'Inventario',
                route: '/inventory',
              ),
              buildTile(
                keyName: 'open_maintenance_button',
                icon: Icons.build_outlined,
                label: 'Mantenimiento',
                route: '/maintenance',
              ),
              buildTile(
                keyName: 'open_documents_button',
                icon: Icons.folder_outlined,
                label: 'Documentos',
                route: '/documents',
              ),
              buildTile(
                keyName: 'open_reports_button',
                icon: Icons.bar_chart_outlined,
                label: 'Reportes',
                route: '/reports',
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                child: Text(
                  'RESIDENCIA',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              buildTile(
                keyName: 'open_members_button',
                icon: Icons.group_outlined,
                label: 'Miembros',
                route: '/members',
              ),
              buildTile(
                keyName: 'open_residence_button',
                icon: Icons.home_work_outlined,
                label: 'Mi residencia',
                route: '/residence',
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Persistent shell rendering the 5-destination horizontal bottom navigation bar.
class AppNavigationShell extends ConsumerWidget {
  const AppNavigationShell({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  void _onDestinationSelected(BuildContext context, int index) {
    switch (index) {
      case 0:
        context.go('/');
      case 1:
        context.go('/tasks');
      case 2:
        context.go('/shopping');
      case 3:
        context.go('/expenses');
      case 4:
        showMoreNavigationSheet(context, currentLocation: location);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final selectedIndex = navIndexForLocation(location);
    final updateState = ref.watch(appUpdateControllerProvider);
    final availableRelease = updateState.availableRelease;

    return Scaffold(
      body: availableRelease == null
          ? child
          : Column(
              children: [
                SafeArea(
                  bottom: false,
                  child: _AppUpdateBanner(
                    state: updateState,
                    onUpdate: () => ref
                        .read(appUpdateControllerProvider.notifier)
                        .startUpdate(),
                    onDismiss: () => ref
                        .read(appUpdateControllerProvider.notifier)
                        .dismissUpdate(),
                  ),
                ),
                Expanded(child: child),
              ],
            ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: colors.outlineVariant, width: 1),
          ),
        ),
        child: NavigationBar(
          key: const Key('app_bottom_nav_bar'),
          selectedIndex: selectedIndex,
          onDestinationSelected: (index) =>
              _onDestinationSelected(context, index),
          destinations: const [
            NavigationDestination(
              key: Key('nav_tab_home'),
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Inicio',
            ),
            NavigationDestination(
              key: Key('nav_tab_tasks'),
              icon: Icon(Icons.task_alt_outlined),
              selectedIcon: Icon(Icons.task_alt),
              label: 'Tareas',
            ),
            NavigationDestination(
              key: Key('nav_tab_shopping'),
              icon: Icon(Icons.shopping_cart_outlined),
              selectedIcon: Icon(Icons.shopping_cart),
              label: 'Compras',
            ),
            NavigationDestination(
              key: Key('nav_tab_expenses'),
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Gastos',
            ),
            NavigationDestination(
              key: Key('nav_tab_more'),
              icon: Icon(Icons.grid_view_outlined),
              selectedIcon: Icon(Icons.grid_view),
              label: 'Más',
            ),
          ],
        ),
      ),
    );
  }
}

class _AppUpdateBanner extends StatelessWidget {
  const _AppUpdateBanner({
    required this.state,
    required this.onUpdate,
    required this.onDismiss,
  });

  final AppUpdateState state;
  final VoidCallback onUpdate;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final release = state.availableRelease!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final progress = state.downloadProgress;
    final progressText = progress != null
        ? 'Descargando ${release.version.tag}... ${(progress * 100).round()}%'
        : 'Descargando ${release.version.tag}...';
    final hasRetryError =
        state.errorMessage != null && !state.needsInstallPermission;

    return Container(
      key: const Key('app_update_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        border: Border(
          bottom: BorderSide(color: colors.outlineVariant, width: 1),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.system_update_outlined,
                size: 18,
                color: colors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  state.isDownloading
                      ? progressText
                      : 'Nueva versión disponible: ${release.version.tag}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (state.isDownloading) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              key: const Key('app_update_progress_bar'),
              value: progress,
            ),
          ],
          if (state.errorMessage != null) ...[
            const SizedBox(height: 6),
            Text(
              state.errorMessage!,
              key: const Key('app_update_error_text'),
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                key: const Key('app_update_dismiss_button'),
                onPressed: state.isDownloading ? null : onDismiss,
                child: const Text('Más tarde'),
              ),
              FilledButton(
                key: const Key('app_update_install_button'),
                onPressed: state.isDownloading ? null : onUpdate,
                child: Text(hasRetryError ? 'Reintentar' : 'Actualizar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
