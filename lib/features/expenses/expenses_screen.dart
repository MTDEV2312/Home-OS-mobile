import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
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
        onPressed: () => _showCreateExpenseDialog(context, state),
        child: const Icon(Icons.add),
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

  Future<void> _showCreateExpenseDialog(
    BuildContext context,
    ExpensesState state,
  ) {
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
        onSave: (input) =>
            ref.read(expensesControllerProvider.notifier).createExpense(input),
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

class _ExpenseFormDialog extends StatefulWidget {
  const _ExpenseFormDialog({
    required this.categories,
    required this.currentUser,
    required this.members,
    required this.initialDate,
    required this.onSave,
  });

  final List<ExpenseCategoryModel> categories;
  final AuthUser? currentUser;
  final List<HouseholdMemberDetails> members;
  final DateTime initialDate;
  final Future<void> Function(CreateExpenseInput input) onSave;

  @override
  State<_ExpenseFormDialog> createState() => _ExpenseFormDialogState();
}

class _ExpenseFormDialogState extends State<_ExpenseFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  late final TextEditingController _dateController;
  late String _selectedCategoryValue;
  late String _selectedPayerId;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final d = widget.initialDate;
    _dateController = TextEditingController(
      text:
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
    );
    _selectedCategoryValue = widget.categories.isNotEmpty
        ? widget.categories.first.id
        : defaultExpenseCategories.first;
    _selectedPayerId =
        widget.currentUser?.id ??
        (widget.members.isNotEmpty ? widget.members.first.userId : '');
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
      title: const Text('Registrar gasto'),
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
          child: const Text('Guardar gasto'),
        ),
      ],
    );
  }
}
