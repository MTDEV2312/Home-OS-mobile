import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/auth/auth_widgets.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:material_ui/material_ui.dart';

/// Account registration screen matching HomeOS editorial styling.
class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _acceptedTerms = false;
  bool _loading = false;
  bool _resending = false;
  bool _verificationSent = false;
  String _registeredEmail = '';
  String? _errorMessage;
  String? _termsError;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final formValid = _formKey.currentState?.validate() ?? false;
    setState(() {
      _termsError = _acceptedTerms
          ? null
          : 'Debes aceptar los términos y condiciones.';
    });
    if (!formValid || !_acceptedTerms) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final email = _emailController.text.trim();
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!mounted) return;
    if (!online) {
      setState(() {
        _errorMessage = 'Se requiere conexión a internet para crear una cuenta.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final result = await ref.read(authGatewayProvider).signUp(
            name: _nameController.text.trim(),
            email: email,
            password: _passwordController.text,
          );
      if (result.requiresEmailVerification) {
        if (!mounted) return;
        setState(() {
          _verificationSent = true;
          _registeredEmail = email;
        });
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Te enviamos un enlace de confirmación a tu correo.',
              ),
            ),
          );
      } else {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Cuenta creada con éxito.')),
          );
      }
    } on AuthFailure catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = 'No se pudo crear la cuenta.');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _resendVerification() async {
    final messenger = ScaffoldMessenger.of(context);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!mounted) return;
    if (!online) {
      setState(() {
        _errorMessage =
            'Se requiere conexión a internet para reenviar el enlace.';
      });
      return;
    }

    setState(() {
      _resending = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(authGatewayProvider)
          .resendVerificationEmail(email: _registeredEmail);
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Enlace reenviado. Revisa tu casilla.')),
        );
    } on AuthFailure catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'No se pudo reenviar el enlace de verificación.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _resending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      key: const Key('signup_screen'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: _verificationSent
                  ? Column(
                      key: const Key('signup_verification_sent_view'),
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
                          'Te enviamos un enlace de confirmación a $_registeredEmail. Abre el enlace en tu correo para activar tu cuenta y continuar.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 24),
                        if (_errorMessage != null) ...[
                          AuthErrorBanner(
                            key: const Key('signup_error_banner'),
                            message: _errorMessage!,
                          ),
                          const SizedBox(height: 16),
                        ],
                        FilledButton(
                          key: const Key('signup_back_to_login_button'),
                          onPressed: () => context.go('/login'),
                          child: const Text('Volver al inicio de sesión'),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          key: const Key('signup_resend_verification_button'),
                          onPressed: _resending ? null : _resendVerification,
                          icon: const Icon(Icons.refresh, size: 16),
                          label: Text(
                            _resending ? 'Reenviando...' : 'Reenviar enlace',
                          ),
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
                            'Crear mi hogar',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w300,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Completa tus datos para empezar.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 24),
                          if (_errorMessage != null) ...[
                            AuthErrorBanner(
                              key: const Key('signup_error_banner'),
                              message: _errorMessage!,
                            ),
                            const SizedBox(height: 16),
                          ],
                    TextFormField(
                      key: const Key('signup_name_field'),
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Nombre completo',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'El nombre es requerido';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('signup_email_field'),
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
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('signup_password_field'),
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Contraseña',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          key: const Key('signup_toggle_password_visibility'),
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
                          return 'La contraseña es requerida';
                        }
                        if (value.length < 6) {
                          return 'La contraseña debe tener al menos 6 caracteres';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('signup_confirm_password_field'),
                      controller: _confirmPasswordController,
                      obscureText: _obscureConfirmPassword,
                      decoration: InputDecoration(
                        labelText: 'Confirmar contraseña',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          key: const Key(
                            'signup_toggle_confirm_password_visibility',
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
                          return 'Las contraseñas no coinciden';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      key: const Key('signup_terms_checkbox'),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      value: _acceptedTerms,
                      onChanged: (value) {
                        setState(() {
                          _acceptedTerms = value ?? false;
                          if (_acceptedTerms) {
                            _termsError = null;
                          }
                        });
                      },
                      title: const Text(
                        'Acepto los Términos y la Política de privacidad',
                      ),
                    ),
                    if (_termsError != null) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _termsError!,
                          key: const Key('signup_terms_error'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.error,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const Key('signup_submit_button'),
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Crear cuenta'),
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      key: const Key('signup_go_to_login_button'),
                      onPressed: _loading ? null : () => context.go('/login'),
                      child: const Text('¿Ya tienes cuenta? Iniciar sesión'),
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
