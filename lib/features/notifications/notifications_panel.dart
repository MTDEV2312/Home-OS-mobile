import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/notifications/notifications_controller.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the in-app notifications sheet from the dashboard app bar.
Future<void> showNotificationsPanel(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const NotificationsPanel(),
  );
}

/// Bottom sheet displaying active in-app notifications for the current household.
class NotificationsPanel extends ConsumerWidget {
  const NotificationsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(notificationsControllerProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SafeArea(
      key: const Key('notifications_panel'),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  Text(
                    'Notificaciones',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (state.unreadCount > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        state.unreadCount == 1
                            ? '1 nueva'
                            : '${state.unreadCount} nuevas',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (state.unreadCount > 0)
                    TextButton(
                      key: const Key('notifications_mark_all_read_button'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => ref
                          .read(notificationsControllerProvider.notifier)
                          .markAllAsRead(),
                      child: const Text('Marcar leídas'),
                    ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            if (state.items.isEmpty)
              Padding(
                key: const Key('notifications_empty_state'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 40,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.notifications_off_outlined,
                      size: 32,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No tienes notificaciones pendientes',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Te avisaremos cuando haya novedades o avisos en tu hogar.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: state.items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = state.items[index];
                    final iconData = switch (item.type) {
                      AppNotificationType.success => Icons.check_circle_outline,
                      AppNotificationType.warning =>
                        Icons.warning_amber_outlined,
                      AppNotificationType.alert => Icons.error_outline,
                      AppNotificationType.info => Icons.info_outline,
                    };
                    final iconColor = switch (item.type) {
                      AppNotificationType.success => colors.primary,
                      AppNotificationType.warning => colors.primary,
                      AppNotificationType.alert => colors.error,
                      AppNotificationType.info => colors.onSurfaceVariant,
                    };

                    return InkWell(
                      key: Key('notification_item_${item.id}'),
                      onTap: () async {
                        await ref
                            .read(notificationsControllerProvider.notifier)
                            .markAsRead(item.id);
                        if (!context.mounted) return;
                        if (item.link != null) {
                          Navigator.of(context).pop();
                          context.go(item.link!);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        color: item.read
                            ? null
                            : colors.surfaceContainer.withValues(alpha: 0.45),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(iconData, size: 18, color: iconColor),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if (!item.read) ...[
                                        Container(
                                          key: Key(
                                            'notification_unread_dot_${item.id}',
                                          ),
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            color: colors.error,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Expanded(
                                        child: Text(
                                          item.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: item.read
                                                    ? FontWeight.w500
                                                    : FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.description,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!item.read)
                              IconButton(
                                key: Key('notification_mark_read_${item.id}'),
                                tooltip: 'Marcar como leída',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => ref
                                    .read(
                                      notificationsControllerProvider.notifier,
                                    )
                                    .markAsRead(item.id),
                                icon: Icon(
                                  Icons.done,
                                  size: 18,
                                  color: colors.primary,
                                ),
                              ),
                            IconButton(
                              key: Key('notification_delete_${item.id}'),
                              tooltip: 'Eliminar',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => ref
                                  .read(
                                    notificationsControllerProvider.notifier,
                                  )
                                  .deleteNotification(item.id),
                              icon: Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            if (state.items.isNotEmpty) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
                child: Row(
                  children: [
                    Text(
                      state.items.length == 1
                          ? '1 notificación'
                          : '${state.items.length} notificaciones',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      key: const Key('notifications_clear_all_button'),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.error,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => ref
                          .read(notificationsControllerProvider.notifier)
                          .clearAll(),
                      child: const Text('Limpiar todo'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
