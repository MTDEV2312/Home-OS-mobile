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

  @override
  TasksState build() {
    final now = ref.watch(clockProvider)();
    final householdId = ref.watch(
      householdControllerProvider.select(
        (s) => s.activeHousehold?.household.id,
      ),
    );
    _disposed = false;
    ref.onDispose(() => _disposed = true);

    if (householdId == null) {
      return TasksState(referenceDate: now);
    }

    Future.microtask(() => _load(householdId, now));
    return TasksState(isLoading: true, referenceDate: now);
  }

  void setFilter(TaskFilter filter) {
    state = state.copyWith(filter: filter);
  }

  /// Creates a task online, caches it in SQLite, and refreshes dashboard metrics.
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

    final created = await ref
        .read(taskGatewayProvider)
        .createTask(
          householdId: householdId,
          creatorId: creatorId,
          input: input,
        );
    final db = ref.read(appDatabaseProvider);
    if (db != null) {
      await db.upsertTask(_toCompanion(householdId, created));
    }
    if (!_disposed) {
      state = state.copyWith(tasks: [...state.tasks, created]);
    }
    await ref.read(dashboardControllerProvider.notifier).refresh();
  }

  /// Toggles a task between COMPLETED and PENDING online, updates cache, and refreshes dashboard.
  Future<void> toggleTaskStatus(HouseholdTask task) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) return;

    final nextStatus = task.isCompleted ? 'PENDING' : 'COMPLETED';
    final updated = await ref
        .read(taskGatewayProvider)
        .updateTaskStatus(
          householdId: householdId,
          taskId: task.id,
          status: nextStatus,
        );
    final db = ref.read(appDatabaseProvider);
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

  Future<void> _load(String householdId, DateTime now) async {
    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();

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

    if (!_disposed) {
      state = state.copyWith(
        tasks: tasks,
        isLoading: false,
        isOffline: isOffline,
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
