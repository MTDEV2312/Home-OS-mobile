import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_gateway.dart';
import 'package:home_os_mobile/features/reports/reports_aggregator.dart';
import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';

/// User-facing error raised during report export.
class ReportExportFailure implements Exception {
  const ReportExportFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Injectable port for saving a generated CSV report.
abstract interface class HouseholdReportExporter {
  Future<bool> exportCsv({
    required String fileName,
    required String csvContent,
  });
}

/// Default [HouseholdReportExporter] backed by `FilePicker.saveFile`.
class FilePickerHouseholdReportExporter implements HouseholdReportExporter {
  const FilePickerHouseholdReportExporter();

  @override
  Future<bool> exportCsv({
    required String fileName,
    required String csvContent,
  }) async {
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(csvContent)),
      mimeType: 'text/csv',
      dialogTitle: 'Exportar reporte',
    );
    return uri != null;
  }
}

final householdReportExporterProvider = Provider<HouseholdReportExporter>(
  (ref) => const FilePickerHouseholdReportExporter(),
);

/// Raw household datasets and active window powering the Reports screen.
class ReportsState {
  const ReportsState({
    this.expenses = const [],
    this.budgets = const [],
    this.tasks = const [],
    this.shoppingItems = const [],
    this.assets = const [],
    this.period = ReportPeriod.sixMonths,
    required this.referenceDate,
    this.isLoading = false,
    this.isOffline = false,
  });

  final List<ExpenseModel> expenses;
  final List<ExpenseBudgetModel> budgets;
  final List<HouseholdTask> tasks;
  final List<ShoppingItemModel> shoppingItems;
  final List<AssetModel> assets;
  final ReportPeriod period;
  final DateTime referenceDate;
  final bool isLoading;
  final bool isOffline;

  HouseholdReportSummary get summary => buildHouseholdReportSummary(
    period: period,
    referenceDate: referenceDate,
    expenses: expenses,
    budgets: budgets,
    tasks: tasks,
    shoppingItems: shoppingItems,
    assets: assets,
  );

  ReportsState copyWith({
    List<ExpenseModel>? expenses,
    List<ExpenseBudgetModel>? budgets,
    List<HouseholdTask>? tasks,
    List<ShoppingItemModel>? shoppingItems,
    List<AssetModel>? assets,
    ReportPeriod? period,
    DateTime? referenceDate,
    bool? isLoading,
    bool? isOffline,
  }) {
    return ReportsState(
      expenses: expenses ?? this.expenses,
      budgets: budgets ?? this.budgets,
      tasks: tasks ?? this.tasks,
      shoppingItems: shoppingItems ?? this.shoppingItems,
      assets: assets ?? this.assets,
      period: period ?? this.period,
      referenceDate: referenceDate ?? this.referenceDate,
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
    );
  }
}

/// Loads consolidated household datasets from existing gateways or SQLite cache.
class ReportsController extends Notifier<ReportsState> {
  bool _disposed = false;

  @override
  ReportsState build() {
    final now = ref.watch(clockProvider)();
    final householdId = ref.watch(
      householdControllerProvider.select(
        (s) => s.activeHousehold?.household.id,
      ),
    );
    _disposed = false;
    ref.onDispose(() => _disposed = true);

    if (householdId == null) {
      return ReportsState(referenceDate: now);
    }

    Future.microtask(() => _load(householdId));
    return ReportsState(referenceDate: now, isLoading: true);
  }

  /// Updates the active reporting time window (`3m`, `6m`, `1a`).
  void selectPeriod(ReportPeriod period) {
    state = state.copyWith(period: period);
  }

  /// Exports the active report period's expenses and tasks as a CSV file.
  Future<bool> exportCurrentReport() async {
    final summary = state.summary;
    if (!summary.hasExportableData) {
      throw const ReportExportFailure('No hay datos para exportar.');
    }

    final csvContent = buildHouseholdReportCsv(summary);
    final fileName =
        'reporte_hogar_${summary.period.label}_${state.referenceDate.millisecondsSinceEpoch}.csv';
    return ref
        .read(householdReportExporterProvider)
        .exportCsv(fileName: fileName, csvContent: csvContent);
  }

  /// Reloads report datasets from backend or local cache.
  Future<void> refresh() async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) return;
    await _load(householdId);
  }

  Future<void> _load(String householdId) async {
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (_disposed) return;

    if (online) {
      try {
        final results = await Future.wait([
          ref.read(expenseGatewayProvider).getExpensesData(householdId),
          ref.read(taskGatewayProvider).getTasks(householdId),
          ref.read(shoppingGatewayProvider).getShoppingData(householdId),
          ref.read(maintenanceGatewayProvider).getMaintenanceData(householdId),
        ]);
        if (_disposed) return;

        final expenseData = results[0] as ExpensesData;
        final tasks = results[1] as List<HouseholdTask>;
        final shoppingData = results[2] as ShoppingData;
        final maintenanceData = results[3] as MaintenanceData;

        state = state.copyWith(
          expenses: expenseData.expenses,
          budgets: expenseData.budgets,
          tasks: tasks,
          shoppingItems: shoppingData.items,
          assets: maintenanceData.assets,
          isLoading: false,
          isOffline: false,
        );
        return;
      } catch (_) {
        if (_disposed) return;
      }
    }

    await _loadFromCache(householdId);
  }

  Future<void> _loadFromCache(String householdId) async {
    final db = ref.read(appDatabaseProvider);
    if (db == null) {
      state = state.copyWith(isLoading: false, isOffline: true);
      return;
    }

    final results = await Future.wait([
      db.getExpensesForHousehold(householdId),
      db.getBudgetsForHousehold(householdId),
      db.getTasksForHousehold(householdId),
      db.getShoppingItemsForHousehold(householdId),
      db.getAssetsForHousehold(householdId),
    ]);
    if (_disposed) return;

    final cachedExpenses = results[0] as List<CachedExpense>;
    final cachedBudgets = results[1] as List<CachedBudget>;
    final cachedTasks = results[2] as List<CachedTask>;
    final cachedItems = results[3] as List<CachedShoppingListItem>;
    final cachedAssets = results[4] as List<CachedAsset>;

    state = state.copyWith(
      expenses: [
        for (final row in cachedExpenses)
          ExpenseModel(
            id: row.id,
            householdId: row.householdId,
            description: row.description,
            amount: row.amount,
            date: row.date,
            payerId: row.payerId,
            categoryId: row.categoryId,
            categoryName: row.categoryName,
          ),
      ],
      budgets: [
        for (final row in cachedBudgets)
          ExpenseBudgetModel(
            id: row.id,
            householdId: row.householdId,
            amount: row.amount,
            period: row.period,
            startDate: row.startDate,
          ),
      ],
      tasks: [
        for (final row in cachedTasks)
          HouseholdTask(
            id: row.id,
            householdId: row.householdId,
            title: row.title,
            description: row.description,
            priority: row.priority,
            status: row.status,
            dueDate: row.dueDate,
            assignedTo: row.assignedTo,
            isRecurring: row.isRecurring,
            recurrenceRule: row.recurrenceRule,
            updatedAt: row.updatedAt,
          ),
      ],
      shoppingItems: [
        for (final row in cachedItems)
          ShoppingItemModel(
            id: row.id,
            listId: row.listId,
            householdId: row.householdId,
            addedBy: row.addedBy,
            itemName: row.itemName,
            quantity: row.quantity,
            category: row.category,
            isPurchased: row.isPurchased,
            createdAt: row.createdAt,
            updatedAt: row.updatedAt,
          ),
      ],
      assets: [
        for (final row in cachedAssets)
          AssetModel(
            id: row.id,
            householdId: row.householdId,
            name: row.name,
            category: AssetCategory.fromDbValue(row.category),
            modelNumber: row.modelNumber,
            serialNumber: row.serialNumber,
            purchaseDate: row.purchaseDate,
            warrantyExpiry: row.warrantyExpiry,
            location: row.location,
            manualUrl: row.manualUrl,
            createdBy: row.createdBy,
            createdAt: row.createdAt,
            updatedAt: row.updatedAt,
          ),
      ],
      isLoading: false,
      isOffline: true,
    );
  }
}

final reportsControllerProvider =
    NotifierProvider<ReportsController, ReportsState>(ReportsController.new);
