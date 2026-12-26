import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/core/config/env_config.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/core/theme/app_theme.dart';
import 'package:home_os_mobile/core/widgets/app_navigation_shell.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/auth/authenticated_home_screen.dart';
import 'package:home_os_mobile/features/auth/forgot_password_screen.dart';
import 'package:home_os_mobile/features/auth/login_screen.dart';
import 'package:home_os_mobile/features/auth/reset_password_screen.dart';
import 'package:home_os_mobile/features/auth/signup_screen.dart';
import 'package:home_os_mobile/features/auth/supabase_auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_controller.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/dashboard/supabase_dashboard_gateway.dart';
import 'package:home_os_mobile/features/documents/document_gateway.dart';
import 'package:home_os_mobile/features/documents/documents_screen.dart';
import 'package:home_os_mobile/features/documents/supabase_document_gateway.dart';
import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
import 'package:home_os_mobile/features/expenses/expenses_controller.dart';
import 'package:home_os_mobile/features/expenses/expenses_screen.dart';
import 'package:home_os_mobile/features/expenses/supabase_expense_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/households/household_setup_screen.dart';
import 'package:home_os_mobile/features/households/residence_screen.dart';
import 'package:home_os_mobile/features/households/supabase_household_gateway.dart';
import 'package:home_os_mobile/features/inventory/inventory_gateway.dart';
import 'package:home_os_mobile/features/inventory/inventory_screen.dart';
import 'package:home_os_mobile/features/inventory/supabase_inventory_gateway.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_controller.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_gateway.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_screen.dart';
import 'package:home_os_mobile/features/maintenance/supabase_maintenance_gateway.dart';
import 'package:home_os_mobile/features/members/members_screen.dart';
import 'package:home_os_mobile/features/notifications/firebase_remote_push_gateway.dart';
import 'package:home_os_mobile/features/notifications/flutter_local_notifications_gateway.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
import 'package:home_os_mobile/features/notifications/local_reminder_coordinator.dart';
import 'package:home_os_mobile/features/notifications/notifications_controller.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:home_os_mobile/features/notifications/remote_push_coordinator.dart';
import 'package:home_os_mobile/features/notifications/remote_push_gateway.dart';
import 'package:home_os_mobile/features/notifications/supabase_device_token_gateway.dart';
import 'package:home_os_mobile/features/realtime/household_realtime_coordinator.dart';
import 'package:home_os_mobile/features/realtime/household_realtime_gateway.dart';
import 'package:home_os_mobile/features/realtime/supabase_household_realtime_gateway.dart';
import 'package:home_os_mobile/features/reports/reports_screen.dart';
import 'package:home_os_mobile/features/settings/settings_controller.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:home_os_mobile/features/settings/settings_screen.dart';
import 'package:home_os_mobile/features/settings/supabase_settings_gateway.dart';
import 'package:home_os_mobile/features/shopping/shopping_controller.dart';
import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';
import 'package:home_os_mobile/features/shopping/shopping_screen.dart';
import 'package:home_os_mobile/features/shopping/supabase_shopping_gateway.dart';
import 'package:home_os_mobile/features/tasks/supabase_task_gateway.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';
import 'package:home_os_mobile/features/tasks/tasks_controller.dart';
import 'package:home_os_mobile/features/tasks/tasks_screen.dart';
import 'package:home_os_mobile/features/updates/app_update_gateway.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  EnvConfig.validate();
  await Supabase.initialize(
    url: EnvConfig.supabaseUrl,
    publishableKey: EnvConfig.supabasePublishableKey,
  );
  final prefs = await SharedPreferences.getInstance();
  final database = AppDatabase();

  runApp(
    ProviderScope(
      overrides: [
        authGatewayProvider.overrideWithValue(
          SupabaseAuthGateway(Supabase.instance.client.auth),
        ),
        householdGatewayProvider.overrideWithValue(
          SupabaseHouseholdGateway(Supabase.instance.client),
        ),
        activeHouseholdStoreProvider.overrideWithValue(
          SharedPreferencesActiveHouseholdStore(prefs),
        ),
        settingsPreferencesStoreProvider.overrideWithValue(
          SharedPreferencesSettingsStore(prefs),
        ),
        notificationsStoreProvider.overrideWithValue(
          SharedPreferencesNotificationsStore(prefs),
        ),
        localNotificationsGatewayProvider.overrideWithValue(
          FlutterLocalNotificationsGateway(),
        ),
        remotePushGatewayProvider.overrideWithValue(
          FirebaseRemotePushGateway(),
        ),
        deviceTokenGatewayProvider.overrideWithValue(
          SupabaseDeviceTokenGateway(Supabase.instance.client),
        ),
        settingsGatewayProvider.overrideWithValue(
          SupabaseSettingsGateway(Supabase.instance.client),
        ),
        appDatabaseProvider.overrideWithValue(database),
        dashboardGatewayProvider.overrideWithValue(
          SupabaseDashboardGateway(Supabase.instance.client),
        ),
        taskGatewayProvider.overrideWithValue(
          SupabaseTaskGateway(Supabase.instance.client),
        ),
        shoppingGatewayProvider.overrideWithValue(
          SupabaseShoppingGateway(Supabase.instance.client),
        ),
        expenseGatewayProvider.overrideWithValue(
          SupabaseExpenseGateway(Supabase.instance.client),
        ),
        inventoryGatewayProvider.overrideWithValue(
          SupabaseInventoryGateway(Supabase.instance.client),
        ),
        maintenanceGatewayProvider.overrideWithValue(
          SupabaseMaintenanceGateway(Supabase.instance.client),
        ),
        documentGatewayProvider.overrideWithValue(
          SupabaseDocumentGateway(Supabase.instance.client),
        ),
        householdRealtimeGatewayProvider.overrideWithValue(
          SupabaseHouseholdRealtimeGateway(Supabase.instance.client),
        ),
        connectivityMonitorProvider.overrideWithValue(
          ConnectivityPlusMonitor(),
        ),
        appUpdateGatewayProvider.overrideWithValue(
          GitHubAndroidUpdateGateway(),
        ),
        appUpdateStoreProvider.overrideWithValue(
          SharedPreferencesAppUpdateStore(prefs),
        ),
      ],
      child: HomeOsApp(
        lightTheme: AppTheme.withGoogleFonts(AppTheme.light),
        darkTheme: AppTheme.withGoogleFonts(AppTheme.dark),
      ),
    ),
  );
}

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

void _refreshModuleForRoute(Ref ref, String route) {
  switch (route) {
    case '/tasks':
      if (ref.read(tasksControllerProvider.exists)) {
        unawaited(ref.read(tasksControllerProvider.notifier).refresh());
      }
    case '/shopping':
      if (ref.read(shoppingControllerProvider.exists)) {
        unawaited(ref.read(shoppingControllerProvider.notifier).refresh());
      }
    case '/expenses':
      if (ref.read(expensesControllerProvider.exists)) {
        unawaited(ref.read(expensesControllerProvider.notifier).refresh());
      }
      if (ref.read(dashboardControllerProvider.exists)) {
        unawaited(ref.read(dashboardControllerProvider.notifier).refresh());
      }
    case '/maintenance':
      if (ref.read(maintenanceControllerProvider.exists)) {
        unawaited(ref.read(maintenanceControllerProvider.notifier).refresh());
      }
      if (ref.read(notificationsControllerProvider.exists)) {
        unawaited(ref.read(notificationsControllerProvider.notifier).refresh());
      }
  }
}

/// Application router that guards routes based on auth and household state.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  NotificationTapPayload? pendingTapPayload;
  late final GoRouter router;

  void tryConsumePendingTap() {
    final payload = pendingTapPayload;
    if (payload == null) return;
    final isLoggedIn = ref.read(currentAuthUserProvider) != null;
    if (!isLoggedIn) return;
    if (ref.read(passwordRecoveryActiveProvider)) return;
    final householdState = ref.read(householdControllerProvider);
    if (householdState.isLoading || householdState.activeHousehold == null) {
      return;
    }

    pendingTapPayload = null;
    final notificationId = payload.notificationId;
    if (notificationId != null) {
      unawaited(
        ref
            .read(notificationsControllerProvider.notifier)
            .markAsRead(notificationId),
      );
    }
    _refreshModuleForRoute(ref, payload.route);
    router.go(payload.route);
  }

  ref.listen<AuthUser?>(
    currentAuthUserProvider,
    (_, _) {
      refreshNotifier.refresh();
      tryConsumePendingTap();
    },
  );
  ref.listen<bool>(
    passwordRecoveryActiveProvider,
    (_, _) {
      refreshNotifier.refresh();
      tryConsumePendingTap();
    },
  );
  ref.listen<HouseholdState>(
    householdControllerProvider,
    (_, _) {
      refreshNotifier.refresh();
      tryConsumePendingTap();
    },
  );

  router = GoRouter(
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final isPasswordRecovery = ref.read(passwordRecoveryActiveProvider);
      final onResetPassword = state.matchedLocation == '/reset-password';
      if (isPasswordRecovery) {
        return onResetPassword ? null : '/reset-password';
      }

      final isLoggedIn = ref.read(currentAuthUserProvider) != null;
      final householdState = ref.read(householdControllerProvider);
      final onPublicAuth =
          state.matchedLocation == '/login' ||
          state.matchedLocation == '/signup' ||
          state.matchedLocation == '/forgot-password' ||
          onResetPassword;
      final onSetup = state.matchedLocation == '/household-setup';
      final isAddingNew = state.uri.queryParameters['new'] == '1';

      if (!isLoggedIn) {
        return onPublicAuth ? null : '/login';
      }
      if (onPublicAuth) {
        return '/';
      }
      if (!householdState.isLoading) {
        if (householdState.households.isEmpty && !onSetup) {
          return '/household-setup';
        }
        if (householdState.households.isNotEmpty && onSetup && !isAddingNew) {
          return '/';
        }
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (context, state) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: '/household-setup',
        builder: (context, state) => HouseholdSetupScreen(
          allowBack: state.uri.queryParameters['new'] == '1',
          initialJoinMode: state.uri.queryParameters['mode'] == 'join',
        ),
      ),
      ShellRoute(
        builder: (context, state, child) => AppNavigationShell(
          location: state.matchedLocation,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/residence',
            builder: (context, state) => const ResidenceScreen(),
          ),
          GoRoute(
            path: '/members',
            builder: (context, state) => const MembersScreen(),
          ),
          GoRoute(
            path: '/tasks',
            builder: (context, state) => const TasksScreen(),
          ),
          GoRoute(
            path: '/shopping',
            builder: (context, state) => const ShoppingScreen(),
          ),
          GoRoute(
            path: '/expenses',
            builder: (context, state) => const ExpensesScreen(),
          ),
          GoRoute(
            path: '/inventory',
            builder: (context, state) => const InventoryScreen(),
          ),
          GoRoute(
            path: '/maintenance',
            builder: (context, state) => const MaintenanceScreen(),
          ),
          GoRoute(
            path: '/documents',
            builder: (context, state) => const DocumentsScreen(),
          ),
          GoRoute(
            path: '/reports',
            builder: (context, state) => const ReportsScreen(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
          GoRoute(
            path: '/',
            builder: (context, state) => const AuthenticatedHomeScreen(),
          ),
        ],
      ),
    ],
  );

  final localNotifications = ref.watch(localNotificationsGatewayProvider);
  final tapSubscription = localNotifications.onNotificationTap.listen((payload) {
    pendingTapPayload = payload;
    tryConsumePendingTap();
  });
  unawaited(localNotifications.initialize());

  final remotePush = ref.watch(remotePushGatewayProvider);
  final remoteTapSubscription = remotePush.onMessageOpenedApp.listen((payload) {
    pendingTapPayload = payload;
    tryConsumePendingTap();
  });
  unawaited(
    remotePush.getInitialTapPayload().then((payload) {
      if (payload != null) {
        pendingTapPayload = payload;
        tryConsumePendingTap();
      }
    }),
  );

  ref.onDispose(() {
    tapSubscription.cancel();
    remoteTapSubscription.cancel();
    router.dispose();
    refreshNotifier.dispose();
  });

  return router;
});

/// Root widget for HomeOS Mobile.
class HomeOsApp extends ConsumerWidget {
  const HomeOsApp({super.key, this.lightTheme, this.darkTheme});

  final ThemeData? lightTheme;
  final ThemeData? darkTheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themePreference = ref.watch(themePreferenceProvider);
    ref.watch(householdRealtimeCoordinatorProvider);
    ref.watch(localReminderCoordinatorProvider);
    ref.watch(remotePushCoordinatorProvider);
    return MaterialApp.router(
      title: 'HomeOS',
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: lightTheme ?? AppTheme.light,
      darkTheme: darkTheme ?? AppTheme.dark,
      themeMode: themePreference.themeMode,
      routerConfig: router,
    );
  }
}
