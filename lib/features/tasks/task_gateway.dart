import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Task operation error with a user-facing message.
class TaskFailure implements Exception {
  const TaskFailure(this.message);

  final String message;
}

const Object _unset = Object();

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
    Object? description = _unset,
    String? priority,
    String? status,
    Object? dueDate = _unset,
    Object? assignedTo = _unset,
    bool? isRecurring,
    Object? recurrenceRule = _unset,
    Object? updatedAt = _unset,
  }) {
    return HouseholdTask(
      id: id ?? this.id,
      householdId: householdId,
      title: title ?? this.title,
      description: identical(description, _unset)
          ? this.description
          : description as String?,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      dueDate: identical(dueDate, _unset) ? this.dueDate : dueDate as String?,
      assignedTo: identical(assignedTo, _unset)
          ? this.assignedTo
          : assignedTo as String?,
      isRecurring: isRecurring ?? this.isRecurring,
      recurrenceRule: identical(recurrenceRule, _unset)
          ? this.recurrenceRule
          : recurrenceRule as String?,
      updatedAt: identical(updatedAt, _unset)
          ? this.updatedAt
          : updatedAt as DateTime?,
    );
  }
}

/// Input payload for creating or updating a household task.
class CreateTaskInput {
  const CreateTaskInput({
    required this.title,
    this.description,
    this.priority = 'MEDIUM',
    this.dueDate,
    this.assignedTo,
    this.isRecurring = false,
    this.recurrenceRule,
  });

  final String title;
  final String? description;
  final String priority;
  final String? dueDate;
  final String? assignedTo;
  final bool isRecurring;
  final String? recurrenceRule;
}

/// Contract for household task queries and mutations.
abstract class TaskGateway {
  Future<List<HouseholdTask>> getTasks(String householdId);

  Future<HouseholdTask> createTask({
    required String householdId,
    required String creatorId,
    required CreateTaskInput input,
  });

  Future<HouseholdTask> updateTask({
    required String householdId,
    required String taskId,
    required CreateTaskInput input,
  });

  Future<HouseholdTask> updateTaskStatus({
    required String householdId,
    required String taskId,
    required String status,
  });

  Future<void> deleteTask({
    required String householdId,
    required String taskId,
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
  Future<HouseholdTask> updateTask({
    required String householdId,
    required String taskId,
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

  @override
  Future<void> deleteTask({
    required String householdId,
    required String taskId,
  }) {
    throw UnimplementedError('TaskGateway not configured');
  }
}

/// Provides the active [TaskGateway] implementation.
final taskGatewayProvider = Provider<TaskGateway>(
  (ref) => const EmptyTaskGateway(),
);
