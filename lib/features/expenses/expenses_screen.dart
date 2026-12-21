import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
import 'package:home_os_mobile/features/expenses/expense_pdf_report.dart';
import 'package:home_os_mobile/features/expenses/expenses_controller.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/members/members_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Screen displaying monthly expenses and budget summary for the active household.
class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  bool _isExportingPdf = false;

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
    ref.watch(membersControllerProvider);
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
            key: const Key('export_expenses_pdf_button'),
            tooltip: 'Reporte PDF',
            onPressed: _isExportingPdf ? null : () => _exportMonthlyPdf(state),
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
          IconButton(
            key: const Key('expenses_refresh_button'),
            tooltip: 'Actualizar',
            onPressed: () => controller.refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('new_expense_button'),
        tooltip: 'Nuevo gasto',
        onPressed: () => _showExpenseDialog(context, state),
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: state.isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: () => controller.refresh(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
                  children: [
                    if (state.isOffline) ...[
                      Container(
                        key: const Key('expenses_offline_banner'),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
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
                              size: 16,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Modo sin conexión · Mostrando datos guardados',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (state.pendingSyncCount > 0) ...[
                      Container(
                        key: const Key('expenses_pending_sync_banner'),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.sync, size: 16, color: colors.onSurface),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                state.pendingSyncCount == 1
                                    ? '1 cambio pendiente de sincronizar'
                                    : '${state.pendingSyncCount} cambios pendientes de sincronizar',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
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
                            Padding(
                              padding: const EdgeInsets.only(top: 4, bottom: 4),
                              child: Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  if (!state.isCurrentMonth)
                                    TextButton.icon(
                                      key: const Key(
                                        'expenses_current_month_button',
                                      ),
                                      onPressed: controller.resetToCurrentMonth,
                                      icon: const Icon(Icons.today, size: 16),
                                      label: const Text('Volver a mes actual'),
                                    ),
                                  OutlinedButton.icon(
                                    key: const Key('edit_budget_button'),
                                    onPressed: () =>
                                        _showBudgetDialog(context, state),
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 16,
                                    ),
                                    label: const Text('Editar presupuesto'),
                                  ),
                                ],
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
                                IconButton(
                                  key: Key('expense_edit_${expense.id}'),
                                  tooltip: 'Editar gasto',
                                  onPressed: () => _showExpenseDialog(
                                    context,
                                    state,
                                    initialExpense: expense,
                                  ),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                  ),
                                ),
                                IconButton(
                                  key: Key('expense_delete_${expense.id}'),
                                  tooltip: 'Eliminar gasto',
                                  onPressed: () =>
                                      _confirmDeleteExpense(context, expense),
                                  icon: Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: colors.error,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    const SizedBox(height: 20),
                    Text(
                      'Historial de los últimos 6 meses',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      key: const Key('expenses_history_section'),
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final entry in state.historyLast6Months) ...[
                            _HistoryMonthCard(
                              key: Key(
                                'expenses_history_card_${entry.periodKey}',
                              ),
                              entry: entry,
                              isSelected:
                                  entry.periodKey == state.selectedPeriodKey,
                              onTap: () => controller.selectPeriod(
                                entry.year,
                                entry.month,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    _TrendChartCard(
                      key: const Key('expenses_trend_chart_card'),
                      points: state.monthlyTrend,
                    ),
                    const SizedBox(height: 12),
                    _CategoryChartCard(
                      key: const Key('expenses_category_chart_card'),
                      periodLabel: state.selectedPeriodLabel,
                      entries: state.categoryBreakdown,
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _exportMonthlyPdf(ExpensesState state) async {
    if (_isExportingPdf) return;
    setState(() => _isExportingPdf = true);
    try {
      final householdName =
          ref.read(householdControllerProvider).activeHousehold?.household.name ??
          'Hogar';
      final currentUser = ref.read(currentAuthUserProvider);
      final members = ref.read(membersControllerProvider).members;
      final memberNamesById = <String, String>{
        for (final m in members)
          m.userId: m.name.trim().isNotEmpty ? m.name.trim() : m.email,
      };
      String resolvePayer(String? payerId) {
        if (payerId == null || payerId.isEmpty) return 'Miembro';
        if (currentUser != null && payerId == currentUser.id) return 'Tú';
        return memberNamesById[payerId] ?? 'Miembro';
      }

      final reportData = MonthlyExpenseReportData(
        householdName: householdName,
        periodLabel: state.selectedPeriodLabel,
        periodKey: state.selectedPeriodKey,
        allocatedBudget: state.periodBudget,
        totalSpent: state.periodSpent,
        remainingBudget: state.periodAvailable,
        usedPercentage: state.budgetUsedPercent,
        generatedAt: ref.read(clockProvider)(),
        categoryBreakdown: state.categoryBreakdown,
        expenses: [
          for (final e in state.periodExpenses)
            MonthlyExpenseReportRow(
              date: _formatShortDate(e.date),
              category: e.categoryName ?? 'Varios',
              description: e.description,
              paidBy: resolvePayer(e.payerId),
              amount: e.amount,
            ),
        ],
      );
      final bytes = await buildMonthlyExpenseReportPdf(reportData);
      await ref
          .read(expenseReportExporterProvider)
          .exportPdf(
            bytes: bytes,
            filename: 'reporte-gastos-${state.selectedPeriodKey}.pdf',
          );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo generar el reporte PDF.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExportingPdf = false);
      }
    }
  }

  Future<void> _showExpenseDialog(
    BuildContext context,
    ExpensesState state, {
    ExpenseModel? initialExpense,
  }) {
    final currentUser = ref.read(currentAuthUserProvider);
    final members = ref.read(membersControllerProvider).members;
    final now = ref.read(clockProvider)();
    return showDialog<void>(
      context: context,
      builder: (_) => _ExpenseFormDialog(
        categories: state.categories,
        currentUser: currentUser,
        members: members,
        initialDate: now,
        initialExpense: initialExpense,
        onSave: (input) => initialExpense == null
            ? ref.read(expensesControllerProvider.notifier).createExpense(input)
            : ref
                  .read(expensesControllerProvider.notifier)
                  .updateExpense(initialExpense, input),
      ),
    );
  }

  Future<void> _showBudgetDialog(BuildContext context, ExpensesState state) {
    return showDialog<void>(
      context: context,
      builder: (_) => _BudgetFormDialog(
        periodLabel: state.selectedPeriodLabel,
        initialAmount: state.periodBudget,
        onSave: (amount) => ref
            .read(expensesControllerProvider.notifier)
            .setMonthlyBudget(amount),
      ),
    );
  }

  Future<void> _confirmDeleteExpense(
    BuildContext context,
    ExpenseModel expense,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar gasto'),
        content: Text(
          '¿Deseas eliminar "${expense.description}"? Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            key: const Key('cancel_delete_expense_button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirm_delete_expense_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref.read(expensesControllerProvider.notifier).deleteExpense(expense);
    }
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

const _categoryChartColors = <Color>[
  Color(0xFF9D9652),
  Color(0xFFC7CDBE),
  Color(0xFFBBD9DC),
  Color(0xFFE5DCC8),
  Color(0xFFC97963),
  Color(0xFF8B9682),
];

class _TrendChartCard extends StatelessWidget {
  const _TrendChartCard({super.key, required this.points});

  final List<MonthlyTrendPoint> points;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final maxTotal = points.fold<double>(
      0,
      (best, p) => p.total > best ? p.total : best,
    );

    return Card(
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
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tendencia histórica general',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Evolución mensual consolidada',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                Icon(
                  Icons.trending_up,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (points.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    'No hay suficientes datos de gastos para graficar tendencias.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                height: 160,
                child: LineChart(
                  LineChartData(
                    minX: 0,
                    maxX: points.length == 1
                        ? 1
                        : (points.length - 1).toDouble(),
                    minY: 0,
                    maxY: maxTotal > 0 ? maxTotal * 1.15 : 100,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: 1,
                          reservedSize: 24,
                          getTitlesWidget: (value, meta) {
                            final idx = value.round();
                            if (idx < 0 ||
                                idx >= points.length ||
                                (value - idx).abs() > 0.01) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                points[idx].shortMonth,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: [
                          for (var i = 0; i < points.length; i++)
                            FlSpot(i.toDouble(), points[i].total),
                        ],
                        isCurved: points.length > 2,
                        color: colors.primary,
                        barWidth: 2,
                        dotData: FlDotData(show: points.length == 1),
                        belowBarData: BarAreaData(
                          show: true,
                          color: colors.primary.withValues(alpha: 0.16),
                        ),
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
}

class _CategoryChartCard extends StatelessWidget {
  const _CategoryChartCard({
    super.key,
    required this.periodLabel,
    required this.entries,
  });

  final String periodLabel;
  final List<CategoryBreakdownEntry> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final maxAmount = entries.fold<double>(
      0,
      (best, e) => e.amount > best ? e.amount : best,
    );

    return Card(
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
            Text(
              'Por categoría',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              periodLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    'Sin gastos en $periodLabel',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else ...[
              SizedBox(
                height: 140,
                child: BarChart(
                  BarChartData(
                    minY: 0,
                    maxY: maxAmount > 0 ? maxAmount * 1.15 : 100,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 24,
                          getTitlesWidget: (value, meta) {
                            final idx = value.round();
                            if (idx < 0 || idx >= entries.length) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: SizedBox(
                                width: 64,
                                child: Text(
                                  entries[idx].name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < entries.length; i++)
                        BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: entries[i].amount,
                              width: 18,
                              color: _categoryChartColors[
                                  i % _categoryChartColors.length],
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(3),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < entries.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _categoryChartColors[
                              i % _categoryChartColors.length],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          entries[i].name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _ExpensesScreenState._formatAmount(entries[i].amount),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _HistoryMonthCard extends StatelessWidget {
  const _HistoryMonthCard({
    super.key,
    required this.entry,
    required this.isSelected,
    required this.onTap,
  });

  final MonthlyHistoryEntry entry;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final countLabel = entry.count == 1 ? '1 gasto' : '${entry.count} gastos';

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        width: 188,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? colors.surfaceContainer : colors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? colors.onSurface : colors.outlineVariant,
            width: isSelected ? 1.4 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    entry.shortLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (isSelected)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.onSurface,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Activo',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: colors.surface,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _historyRow(
              theme,
              colors,
              'Gastado',
              _ExpensesScreenState._formatAmount(entry.spent),
              valueColor: colors.onSurface,
            ),
            const SizedBox(height: 2),
            _historyRow(
              theme,
              colors,
              'Presup.',
              entry.budget > 0
                  ? _ExpensesScreenState._formatAmount(entry.budget)
                  : '—',
            ),
            const SizedBox(height: 2),
            _historyRow(
              theme,
              colors,
              'Restante',
              entry.budget > 0
                  ? _ExpensesScreenState._formatAmount(entry.remaining)
                  : '—',
              valueColor: entry.budget > 0 && entry.remaining <= 0
                  ? colors.error
                  : null,
            ),
            const SizedBox(height: 6),
            Divider(height: 1, color: colors.outlineVariant),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  countLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                Text(
                  '${entry.usedPercent}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: entry.usedPercent > 100
                        ? colors.error
                        : colors.primary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _historyRow(
    ThemeData theme,
    ColorScheme colors,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: valueColor ?? colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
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

class _ExpenseFormDialog extends StatefulWidget {
  const _ExpenseFormDialog({
    required this.categories,
    required this.currentUser,
    required this.members,
    required this.initialDate,
    this.initialExpense,
    required this.onSave,
  });

  final List<ExpenseCategoryModel> categories;
  final AuthUser? currentUser;
  final List<HouseholdMemberDetails> members;
  final DateTime initialDate;
  final ExpenseModel? initialExpense;
  final Future<void> Function(CreateExpenseInput input) onSave;

  @override
  State<_ExpenseFormDialog> createState() => _ExpenseFormDialogState();
}

class _ExpenseFormDialogState extends State<_ExpenseFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _dateController;
  late String _selectedCategoryValue;
  late String _selectedPayerId;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialExpense;
    _amountController = TextEditingController(
      text: initial == null
          ? ''
          : (initial.amount == initial.amount.roundToDouble()
                ? initial.amount.toInt().toString()
                : initial.amount.toString()),
    );
    _descriptionController = TextEditingController(
      text: initial?.description ?? '',
    );
    final d = widget.initialDate;
    final defaultDate =
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    _dateController = TextEditingController(
      text: initial != null && initial.date.isNotEmpty
          ? initial.date.split('T').first
          : defaultDate,
    );

    if (widget.categories.isNotEmpty) {
      String? matchedId;
      if (initial != null) {
        for (final c in widget.categories) {
          if (c.id == initial.categoryId ||
              (initial.categoryName != null &&
                  c.name == initial.categoryName)) {
            matchedId = c.id;
            break;
          }
        }
      }
      _selectedCategoryValue = matchedId ?? widget.categories.first.id;
    } else {
      final matchedName =
          initial?.categoryName != null &&
              defaultExpenseCategories.contains(initial!.categoryName)
          ? initial.categoryName!
          : defaultExpenseCategories.first;
      _selectedCategoryValue = matchedName;
    }

    final validPayerIds = <String>{
      if (widget.currentUser != null) widget.currentUser!.id,
      for (final m in widget.members) m.userId,
    };
    if (initial?.payerId != null && validPayerIds.contains(initial!.payerId)) {
      _selectedPayerId = initial.payerId!;
    } else {
      _selectedPayerId =
          widget.currentUser?.id ??
          (widget.members.isNotEmpty ? widget.members.first.userId : '');
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final rawAmount = _amountController.text.trim().replaceAll(',', '.');
    final amount = double.tryParse(rawAmount) ?? 0;

    String? categoryId;
    String? categoryName;
    if (widget.categories.isNotEmpty) {
      for (final c in widget.categories) {
        if (c.id == _selectedCategoryValue) {
          categoryId = c.id;
          categoryName = c.name;
          break;
        }
      }
    } else {
      categoryName = _selectedCategoryValue;
    }

    final rawDate = _dateController.text.trim();
    final isoDate = rawDate.isNotEmpty
        ? '${rawDate}T12:00:00.000Z'
        : widget.initialDate.toUtc().toIso8601String();

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    try {
      await widget.onSave(
        CreateExpenseInput(
          amount: amount,
          description: _descriptionController.text.trim(),
          date: isoDate,
          payerId: _selectedPayerId,
          categoryId: categoryId,
          categoryName: categoryName,
        ),
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on ExpenseFailure catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = 'No se pudo guardar el gasto.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = widget.currentUser?.id;
    final otherMembers = [
      for (final m in widget.members)
        if (m.userId != currentUserId) m,
    ];
    final payerItems = <DropdownMenuItem<String>>[
      if (currentUserId != null)
        DropdownMenuItem(
          value: currentUserId,
          child: Text(
            'Tú (${widget.currentUser?.name?.trim().isNotEmpty == true ? widget.currentUser!.name!.trim() : widget.currentUser!.email})',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      for (final m in otherMembers)
        DropdownMenuItem(
          value: m.userId,
          child: Text(
            m.name.trim().isNotEmpty ? m.name.trim() : m.email,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];

    return AlertDialog(
      title: Text(
        widget.initialExpense == null ? 'Registrar gasto' : 'Editar gasto',
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('expense_amount_field'),
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Monto',
                  prefixText: '\$ ',
                ),
                validator: (value) {
                  final parsed = double.tryParse(
                    (value ?? '').trim().replaceAll(',', '.'),
                  );
                  if (parsed == null || parsed <= 0) {
                    return 'Ingresa un monto válido';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('expense_description_field'),
                controller: _descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Descripción',
                ),
                validator: (value) {
                  if ((value ?? '').trim().isEmpty) {
                    return 'La descripción es requerida';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const Key('expense_category_field'),
                initialValue: _selectedCategoryValue,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Categoría',
                ),
                items: widget.categories.isNotEmpty
                    ? [
                        for (final c in widget.categories)
                          DropdownMenuItem(
                            value: c.id,
                            child: Text(
                              c.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ]
                    : [
                        for (final name in defaultExpenseCategories)
                          DropdownMenuItem(
                            value: name,
                            child: Text(
                              name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _selectedCategoryValue = value);
                  }
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const Key('expense_payer_field'),
                initialValue: _selectedPayerId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Pagado por',
                ),
                items: payerItems,
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _selectedPayerId = value);
                  }
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('expense_date_field'),
                controller: _dateController,
                decoration: const InputDecoration(
                  labelText: 'Fecha (AAAA-MM-DD)',
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('save_expense_button'),
          onPressed: _isSaving ? null : _submit,
          child: Text(
            widget.initialExpense == null
                ? 'Guardar gasto'
                : 'Guardar cambios',
          ),
        ),
      ],
    );
  }
}

class _BudgetFormDialog extends StatefulWidget {
  const _BudgetFormDialog({
    required this.periodLabel,
    required this.initialAmount,
    required this.onSave,
  });

  final String periodLabel;
  final double initialAmount;
  final Future<void> Function(double amount) onSave;

  @override
  State<_BudgetFormDialog> createState() => _BudgetFormDialogState();
}

class _BudgetFormDialogState extends State<_BudgetFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.initialAmount > 0
          ? (widget.initialAmount == widget.initialAmount.roundToDouble()
                ? widget.initialAmount.toInt().toString()
                : widget.initialAmount.toString())
          : '',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final parsed =
        double.tryParse(_amountController.text.trim().replaceAll(',', '.')) ??
        0;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    try {
      await widget.onSave(parsed);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on ExpenseFailure catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = 'No se pudo guardar el presupuesto.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Presupuesto de ${widget.periodLabel}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('budget_amount_field'),
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Monto mensual asignado',
                prefixText: '\$ ',
              ),
              validator: (value) {
                final parsed = double.tryParse(
                  (value ?? '').trim().replaceAll(',', '.'),
                );
                if (parsed == null || parsed <= 0) {
                  return 'Ingresa un presupuesto válido';
                }
                return null;
              },
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('save_budget_button'),
          onPressed: _isSaving ? null : _submit,
          child: const Text('Asignar'),
        ),
      ],
    );
  }
}
