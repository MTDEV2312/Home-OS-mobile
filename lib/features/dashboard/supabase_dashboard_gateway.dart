import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [DashboardGateway].
class SupabaseDashboardGateway implements DashboardGateway {
  const SupabaseDashboardGateway(this._client);

  final sb.SupabaseClient _client;

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    final results = await Future.wait([
      _client
          .from('tasks')
          .select('*')
          .eq('household_id', householdId)
          .order('due_date', ascending: true),
      _client
          .from('expenses')
          .select('*, expense_categories:category_id(name)')
          .eq('household_id', householdId)
          .order('date', ascending: false),
      _client.from('budgets').select('*').eq('household_id', householdId),
    ]);

    final tasksRows = results[0] as List<dynamic>;
    final expensesRows = results[1] as List<dynamic>;
    final budgetsRows = results[2] as List<dynamic>;

    return DashboardSnapshot(
      tasks: [
        for (final raw in tasksRows)
          _parseTask(Map<String, dynamic>.from(raw as Map)),
      ],
      expenses: [
        for (final raw in expensesRows)
          _parseExpense(Map<String, dynamic>.from(raw as Map)),
      ],
      budgets: [
        for (final raw in budgetsRows)
          _parseBudget(Map<String, dynamic>.from(raw as Map)),
      ],
    );
  }

  static DashboardTask _parseTask(Map<String, dynamic> map) {
    final updatedAtRaw = map['updated_at'] as String?;
    return DashboardTask(
      id: map['id'] as String,
      householdId: (map['household_id'] ?? '') as String,
      title: (map['title'] ?? '') as String,
      description: map['description'] as String?,
      priority: (map['priority'] ?? 'MEDIUM') as String,
      status: (map['status'] ?? 'PENDING') as String,
      dueDate: map['due_date'] as String?,
      assignedTo: map['assigned_to'] as String?,
      isRecurring: (map['is_recurring'] as bool?) ?? false,
      recurrenceRule: map['recurrence_rule'] as String?,
      updatedAt: updatedAtRaw != null ? DateTime.tryParse(updatedAtRaw) : null,
    );
  }

  static DashboardExpense _parseExpense(Map<String, dynamic> map) {
    final createdAtRaw = map['created_at'] as String?;
    final category = map['expense_categories'];
    String? categoryName;
    if (category is Map) {
      categoryName = category['name'] as String?;
    }
    return DashboardExpense(
      id: map['id'] as String,
      householdId: (map['household_id'] ?? '') as String,
      description: (map['description'] ?? '') as String,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      date: (map['date'] ?? createdAtRaw ?? '') as String,
      payerId: map['payer_id'] as String?,
      categoryId: map['category_id'] as String?,
      categoryName: categoryName,
      createdAt: createdAtRaw != null ? DateTime.tryParse(createdAtRaw) : null,
    );
  }

  static DashboardBudget _parseBudget(Map<String, dynamic> map) {
    return DashboardBudget(
      id: map['id'] as String,
      householdId: (map['household_id'] ?? '') as String,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      period: (map['period'] ?? 'MONTHLY') as String,
      startDate: (map['start_date'] ?? '') as String,
    );
  }
}

/// Device connectivity monitor powered by `connectivity_plus`.
class ConnectivityPlusMonitor implements ConnectivityMonitor {
  ConnectivityPlusMonitor([Connectivity? connectivity])
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  @override
  Future<bool> isOnline() async {
    final results = await _connectivity.checkConnectivity();
    return results.any((result) => result != ConnectivityResult.none);
  }

  @override
  Stream<bool> get onStatusChange => _connectivity.onConnectivityChanged
      .map((results) => results.any((r) => r != ConnectivityResult.none))
      .distinct();
}
