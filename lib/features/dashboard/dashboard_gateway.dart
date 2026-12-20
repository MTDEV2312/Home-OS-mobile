import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';

/// Task summary displayed on the household dashboard.
class DashboardTask {
  const DashboardTask({
    required this.id,
    required this.householdId,
    required this.title,
    this.description,
    required this.priority,
    required this.status,
    this.dueDate,
    this.assignedTo,
    this.isRecurring = false,
    this.recurrenceRule,
    this.updatedAt,
  });

  final String id;
  final String householdId;
  final String title;
  final String? description;
  final String priority;
  final String status;
  final String? dueDate;
  final String? assignedTo;
  final bool isRecurring;
  final String? recurrenceRule;
  final DateTime? updatedAt;

  bool get isCompleted => status.toUpperCase() == 'COMPLETED';

  String get priorityLabel {
    switch (priority.toUpperCase()) {
      case 'URGENT':
        return 'Urgente';
      case 'HIGH':
        return 'Alta';
      case 'LOW':
        return 'Baja';
      default:
        return 'Media';
    }
  }
}

/// Expense summary displayed on the household dashboard.
class DashboardExpense {
  const DashboardExpense({
    required this.id,
    required this.householdId,
    required this.description,
    required this.amount,
    required this.date,
    this.payerId,
    this.categoryId,
    this.categoryName,
    this.createdAt,
  });

  final String id;
  final String householdId;
  final String description;
  final double amount;
  final String date;
  final String? payerId;
  final String? categoryId;
  final String? categoryName;
  final DateTime? createdAt;
}

/// Budget summary displayed on the household dashboard.
class DashboardBudget {
  const DashboardBudget({
    required this.id,
    required this.householdId,
    required this.amount,
    required this.period,
    required this.startDate,
  });

  final String id;
  final String householdId;
  final double amount;
  final String period;
  final String startDate;
}

/// Snapshot of dashboard data for a single household.
class DashboardSnapshot {
  const DashboardSnapshot({
    this.tasks = const [],
    this.expenses = const [],
    this.budgets = const [],
  });

  final List<DashboardTask> tasks;
  final List<DashboardExpense> expenses;
  final List<DashboardBudget> budgets;
}

/// Contract for fetching dashboard data from remote backend.
abstract class DashboardGateway {
  Future<DashboardSnapshot> fetchDashboard(String householdId);
}

/// Safe empty gateway default for unrelated widget tests.
class EmptyDashboardGateway implements DashboardGateway {
  const EmptyDashboardGateway();

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    return const DashboardSnapshot();
  }
}

/// Contract for monitoring device network connectivity.
abstract class ConnectivityMonitor {
  Future<bool> isOnline();
  Stream<bool> get onStatusChange;
}

/// Safe online connectivity default for unrelated widget tests.
class AlwaysOnlineConnectivityMonitor implements ConnectivityMonitor {
  const AlwaysOnlineConnectivityMonitor();

  @override
  Future<bool> isOnline() async => true;

  @override
  Stream<bool> get onStatusChange => const Stream.empty();
}

/// Optional local SQLite database; `null` disables persistence in unrelated tests.
final appDatabaseProvider = Provider<AppDatabase?>((ref) => null);

/// Provides the active [DashboardGateway] implementation.
final dashboardGatewayProvider = Provider<DashboardGateway>(
  (ref) => const EmptyDashboardGateway(),
);

/// Provides the active [ConnectivityMonitor] implementation.
final connectivityMonitorProvider = Provider<ConnectivityMonitor>(
  (ref) => const AlwaysOnlineConnectivityMonitor(),
);

/// Clock callback for deterministic current-month filtering in tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
