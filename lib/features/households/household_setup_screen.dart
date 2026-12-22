import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/auth/auth_widgets.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/households/invite_qr_scanner.dart';
import 'package:material_ui/material_ui.dart';

enum _SetupMode { create, join }

/// Initial setup screen shown when creating or joining a household.
class HouseholdSetupScreen extends ConsumerStatefulWidget {
  const HouseholdSetupScreen({
    super.key,
    this.allowBack = false,
    this.initialJoinMode = false,
  });

  final bool allowBack;
  final bool initialJoinMode;

  @override
  ConsumerState<HouseholdSetupScreen> createState() =>
      _HouseholdSetupScreenState();
}

class _HouseholdSetupScreenState extends ConsumerState<HouseholdSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _codeController = TextEditingController();
  late _SetupMode _mode;
  bool _loading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialJoinMode ? _SetupMode.join : _SetupMode.create;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _setMode(_SetupMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _errorMessage = null;
    });
  }

  Future<void> _scanQr() async {
    final raw = await ref
        .read(inviteQrScannerProvider)
        .scanInviteCode(context);
    if (!mounted || raw == null) return;

    final extracted = extractInviteCode(raw);
    if (extracted == null) {
      setState(() {
        _errorMessage =
            'El código QR escaneado no contiene una invitación válida.';
      });
      return;
    }

    setState(() {
      _codeController.text = extracted;
      _errorMessage = null;
    });
  }

  Future<void> _submitCreate() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(householdControllerProvider.notifier)
          .createHousehold(_nameController.text.trim());
      if (mounted && widget.allowBack) {
        context.go('/');
      }
    } on HouseholdFailure catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = 'Error al crear el hogar.');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _submitJoin() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(householdControllerProvider.notifier)
          .joinHouseholdByInviteCode(_codeController.text);
      if (mounted && widget.allowBack) {
        context.go('/');
      }
    } on HouseholdFailure catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'No se pudo unir al hogar. Verifica el código.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      key: const Key('household_setup_screen'),
      appBar: widget.allowBack
          ? AppBar(
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => context.go('/'),
              ),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AuthBrandHeader(),
                    const SizedBox(height: 24),
                    Text(
                      'Tu hogar',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w300,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Crea un hogar nuevo o únete a uno existente con un código de invitación.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: _ModeTabButton(
                            key: const Key('household_mode_create_button'),
                            label: 'Crear hogar',
                            selected: _mode == _SetupMode.create,
                            onTap: _loading
                                ? null
                                : () => _setMode(_SetupMode.create),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ModeTabButton(
                            key: const Key('household_mode_join_button'),
                            label: 'Unirme con código',
                            selected: _mode == _SetupMode.join,
                            onTap: _loading
                                ? null
                                : () => _setMode(_SetupMode.join),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    if (_errorMessage != null) ...[
                      AuthErrorBanner(
                        key: const Key('household_setup_error'),
                        message: _errorMessage!,
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (_mode == _SetupMode.create) ...[
                      TextFormField(
                        key: const Key('household_name_field'),
                        controller: _nameController,
                        decoration: const InputDecoration(
                          labelText: 'Nombre del hogar',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final trimmed = value?.trim() ?? '';
                          if (trimmed.isEmpty) {
                            return 'El nombre es requerido';
                          }
                          if (trimmed.length < 2) {
                            return 'El nombre debe tener al menos 2 caracteres';
                          }
                          if (trimmed.length > 100) {
                            return 'El nombre no puede exceder 100 caracteres';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        key: const Key('household_create_button'),
                        onPressed: _loading ? null : _submitCreate,
                        child: _loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Crear hogar'),
                      ),
                    ] else ...[
                      TextFormField(
                        key: const Key('household_invite_code_field'),
                        controller: _codeController,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Código de invitación',
                          hintText: 'Ej. NORTE123',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final trimmed = value?.trim() ?? '';
                          if (trimmed.isEmpty) {
                            return 'El código de invitación es requerido';
                          }
                          if (extractInviteCode(trimmed) == null) {
                            return 'Ingresa un código de invitación válido.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const Key('household_scan_qr_button'),
                        onPressed: _loading ? null : _scanQr,
                        icon: const Icon(Icons.qr_code_scanner_outlined),
                        label: const Text('Escanear QR'),
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        key: const Key('household_join_button'),
                        onPressed: _loading ? null : _submitJoin,
                        child: _loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Unirme al hogar'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  const _ModeTabButton({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? colors.surfaceContainerHigh : colors.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? colors.primary : colors.outlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? colors.primary : colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
