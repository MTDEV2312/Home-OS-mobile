import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/auth/auth_widgets.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:material_ui/material_ui.dart';

/// Password reset screen reached from a password recovery deep link.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _loading = false;
  bool _success = false;
  String? _errorMessage;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!mounted) return;
    if (!online) {
      setState(() {
        _errorMessage =
            'Se requiere conexión a internet para restablecer tu contraseña.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(authGatewayProvider)
          .completePasswordReset(newPassword: _passwordController.text);
      if (!mounted) return;
      setState(() => _success = true);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Contraseña restablecida con éxito.'),
          ),
        );
    } on AuthFailure catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'No se pudo restablecer la contraseña. El enlace puede haber expirado.',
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
    final isRecoveryActive = ref.watch(passwordRecoveryActiveProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      key: const Key('reset_password_screen'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: _success
                  ? Column(
                      key: const Key('reset_password_success_view'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const AuthBrandHeader(),
                        const SizedBox(height: 24),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Icon(
                            Icons.check_circle_outline,
                            size: 40,
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Contraseña actualizada',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Tu contraseña fue cambiada correctamente. Ya puedes iniciar sesión con tu nueva clave.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton(
                          key: const Key('reset_password_go_to_login_button'),
                          onPressed: () {
                            ref
                                .read(passwordRecoveryActiveProvider.notifier)
                                .clear();
                            context.go('/login');
                          },
                          child: const Text('Ir al inicio de sesión'),
                        ),
                      ],
                    )
                  : !isRecoveryActive
                      ? Column(
                          key: const Key('reset_password_invalid_view'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const AuthBrandHeader(),
                            const SizedBox(height: 24),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: colors.errorContainer,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: colors.error),
                                ),
                                child: Icon(
                                  Icons.error_outline,
                                  size: 20,
                                  color: colors.error,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Enlace inválido o expirado',
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w300,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Abre esta pantalla desde el enlace que te enviamos por correo, o solicita uno nuevo.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 24),
                            FilledButton(
                              key: const Key(
                                'reset_password_request_new_link_button',
                              ),
                              onPressed: () => context.go('/forgot-password'),
                              child: const Text('Solicitar nuevo enlace'),
                            ),
                            const SizedBox(height: 12),
                            TextButton(
                              key: const Key(
                                'reset_password_invalid_back_to_login_button',
                              ),
                              onPressed: () => context.go('/login'),
                              child: const Text('Volver al inicio de sesión'),
                            ),
                          ],
                        )
                      : Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const AuthBrandHeader(),
                          const SizedBox(height: 24),
                          Text(
                            'Nueva contraseña',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w300,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Ingresa una contraseña segura de al menos 8 caracteres para tu cuenta.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 24),
                          if (_errorMessage != null) ...[
                            AuthErrorBanner(
                              key: const Key('reset_password_error_banner'),
                              message: _errorMessage!,
                            ),
                            const SizedBox(height: 16),
                          ],
                          TextFormField(
                            key: const Key('reset_password_field'),
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            decoration: InputDecoration(
                              labelText: 'Nueva contraseña',
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                key: const Key(
                                  'reset_toggle_password_visibility',
                                ),
                                tooltip: _obscurePassword
                                    ? 'Mostrar contraseña'
                                    : 'Ocultar contraseña',
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Ingresa una nueva contraseña.';
                              }
                              if (value.length < 8) {
                                return 'La contraseña debe tener al menos 8 caracteres.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            key: const Key('reset_confirm_password_field'),
                            controller: _confirmPasswordController,
                            obscureText: _obscureConfirmPassword,
                            decoration: InputDecoration(
                              labelText: 'Confirmar contraseña',
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                key: const Key(
                                  'reset_toggle_confirm_password_visibility',
                                ),
                                tooltip: _obscureConfirmPassword
                                    ? 'Mostrar contraseña'
                                    : 'Ocultar contraseña',
                                icon: Icon(
                                  _obscureConfirmPassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _obscureConfirmPassword =
                                        !_obscureConfirmPassword;
                                  });
                                },
                              ),
                            ),
                            validator: (value) {
                              if (value != _passwordController.text) {
                                return 'Las contraseñas no coinciden.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 24),
                          FilledButton(
                            key: const Key('reset_password_submit_button'),
                            onPressed: _loading ? null : _submit,
                            child: _loading
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Guardar contraseña'),
                          ),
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
