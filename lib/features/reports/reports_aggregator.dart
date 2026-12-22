import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_gateway.dart';
import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';

const _shortMonths = [
  'Ene',
  'Feb',
  'Mar',
  'Abr',
  'May',
  'Jun',
  'Jul',
  'Ago',
  'Sep',
  'Oct',
  'Nov',
  'Dic',
];

/// Time window options for household analytics reports.
enum ReportPeriod {
  threeMonths('3m', 3),
  sixMonths('6m', 6),
  oneYear('1a', 12);

  const ReportPeriod(this.label, this.months);

  final String label;
  final int months;
}

/// Aggregated spend and reference budget for a single calendar month.
class MonthlySpendPoint {
  const MonthlySpendPoint({
    required this.monthKey,
    required this.label,
    required this.total,
    required this.budget,
  });

  final String monthKey;
  final String label;
  final double total;
  final double budget;
}

/// Aggregated task totals and completions for a single calendar month.
class MonthlyTaskPoint {
  const MonthlyTaskPoint({
    required this.monthKey,
    required this.label,
    required this.total,
    required this.completed,
  });

  final String monthKey;
  final String label;
  final int total;
  final int completed;
}

/// Frequency entry for the most added shopping list items.
class TopShoppingItemStat {
  const TopShoppingItemStat({required this.name, required this.count});

  final String name;
  final int count;
}

/// Computed report summary filtered to a [ReportPeriod].
class HouseholdReportSummary {
  const HouseholdReportSummary({
    required this.period,
    required this.expenses,
    required this.tasks,
    required this.budgetTotal,
    required this.monthlySpend,
    required this.monthlyTasks,
    required this.assetsCount,
    required this.shoppingItemsCount,
    required this.topShoppingItems,
  });

  final ReportPeriod period;
  final List<ExpenseModel> expenses;
  final List<HouseholdTask> tasks;
  final double budgetTotal;
  final List<MonthlySpendPoint> monthlySpend;
  final List<MonthlyTaskPoint> monthlyTasks;
  final int assetsCount;
  final int shoppingItemsCount;
  final List<TopShoppingItemStat> topShoppingItems;

  int get expensesCount => expenses.length;

  double get totalSpent =>
      expenses.fold(0.0, (sum, expense) => sum + expense.amount);

  double get avgMonthlySpend =>
      monthlySpend.isEmpty ? 0.0 : totalSpent / monthlySpend.length;

  int get totalTasksCount => tasks.length;

  int get completedTasksCount => tasks.where((t) => t.isCompleted).length;

  int get taskCompletionPercent => totalTasksCount == 0
      ? 0
      : ((completedTasksCount / totalTasksCount) * 100).round();

  bool get hasExportableData => expenses.isNotEmpty || tasks.isNotEmpty;
}

/// Aggregates expenses, budgets, tasks, shopping items, and assets for [period].
HouseholdReportSummary buildHouseholdReportSummary({
  required ReportPeriod period,
  required DateTime referenceDate,
  required List<ExpenseModel> expenses,
  required List<ExpenseBudgetModel> budgets,
  required List<HouseholdTask> tasks,
  required List<ShoppingItemModel> shoppingItems,
  required List<AssetModel> assets,
}) {
  final startMonth = DateTime(
    referenceDate.year,
    referenceDate.month - (period.months - 1),
    1,
  );
  final endMonth = DateTime(referenceDate.year, referenceDate.month + 1, 1);

  bool inWindow(DateTime date) =>
      !date.isBefore(startMonth) && date.isBefore(endMonth);

  final sortedBudgets = List<ExpenseBudgetModel>.of(budgets)
    ..sort((a, b) => b.startDate.compareTo(a.startDate));
  final budgetTotal = sortedBudgets.isEmpty ? 0.0 : sortedBudgets.first.amount;

  final filteredExpenses = <ExpenseModel>[];
  final spendByMonth = <String, double>{};
  for (final expense in expenses) {
    final parsed = _parseExpenseDate(expense, referenceDate);
    if (!inWindow(parsed)) continue;
    filteredExpenses.add(expense);
    final key = _monthKey(parsed);
    spendByMonth[key] = (spendByMonth[key] ?? 0.0) + expense.amount;
  }

  final spendKeys = spendByMonth.keys.toList()..sort();
  final monthlySpend = [
    for (final key in spendKeys)
      MonthlySpendPoint(
        monthKey: key,
        label: _monthLabelFromKey(key),
        total: spendByMonth[key]!,
        budget: budgetTotal,
      ),
  ];

  final filteredTasks = <HouseholdTask>[];
  final tasksByMonth = <String, ({int total, int completed})>{};
  for (final task in tasks) {
    final parsed = _parseTaskDate(task, referenceDate);
    if (!inWindow(parsed)) continue;
    filteredTasks.add(task);
    final key = _monthKey(parsed);
    final current = tasksByMonth[key] ?? (total: 0, completed: 0);
    tasksByMonth[key] = (
      total: current.total + 1,
      completed: current.completed + (task.isCompleted ? 1 : 0),
    );
  }

  final taskKeys = tasksByMonth.keys.toList()..sort();
  final monthlyTasks = [
    for (final key in taskKeys)
      MonthlyTaskPoint(
        monthKey: key,
        label: _monthLabelFromKey(key),
        total: tasksByMonth[key]!.total,
        completed: tasksByMonth[key]!.completed,
      ),
  ];

  final countsByNormalized = <String, ({String label, int count})>{};
  for (final item in shoppingItems) {
    final trimmed = item.itemName.trim();
    if (trimmed.isEmpty) continue;
    final key = trimmed.toLowerCase();
    final existing = countsByNormalized[key];
    countsByNormalized[key] = (
      label: existing?.label ?? trimmed,
      count: (existing?.count ?? 0) + 1,
    );
  }

  final topItems =
      [
        for (final entry in countsByNormalized.values)
          TopShoppingItemStat(name: entry.label, count: entry.count),
      ]..sort((a, b) {
        final byCount = b.count.compareTo(a.count);
        return byCount != 0 ? byCount : a.name.compareTo(b.name);
      });

  return HouseholdReportSummary(
    period: period,
    expenses: filteredExpenses,
    tasks: filteredTasks,
    budgetTotal: budgetTotal,
    monthlySpend: monthlySpend,
    monthlyTasks: monthlyTasks,
    assetsCount: assets.length,
    shoppingItemsCount: shoppingItems.length,
    topShoppingItems: topItems.take(5).toList(),
  );
}

/// Builds a CSV export containing the expenses and tasks in [summary].
String buildHouseholdReportCsv(HouseholdReportSummary summary) {
  final buffer = StringBuffer('Tipo,Descripcion,Monto/Estado,Fecha\n');
  for (final expense in summary.expenses) {
    final escaped = _escapeCsvField(expense.description);
    buffer.writeln('Gasto,$escaped,${expense.amount},${expense.date}');
  }
  for (final task in summary.tasks) {
    final escaped = _escapeCsvField(task.title);
    final date = task.dateOnly ?? '';
    buffer.writeln('Tarea,$escaped,${task.status},$date');
  }
  return buffer.toString().trimRight();
}

String _escapeCsvField(String raw) {
  final escaped = raw.replaceAll('"', '""');
  return '"$escaped"';
}

DateTime _parseExpenseDate(ExpenseModel expense, DateTime fallback) {
  return DateTime.tryParse(expense.date.trim()) ??
      expense.createdAt ??
      fallback;
}

DateTime _parseTaskDate(HouseholdTask task, DateTime fallback) {
  final dateOnly = task.dateOnly;
  if (dateOnly != null) {
    final parsed = DateTime.tryParse(dateOnly);
    if (parsed != null) return parsed;
  }
  return task.updatedAt ?? fallback;
}

String _monthKey(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  return '${date.year}-$month';
}

String _monthLabelFromKey(String monthKey) {
  final parts = monthKey.split('-');
  if (parts.length != 2) return monthKey;
  final month = int.tryParse(parts[1]);
  if (month == null || month < 1 || month > 12) return monthKey;
  return _shortMonths[month - 1];
}
