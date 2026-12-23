import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/widgets/user_avatar.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/members/members_controller.dart';
import 'package:home_os_mobile/features/settings/settings_controller.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';
import 'package:home_os_mobile/features/tasks/tasks_controller.dart';
import 'package:home_os_mobile/features/tasks/tasks_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the read-only/actionable detail sheet for a household task.
Future<void> showTaskDetailSheet(
  BuildContext context, {
  required HouseholdTask initialTask,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => TaskDetailSheet(initialTask: initialTask),
  );
}

/// Modal bottom sheet showing full task details with live updates.
class TaskDetailSheet extends ConsumerWidget {
  const TaskDetailSheet({super.key, required this.initialTask});

  final HouseholdTask initialTask;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksState = ref.watch(tasksControllerProvider);
    final membersState = ref.watch(membersControllerProvider);
    final currentUserId = ref.watch(currentAuthUserProvider)?.id;
    final settingsState = ref.watch(settingsControllerProvider);

    HouseholdTask task = initialTask;
    for (final candidate in tasksState.tasks) {
      if (candidate.id == initialTask.id) {
        task = candidate;
        break;
      }
    }

    HouseholdMemberDetails? assignee;
    final assignedId = task.assignedTo;
    if (assignedId != null) {
      for (final member in membersState.members) {
        if (member.userId == assignedId) {
          assignee = member;
          break;
        }
      }
    }

    final isCurrentAssignee =
        assignee != null && assignee.userId == currentUserId;
    final assigneeName = assignee != null
        ? (assignee.name.trim().isNotEmpty
              ? assignee.name.trim()
              : assignee.email)
        : null;
    final assigneePreviewBytes = isCurrentAssignee
        ? settingsState.avatarPreviewBytes
        : null;
    final assigneeAvatarUrl = assignee == null
        ? null
        : (isCurrentAssignee
              ? (settingsState.avatarCleared
                    ? null
                    : (settingsState.avatarUrl ?? assignee.avatarUrl))
              : assignee.avatarUrl);

    final descriptionText = task.description?.trim() ?? '';
    final dueDateText = task.dateOnly;
    final recurrenceText = task.isRecurring
        ? (task.recurrenceRule?.trim().isNotEmpty == true
              ? task.recurrenceRule!.trim()
              : 'Recurrente')
        : 'Única vez';

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SafeArea(
      key: const Key('task_detail_sheet'),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: task.isCompleted
                          ? colors.surfaceContainerHigh
                          : colors.surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      task.isCompleted ? 'Completada' : 'Pendiente',
                      key: const Key('task_detail_status'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      task.priorityLabel,
                      key: const Key('task_detail_priority'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onPrimaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                task.title,
                key: const Key('task_detail_title'),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  decoration: task.isCompleted
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'DESCRIPCIÓN',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                descriptionText.isNotEmpty
                    ? descriptionText
                    : 'Sin descripción',
                key: const Key('task_detail_description'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: descriptionText.isNotEmpty
                      ? colors.onSurface
                      : colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 16),
              _DetailRow(
                icon: Icons.event_outlined,
                label: 'Fecha límite',
                child: Text(
                  dueDateText ?? 'Sin fecha límite',
                  key: const Key('task_detail_due_date'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: dueDateText != null
                        ? colors.onSurface
                        : colors.onSurfaceVariant,
                    fontWeight: dueDateText != null
                        ? FontWeight.w500
                        : FontWeight.normal,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _DetailRow(
                key: const Key('task_detail_assignee'),
                icon: Icons.person_outline,
                label: 'Responsable',
                child: assignee != null && assigneeName != null
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          UserAvatar(
                            name: assigneeName,
                            email: assignee.email,
                            avatarUrl: assigneeAvatarUrl,
                            previewBytes: assigneePreviewBytes,
                            radius: 12,
                            backgroundColor: colors.primaryContainer,
                            foregroundColor: colors.onPrimaryContainer,
                            imageKey: const Key(
                              'task_detail_assignee_avatar_memory',
                            ),
                            networkImageKey: const Key(
                              'task_detail_assignee_avatar_network',
                            ),
                            initialsKey: const Key(
                              'task_detail_assignee_avatar_initials',
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              assigneeName,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Text(
                        'Sin asignar',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              _DetailRow(
                icon: Icons.repeat,
                label: 'Recurrencia',
                child: Text(
                  recurrenceText,
                  key: const Key('task_detail_recurrence'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: task.isRecurring
                        ? colors.onSurface
                        : colors.onSurfaceVariant,
                    fontWeight: task.isRecurring
                        ? FontWeight.w500
                        : FontWeight.normal,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const Key('task_detail_toggle_status_button'),
                onPressed: () => ref
                    .read(tasksControllerProvider.notifier)
                    .toggleTaskStatus(task),
                icon: Icon(
                  task.isCompleted
                      ? Icons.replay_outlined
                      : Icons.check_circle_outline,
                  size: 18,
                ),
                label: Text(
                  task.isCompleted
                      ? 'Marcar como pendiente'
                      : 'Marcar como completada',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('task_detail_edit_button'),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => TaskFormDialog(initialTask: task),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Editar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('task_detail_delete_button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.error,
                      ),
                      onPressed: () async {
                        final deleted = await confirmDeleteTaskDialog(
                          context,
                          ref,
                          task,
                        );
                        if (deleted && context.mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Eliminar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    super.key,
    required this.icon,
    required this.label,
    required this.child,
  });

  final IconData icon;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      children: [
        Icon(icon, size: 18, color: colors.onSurfaceVariant),
        const SizedBox(width: 10),
        SizedBox(
          width: 104,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}
