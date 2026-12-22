import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/auth/auth_widgets.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/households/invite_household_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Screen for managing the active household's identity and invitation code.
class ResidenceScreen extends ConsumerStatefulWidget {
  const ResidenceScreen({super.key});

  @override
  ConsumerState<ResidenceScreen> createState() => _ResidenceScreenState();
}

class _ResidenceScreenState extends ConsumerState<ResidenceScreen> {
  final _nameController = TextEditingController();
  bool _editingName = false;
  bool _saving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _startEditName(String currentName) {
    setState(() {
      _nameController.text = currentName;
      _editingName = true;
      _errorMessage = null;
    });
  }

  Future<void> _saveName() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(householdControllerProvider.notifier)
          .renameActiveHousehold(_nameController.text);
      if (!mounted) return;
      setState(() => _editingName = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Nombre actualizado.')),
        );
    } on HouseholdFailure catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'No se pudo actualizar el nombre del hogar.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _regenerateCode() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(householdControllerProvider.notifier)
          .regenerateActiveInviteCode();
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Código regenerado.')),
        );
    } on HouseholdFailure catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'No se pudo regenerar el código de invitación.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _copyCode(String code) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Código copiado.')));
  }

  Future<void> _confirmLeave() async {
    final colors = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          key: const Key('confirm_leave_household_dialog'),
          title: const Text('¿Abandonar este hogar?'),
          content: const Text(
            'Dejarás de tener acceso al hogar. Puedes ser invitado nuevamente en el futuro.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('confirm_leave_household_button'),
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Abandonar'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      final hasRemaining = await ref
          .read(householdControllerProvider.notifier)
          .leaveActiveHousehold();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Abandonaste el hogar.')),
        );
      if (hasRemaining && mounted) {
        context.go('/');
      }
    } on HouseholdFailure catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'No se pudo abandonar el hogar.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _confirmDelete() async {
    final colors = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          key: const Key('confirm_delete_household_dialog'),
          title: const Text('¿Eliminar este hogar?'),
          content: const Text(
            'Esta acción es irreversible. Se eliminarán todos los datos, miembros y registros del hogar.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('confirm_delete_household_button'),
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Eliminar'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      final hasRemaining = await ref
          .read(householdControllerProvider.notifier)
          .deleteActiveHousehold();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Hogar eliminado.')),
        );
      if (hasRemaining && mounted) {
        context.go('/');
      }
    } on HouseholdFailure catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'No se pudo eliminar el hogar.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final householdState = ref.watch(householdControllerProvider);
    final activeHousehold = householdState.activeHousehold;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (activeHousehold == null) {
      return Scaffold(
        key: const Key('residence_screen'),
        appBar: AppBar(
          title: const Text('Mi residencia'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/'),
          ),
        ),
        body: const Center(child: Text('No hay un hogar activo seleccionado.')),
      );
    }

    final household = activeHousehold.household;
    final canManage = activeHousehold.role == HouseholdRole.owner ||
        activeHousehold.role == HouseholdRole.admin;

    return Scaffold(
      key: const Key('residence_screen'),
      appBar: AppBar(
        title: const Text('Mi residencia'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_errorMessage != null) ...[
                AuthErrorBanner(
                  key: const Key('residence_error_banner'),
                  message: _errorMessage!,
                ),
                const SizedBox(height: 16),
              ],
              Card(
                key: const Key('residence_identity_section'),
                elevation: 0,
                color: colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'IDENTIDAD',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_editingName) ...[
                        TextField(
                          key: const Key('residence_name_input'),
                          controller: _nameController,
                          enabled: !_saving,
                          decoration: const InputDecoration(
                            labelText: 'Nombre del hogar',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              key: const Key('residence_cancel_name_button'),
                              onPressed: _saving
                                  ? null
                                  : () => setState(() {
                                        _editingName = false;
                                        _errorMessage = null;
                                      }),
                              child: const Text('Cancelar'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              key: const Key('residence_save_name_button'),
                              onPressed: _saving ? null : _saveName,
                              child: const Text('Guardar'),
                            ),
                          ],
                        ),
                      ] else ...[
                        Text(
                          household.name,
                          key: const Key('residence_name_display'),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          activeHousehold.role.label,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (canManage) ...[
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              key: const Key('residence_edit_name_button'),
                              onPressed: _saving
                                  ? null
                                  : () => _startEditName(household.name),
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: const Text('Editar nombre'),
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                key: const Key('residence_invite_section'),
                elevation: 0,
                color: colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'CÓDIGO DE INVITACIÓN',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: theme.scaffoldBackgroundColor,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Text(
                          household.inviteCode,
                          key: const Key('residence_invite_code_text'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('residence_copy_code_button'),
                            onPressed: household.inviteCode.isEmpty
                                ? null
                                : () => _copyCode(household.inviteCode),
                            icon: const Icon(Icons.copy, size: 16),
                            label: const Text('Copiar código'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('residence_show_qr_button'),
                            onPressed: household.inviteCode.isEmpty
                                ? null
                                : () => showDialog<void>(
                                      context: context,
                                      builder: (_) => InviteHouseholdDialog(
                                        household: household,
                                        initialShowQr: true,
                                      ),
                                    ),
                            icon: const Icon(Icons.qr_code, size: 16),
                            label: const Text('Ver QR'),
                          ),
                          if (canManage)
                            OutlinedButton.icon(
                              key: const Key(
                                'residence_regenerate_code_button',
                              ),
                              onPressed: _saving ? null : _regenerateCode,
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Regenerar'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                key: const Key('residence_danger_section'),
                elevation: 0,
                color: colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: colors.error.withValues(alpha: 0.4)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'ZONA DE RIESGO',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.error,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const Key('residence_leave_button'),
                        onPressed: _saving ? null : _confirmLeave,
                        icon: Icon(
                          Icons.logout,
                          size: 16,
                          color: colors.error,
                        ),
                        label: Text(
                          'Abandonar hogar',
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                      if (activeHousehold.role == HouseholdRole.owner) ...[
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          key: const Key('residence_delete_button'),
                          style: FilledButton.styleFrom(
                            backgroundColor: colors.error,
                            foregroundColor: colors.onError,
                          ),
                          onPressed: _saving ? null : _confirmDelete,
                          icon: const Icon(Icons.delete_outline, size: 16),
                          label: const Text('Eliminar hogar'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
