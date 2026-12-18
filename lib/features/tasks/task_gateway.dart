import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Task operation error with a user-facing message.
class TaskFailure implements Exception {
  const TaskFailure(this.message);

  final String message;
}

/// Task entity mirrored from Supabase `tasks` table and Drift cache.
class HouseholdTask {
  const HouseholdTask({
    required this.id,
    required this.householdId,
    required this.title,
    this.description,
    this.priority = 'MEDIUM',
    this.status = 'PENDING',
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

  /// Normalized `YYYY-MM-DD` due date for filtering and display.
  String? get dateOnly {
    final raw = dueDate?.trim();
    if (raw == null || raw.isEmpty) return null;
    return raw.contains('T') ? raw.split('T').first : raw;
  }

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

  HouseholdTask copyWith({
    String? id,
    String? title,
    String? description,
    String? priority,
    String? status,
    String? dueDate,
    String? assignedTo,
    bool? isRecurring,
    String? recurrenceRule,
    DateTime? updatedAt,
  }) {
    return HouseholdTask(
      id: id ?? this.id,
      householdId: householdId,
      title: title ?? this.title,
      description: description ?? this.description,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      dueDate: dueDate ?? this.dueDate,
      assignedTo: assignedTo ?? this.assignedTo,
      isRecurring: isRecurring ?? this.isRecurring,
      recurrenceRule: recurrenceRule ?? this.recurrenceRule,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Input payload for creating a household task.
class CreateTaskInput {
  const CreateTaskInput({
    required this.title,
    this.description,
    this.priority = 'MEDIUM',
    this.dueDate,
  });

  final String title;
  final String? description;
  final String priority;
  final String? dueDate;
}

/// Contract for household task queries and mutations.
abstract class TaskGateway {
  Future<List<HouseholdTask>> getTasks(String householdId);

  Future<HouseholdTask> createTask({
    required String householdId,
    required String creatorId,
    required CreateTaskInput input,
  });

  Future<HouseholdTask> updateTaskStatus({
    required String householdId,
    required String taskId,
    required String status,
  });
}

/// Safe empty default for unrelated widget tests.
class EmptyTaskGateway implements TaskGateway {
  const EmptyTaskGateway();

  @override
  Future<List<HouseholdTask>> getTasks(String householdId) async => const [];

  @override
  Future<HouseholdTask> createTask({
    required String householdId,
    required String creatorId,
    required CreateTaskInput input,
  }) {
    throw UnimplementedError('TaskGateway not configured');
  }

  @override
  Future<HouseholdTask> updateTaskStatus({
    required String householdId,
    required String taskId,
    required String status,
  }) {
    throw UnimplementedError('TaskGateway not configured');
  }
}

/// Provides the active [TaskGateway] implementation.
final taskGatewayProvider = Provider<TaskGateway>(
  (ref) => const EmptyTaskGateway(),
);
