import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/core/config/env_config.dart';
import 'package:home_os_mobile/core/theme/app_theme.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/auth/authenticated_home_screen.dart';
import 'package:home_os_mobile/features/auth/login_screen.dart';
import 'package:home_os_mobile/features/auth/supabase_auth_gateway.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  EnvConfig.validate();
  await Supabase.initialize(
    url: EnvConfig.supabaseUrl,
    publishableKey: EnvConfig.supabasePublishableKey,
  );

  runApp(
    ProviderScope(
      overrides: [
        authGatewayProvider.overrideWithValue(
          SupabaseAuthGateway(Supabase.instance.client.auth),
        ),
      ],
      child: HomeOsApp(
        lightTheme: AppTheme.withGoogleFonts(AppTheme.light),
        darkTheme: AppTheme.withGoogleFonts(AppTheme.dark),
      ),
    ),
  );
}

class _AuthRefreshListenable extends ChangeNotifier {
  _AuthRefreshListenable(Stream<AuthUser?> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<AuthUser?> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

/// Application router that guards routes based on authentication state.
final appRouterProvider = Provider<GoRouter>((ref) {
  final gateway = ref.watch(authGatewayProvider);
  final refreshListenable = _AuthRefreshListenable(gateway.onAuthStateChange);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final isLoggedIn = gateway.currentUser != null;
      final onLogin = state.matchedLocation == '/login';
      if (!isLoggedIn && !onLogin) return '/login';
      if (isLoggedIn && onLogin) return '/';
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/',
        builder: (context, state) => const AuthenticatedHomeScreen(),
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refreshListenable.dispose();
  });

  return router;
});

/// Root widget for HomeOS Mobile.
class HomeOsApp extends ConsumerWidget {
  const HomeOsApp({
    super.key,
    this.lightTheme,
    this.darkTheme,
  });

  final ThemeData? lightTheme;
  final ThemeData? darkTheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'HomeOS',
      theme: lightTheme ?? AppTheme.light,
      darkTheme: darkTheme ?? AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: router,
    );
  }
}
