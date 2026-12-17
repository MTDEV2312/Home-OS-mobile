import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';

/// State of the home dashboard for the active household.
class DashboardState {
  const DashboardState({
    this.tasks = const [],
    this.expenses = const [],
    this.budgets = const [],
    this.isLoading = false,
    this.isOffline = false,
    required this.referenceDate,
  });

  final List<DashboardTask> tasks;
  final List<DashboardExpense> expenses;
  final List<DashboardBudget> budgets;
  final bool isLoading;
  final bool isOffline;
  final DateTime referenceDate;

  int get pendingTasksCount => tasks.where((t) => !t.isCompleted).length;

  List<DashboardTask> get pendingTasks =>
      tasks.where((t) => !t.isCompleted).take(5).toList();

  String get _currentPeriodPrefix =>
      '${referenceDate.year}-${referenceDate.month.toString().padLeft(2, '0')}';

  List<DashboardExpense> get currentMonthExpenses => expenses
      .where((e) => e.date.startsWith(_currentPeriodPrefix))
      .toList();

  double get monthlySpent =>
      currentMonthExpenses.fold<double>(0, (sum, e) => sum + e.amount);

  double get monthlyBudget {
    if (budgets.isEmpty) return 0;
    for (final b in budgets) {
      if (b.period == 'MONTHLY' && b.startDate.startsWith(_currentPeriodPrefix)) {
        return b.amount;
      }
    }
    for (final b in budgets) {
      if (b.period == 'MONTHLY') return b.amount;
    }
    return budgets.first.amount;
  }
}

/// Loads dashboard summary for the active household and persists it to SQLite.
class DashboardController extends Notifier<DashboardState> {
  @override
  DashboardState build() {
    final now = ref.watch(clockProvider)();
    final householdId = ref.watch(
      householdControllerProvider.select((s) => s.activeHousehold?.household.id),
    );
    if (householdId == null) {
      return DashboardState(referenceDate: now);
    }

    var disposed = false;
    ref.onDispose(() => disposed = true);

    Future.microtask(() async {
      final db = ref.read(appDatabaseProvider);
      final online = await ref.read(connectivityMonitorProvider).isOnline();

      DashboardSnapshot snapshot;
      var isOffline = !online;

      if (online) {
        try {
          snapshot = await ref
              .read(dashboardGatewayProvider)
              .fetchDashboard(householdId);
          if (db != null) {
            await _saveSnapshot(db, householdId, snapshot);
          }
          isOffline = false;
        } catch (_) {
          snapshot = db != null
              ? await _readCachedSnapshot(db, householdId)
              : const DashboardSnapshot();
          isOffline = true;
        }
      } else {
        snapshot = db != null
            ? await _readCachedSnapshot(db, householdId)
            : const DashboardSnapshot();
      }

      if (!disposed) {
        state = DashboardState(
          tasks: snapshot.tasks,
          expenses: snapshot.expenses,
          budgets: snapshot.budgets,
          isLoading: false,
          isOffline: isOffline,
          referenceDate: now,
        );
      }
    });

    return DashboardState(isLoading: true, referenceDate: now);
  }

  Future<DashboardSnapshot> _readCachedSnapshot(
    AppDatabase db,
    String householdId,
  ) async {
    final cachedTasks = await db.getTasksForHousehold(householdId);
    final cachedExpenses = await db.getExpensesForHousehold(householdId);
    final cachedBudgets = await db.getBudgetsForHousehold(householdId);

    return DashboardSnapshot(
      tasks: [
        for (final t in cachedTasks)
          DashboardTask(
            id: t.id,
            householdId: t.householdId,
            title: t.title,
            priority: t.priority,
            status: t.status,
            dueDate: t.dueDate,
            assignedTo: t.assignedTo,
            updatedAt: t.updatedAt,
          ),
      ],
      expenses: [
        for (final e in cachedExpenses)
          DashboardExpense(
            id: e.id,
            householdId: e.householdId,
            description: e.description,
            amount: e.amount,
            date: e.date,
            categoryName: e.categoryName,
            createdAt: e.createdAt,
          ),
      ],
      budgets: [
        for (final b in cachedBudgets)
          DashboardBudget(
            id: b.id,
            householdId: b.householdId,
            amount: b.amount,
            period: b.period,
            startDate: b.startDate,
          ),
      ],
    );
  }

  Future<void> _saveSnapshot(
    AppDatabase db,
    String householdId,
    DashboardSnapshot snapshot,
  ) {
    return db.replaceDashboardSnapshot(
      householdId: householdId,
      tasks: [
        for (final t in snapshot.tasks)
          CachedTasksCompanion.insert(
            id: t.id,
            householdId: householdId,
            title: t.title,
            priority: t.priority,
            status: t.status,
            dueDate: Value(t.dueDate),
            assignedTo: Value(t.assignedTo),
            updatedAt: Value(t.updatedAt),
          ),
      ],
      expenses: [
        for (final e in snapshot.expenses)
          CachedExpensesCompanion.insert(
            id: e.id,
            householdId: householdId,
            description: e.description,
            amount: e.amount,
            date: e.date,
            categoryName: Value(e.categoryName),
            createdAt: Value(e.createdAt),
          ),
      ],
      budgets: [
        for (final b in snapshot.budgets)
          CachedBudgetsCompanion.insert(
            id: b.id,
            householdId: householdId,
            amount: b.amount,
            period: b.period,
            startDate: b.startDate,
          ),
      ],
    );
  }
}

final dashboardControllerProvider =
    NotifierProvider<DashboardController, DashboardState>(
  DashboardController.new,
);
