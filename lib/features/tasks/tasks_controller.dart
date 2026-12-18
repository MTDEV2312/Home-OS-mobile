import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_controller.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';

/// View filters matching HomeOS web Tasks screen.
enum TaskFilter {
  todas('Todas'),
  hoy('Hoy'),
  proximas('Próximas'),
  completadas('Completadas');

  const TaskFilter(this.label);

  final String label;
}

/// State of the household tasks list and offline sync status.
class TasksState {
  const TasksState({
    this.tasks = const [],
    this.filter = TaskFilter.todas,
    this.isLoading = false,
    this.isOffline = false,
    this.pendingSyncCount = 0,
    required this.referenceDate,
  });

  final List<HouseholdTask> tasks;
  final TaskFilter filter;
  final bool isLoading;
  final bool isOffline;
  final int pendingSyncCount;
  final DateTime referenceDate;

  String get _todayStr {
    final y = referenceDate.year;
    final m = referenceDate.month.toString().padLeft(2, '0');
    final d = referenceDate.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  List<HouseholdTask> get filteredTasks {
    switch (filter) {
      case TaskFilter.todas:
        return tasks;
      case TaskFilter.hoy:
        return tasks
            .where((t) => !t.isCompleted && t.dateOnly == _todayStr)
            .toList();
      case TaskFilter.proximas:
        return tasks
            .where(
              (t) =>
                  !t.isCompleted &&
                  (t.dateOnly == null || t.dateOnly != _todayStr),
            )
            .toList();
      case TaskFilter.completadas:
        return tasks.where((t) => t.isCompleted).toList();
    }
  }

  TasksState copyWith({
    List<HouseholdTask>? tasks,
    TaskFilter? filter,
    bool? isLoading,
    bool? isOffline,
    int? pendingSyncCount,
    DateTime? referenceDate,
  }) {
    return TasksState(
      tasks: tasks ?? this.tasks,
      filter: filter ?? this.filter,
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
      pendingSyncCount: pendingSyncCount ?? this.pendingSyncCount,
      referenceDate: referenceDate ?? this.referenceDate,
    );
  }
}

/// Loads, caches, and filters tasks for the active household.
class TasksController extends Notifier<TasksState> {
  bool _disposed = false;
  bool _isSyncing = false;
  int _localIdSeq = 0;

  @override
  TasksState build() {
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
      return TasksState(referenceDate: now);
    }

    Future.microtask(() => _load(householdId, now));
    return TasksState(isLoading: true, referenceDate: now);
  }

  void setFilter(TaskFilter filter) {
    state = state.copyWith(filter: filter);
  }

  /// Reloads tasks for the active household (flushing pending ops first if online).
  Future<void> refresh() async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null || _disposed) return;

    final now = ref.read(clockProvider)();
    await _load(householdId, now);
  }

  /// Creates a task online, or saves locally and queues sync when offline.
  Future<void> createTask(CreateTaskInput input) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    final creatorId = ref.read(currentAuthUserProvider)?.id;
    if (householdId == null || creatorId == null) {
      throw const TaskFailure('No hay un hogar o usuario activo');
    }

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final now = ref.read(clockProvider)();
      final localId =
          'local-task-${now.microsecondsSinceEpoch}-${++_localIdSeq}';
      final localTask = HouseholdTask(
        id: localId,
        householdId: householdId,
        title: input.title,
        description: input.description,
        priority: input.priority,
        status: 'PENDING',
        dueDate: input.dueDate,
        assignedTo: input.assignedTo,
        isRecurring: input.isRecurring,
        recurrenceRule: input.isRecurring ? input.recurrenceRule : null,
        updatedAt: now,
      );
      final pendingCount = await _persistOfflineTaskMutation(
        db: db,
        householdId: householdId,
        task: localTask,
        entityId: localId,
        operation: 'CREATE',
        payload: {
          'creator_id': creatorId,
          'title': input.title,
          'description': input.description,
          'priority': input.priority,
          'due_date': input.dueDate,
          'assigned_to': input.assignedTo,
          'is_recurring': input.isRecurring,
          'recurrence_rule': input.isRecurring ? input.recurrenceRule : null,
          'status': 'PENDING',
        },
      );
      if (!_disposed) {
        state = state.copyWith(
          tasks: [...state.tasks, localTask],
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      await ref.read(dashboardControllerProvider.notifier).refresh();
      return;
    }

    final created = await ref
        .read(taskGatewayProvider)
        .createTask(
          householdId: householdId,
          creatorId: creatorId,
          input: input,
        );
    if (db != null) {
      await db.upsertTask(_toCompanion(householdId, created));
    }
    if (!_disposed) {
      state = state.copyWith(tasks: [...state.tasks, created]);
    }
    await ref.read(dashboardControllerProvider.notifier).refresh();
  }

  /// Updates editable fields of a task online or queues offline.
  Future<void> updateTask(HouseholdTask task, CreateTaskInput input) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const TaskFailure('No hay un hogar activo');
    }

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final updated = task.copyWith(
        title: input.title,
        description: input.description,
        priority: input.priority,
        dueDate: input.dueDate,
        assignedTo: input.assignedTo,
        isRecurring: input.isRecurring,
        recurrenceRule: input.isRecurring ? input.recurrenceRule : null,
        updatedAt: ref.read(clockProvider)(),
      );
      final pendingCount = await _persistOfflineTaskMutation(
        db: db,
        householdId: householdId,
        task: updated,
        entityId: task.id,
        operation: 'UPDATE',
        payload: {
          'title': input.title,
          'description': input.description,
          'priority': input.priority,
          'due_date': input.dueDate,
          'assigned_to': input.assignedTo,
          'is_recurring': input.isRecurring,
          'recurrence_rule': input.isRecurring ? input.recurrenceRule : null,
        },
      );
      if (!_disposed) {
        state = state.copyWith(
          tasks: [
            for (final t in state.tasks)
              if (t.id == updated.id) updated else t,
          ],
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      await ref.read(dashboardControllerProvider.notifier).refresh();
      return;
    }

    final updated = await ref
        .read(taskGatewayProvider)
        .updateTask(householdId: householdId, taskId: task.id, input: input);
    if (db != null) {
      await db.upsertTask(_toCompanion(householdId, updated));
    }
    if (!_disposed) {
      state = state.copyWith(
        tasks: [
          for (final t in state.tasks)
            if (t.id == updated.id) updated else t,
        ],
      );
    }
    await ref.read(dashboardControllerProvider.notifier).refresh();
  }

  /// Deletes a task online, or removes locally and queues/cancels sync offline.
  Future<void> deleteTask(HouseholdTask task) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) return;

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final isLocalOnly = task.id.startsWith('local-task-');
      int pendingCount;
      if (db != null) {
        await db.deleteTask(householdId: householdId, taskId: task.id);
        await db.deletePendingSyncOperationsForEntity(
          householdId: householdId,
          entityType: 'task',
          entityId: task.id,
        );
        if (!isLocalOnly) {
          await db.enqueueSyncOperation(
            PendingSyncOperationsCompanion.insert(
              householdId: householdId,
              entityType: 'task',
              entityId: task.id,
              operation: 'DELETE',
              payload: '{}',
            ),
          );
        }
        pendingCount = (await db.getPendingSyncOperations(
          householdId,
          entityType: 'task',
        )).length;
      } else {
        pendingCount = isLocalOnly
            ? (state.pendingSyncCount > 0 ? state.pendingSyncCount - 1 : 0)
            : state.pendingSyncCount + 1;
      }
      if (!_disposed) {
        state = state.copyWith(
          tasks: [
            for (final t in state.tasks)
              if (t.id != task.id) t,
          ],
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      await ref.read(dashboardControllerProvider.notifier).refresh();
      return;
    }

    await ref
        .read(taskGatewayProvider)
        .deleteTask(householdId: householdId, taskId: task.id);
    if (db != null) {
      await db.deleteTask(householdId: householdId, taskId: task.id);
    }
    if (!_disposed) {
      state = state.copyWith(
        tasks: [
          for (final t in state.tasks)
            if (t.id != task.id) t,
        ],
      );
    }
    await ref.read(dashboardControllerProvider.notifier).refresh();
  }

  /// Toggles a task between COMPLETED and PENDING online or queues offline.
  Future<void> toggleTaskStatus(HouseholdTask task) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) return;

    final nextStatus = task.isCompleted ? 'PENDING' : 'COMPLETED';
    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final updated = task.copyWith(
        status: nextStatus,
        updatedAt: ref.read(clockProvider)(),
      );
      final pendingCount = await _persistOfflineTaskMutation(
        db: db,
        householdId: householdId,
        task: updated,
        entityId: task.id,
        operation: 'UPDATE_STATUS',
        payload: {'status': nextStatus},
      );
      if (!_disposed) {
        state = state.copyWith(
          tasks: [
            for (final t in state.tasks)
              if (t.id == updated.id) updated else t,
          ],
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      await ref.read(dashboardControllerProvider.notifier).refresh();
      return;
    }

    final updated = await ref
        .read(taskGatewayProvider)
        .updateTaskStatus(
          householdId: householdId,
          taskId: task.id,
          status: nextStatus,
        );
    if (db != null) {
      await db.upsertTask(_toCompanion(householdId, updated));
    }
    if (!_disposed) {
      state = state.copyWith(
        tasks: [
          for (final t in state.tasks)
            if (t.id == updated.id) updated else t,
        ],
      );
    }
    await ref.read(dashboardControllerProvider.notifier).refresh();
  }

  Future<int> _persistOfflineTaskMutation({
    required AppDatabase? db,
    required String householdId,
    required HouseholdTask task,
    required String entityId,
    required String operation,
    required Map<String, Object?> payload,
  }) async {
    if (db == null) {
      return state.pendingSyncCount + 1;
    }
    await db.upsertTask(_toCompanion(householdId, task));
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: householdId,
        entityType: 'task',
        entityId: entityId,
        operation: operation,
        payload: jsonEncode(payload),
      ),
    );
    return (await db.getPendingSyncOperations(
      householdId,
      entityType: 'task',
    )).length;
  }

  /// Flushes queued offline task mutations in FIFO order when back online.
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
          entityType: 'task',
        );
        if (ops.isEmpty) break;
        final op = ops.first;

        try {
          final payload = Map<String, dynamic>.from(
            jsonDecode(op.payload) as Map,
          );
          if (op.operation == 'CREATE') {
            final creatorId =
                (payload['creator_id'] as String?) ??
                ref.read(currentAuthUserProvider)?.id;
            if (creatorId == null) break;
            final created = await ref
                .read(taskGatewayProvider)
                .createTask(
                  householdId: householdId,
                  creatorId: creatorId,
                  input: CreateTaskInput(
                    title: (payload['title'] ?? '') as String,
                    description: payload['description'] as String?,
                    priority: (payload['priority'] ?? 'MEDIUM') as String,
                    dueDate: payload['due_date'] as String?,
                    assignedTo: payload['assigned_to'] as String?,
                    isRecurring: (payload['is_recurring'] as bool?) ?? false,
                    recurrenceRule: payload['recurrence_rule'] as String?,
                  ),
                );
            await db.replaceTaskId(
              localId: op.entityId,
              syncedTask: _toCompanion(householdId, created),
            );
            await db.remapPendingSyncEntityId(
              householdId: householdId,
              entityType: 'task',
              fromEntityId: op.entityId,
              toEntityId: created.id,
            );
            await db.deletePendingSyncOperation(op.id);
          } else if (op.operation == 'UPDATE_STATUS') {
            final status = (payload['status'] ?? 'PENDING') as String;
            final updated = await ref
                .read(taskGatewayProvider)
                .updateTaskStatus(
                  householdId: householdId,
                  taskId: op.entityId,
                  status: status,
                );
            await db.upsertTask(_toCompanion(householdId, updated));
            await db.deletePendingSyncOperation(op.id);
          } else if (op.operation == 'UPDATE') {
            final updated = await ref
                .read(taskGatewayProvider)
                .updateTask(
                  householdId: householdId,
                  taskId: op.entityId,
                  input: CreateTaskInput(
                    title: (payload['title'] ?? '') as String,
                    description: payload['description'] as String?,
                    priority: (payload['priority'] ?? 'MEDIUM') as String,
                    dueDate: payload['due_date'] as String?,
                    assignedTo: payload['assigned_to'] as String?,
                    isRecurring: (payload['is_recurring'] as bool?) ?? false,
                    recurrenceRule: payload['recurrence_rule'] as String?,
                  ),
                );
            await db.upsertTask(_toCompanion(householdId, updated));
            await db.deletePendingSyncOperation(op.id);
          } else if (op.operation == 'DELETE') {
            await ref
                .read(taskGatewayProvider)
                .deleteTask(householdId: householdId, taskId: op.entityId);
            await db.deleteTask(householdId: householdId, taskId: op.entityId);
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
        entityType: 'task',
      )).length;

      if (remaining == 0) {
        try {
          final remoteTasks = await ref
              .read(taskGatewayProvider)
              .getTasks(householdId);
          await _cacheTasks(db, householdId, remoteTasks);
          if (!_disposed) {
            state = state.copyWith(
              tasks: remoteTasks,
              isLoading: false,
              isOffline: false,
              pendingSyncCount: 0,
            );
          }
          await ref.read(dashboardControllerProvider.notifier).refresh();
        } catch (_) {
          final cached = await _readCachedTasks(db, householdId);
          if (!_disposed) {
            state = state.copyWith(
              tasks: cached,
              isLoading: false,
              isOffline: true,
              pendingSyncCount: 0,
            );
          }
        }
      } else {
        final cached = await _readCachedTasks(db, householdId);
        if (!_disposed) {
          state = state.copyWith(
            tasks: cached,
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

  Future<void> _load(String householdId, DateTime now) async {
    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();

    if (online && db != null) {
      final pending = await db.getPendingSyncOperations(
        householdId,
        entityType: 'task',
      );
      if (pending.isNotEmpty) {
        await syncPendingOperations(householdId);
        return;
      }
    }

    List<HouseholdTask> tasks;
    var isOffline = !online;

    if (online) {
      try {
        tasks = await ref.read(taskGatewayProvider).getTasks(householdId);
        if (db != null) {
          await _cacheTasks(db, householdId, tasks);
        }
        isOffline = false;
      } catch (_) {
        tasks = db != null ? await _readCachedTasks(db, householdId) : const [];
        isOffline = true;
      }
    } else {
      tasks = db != null ? await _readCachedTasks(db, householdId) : const [];
    }

    final pendingSyncCount = db != null
        ? (await db.getPendingSyncOperations(
            householdId,
            entityType: 'task',
          )).length
        : 0;

    if (!_disposed) {
      state = state.copyWith(
        tasks: tasks,
        isLoading: false,
        isOffline: isOffline,
        pendingSyncCount: pendingSyncCount,
        referenceDate: now,
      );
    }
  }

  CachedTasksCompanion _toCompanion(String householdId, HouseholdTask task) {
    return CachedTasksCompanion.insert(
      id: task.id,
      householdId: householdId,
      title: task.title,
      description: Value(task.description),
      priority: task.priority,
      status: task.status,
      dueDate: Value(task.dueDate),
      assignedTo: Value(task.assignedTo),
      isRecurring: Value(task.isRecurring),
      recurrenceRule: Value(task.recurrenceRule),
      updatedAt: Value(task.updatedAt),
    );
  }

  Future<void> _cacheTasks(
    AppDatabase db,
    String householdId,
    List<HouseholdTask> tasks,
  ) {
    return db.replaceTasksForHousehold(householdId, [
      for (final t in tasks) _toCompanion(householdId, t),
    ]);
  }

  Future<List<HouseholdTask>> _readCachedTasks(
    AppDatabase db,
    String householdId,
  ) async {
    final rows = await db.getTasksForHousehold(householdId);
    return [
      for (final r in rows)
        HouseholdTask(
          id: r.id,
          householdId: r.householdId,
          title: r.title,
          description: r.description,
          priority: r.priority,
          status: r.status,
          dueDate: r.dueDate,
          assignedTo: r.assignedTo,
          isRecurring: r.isRecurring,
          recurrenceRule: r.recurrenceRule,
          updatedAt: r.updatedAt,
        ),
    ];
  }
}

final tasksControllerProvider = NotifierProvider<TasksController, TasksState>(
  TasksController.new,
);
