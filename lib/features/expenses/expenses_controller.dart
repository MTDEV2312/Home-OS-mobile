import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_controller.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';

const _spanishMonths = <String>[
  'Enero',
  'Febrero',
  'Marzo',
  'Abril',
  'Mayo',
  'Junio',
  'Julio',
  'Agosto',
  'Septiembre',
  'Octubre',
  'Noviembre',
  'Diciembre',
];

const _spanishShortMonths = <String>[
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

/// Summary card entry for one month inside the 6-month expense history.
class MonthlyHistoryEntry {
  const MonthlyHistoryEntry({
    required this.year,
    required this.month,
    required this.periodKey,
    required this.shortLabel,
    required this.spent,
    required this.budget,
    required this.remaining,
    required this.usedPercent,
    required this.count,
  });

  final int year;
  final int month;
  final String periodKey;
  final String shortLabel;
  final double spent;
  final double budget;
  final double remaining;
  final int usedPercent;
  final int count;
}

/// Chronological monthly spending total used by the historical trend chart.
class MonthlyTrendPoint {
  const MonthlyTrendPoint({
    required this.periodKey,
    required this.shortMonth,
    required this.total,
  });

  final String periodKey;
  final String shortMonth;
  final double total;
}

/// Category spending aggregate for the active period.
class CategoryBreakdownEntry {
  const CategoryBreakdownEntry({
    required this.name,
    required this.amount,
    required this.percentage,
  });

  final String name;
  final double amount;
  final int percentage;
}

/// State of household expenses, monthly budget summary, and sync status.
class ExpensesState {
  const ExpensesState({
    this.expenses = const [],
    this.budgets = const [],
    this.categories = const [],
    required this.selectedYear,
    required this.selectedMonth,
    required this.referenceDate,
    this.isLoading = false,
    this.isOffline = false,
    this.pendingSyncCount = 0,
  });

  final List<ExpenseModel> expenses;
  final List<ExpenseBudgetModel> budgets;
  final List<ExpenseCategoryModel> categories;
  final int selectedYear;
  final int selectedMonth;
  final DateTime referenceDate;
  final bool isLoading;
  final bool isOffline;
  final int pendingSyncCount;

  String get selectedPeriodKey =>
      '$selectedYear-${selectedMonth.toString().padLeft(2, '0')}';

  String get currentPeriodKey =>
      '${referenceDate.year}-${referenceDate.month.toString().padLeft(2, '0')}';

  bool get isCurrentMonth => selectedPeriodKey == currentPeriodKey;

  String get selectedPeriodLabel =>
      '${_spanishMonths[selectedMonth - 1]} $selectedYear';

  List<ExpenseModel> get periodExpenses =>
      expenses.where((e) => e.date.startsWith(selectedPeriodKey)).toList();

  double get periodSpent =>
      periodExpenses.fold<double>(0, (sum, e) => sum + e.amount);

  double _budgetForPeriod(String periodKey) {
    if (budgets.isEmpty) return 0;
    for (final b in budgets) {
      if (b.period == 'MONTHLY' && b.startDate.startsWith(periodKey)) {
        return b.amount;
      }
    }
    for (final b in budgets) {
      if (b.period == 'MONTHLY') return b.amount;
    }
    return 0;
  }

  double get periodBudget => _budgetForPeriod(selectedPeriodKey);

  double get periodAvailable {
    if (periodBudget <= 0) return 0;
    final diff = periodBudget - periodSpent;
    return diff > 0 ? diff : 0;
  }

  int get daysInSelectedMonth =>
      DateTime(selectedYear, selectedMonth + 1, 0).day;

  int get periodDailyAverage => (periodSpent / daysInSelectedMonth).round();

  int get budgetUsedPercent =>
      periodBudget > 0 ? ((periodSpent / periodBudget) * 100).round() : 0;

  double get budgetProgress =>
      periodBudget > 0 ? (periodSpent / periodBudget).clamp(0.0, 1.0) : 0.0;

  /// Returns summary entries for the 6 months ending at [referenceDate].
  List<MonthlyHistoryEntry> get historyLast6Months {
    final entries = <MonthlyHistoryEntry>[];
    for (var offset = 5; offset >= 0; offset--) {
      final date = DateTime(referenceDate.year, referenceDate.month - offset);
      final key = '${date.year}-${date.month.toString().padLeft(2, '0')}';
      final monthExpenses = expenses.where((e) => e.date.startsWith(key));
      var spent = 0.0;
      var count = 0;
      for (final e in monthExpenses) {
        spent += e.amount;
        count++;
      }
      final budget = _budgetForPeriod(key);
      final remaining = budget > 0
          ? ((budget - spent) > 0 ? budget - spent : 0.0)
          : 0.0;
      final usedPercent = budget > 0 ? ((spent / budget) * 100).round() : 0;
      entries.add(
        MonthlyHistoryEntry(
          year: date.year,
          month: date.month,
          periodKey: key,
          shortLabel: '${_spanishShortMonths[date.month - 1]} ${date.year}',
          spent: spent,
          budget: budget,
          remaining: remaining,
          usedPercent: usedPercent,
          count: count,
        ),
      );
    }
    return entries;
  }

  /// Returns monthly spending totals ordered chronologically ascending.
  List<MonthlyTrendPoint> get monthlyTrend {
    if (expenses.isEmpty) return const [];
    final totalsByPeriod = <String, double>{};
    for (final e in expenses) {
      if (e.date.length < 7) continue;
      final key = e.date.substring(0, 7);
      totalsByPeriod[key] = (totalsByPeriod[key] ?? 0) + e.amount;
    }
    final sortedKeys = totalsByPeriod.keys.toList()..sort();
    return [
      for (final key in sortedKeys)
        MonthlyTrendPoint(
          periodKey: key,
          shortMonth: _shortMonthForKey(key),
          total: totalsByPeriod[key]!,
        ),
    ];
  }

  /// Returns spending grouped by category for the selected period only.
  List<CategoryBreakdownEntry> get categoryBreakdown {
    final current = periodExpenses;
    if (current.isEmpty) return const [];
    final totals = <String, double>{};
    var totalSpent = 0.0;
    for (final e in current) {
      final rawName = e.categoryName?.trim();
      final name = (rawName != null && rawName.isNotEmpty) ? rawName : 'Varios';
      totals[name] = (totals[name] ?? 0) + e.amount;
      totalSpent += e.amount;
    }
    final entries = totals.entries.toList()
      ..sort((a, b) {
        final byAmount = b.value.compareTo(a.value);
        if (byAmount != 0) return byAmount;
        return a.key.compareTo(b.key);
      });
    return [
      for (final entry in entries)
        CategoryBreakdownEntry(
          name: entry.key,
          amount: entry.value,
          percentage: totalSpent > 0
              ? ((entry.value / totalSpent) * 100).round()
              : 0,
        ),
    ];
  }

  static String _shortMonthForKey(String periodKey) {
    final parts = periodKey.split('-');
    if (parts.length == 2) {
      final month = int.tryParse(parts[1]);
      if (month != null && month >= 1 && month <= 12) {
        return _spanishShortMonths[month - 1];
      }
    }
    return periodKey;
  }

  ExpensesState copyWith({
    List<ExpenseModel>? expenses,
    List<ExpenseBudgetModel>? budgets,
    List<ExpenseCategoryModel>? categories,
    int? selectedYear,
    int? selectedMonth,
    DateTime? referenceDate,
    bool? isLoading,
    bool? isOffline,
    int? pendingSyncCount,
  }) {
    return ExpensesState(
      expenses: expenses ?? this.expenses,
      budgets: budgets ?? this.budgets,
      categories: categories ?? this.categories,
      selectedYear: selectedYear ?? this.selectedYear,
      selectedMonth: selectedMonth ?? this.selectedMonth,
      referenceDate: referenceDate ?? this.referenceDate,
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
      pendingSyncCount: pendingSyncCount ?? this.pendingSyncCount,
    );
  }
}

/// Loads and caches expenses, budgets, and categories for the active household.
class ExpensesController extends Notifier<ExpensesState> {
  bool _disposed = false;
  bool _isSyncing = false;
  int _localIdSeq = 0;

  static const _syncEntityTypes = ['expense', 'budget'];

  @override
  ExpensesState build() {
    final now = ref.watch(clockProvider)();
    final householdId = ref.watch(
      householdControllerProvider.select(
        (s) => s.activeHousehold?.household.id,
      ),
    );
    _disposed = false;

    StreamSubscription<bool>? connectivitySub;
    if (householdId != null) {
      connectivitySub = ref
          .read(connectivityMonitorProvider)
          .onStatusChange
          .listen((online) {
            if (online && !_disposed) {
              unawaited(syncPendingOperations(householdId));
            }
          });
    }

    ref.onDispose(() {
      _disposed = true;
      connectivitySub?.cancel();
    });

    if (householdId == null) {
      return ExpensesState(
        selectedYear: now.year,
        selectedMonth: now.month,
        referenceDate: now,
      );
    }

    Future.microtask(() => _load(householdId));
    return ExpensesState(
      selectedYear: now.year,
      selectedMonth: now.month,
      referenceDate: now,
      isLoading: true,
    );
  }

  /// Navigates to the previous calendar month.
  void previousMonth() {
    var year = state.selectedYear;
    var month = state.selectedMonth - 1;
    if (month <= 0) {
      month = 12;
      year -= 1;
    }
    state = state.copyWith(selectedYear: year, selectedMonth: month);
  }

  /// Navigates to the next calendar month.
  void nextMonth() {
    var year = state.selectedYear;
    var month = state.selectedMonth + 1;
    if (month > 12) {
      month = 1;
      year += 1;
    }
    state = state.copyWith(selectedYear: year, selectedMonth: month);
  }

  /// Resets the selected period back to the current month.
  void resetToCurrentMonth() {
    final refDate = state.referenceDate;
    state = state.copyWith(
      selectedYear: refDate.year,
      selectedMonth: refDate.month,
    );
  }

  /// Directly selects the given [year] and [month] period.
  void selectPeriod(int year, int month) {
    state = state.copyWith(selectedYear: year, selectedMonth: month);
  }

  /// Creates a new expense online, updates cache, and refreshes dashboard.
  Future<void> createExpense(CreateExpenseInput input) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const ExpenseFailure('No hay un hogar activo');
    }
    if (input.amount <= 0) {
      throw const ExpenseFailure('Ingresa un monto válido');
    }
    final trimmedDescription = input.description.trim();
    if (trimmedDescription.isEmpty) {
      throw const ExpenseFailure('La descripción es requerida');
    }

    final normalized = CreateExpenseInput(
      amount: input.amount,
      description: trimmedDescription,
      date: input.date,
      payerId: input.payerId,
      categoryId: input.categoryId,
      categoryName: input.categoryName,
    );

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final now = ref.read(clockProvider)();
      final localId =
          'local-expense-${now.microsecondsSinceEpoch}-${++_localIdSeq}';
      final localExpense = ExpenseModel(
        id: localId,
        householdId: householdId,
        description: normalized.description,
        amount: normalized.amount,
        date: normalized.date,
        payerId: normalized.payerId,
        categoryId: normalized.categoryId,
        categoryName: normalized.categoryName,
        createdAt: now,
      );
      if (db != null) {
        await db.upsertExpense(_expenseToCompanion(householdId, localExpense));
      }
      final pendingCount = await _enqueueExpenseSync(
        db: db,
        householdId: householdId,
        entityId: localId,
        operation: 'CREATE',
        payload: {
          'amount': normalized.amount,
          'description': normalized.description,
          'date': normalized.date,
          'payer_id': normalized.payerId,
          'category_id': normalized.categoryId,
          'category_name': normalized.categoryName,
        },
      );
      if (!_disposed) {
        final nextExpenses = [...state.expenses, localExpense]
          ..sort((a, b) => b.date.compareTo(a.date));
        state = state.copyWith(
          expenses: nextExpenses,
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      await ref.read(dashboardControllerProvider.notifier).refresh();
      return;
    }

    final created = await ref
        .read(expenseGatewayProvider)
        .createExpense(householdId: householdId, input: normalized);
    if (db != null) {
      await db.upsertExpense(_expenseToCompanion(householdId, created));
    }
    if (!_disposed) {
      final nextExpenses = [...state.expenses, created]
        ..sort((a, b) => b.date.compareTo(a.date));
      state = state.copyWith(expenses: nextExpenses);
    }
    await ref.read(dashboardControllerProvider.notifier).refresh();
  }

  /// Updates an existing expense online, updates cache, and refreshes dashboard.
  Future<void> updateExpense(
    ExpenseModel expense,
    CreateExpenseInput input,
  ) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const ExpenseFailure('No hay un hogar activo');
    }
    if (input.amount <= 0) {
      throw const ExpenseFailure('Ingresa un monto válido');
    }
    final trimmedDescription = input.description.trim();
    if (trimmedDescription.isEmpty) {
      throw const ExpenseFailure('La descripción es requerida');
    }

    final normalized = CreateExpenseInput(
      amount: input.amount,
      description: trimmedDescription,
      date: input.date,
      payerId: input.payerId,
      categoryId: input.categoryId,
      categoryName: input.categoryName,
    );

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final updated = expense.copyWith(
        amount: normalized.amount,
        description: normalized.description,
        date: normalized.date,
        payerId: normalized.payerId,
        categoryId: normalized.categoryId,
        categoryName: normalized.categoryName,
      );
      if (db != null) {
        await db.upsertExpense(_expenseToCompanion(householdId, updated));
      }
      final pendingCount = await _enqueueExpenseSync(
        db: db,
        householdId: householdId,
        entityType: 'expense',
        entityId: expense.id,
        operation: 'UPDATE',
        payload: {
          'amount': normalized.amount,
          'description': normalized.description,
          'date': normalized.date,
          'payer_id': normalized.payerId,
          'category_id': normalized.categoryId,
          'category_name': normalized.categoryName,
        },
      );
      if (!_disposed) {
        final nextExpenses = [
          for (final e in state.expenses)
            if (e.id == updated.id) updated else e,
        ]..sort((a, b) => b.date.compareTo(a.date));
        state = state.copyWith(
          expenses: nextExpenses,
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      await ref.read(dashboardControllerProvider.notifier).refresh();
      return;
    }

    final updated = await ref
        .read(expenseGatewayProvider)
        .updateExpense(
          householdId: householdId,
          expenseId: expense.id,
          input: normalized,
        );
    if (db != null) {
      await db.upsertExpense(_expenseToCompanion(householdId, updated));
    }
    if (!_disposed) {
      final nextExpenses = [
        for (final e in state.expenses)
          if (e.id == updated.id) updated else e,
      ]..sort((a, b) => b.date.compareTo(a.date));
      state = state.copyWith(expenses: nextExpenses);
    }
    await ref.read(dashboardControllerProvider.notifier).refresh();
  }

  /// Deletes an expense online or queues offline, canceling unsynced local ops.
  Future<void> deleteExpense(ExpenseModel expense) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) return;

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final isLocalOnly = expense.id.startsWith('local-expense-');
      var pendingCount = state.pendingSyncCount;
      if (db != null) {
        await db.deleteExpense(householdId: householdId, expenseId: expense.id);
        await db.deletePendingSyncOperationsForEntity(
          householdId: householdId,
          entityType: 'expense',
          entityId: expense.id,
        );
      }
      if (!isLocalOnly) {
        pendingCount = await _enqueueExpenseSync(
          db: db,
          householdId: householdId,
          entityType: 'expense',
          entityId: expense.id,
          operation: 'DELETE',
          payload: const {},
        );
      } else if (db != null) {
        pendingCount = (await db.getPendingSyncOperations(
          householdId,
          entityTypes: _syncEntityTypes,
        )).length;
      }
      if (!_disposed) {
        state = state.copyWith(
          expenses: [
            for (final e in state.expenses)
              if (e.id != expense.id) e,
          ],
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      await ref.read(dashboardControllerProvider.notifier).refresh();
      return;
    }

    await ref
        .read(expenseGatewayProvider)
        .deleteExpense(householdId: householdId, expenseId: expense.id);
    if (db != null) {
      await db.deleteExpense(householdId: householdId, expenseId: expense.id);
    }
    if (!_disposed) {
      state = state.copyWith(
        expenses: [
          for (final e in state.expenses)
            if (e.id != expense.id) e,
        ],
      );
    }
    await ref.read(dashboardControllerProvider.notifier).refresh();
  }

  /// Sets or updates the monthly budget for the selected period online or offline.
  Future<void> setMonthlyBudget(double amount) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const ExpenseFailure('No hay un hogar activo');
    }
    if (amount <= 0) {
      throw const ExpenseFailure('Ingresa un presupuesto válido');
    }

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final periodKey = state.selectedPeriodKey;
      final startDate = '$periodKey-01';
      ExpenseBudgetModel? existing;
      for (final b in state.budgets) {
        if (b.period == 'MONTHLY' && b.startDate.startsWith(periodKey)) {
          existing = b;
          break;
        }
      }
      final localBudget = ExpenseBudgetModel(
        id: existing?.id ?? 'local-budget-$periodKey',
        householdId: householdId,
        amount: amount,
        period: 'MONTHLY',
        startDate: existing?.startDate ?? startDate,
      );
      if (db != null) {
        await db.upsertBudget(_budgetToCompanion(householdId, localBudget));
        await db.deletePendingSyncOperationsForEntity(
          householdId: householdId,
          entityType: 'budget',
          entityId: periodKey,
        );
      }
      final pendingCount = await _enqueueExpenseSync(
        db: db,
        householdId: householdId,
        entityType: 'budget',
        entityId: periodKey,
        operation: 'SET_MONTHLY_BUDGET',
        payload: {
          'amount': amount,
          'year': state.selectedYear,
          'month': state.selectedMonth,
        },
      );
      if (!_disposed) {
        final exists = state.budgets.any((b) => b.id == localBudget.id);
        final nextBudgets = exists
            ? [
                for (final b in state.budgets)
                  if (b.id == localBudget.id) localBudget else b,
              ]
            : [...state.budgets, localBudget];
        state = state.copyWith(
          budgets: nextBudgets,
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      await ref.read(dashboardControllerProvider.notifier).refresh();
      return;
    }

    final saved = await ref
        .read(expenseGatewayProvider)
        .setMonthlyBudget(
          householdId: householdId,
          amount: amount,
          year: state.selectedYear,
          month: state.selectedMonth,
        );
    if (db != null) {
      await db.upsertBudget(_budgetToCompanion(householdId, saved));
    }
    if (!_disposed) {
      final exists = state.budgets.any((b) => b.id == saved.id);
      final nextBudgets = exists
          ? [
              for (final b in state.budgets)
                if (b.id == saved.id) saved else b,
            ]
          : [...state.budgets, saved];
      state = state.copyWith(budgets: nextBudgets);
    }
    await ref.read(dashboardControllerProvider.notifier).refresh();
  }

  Future<int> _enqueueExpenseSync({
    required AppDatabase? db,
    required String householdId,
    String entityType = 'expense',
    required String entityId,
    required String operation,
    required Map<String, Object?> payload,
  }) async {
    if (db == null) {
      return state.pendingSyncCount + 1;
    }
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: householdId,
        entityType: entityType,
        entityId: entityId,
        operation: operation,
        payload: jsonEncode(payload),
      ),
    );
    return (await db.getPendingSyncOperations(
      householdId,
      entityTypes: _syncEntityTypes,
    )).length;
  }

  /// Reloads expenses, budgets, and categories for the active household.
  Future<void> refresh() async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null || _disposed) return;
    await _load(householdId);
  }

  /// Flushes queued offline expense mutations in FIFO order when back online.
  Future<void> syncPendingOperations(String householdId) async {
    if (_isSyncing || _disposed) return;
    _isSyncing = true;
    try {
      final db = ref.read(appDatabaseProvider);
      final online = await ref.read(connectivityMonitorProvider).isOnline();
      if (db == null || !online || _disposed) return;

      while (!_disposed) {
        final ops = await db.getPendingSyncOperations(
          householdId,
          entityTypes: _syncEntityTypes,
        );
        if (ops.isEmpty) break;
        final op = ops.first;

        try {
          final payload = Map<String, dynamic>.from(
            jsonDecode(op.payload) as Map,
          );
          if (op.entityType == 'expense' && op.operation == 'CREATE') {
            final payerId =
                (payload['payer_id'] as String?) ??
                ref.read(currentAuthUserProvider)?.id;
            if (payerId == null) break;
            final created = await ref
                .read(expenseGatewayProvider)
                .createExpense(
                  householdId: householdId,
                  input: CreateExpenseInput(
                    amount: (payload['amount'] as num).toDouble(),
                    description: (payload['description'] ?? '') as String,
                    date: (payload['date'] ?? '') as String,
                    payerId: payerId,
                    categoryId: payload['category_id'] as String?,
                    categoryName: payload['category_name'] as String?,
                  ),
                );
            await db.replaceExpenseId(
              localId: op.entityId,
              syncedExpense: _expenseToCompanion(householdId, created),
            );
            await db.remapPendingSyncEntityId(
              householdId: householdId,
              entityType: 'expense',
              fromEntityId: op.entityId,
              toEntityId: created.id,
            );
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'expense' && op.operation == 'UPDATE') {
            final payerId =
                (payload['payer_id'] as String?) ??
                ref.read(currentAuthUserProvider)?.id;
            if (payerId == null) break;
            final updated = await ref
                .read(expenseGatewayProvider)
                .updateExpense(
                  householdId: householdId,
                  expenseId: op.entityId,
                  input: CreateExpenseInput(
                    amount: (payload['amount'] as num).toDouble(),
                    description: (payload['description'] ?? '') as String,
                    date: (payload['date'] ?? '') as String,
                    payerId: payerId,
                    categoryId: payload['category_id'] as String?,
                    categoryName: payload['category_name'] as String?,
                  ),
                );
            await db.upsertExpense(_expenseToCompanion(householdId, updated));
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'expense' && op.operation == 'DELETE') {
            await ref
                .read(expenseGatewayProvider)
                .deleteExpense(
                  householdId: householdId,
                  expenseId: op.entityId,
                );
            await db.deleteExpense(
              householdId: householdId,
              expenseId: op.entityId,
            );
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'budget' &&
              op.operation == 'SET_MONTHLY_BUDGET') {
            final saved = await ref
                .read(expenseGatewayProvider)
                .setMonthlyBudget(
                  householdId: householdId,
                  amount: (payload['amount'] as num).toDouble(),
                  year: (payload['year'] as num).toInt(),
                  month: (payload['month'] as num).toInt(),
                );
            await db.upsertBudget(_budgetToCompanion(householdId, saved));
            await db.deletePendingSyncOperation(op.id);
          } else {
            break;
          }
        } catch (_) {
          break;
        }
      }

      final remaining = (await db.getPendingSyncOperations(
        householdId,
        entityTypes: _syncEntityTypes,
      )).length;

      if (remaining == 0) {
        try {
          final remote = await ref
              .read(expenseGatewayProvider)
              .getExpensesData(householdId);
          await _cacheData(db, householdId, remote);
          if (!_disposed) {
            state = state.copyWith(
              expenses: remote.expenses,
              budgets: remote.budgets,
              categories: remote.categories,
              isLoading: false,
              isOffline: false,
              pendingSyncCount: 0,
            );
          }
          await ref.read(dashboardControllerProvider.notifier).refresh();
        } catch (_) {
          final cached = await _readCachedData(db, householdId);
          if (!_disposed) {
            state = state.copyWith(
              expenses: cached.expenses,
              budgets: cached.budgets,
              categories: cached.categories,
              isLoading: false,
              isOffline: true,
              pendingSyncCount: 0,
            );
          }
        }
      } else {
        final cached = await _readCachedData(db, householdId);
        if (!_disposed) {
          state = state.copyWith(
            expenses: cached.expenses,
            budgets: cached.budgets,
            categories: cached.categories,
            isLoading: false,
            isOffline: true,
            pendingSyncCount: remaining,
          );
        }
      }
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _load(String householdId) async {
    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();

    if (online && db != null) {
      final pending = await db.getPendingSyncOperations(
        householdId,
        entityTypes: _syncEntityTypes,
      );
      if (pending.isNotEmpty) {
        await syncPendingOperations(householdId);
        return;
      }
    }

    ExpensesData data;
    var isOffline = !online;

    if (online) {
      try {
        data = await ref
            .read(expenseGatewayProvider)
            .getExpensesData(householdId);
        if (db != null) {
          await _cacheData(db, householdId, data);
        }
        isOffline = false;
      } catch (_) {
        data = db != null
            ? await _readCachedData(db, householdId)
            : const ExpensesData();
        isOffline = true;
      }
    } else {
      data = db != null
          ? await _readCachedData(db, householdId)
          : const ExpensesData();
    }

    final pendingSyncCount = db != null
        ? (await db.getPendingSyncOperations(
            householdId,
            entityTypes: _syncEntityTypes,
          )).length
        : 0;

    if (!_disposed) {
      state = state.copyWith(
        expenses: data.expenses,
        budgets: data.budgets,
        categories: data.categories,
        isLoading: false,
        isOffline: isOffline,
        pendingSyncCount: pendingSyncCount,
      );
    }
  }

  CachedExpensesCompanion _expenseToCompanion(
    String householdId,
    ExpenseModel e,
  ) {
    return CachedExpensesCompanion.insert(
      id: e.id,
      householdId: householdId,
      description: e.description,
      amount: e.amount,
      date: e.date,
      payerId: Value(e.payerId),
      categoryId: Value(e.categoryId),
      categoryName: Value(e.categoryName),
      createdAt: Value(e.createdAt),
    );
  }

  CachedBudgetsCompanion _budgetToCompanion(
    String householdId,
    ExpenseBudgetModel b,
  ) {
    return CachedBudgetsCompanion.insert(
      id: b.id,
      householdId: householdId,
      amount: b.amount,
      period: b.period,
      startDate: b.startDate,
    );
  }

  Future<void> _cacheData(
    AppDatabase db,
    String householdId,
    ExpensesData data,
  ) {
    return db.replaceExpensesDataForHousehold(
      householdId: householdId,
      expenses: [
        for (final e in data.expenses) _expenseToCompanion(householdId, e),
      ],
      budgets: [
        for (final b in data.budgets) _budgetToCompanion(householdId, b),
      ],
      categories: [
        for (final c in data.categories)
          CachedExpenseCategoriesCompanion.insert(
            id: c.id,
            householdId: householdId,
            name: c.name,
            icon: Value(c.icon),
            color: Value(c.color),
            createdAt: Value(c.createdAt),
          ),
      ],
    );
  }

  Future<ExpensesData> _readCachedData(
    AppDatabase db,
    String householdId,
  ) async {
    final results = await Future.wait([
      db.getExpensesForHousehold(householdId),
      db.getBudgetsForHousehold(householdId),
      db.getExpenseCategoriesForHousehold(householdId),
    ]);
    final cachedExpenses = results[0] as List<CachedExpense>;
    final cachedBudgets = results[1] as List<CachedBudget>;
    final cachedCategories = results[2] as List<CachedExpenseCategory>;

    return ExpensesData(
      expenses: [
        for (final e in cachedExpenses)
          ExpenseModel(
            id: e.id,
            householdId: e.householdId,
            description: e.description,
            amount: e.amount,
            date: e.date,
            payerId: e.payerId,
            categoryId: e.categoryId,
            categoryName: e.categoryName,
            createdAt: e.createdAt,
          ),
      ],
      budgets: [
        for (final b in cachedBudgets)
          ExpenseBudgetModel(
            id: b.id,
            householdId: b.householdId,
            amount: b.amount,
            period: b.period,
            startDate: b.startDate,
          ),
      ],
      categories: [
        for (final c in cachedCategories)
          ExpenseCategoryModel(
            id: c.id,
            householdId: c.householdId,
            name: c.name,
            icon: c.icon,
            color: c.color,
            createdAt: c.createdAt,
          ),
      ],
    );
  }
}

final expensesControllerProvider =
    NotifierProvider<ExpensesController, ExpensesState>(ExpensesController.new);
