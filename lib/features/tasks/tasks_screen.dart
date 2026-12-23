import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/core/widgets/date_picker_field.dart';
import 'package:home_os_mobile/core/widgets/user_avatar.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/members/members_controller.dart';
import 'package:home_os_mobile/features/settings/settings_controller.dart';
import 'package:home_os_mobile/features/tasks/task_detail_sheet.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';
import 'package:home_os_mobile/features/tasks/tasks_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Screen displaying tasks for the active household with view filters.
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(tasksControllerProvider);
      if (!state.isLoading) {
        ref.read(tasksControllerProvider.notifier).refresh();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(tasksControllerProvider);
    final membersState = ref.watch(membersControllerProvider);
    final currentUserId = ref.watch(currentAuthUserProvider)?.id;
    final settingsState = ref.watch(settingsControllerProvider);
    final membersById = <String, HouseholdMemberDetails>{
      for (final m in membersState.members) m.userId: m,
    };
    final tasks = state.filteredTasks;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      key: const Key('tasks_screen'),
      appBar: AppBar(
        title: const Text('Tareas'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
        actions: [
          IconButton(
            key: const Key('tasks_refresh_button'),
            tooltip: 'Actualizar',
            onPressed: () =>
                ref.read(tasksControllerProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                children: [
                  for (final filter in TaskFilter.values) ...[
                    ChoiceChip(
                      key: Key('task_filter_${filter.name}'),
                      label: Text(filter.label),
                      selected: state.filter == filter,
                      onSelected: (_) => ref
                          .read(tasksControllerProvider.notifier)
                          .setFilter(filter),
                    ),
                    if (filter != TaskFilter.values.last)
                      const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            if (state.pendingSyncCount > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: Container(
                  key: const Key('tasks_pending_sync_banner'),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.sync, size: 16, color: colors.onSurface),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          state.pendingSyncCount == 1
                              ? '1 cambio pendiente de sincronizar'
                              : '${state.pendingSyncCount} cambios pendientes de sincronizar',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: state.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: () =>
                          ref.read(tasksControllerProvider.notifier).refresh(),
                      child: tasks.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: const [
                                Padding(
                                  padding: EdgeInsets.all(48),
                                  child: Center(
                                    child: Text('No hay tareas en esta vista.'),
                                  ),
                                ),
                              ],
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
                              itemCount: tasks.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final task = tasks[index];
                        final dateText = task.dateOnly;
                        final assignee = task.assignedTo != null
                            ? membersById[task.assignedTo!]
                            : null;
                        final assigneeName = assignee != null
                            ? (assignee.name.trim().isNotEmpty
                                  ? assignee.name.trim()
                                  : assignee.email)
                            : null;
                        final isCurrentAssignee =
                            assignee != null &&
                            assignee.userId == currentUserId;
                        final assigneePreviewBytes = isCurrentAssignee
                            ? settingsState.avatarPreviewBytes
                            : null;
                        final assigneeAvatarUrl = assignee == null
                            ? null
                            : (isCurrentAssignee
                                  ? (settingsState.avatarCleared
                                        ? null
                                        : (settingsState.avatarUrl ??
                                              assignee.avatarUrl))
                                  : assignee.avatarUrl);
                        final recurrenceText = task.isRecurring
                            ? (task.recurrenceRule ?? 'Recurrente')
                            : null;
                        final hasMeta =
                            dateText != null ||
                            assigneeName != null ||
                            recurrenceText != null;

                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                          child: Row(
                            children: [
                              Checkbox(
                                key: Key('task_toggle_${task.id}'),
                                value: task.isCompleted,
                                onChanged: (_) => ref
                                    .read(tasksControllerProvider.notifier)
                                    .toggleTaskStatus(task),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: InkWell(
                                  key: Key('task_open_detail_${task.id}'),
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () => showTaskDetailSheet(
                                    context,
                                    initialTask: task,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 2,
                                      horizontal: 2,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          task.title,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                                decoration: task.isCompleted
                                                    ? TextDecoration.lineThrough
                                                    : null,
                                              ),
                                        ),
                                        if (hasMeta) ...[
                                          const SizedBox(height: 4),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 2,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              if (dateText != null)
                                                Text(
                                                  dateText,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: colors
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                              if (assignee != null &&
                                                  assigneeName != null)
                                                Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    UserAvatar(
                                                      name: assigneeName,
                                                      email: assignee.email,
                                                      avatarUrl:
                                                          assigneeAvatarUrl,
                                                      previewBytes:
                                                          assigneePreviewBytes,
                                                      radius: 9,
                                                      backgroundColor: colors
                                                          .primaryContainer,
                                                      foregroundColor: colors
                                                          .onPrimaryContainer,
                                                      imageKey: Key(
                                                        'task_assignee_avatar_memory_${task.id}',
                                                      ),
                                                      networkImageKey: Key(
                                                        'task_assignee_avatar_network_${task.id}',
                                                      ),
                                                      initialsKey: Key(
                                                        'task_assignee_avatar_initials_${task.id}',
                                                      ),
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Flexible(
                                                      child: Text(
                                                        assigneeName,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: theme
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: colors
                                                                  .onSurfaceVariant,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              if (recurrenceText != null)
                                                Text(
                                                  recurrenceText,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: colors
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  task.priorityLabel,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onPrimaryContainer,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              IconButton(
                                key: Key('task_edit_${task.id}'),
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                tooltip: 'Editar tarea',
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (_) =>
                                      TaskFormDialog(initialTask: task),
                                ),
                              ),
                              IconButton(
                                key: Key('task_delete_${task.id}'),
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                  color: colors.error,
                                ),
                                tooltip: 'Eliminar tarea',
                                onPressed: () =>
                                    confirmDeleteTaskDialog(context, ref, task),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('add_task_button'),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => const TaskFormDialog(),
        ),
        child: const Icon(Icons.add),
      ),
    );
  }
}

/// Shows a confirmation dialog and deletes [task] when confirmed.
Future<bool> confirmDeleteTaskDialog(
  BuildContext context,
  WidgetRef ref,
  HouseholdTask task,
) async {
  final notifier = ref.read(tasksControllerProvider.notifier);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Eliminar tarea'),
      content: Text('¿Deseas eliminar "${task.title}"?'),
      actions: [
        TextButton(
          key: const Key('cancel_delete_task_button'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('confirm_delete_task_button'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Eliminar'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    await notifier.deleteTask(task);
    return true;
  }
  return false;
}

/// Dialog for creating or editing a household task.
class TaskFormDialog extends ConsumerStatefulWidget {
  const TaskFormDialog({super.key, this.initialTask});

  final HouseholdTask? initialTask;

  @override
  ConsumerState<TaskFormDialog> createState() => _TaskFormDialogState();
}

class _TaskFormDialogState extends ConsumerState<TaskFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  String? _dueDate;
  late String _priority;
  String? _assignedTo;
  late bool _isRecurring;
  late String _recurrenceRule;
  bool _submitting = false;
  String? _error;

  static const _priorityOptions = <(String, String)>[
    ('LOW', 'Baja'),
    ('MEDIUM', 'Media'),
    ('HIGH', 'Alta'),
    ('URGENT', 'Urgente'),
  ];

  static const _recurrenceOptions = <String>[
    'Diaria',
    'Semanal',
    'Mensual',
    'Trimestral',
    'Personalizada',
  ];

  @override
  void initState() {
    super.initState();
    final task = widget.initialTask;
    _titleController = TextEditingController(text: task?.title ?? '');
    _descriptionController = TextEditingController(
      text: task?.description ?? '',
    );
    _dueDate = task?.dateOnly;
    _priority = task?.priority ?? 'MEDIUM';
    _assignedTo = task?.assignedTo;
    _isRecurring = task?.isRecurring ?? false;
    _recurrenceRule = _recurrenceOptions.contains(task?.recurrenceRule)
        ? task!.recurrenceRule!
        : 'Semanal';
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    final desc = _descriptionController.text.trim();
    final input = CreateTaskInput(
      title: _titleController.text.trim(),
      description: desc.isEmpty ? null : desc,
      priority: _priority,
      dueDate: _dueDate,
      assignedTo: _assignedTo,
      isRecurring: _isRecurring,
      recurrenceRule: _isRecurring ? _recurrenceRule : null,
    );

    try {
      final controller = ref.read(tasksControllerProvider.notifier);
      if (widget.initialTask == null) {
        await controller.createTask(input);
      } else {
        await controller.updateTask(widget.initialTask!, input);
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on TaskFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _submitting = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = widget.initialTask == null
              ? 'No se pudo crear la tarea'
              : 'No se pudo actualizar la tarea';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.initialTask != null;
    final members = ref.watch(membersControllerProvider).members;

    return AlertDialog(
      title: Text(isEditing ? 'Editar tarea' : 'Nueva tarea'),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('task_title_field'),
                  controller: _titleController,
                  decoration: const InputDecoration(labelText: 'Título'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'El título es requerido'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('task_description_field'),
                  controller: _descriptionController,
                  decoration: const InputDecoration(labelText: 'Descripción'),
                  maxLines: 2,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('task_priority_field'),
                  initialValue: _priority,
                  decoration: const InputDecoration(labelText: 'Prioridad'),
                  items: [
                    for (final (value, label) in _priorityOptions)
                      DropdownMenuItem(value: value, child: Text(label)),
                  ],
                  onChanged: _submitting
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() => _priority = value);
                          }
                        },
                ),
                const SizedBox(height: 12),
                DatePickerField(
                  key: const Key('task_due_date_field'),
                  clearButtonKey: const Key('task_due_date_clear_button'),
                  labelText: 'Fecha límite',
                  value: _dueDate,
                  now: ref.watch(clockProvider)(),
                  enabled: !_submitting,
                  allowClear: true,
                  onChanged: (value) => setState(() => _dueDate = value),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  key: const Key('task_assignee_field'),
                  initialValue: _assignedTo,
                  decoration: const InputDecoration(labelText: 'Asignar a'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Sin asignar'),
                    ),
                    for (final member in members)
                      DropdownMenuItem<String?>(
                        value: member.userId,
                        child: Text(
                          member.name.trim().isNotEmpty
                              ? member.name.trim()
                              : member.email,
                        ),
                      ),
                    if (_assignedTo != null &&
                        !members.any((m) => m.userId == _assignedTo))
                      DropdownMenuItem<String?>(
                        value: _assignedTo,
                        child: const Text('Miembro asignado'),
                      ),
                  ],
                  onChanged: _submitting
                      ? null
                      : (value) => setState(() => _assignedTo = value),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  key: const Key('task_recurring_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tarea recurrente'),
                  value: _isRecurring,
                  onChanged: _submitting
                      ? null
                      : (value) => setState(() => _isRecurring = value),
                ),
                if (_isRecurring) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    key: const Key('task_recurrence_rule_field'),
                    initialValue: _recurrenceRule,
                    decoration: const InputDecoration(labelText: 'Frecuencia'),
                    items: [
                      for (final option in _recurrenceOptions)
                        DropdownMenuItem(value: option, child: Text(option)),
                    ],
                    onChanged: _submitting
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _recurrenceRule = value);
                            }
                          },
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('save_task_button'),
          onPressed: _submitting ? null : _submit,
          child: Text(isEditing ? 'Guardar cambios' : 'Guardar'),
        ),
      ],
    );
  }
}
