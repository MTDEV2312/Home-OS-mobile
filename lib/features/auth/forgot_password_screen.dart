import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/auth/auth_widgets.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:material_ui/material_ui.dart';

/// Password recovery request screen matching HomeOS editorial styling.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _loading = false;
  bool _sent = false;
  String _sentEmail = '';
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final email = _emailController.text.trim();
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!mounted) return;
    if (!online) {
      setState(() {
        _errorMessage =
            'Se requiere conexión a internet para recuperar tu contraseña.';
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
          .sendPasswordResetEmail(email: email);
      if (!mounted) return;
      setState(() {
        _sent = true;
        _sentEmail = email;
      });
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Enlace de recuperación enviado a tu casilla.'),
          ),
        );
    } on AuthFailure catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'No se pudo enviar el correo de recuperación.',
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
      key: const Key('forgot_password_screen'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: _sent
                  ? Column(
                      key: const Key('forgot_password_sent_view'),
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
                              color: colors.surfaceContainer,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.mark_email_read_outlined,
                              size: 20,
                              color: colors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Revisa tu correo',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Te enviamos un enlace para restablecer tu contraseña a $_sentEmail. Abre el enlace desde tu correo para elegir una nueva clave.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton(
                          key: const Key('forgot_password_back_to_login_button'),
                          onPressed: () => context.go('/login'),
                          child: const Text('Volver al inicio de sesión'),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          key: const Key(
                            'forgot_password_try_another_email_button',
                          ),
                          onPressed: () => setState(() {
                            _sent = false;
                            _errorMessage = null;
                          }),
                          child: const Text('Usar otro email'),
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
                            '¿Olvidaste tu contraseña?',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w300,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Ingresa tu email y te enviaremos un enlace para restablecer tu contraseña.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 24),
                          if (_errorMessage != null) ...[
                            AuthErrorBanner(
                              key: const Key('forgot_password_error_banner'),
                              message: _errorMessage!,
                            ),
                            const SizedBox(height: 16),
                          ],
                          TextFormField(
                            key: const Key('forgot_password_email_field'),
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) {
                              final trimmed = value?.trim() ?? '';
                              if (trimmed.isEmpty) {
                                return 'El correo es requerido';
                              }
                              if (!_emailRegex.hasMatch(trimmed)) {
                                return 'Correo electrónico inválido';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 24),
                          FilledButton(
                            key: const Key('forgot_password_submit_button'),
                            onPressed: _loading ? null : _submit,
                            child: _loading
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Enviar enlace'),
                          ),
                          const SizedBox(height: 16),
                          TextButton(
                            key: const Key(
                              'forgot_password_back_to_login_button',
                            ),
                            onPressed:
                                _loading ? null : () => context.go('/login'),
                            child: const Text('Volver al inicio de sesión'),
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
