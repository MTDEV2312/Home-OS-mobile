import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/core/widgets/user_avatar.dart';
import 'package:home_os_mobile/features/settings/settings_controller.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:home_os_mobile/features/updates/app_update_controller.dart';
import 'package:home_os_mobile/features/updates/app_update_gateway.dart';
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
    final isAndroid = ref.watch(appUpdateGatewayProvider).isAndroid;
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
              avatarUrl: settingsState.avatarUrl,
              avatarPreviewBytes: settingsState.avatarPreviewBytes,
              onSaveName: settingsController.updateDisplayName,
              onUploadAvatar: settingsController.uploadAvatar,
              onDeleteAvatar: settingsController.deleteAvatar,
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
            const SizedBox(height: 16),
            _SecuritySection(
              key: const Key('settings_security_section'),
              onChangePassword: settingsController.changePassword,
            ),
            if (isAndroid) ...[
              const SizedBox(height: 16),
              const _AppUpdatesSection(
                key: Key('settings_updates_section'),
              ),
            ],
          ],
          ),
        ),
      ),
    );
  }
}

class _ProfileSection extends ConsumerStatefulWidget {
  const _ProfileSection({
    super.key,
    required this.displayName,
    required this.email,
    this.avatarUrl,
    this.avatarPreviewBytes,
    required this.onSaveName,
    required this.onUploadAvatar,
    required this.onDeleteAvatar,
  });

  final String displayName;
  final String email;
  final String? avatarUrl;
  final Uint8List? avatarPreviewBytes;
  final Future<void> Function(String name) onSaveName;
  final Future<void> Function(PickedAvatarFile file) onUploadAvatar;
  final Future<void> Function() onDeleteAvatar;

  @override
  ConsumerState<_ProfileSection> createState() => _ProfileSectionState();
}

class _ProfileSectionState extends ConsumerState<_ProfileSection> {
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

  Future<void> _pickAndUploadAvatar() async {
    final messenger = ScaffoldMessenger.of(context);
    PickedAvatarFile? picked;
    try {
      picked = await ref.read(avatarFilePickerProvider).pickAvatar();
    } on SettingsFailure catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      return;
    }
    if (picked == null || !mounted) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await widget.onUploadAvatar(picked);
      if (!mounted) return;
      setState(() => _isSaving = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Foto de perfil actualizada.')),
        );
    } on SettingsFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isSaving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo actualizar tu foto de perfil.';
        _isSaving = false;
      });
    }
  }

  Future<void> _deleteAvatar() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await widget.onDeleteAvatar();
      if (!mounted) return;
      setState(() => _isSaving = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Foto de perfil eliminada.')),
        );
    } on SettingsFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isSaving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo eliminar tu foto de perfil.';
        _isSaving = false;
      });
    }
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
    final previewBytes = widget.avatarPreviewBytes;
    final avatarUrl = widget.avatarUrl;
    final hasAvatar =
        previewBytes != null || normalizeAvatarUrl(avatarUrl) != null;
    final avatarWidget = UserAvatar(
      name: widget.displayName,
      email: widget.email,
      avatarUrl: avatarUrl,
      previewBytes: previewBytes,
      radius: 24,
      backgroundColor: colors.primary,
      foregroundColor: colors.onPrimary,
      imageKey: const Key('settings_avatar_image'),
      networkImageKey: const Key('settings_avatar_network_image'),
      initialsKey: const Key('settings_avatar_initials'),
    );

    return _SettingsSectionCard(
      title: 'Perfil',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              avatarWidget,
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
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('settings_upload_avatar_button'),
                onPressed: _isSaving ? null : _pickAndUploadAvatar,
                icon: const Icon(Icons.camera_alt_outlined, size: 16),
                label: const Text('Cambiar foto'),
              ),
              if (hasAvatar)
                OutlinedButton.icon(
                  key: const Key('settings_delete_avatar_button'),
                  onPressed: _isSaving ? null : _deleteAvatar,
                  icon: Icon(
                    Icons.delete_outline,
                    size: 16,
                    color: colors.error,
                  ),
                  label: Text(
                    'Eliminar foto',
                    style: TextStyle(color: colors.error),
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

class _SecuritySection extends StatefulWidget {
  const _SecuritySection({super.key, required this.onChangePassword});

  final Future<void> Function({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  })
  onChangePassword;

  @override
  State<_SecuritySection> createState() => _SecuritySectionState();
}

class _SecuritySectionState extends State<_SecuritySection> {
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _showCurrent = false;
  bool _showNew = false;
  bool _showConfirm = false;
  bool _isSaving = false;
  String? _error;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await widget.onChangePassword(
        currentPassword: _currentController.text,
        newPassword: _newController.text,
        confirmPassword: _confirmController.text,
      );
      if (!mounted) return;
      _currentController.clear();
      _newController.clear();
      _confirmController.clear();
      setState(() {
        _showCurrent = false;
        _showNew = false;
        _showConfirm = false;
        _isSaving = false;
      });
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Contraseña actualizada.')),
        );
    } on SettingsFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isSaving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo actualizar la contraseña.';
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return _SettingsSectionCard(
      title: 'Seguridad',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('settings_current_password_input'),
            controller: _currentController,
            obscureText: !_showCurrent,
            enabled: !_isSaving,
            decoration: InputDecoration(
              labelText: 'Contraseña actual',
              suffixIcon: IconButton(
                key: const Key('settings_toggle_current_password'),
                tooltip: _showCurrent
                    ? 'Ocultar contraseña'
                    : 'Mostrar contraseña',
                onPressed: () => setState(() => _showCurrent = !_showCurrent),
                icon: Icon(
                  _showCurrent
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('settings_new_password_input'),
            controller: _newController,
            obscureText: !_showNew,
            enabled: !_isSaving,
            decoration: InputDecoration(
              labelText: 'Nueva contraseña',
              suffixIcon: IconButton(
                key: const Key('settings_toggle_new_password'),
                tooltip: _showNew ? 'Ocultar contraseña' : 'Mostrar contraseña',
                onPressed: () => setState(() => _showNew = !_showNew),
                icon: Icon(
                  _showNew
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('settings_confirm_password_input'),
            controller: _confirmController,
            obscureText: !_showConfirm,
            enabled: !_isSaving,
            decoration: InputDecoration(
              labelText: 'Confirmar nueva contraseña',
              suffixIcon: IconButton(
                key: const Key('settings_toggle_confirm_password'),
                tooltip: _showConfirm
                    ? 'Ocultar contraseña'
                    : 'Mostrar contraseña',
                onPressed: () => setState(() => _showConfirm = !_showConfirm),
                icon: Icon(
                  _showConfirm
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              key: const Key('settings_password_error'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.error,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: const Key('settings_save_password_button'),
              onPressed: _isSaving ? null : _submit,
              child: const Text('Actualizar contraseña'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppUpdatesSection extends ConsumerStatefulWidget {
  const _AppUpdatesSection({super.key});

  @override
  ConsumerState<_AppUpdatesSection> createState() => _AppUpdatesSectionState();
}

class _AppUpdatesSectionState extends ConsumerState<_AppUpdatesSection> {
  String? _statusMessage;
  bool _isError = false;

  Future<void> _checkForUpdates() async {
    final result = await ref
        .read(appUpdateControllerProvider.notifier)
        .checkForUpdatesManually();
    if (!mounted) return;

    switch (result.status) {
      case ManualUpdateCheckStatus.updateAvailable:
        setState(() {
          _statusMessage = null;
          _isError = false;
        });
        final release = result.release;
        if (release == null) return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            key: const Key('settings_update_confirm_dialog'),
            title: const Text('Actualización disponible'),
            content: Text(
              'Hay una nueva versión disponible (${release.version.tag}). ¿Deseas actualizar la aplicación ahora?',
            ),
            actions: [
              TextButton(
                key: const Key('settings_update_decline_button'),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Ahora no'),
              ),
              FilledButton(
                key: const Key('settings_update_accept_button'),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Actualizar'),
              ),
            ],
          ),
        );
        if (confirmed == true && mounted) {
          unawaited(
            ref
                .read(appUpdateControllerProvider.notifier)
                .confirmAndStartUpdate(release),
          );
        }
      case ManualUpdateCheckStatus.upToDate:
        setState(() {
          _statusMessage = 'Ya tienes la última versión instalada.';
          _isError = false;
        });
      case ManualUpdateCheckStatus.offline:
        setState(() {
          _statusMessage = 'Sin conexión a internet. Intenta nuevamente.';
          _isError = true;
        });
      case ManualUpdateCheckStatus.error:
        setState(() {
          _statusMessage = 'No se pudo comprobar si hay actualizaciones.';
          _isError = true;
        });
      case ManualUpdateCheckStatus.busy:
      case ManualUpdateCheckStatus.unsupported:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final updateState = ref.watch(appUpdateControllerProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final installed = updateState.installedVersion;
    final installedLabel = installed != null ? 'v$installed' : '—';
    final isBusy = updateState.isChecking || updateState.isDownloading;

    return _SettingsSectionCard(
      title: 'Actualizaciones',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Versión actual',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                installedLabel,
                key: const Key('settings_installed_version'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _statusMessage!,
              key: const Key('settings_update_status_text'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: _isError ? colors.error : colors.onSurfaceVariant,
                fontWeight: _isError ? FontWeight.w500 : null,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              key: const Key('settings_check_updates_button'),
              onPressed: isBusy ? null : _checkForUpdates,
              icon: updateState.isChecking
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.system_update_outlined, size: 16),
              label: Text(
                updateState.isChecking
                    ? 'Buscando actualizaciones...'
                    : 'Buscar actualizaciones',
              ),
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
