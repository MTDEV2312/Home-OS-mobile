import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_controller.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/notifications/notifications_controller.dart';
import 'package:home_os_mobile/features/notifications/notifications_panel.dart';
import 'package:home_os_mobile/features/tasks/task_detail_sheet.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';
import 'package:material_ui/material_ui.dart';

/// Home dashboard displaying active household summary, metrics, tasks, and expenses.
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
    final dashboardState = ref.watch(dashboardControllerProvider);
    final notificationsState = ref.watch(notificationsControllerProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final displayName = user?.name?.trim();
    final recentExpenses = dashboardState.currentMonthExpenses.take(4).toList();

    return Scaffold(
      key: const Key('auth_home_screen'),
      appBar: AppBar(
        title: const Text('HomeOS'),
        actions: [
          IconButton(
            key: const Key('open_notifications_button'),
            tooltip: 'Notificaciones',
            onPressed: () => showNotificationsPanel(context),
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.notifications_outlined),
                if (notificationsState.unreadCount > 0)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      decoration: BoxDecoration(
                        color: colors.error,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${notificationsState.unreadCount}',
                        key: const Key('notifications_unread_badge'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onError,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            key: const Key('dashboard_refresh_button'),
            tooltip: 'Actualizar',
            onPressed: () =>
                ref.read(dashboardControllerProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            key: const Key('open_settings_button'),
            tooltip: 'Configuración',
            onPressed: () => context.go('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
          IconButton(
            key: const Key('logout_button'),
            tooltip: 'Cerrar sesión',
            onPressed: () => ref.read(authGatewayProvider).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () =>
              ref.read(dashboardControllerProvider.notifier).refresh(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (dashboardState.isOffline) ...[
                  Container(
                    key: const Key('offline_banner'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainer,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.cloud_off_outlined,
                          size: 18,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Modo sin conexión · Mostrando datos guardados',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (user != null) ...[
                  if (displayName != null && displayName.isNotEmpty)
                    Text(
                      displayName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Text(
                    user.email,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (activeHousehold != null) ...[
                  Card(
                    elevation: 0,
                    color: colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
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
                          const SizedBox(height: 8),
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
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                key: const Key('household_switcher_button'),
                                onPressed: () => _showHouseholdSwitcher(
                                  context,
                                  ref,
                                  householdState,
                                ),
                                icon: const Icon(Icons.swap_horiz),
                                label: const Text('Cambiar hogar'),
                              ),
                              OutlinedButton.icon(
                                key: const Key('open_residence_button'),
                                onPressed: () => context.go('/residence'),
                                icon: const Icon(Icons.home_work_outlined),
                                label: const Text('Mi residencia'),
                              ),
                              OutlinedButton.icon(
                                key: const Key('open_members_button'),
                                onPressed: () => context.go('/members'),
                                icon: const Icon(Icons.group_outlined),
                                label: const Text('Miembros'),
                              ),
                              OutlinedButton.icon(
                                key: const Key('open_tasks_button'),
                                onPressed: () => context.go('/tasks'),
                                icon: const Icon(Icons.task_alt),
                                label: const Text('Tareas'),
                              ),
                              OutlinedButton.icon(
                                key: const Key('open_shopping_button'),
                                onPressed: () => context.go('/shopping'),
                                icon: const Icon(Icons.shopping_cart_outlined),
                                label: const Text('Compras'),
                              ),
                              OutlinedButton.icon(
                                key: const Key('open_expenses_button'),
                                onPressed: () => context.go('/expenses'),
                                icon: const Icon(Icons.receipt_long_outlined),
                                label: const Text('Gastos'),
                              ),
                              OutlinedButton.icon(
                                key: const Key('open_inventory_button'),
                                onPressed: () => context.go('/inventory'),
                                icon: const Icon(Icons.inventory_2_outlined),
                                label: const Text('Inventario'),
                              ),
                              OutlinedButton.icon(
                                key: const Key('open_maintenance_button'),
                                onPressed: () => context.go('/maintenance'),
                                icon: const Icon(Icons.build_outlined),
                                label: const Text('Mantenimiento'),
                              ),
                              OutlinedButton.icon(
                                key: const Key('open_documents_button'),
                                onPressed: () => context.go('/documents'),
                                icon: const Icon(Icons.folder_outlined),
                                label: const Text('Documentos'),
                              ),
                              OutlinedButton.icon(
                                key: const Key('open_reports_button'),
                                onPressed: () => context.go('/reports'),
                                icon: const Icon(Icons.bar_chart_outlined),
                                label: const Text('Reportes'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (dashboardState.isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else ...[
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 1.65,
                      children: [
                        _MetricCard(
                          key: const Key('metric_pending_tasks'),
                          label: 'Tareas pendientes',
                          value: '${dashboardState.pendingTasksCount}',
                        ),
                        _MetricCard(
                          key: const Key('metric_monthly_expenses'),
                          label: 'Gastos del mes',
                          value:
                              '${dashboardState.currentMonthExpenses.length}',
                        ),
                        _MetricCard(
                          key: const Key('metric_monthly_budget'),
                          label: 'Presupuesto mensual',
                          value: dashboardState.monthlyBudget > 0
                              ? _formatAmount(dashboardState.monthlyBudget)
                              : 'Sin definir',
                        ),
                        _MetricCard(
                          key: const Key('metric_monthly_spent'),
                          label: 'Gastado este mes',
                          value: _formatAmount(dashboardState.monthlySpent),
                        ),
                      ],
                    ),
                    if (dashboardState.monthlyBudget > 0) ...[
                      const SizedBox(height: 12),
                      Card(
                        elevation: 0,
                        color: colors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Progreso del presupuesto',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    '${(dashboardState.budgetProgress * 100).round()}%',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              LinearProgressIndicator(
                                value: dashboardState.budgetProgress,
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(3),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Disponible: ${_formatAmount(dashboardState.availableBudget)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    _DashboardSectionCard(
                      title: 'Tareas pendientes',
                      emptyMessage: 'No hay tareas pendientes.',
                      children: [
                        for (final task in dashboardState.pendingTasks)
                          InkWell(
                            key: Key('dashboard_task_open_detail_${task.id}'),
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => showTaskDetailSheet(
                              context,
                              initialTask: HouseholdTask(
                                id: task.id,
                                householdId: task.householdId,
                                title: task.title,
                                description: task.description,
                                priority: task.priority,
                                status: task.status,
                                dueDate: task.dueDate,
                                assignedTo: task.assignedTo,
                                isRecurring: task.isRecurring,
                                recurrenceRule: task.recurrenceRule,
                                updatedAt: task.updatedAt,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 6,
                                horizontal: 2,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      task.title,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w500,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.primaryContainer,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      task.priorityLabel,
                                      style: theme.textTheme.labelSmall,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.chevron_right,
                                    size: 18,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _DashboardSectionCard(
                      title: 'Gastos recientes',
                      emptyMessage: 'No hay gastos registrados este mes.',
                      children: [
                        for (final expense in recentExpenses)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        expense.description,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w500,
                                            ),
                                      ),
                                      Text(
                                        expense.categoryName ?? 'General',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  _formatAmount(expense.amount),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _formatAmount(double amount) {
    if (amount == amount.roundToDouble()) {
      return '\$ ${amount.toInt()}';
    }
    return '\$ ${amount.toStringAsFixed(2)}';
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
          child: SingleChildScrollView(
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
                ListTile(
                  key: const Key('join_additional_household_button'),
                  leading: const Icon(Icons.qr_code_scanner_outlined),
                  title: const Text('Unirme a un hogar'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.go('/household-setup?new=1&mode=join');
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

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardSectionCard extends StatelessWidget {
  const _DashboardSectionCard({
    required this.title,
    required this.emptyMessage,
    required this.children,
  });

  final String title;
  final String emptyMessage;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 10),
            if (children.isEmpty)
              Text(
                emptyMessage,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else
              ...children,
          ],
        ),
      ),
    );
  }
}
