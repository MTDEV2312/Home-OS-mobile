import 'package:home_os_mobile/features/tasks/task_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [TaskGateway].
class SupabaseTaskGateway implements TaskGateway {
  const SupabaseTaskGateway(this._client);

  final sb.SupabaseClient _client;

  @override
  Future<List<HouseholdTask>> getTasks(String householdId) async {
    try {
      final rows = await _client
          .from('tasks')
          .select('*')
          .eq('household_id', householdId)
          .order('due_date', ascending: true);
      return [
        for (final raw in rows as List<dynamic>)
          _parseTask(Map<String, dynamic>.from(raw as Map)),
      ];
    } on sb.PostgrestException catch (e) {
      throw TaskFailure(e.message);
    }
  }

  @override
  Future<HouseholdTask> createTask({
    required String householdId,
    required String creatorId,
    required CreateTaskInput input,
  }) async {
    try {
      final row = await _client
          .from('tasks')
          .insert({
            'household_id': householdId,
            'creator_id': creatorId,
            'assigned_to': input.assignedTo,
            'title': input.title,
            'description': input.description,
            'due_date': input.dueDate,
            'priority': input.priority,
            'status': 'PENDING',
            'is_recurring': input.isRecurring,
            'recurrence_rule': input.isRecurring ? input.recurrenceRule : null,
          })
          .select()
          .single();
      return _parseTask(Map<String, dynamic>.from(row));
    } on sb.PostgrestException catch (e) {
      throw TaskFailure(e.message);
    }
  }

  @override
  Future<HouseholdTask> updateTask({
    required String householdId,
    required String taskId,
    required CreateTaskInput input,
  }) async {
    try {
      final row = await _client
          .from('tasks')
          .update({
            'title': input.title,
            'description': input.description,
            'priority': input.priority,
            'due_date': input.dueDate,
            'assigned_to': input.assignedTo,
            'is_recurring': input.isRecurring,
            'recurrence_rule': input.isRecurring ? input.recurrenceRule : null,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', taskId)
          .eq('household_id', householdId)
          .select()
          .single();
      return _parseTask(Map<String, dynamic>.from(row));
    } on sb.PostgrestException catch (e) {
      throw TaskFailure(e.message);
    }
  }

  @override
  Future<HouseholdTask> updateTaskStatus({
    required String householdId,
    required String taskId,
    required String status,
  }) async {
    try {
      final row = await _client
          .from('tasks')
          .update({
            'status': status,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', taskId)
          .eq('household_id', householdId)
          .select()
          .single();
      return _parseTask(Map<String, dynamic>.from(row));
    } on sb.PostgrestException catch (e) {
      throw TaskFailure(e.message);
    }
  }

  @override
  Future<void> deleteTask({
    required String householdId,
    required String taskId,
  }) async {
    try {
      await _client
          .from('tasks')
          .delete()
          .eq('id', taskId)
          .eq('household_id', householdId);
    } on sb.PostgrestException catch (e) {
      throw TaskFailure(e.message);
    }
  }

  static HouseholdTask _parseTask(Map<String, dynamic> map) {
    final updatedAtRaw = map['updated_at'] as String?;
    return HouseholdTask(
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
}
