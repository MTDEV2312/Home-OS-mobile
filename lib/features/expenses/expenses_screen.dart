import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/expenses/expenses_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Screen displaying monthly expenses and budget summary for the active household.
class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(expensesControllerProvider);
      if (!state.isLoading) {
        ref.read(expensesControllerProvider.notifier).refresh();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(expensesControllerProvider);
    final controller = ref.read(expensesControllerProvider.notifier);
    final periodExpenses = state.periodExpenses;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      key: const Key('expenses_screen'),
      appBar: AppBar(
        title: const Text('Gastos'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
        actions: [
          IconButton(
            key: const Key('expenses_refresh_button'),
            tooltip: 'Actualizar',
            onPressed: () => controller.refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: state.isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: () => controller.refresh(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  children: [
                    Card(
                      elevation: 0,
                      color: colors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(color: colors.outlineVariant),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                IconButton(
                                  key: const Key('expenses_prev_month_button'),
                                  tooltip: 'Mes anterior',
                                  onPressed: controller.previousMonth,
                                  icon: const Icon(Icons.chevron_left),
                                ),
                                Expanded(
                                  child: Center(
                                    child: Text(
                                      state.selectedPeriodLabel,
                                      key: const Key('expenses_period_label'),
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  key: const Key('expenses_next_month_button'),
                                  tooltip: 'Mes siguiente',
                                  onPressed: controller.nextMonth,
                                  icon: const Icon(Icons.chevron_right),
                                ),
                              ],
                            ),
                            if (!state.isCurrentMonth)
                              Align(
                                alignment: Alignment.center,
                                child: TextButton.icon(
                                  key: const Key(
                                    'expenses_current_month_button',
                                  ),
                                  onPressed: controller.resetToCurrentMonth,
                                  icon: const Icon(Icons.today, size: 16),
                                  label: const Text('Volver a mes actual'),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _ExpenseMetricCard(
                            key: const Key('expenses_metric_budget'),
                            label: 'Presupuesto',
                            value: state.periodBudget > 0
                                ? _formatAmount(state.periodBudget)
                                : 'Sin límite',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ExpenseMetricCard(
                            key: const Key('expenses_metric_spent'),
                            label: 'Gastado',
                            value: _formatAmount(state.periodSpent),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _ExpenseMetricCard(
                            key: const Key('expenses_metric_available'),
                            label: 'Disponible',
                            value: state.periodBudget > 0
                                ? _formatAmount(state.periodAvailable)
                                : '—',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ExpenseMetricCard(
                            key: const Key('expenses_metric_daily_avg'),
                            label: 'Promedio diario',
                            value: _formatAmount(
                              state.periodDailyAverage.toDouble(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (state.periodBudget > 0) ...[
                      const SizedBox(height: 12),
                      Card(
                        key: const Key('expenses_budget_progress'),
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
                                    'Consumo de ${state.selectedPeriodLabel}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    '${state.budgetUsedPercent}% utilizado',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: state.budgetUsedPercent > 100
                                              ? colors.error
                                              : colors.onSurface,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              LinearProgressIndicator(
                                value: state.budgetProgress,
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(3),
                                color: state.budgetUsedPercent > 100
                                    ? colors.error
                                    : colors.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      'Gastos de ${state.selectedPeriodLabel}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (periodExpenses.isEmpty)
                      Card(
                        elevation: 0,
                        color: colors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              'No hay gastos en ${state.selectedPeriodLabel}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      for (final expense in periodExpenses) ...[
                        Card(
                          elevation: 0,
                          color: colors.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: BorderSide(color: colors.outlineVariant),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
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
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${_formatShortDate(expense.date)} · ${expense.categoryName ?? 'Varios'}',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  _formatAmount(expense.amount),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                  ],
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

  static String _formatShortDate(String isoDate) {
    final datePart = isoDate.split('T').first;
    final parts = datePart.split('-');
    if (parts.length == 3) {
      return '${parts[2]}/${parts[1]}/${parts[0]}';
    }
    return isoDate;
  }
}

class _ExpenseMetricCard extends StatelessWidget {
  const _ExpenseMetricCard({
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
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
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
