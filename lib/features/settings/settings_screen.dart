import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/settings/settings_controller.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:material_ui/material_ui.dart';

/// Screen for customizing HomeOS appearance, notifications, and profile.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themePreference = ref.watch(themePreferenceProvider);
    final themeController = ref.read(themePreferenceProvider.notifier);
    final settingsState = ref.watch(settingsControllerProvider);
    final settingsController = ref.read(settingsControllerProvider.notifier);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    Future<void> onToggle({
      bool? tasks,
      bool? expenses,
      bool? maintenance,
      bool? shopping,
    }) async {
      final messenger = ScaffoldMessenger.of(context);
      await settingsController.toggleNotification(
        tasks: tasks,
        expenses: expenses,
        maintenance: maintenance,
        shopping: shopping,
      );
      if (!context.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Preferencia guardada.')));
    }

    return Scaffold(
      key: const Key('settings_screen'),
      appBar: AppBar(
        title: const Text('Configuración'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            _SettingsSectionCard(
              key: const Key('settings_appearance_section'),
              title: 'Apariencia',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Elige cómo deseas que se vea HomeOS.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (final option in AppThemePreference.values) ...[
                        Expanded(
                          child: _ThemeOptionButton(
                            key: Key('settings_theme_${option.storageKey}'),
                            option: option,
                            selected: themePreference == option,
                            onTap: () => themeController.setTheme(option),
                          ),
                        ),
                        if (option != AppThemePreference.values.last)
                          const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _ProfileSection(
              key: const Key('settings_profile_section'),
              displayName: settingsState.displayName,
              email: settingsState.email,
              onSaveName: settingsController.updateDisplayName,
            ),
            const SizedBox(height: 16),
            _SettingsSectionCard(
              key: const Key('settings_notifications_section'),
              title: 'Notificaciones',
              child: Column(
                children: [
                  SwitchListTile(
                    key: const Key('settings_notif_tasks'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Tareas'),
                    subtitle: const Text('Tareas asignadas y vencidas'),
                    value: settingsState.notifications.tasks,
                    onChanged: (value) => onToggle(tasks: value),
                  ),
                  SwitchListTile(
                    key: const Key('settings_notif_expenses'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Gastos'),
                    subtitle: const Text('Nuevos gastos registrados'),
                    value: settingsState.notifications.expenses,
                    onChanged: (value) => onToggle(expenses: value),
                  ),
                  SwitchListTile(
                    key: const Key('settings_notif_maintenance'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mantenimiento'),
                    subtitle: const Text('Servicios próximos o atrasados'),
                    value: settingsState.notifications.maintenance,
                    onChanged: (value) => onToggle(maintenance: value),
                  ),
                  SwitchListTile(
                    key: const Key('settings_notif_shopping'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Compras'),
                    subtitle: const Text('Cambios en listas de compras'),
                    value: settingsState.notifications.shopping,
                    onChanged: (value) => onToggle(shopping: value),
                  ),
                ],
              ),
            ),
          ],
          ),
        ),
      ),
    );
  }
}

class _ProfileSection extends StatefulWidget {
  const _ProfileSection({
    super.key,
    required this.displayName,
    required this.email,
    required this.onSaveName,
  });

  final String displayName;
  final String email;
  final Future<void> Function(String name) onSaveName;

  @override
  State<_ProfileSection> createState() => _ProfileSectionState();
}

class _ProfileSectionState extends State<_ProfileSection> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  String? _error;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.displayName);
    _emailController = TextEditingController(text: widget.email);
  }

  @override
  void didUpdateWidget(covariant _ProfileSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.displayName != widget.displayName &&
        _nameController.text == oldWidget.displayName) {
      _nameController.text = widget.displayName;
    }
    if (oldWidget.email != widget.email) {
      _emailController.text = widget.email;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  String _initials(String source) {
    final parts = source
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .toList();
    if (parts.isEmpty) return 'U';
    return parts.map((p) => p[0].toUpperCase()).join();
  }

  Future<void> _saveProfile() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await widget.onSaveName(_nameController.text);
      if (!mounted) return;
      setState(() => _isSaving = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Perfil actualizado.')));
    } on SettingsFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isSaving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo actualizar tu perfil.';
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final displayLabel = widget.displayName.trim().isNotEmpty
        ? widget.displayName.trim()
        : (widget.email.isNotEmpty ? widget.email.split('@').first : 'Usuario');

    return _SettingsSectionCard(
      title: 'Perfil',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                child: Text(
                  _initials(displayLabel),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayLabel,
                      key: const Key('settings_profile_display_name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      widget.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('settings_name_input'),
            controller: _nameController,
            enabled: !_isSaving,
            decoration: const InputDecoration(labelText: 'Nombre completo'),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('settings_email_input'),
            controller: _emailController,
            enabled: false,
            decoration: const InputDecoration(
              labelText: 'Email',
              helperText: 'El email no se puede cambiar directamente.',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              key: const Key('settings_profile_error'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.error,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: const Key('settings_save_profile_button'),
              onPressed: _isSaving ? null : _saveProfile,
              child: const Text('Guardar cambios'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({
    super.key,
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: colors.surfaceContainer,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(8),
              ),
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: Text(
              title.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.2,
              ),
            ),
          ),
          Padding(padding: const EdgeInsets.all(16), child: child),
        ],
      ),
    );
  }
}

class _ThemeOptionButton extends StatelessWidget {
  const _ThemeOptionButton({
    super.key,
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final AppThemePreference option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final icon = switch (option) {
      AppThemePreference.light => Icons.light_mode_outlined,
      AppThemePreference.dark => Icons.dark_mode_outlined,
      AppThemePreference.system => Icons.settings_brightness_outlined,
    };

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? colors.surfaceContainerHigh : colors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? colors.primary : colors.outlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? colors.primary : colors.onSurfaceVariant,
            ),
            const SizedBox(height: 6),
            Text(
              option.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
