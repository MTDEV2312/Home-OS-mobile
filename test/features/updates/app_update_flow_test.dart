import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/updates/app_update_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

class _FakeDashboardGateway implements DashboardGateway {
  const _FakeDashboardGateway();

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async =>
      const DashboardSnapshot();
}

class _FakeConnectivityMonitor implements ConnectivityMonitor {
  _FakeConnectivityMonitor({this.online = true});

  bool online;
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  Future<void> dispose() => _controller.close();
}

class _FakeAppUpdateGateway implements AppUpdateGateway {
  _FakeAppUpdateGateway({
    required this.isAndroid,
    this.installedVersion,
    this.latestRelease,
    this.throwOnFetch = false,
    this.canInstall = true,
  });

  @override
  final bool isAndroid;
  final String? installedVersion;
  final AppReleaseInfo? latestRelease;
  final bool throwOnFetch;
  bool canInstall;
  Future<String> Function(
    AppReleaseInfo release,
    void Function(double? progress)? onProgress,
  )?
  downloadHandler;

  int fetchCalls = 0;
  int openSettingsCalls = 0;
  int downloadCalls = 0;
  int installCalls = 0;
  String? lastInstalledPath;

  @override
  Future<String?> getInstalledVersion() async => installedVersion;

  @override
  Future<AppReleaseInfo?> fetchLatestRelease() async {
    fetchCalls++;
    if (throwOnFetch) {
      throw Exception('Network failure');
    }
    return latestRelease;
  }

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<void> openUnknownSourcesSettings() async {
    openSettingsCalls++;
  }

  @override
  Future<String> downloadAndVerifyApk({
    required AppReleaseInfo release,
    void Function(double? progress)? onProgress,
  }) async {
    downloadCalls++;
    final handler = downloadHandler;
    if (handler != null) {
      return handler(release, onProgress);
    }
    return '/cache/updates/home-os-mobile-${release.version.tag}.apk';
  }

  @override
  Future<void> installApk(String filePath) async {
    installCalls++;
    lastInstalledPath = filePath;
  }
}

void main() {
  testWidgets(
    'shows dismissible in-app update banner on Android when a newer release exists and hides it for that version when Mas tarde is tapped until a newer version arrives',
    (tester) async {
      final store = InMemoryAppUpdateStore();
      const v120 = AppReleaseInfo(
        version: SemanticVersion(1, 2, 0),
        tagName: 'v1.2.0',
        apkDownloadUrl:
            'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.2.0/home-os-mobile-v1.2.0.apk',
      );
      const v130 = AppReleaseInfo(
        version: SemanticVersion(1, 3, 0),
        tagName: 'v1.3.0',
        apkDownloadUrl:
            'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.3.0/home-os-mobile-v1.3.0.apk',
      );

      Future<void> Function()? disposeCurrent;
      addTearDown(() async => disposeCurrent?.call());

      Future<void> mountApp({
        required AppReleaseInfo release,
        required Key uniqueKey,
      }) async {
        await disposeCurrent?.call();
        final db = AppDatabase.inMemory();
        final authGateway = FakeAuthGateway(
          initialUser: const AuthUser(
            id: 'user-1',
            email: 'ana@test.invalid',
            name: 'Ana Terán',
          ),
        );
        final householdGateway = FakeHouseholdGateway(
          households: const [
            UserHousehold(
              household: Household(
                id: 'hh-1',
                name: 'Casa Norte',
                inviteCode: 'NORTE123',
                ownerId: 'user-1',
              ),
              role: HouseholdRole.owner,
            ),
          ],
        );
        final connectivity = _FakeConnectivityMonitor(online: true);
        final updateGateway = _FakeAppUpdateGateway(
          isAndroid: true,
          installedVersion: '1.1.0',
          latestRelease: release,
        );
        disposeCurrent = () async {
          disposeCurrent = null;
          await connectivity.dispose();
          authGateway.dispose();
          await db.close();
        };

        await tester.pumpWidget(
          ProviderScope(
            key: uniqueKey,
            overrides: [
              authGatewayProvider.overrideWithValue(authGateway),
              householdGatewayProvider.overrideWithValue(householdGateway),
              dashboardGatewayProvider.overrideWithValue(
                const _FakeDashboardGateway(),
              ),
              appDatabaseProvider.overrideWithValue(db),
              connectivityMonitorProvider.overrideWithValue(connectivity),
              appUpdateGatewayProvider.overrideWithValue(updateGateway),
              appUpdateStoreProvider.overrideWithValue(store),
            ],
            child: const HomeOsApp(),
          ),
        );
        await tester.pumpAndSettle();
      }

      // First launch: banner appears and does not block navigation.
      await mountApp(release: v120, uniqueKey: UniqueKey());
      expect(find.byKey(const Key('app_update_banner')), findsOneWidget);
      expect(find.text('Nueva versión disponible: v1.2.0'), findsOneWidget);
      expect(
        find.byKey(const Key('app_update_dismiss_button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tasks_screen')), findsOneWidget);
      expect(find.byKey(const Key('app_update_banner')), findsOneWidget);

      await tester.tap(find.byKey(const Key('app_update_dismiss_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app_update_banner')), findsNothing);
      expect(store.getDismissedVersion(), '1.2.0');

      // Reopen with same v1.2.0 release: stays dismissed.
      await mountApp(release: v120, uniqueKey: UniqueKey());
      expect(find.byKey(const Key('app_update_banner')), findsNothing);

      // Reopen with newer v1.3.0 release: banner reappears.
      await mountApp(release: v130, uniqueKey: UniqueKey());
      expect(find.byKey(const Key('app_update_banner')), findsOneWidget);
      expect(find.text('Nueva versión disponible: v1.3.0'), findsOneWidget);
    },
  );

  testWidgets(
    'stays silent without showing banner or errors when up to date, offline, release check fails, or running outside Android',
    (tester) async {
      const v120 = AppReleaseInfo(
        version: SemanticVersion(1, 2, 0),
        tagName: 'v1.2.0',
        apkDownloadUrl:
            'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.2.0/home-os-mobile-v1.2.0.apk',
      );
      const v130 = AppReleaseInfo(
        version: SemanticVersion(1, 3, 0),
        tagName: 'v1.3.0',
        apkDownloadUrl:
            'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.3.0/home-os-mobile-v1.3.0.apk',
      );

      Future<void> Function()? disposeCurrent;
      addTearDown(() async => disposeCurrent?.call());

      Future<_FakeAppUpdateGateway> mountScenario({
        required bool isAndroid,
        required bool online,
        required String installedVersion,
        AppReleaseInfo? release,
        bool throwOnFetch = false,
      }) async {
        await disposeCurrent?.call();
        final db = AppDatabase.inMemory();
        if (!online) {
          await db.replaceHouseholds('user-1', [
            CachedHouseholdsCompanion.insert(
              userId: 'user-1',
              householdId: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
              role: 'OWNER',
            ),
          ]);
        }
        final authGateway = FakeAuthGateway(
          initialUser: const AuthUser(
            id: 'user-1',
            email: 'ana@test.invalid',
            name: 'Ana Terán',
          ),
        );
        final householdGateway = FakeHouseholdGateway(
          households: const [
            UserHousehold(
              household: Household(
                id: 'hh-1',
                name: 'Casa Norte',
                inviteCode: 'NORTE123',
                ownerId: 'user-1',
              ),
              role: HouseholdRole.owner,
            ),
          ],
        );
        final connectivity = _FakeConnectivityMonitor(online: online);
        final updateGateway = _FakeAppUpdateGateway(
          isAndroid: isAndroid,
          installedVersion: installedVersion,
          latestRelease: release,
          throwOnFetch: throwOnFetch,
        );
        disposeCurrent = () async {
          disposeCurrent = null;
          await connectivity.dispose();
          authGateway.dispose();
          await db.close();
        };

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              authGatewayProvider.overrideWithValue(authGateway),
              householdGatewayProvider.overrideWithValue(householdGateway),
              dashboardGatewayProvider.overrideWithValue(
                const _FakeDashboardGateway(),
              ),
              appDatabaseProvider.overrideWithValue(db),
              connectivityMonitorProvider.overrideWithValue(connectivity),
              appUpdateGatewayProvider.overrideWithValue(updateGateway),
              appUpdateStoreProvider.overrideWithValue(
                InMemoryAppUpdateStore(),
              ),
            ],
            child: const HomeOsApp(),
          ),
        );
        await tester.pumpAndSettle();
        return updateGateway;
      }

      // 1. Up to date
      final upToDate = await mountScenario(
        isAndroid: true,
        online: true,
        installedVersion: '1.2.0',
        release: v120,
      );
      expect(upToDate.fetchCalls, 1);
      expect(find.byKey(const Key('app_update_banner')), findsNothing);
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);

      // 2. Offline
      final offline = await mountScenario(
        isAndroid: true,
        online: false,
        installedVersion: '1.1.0',
        release: v130,
      );
      expect(offline.fetchCalls, 0);
      expect(find.byKey(const Key('app_update_banner')), findsNothing);
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);

      // 3. Release check fails
      final failing = await mountScenario(
        isAndroid: true,
        online: true,
        installedVersion: '1.1.0',
        throwOnFetch: true,
      );
      expect(failing.fetchCalls, 1);
      expect(find.byKey(const Key('app_update_banner')), findsNothing);
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);

      // 4. Non-Android
      final nonAndroid = await mountScenario(
        isAndroid: false,
        online: true,
        installedVersion: '1.1.0',
        release: v130,
      );
      expect(nonAndroid.fetchCalls, 0);
      expect(find.byKey(const Key('app_update_banner')), findsNothing);
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
    },
  );

  testWidgets(
    'downloads APK with progress and launches installer on Actualizar tap, guides user when install permission is missing, and shows retryable error on offline, download, or checksum failure',
    (tester) async {
      const v120 = AppReleaseInfo(
        version: SemanticVersion(1, 2, 0),
        tagName: 'v1.2.0',
        apkDownloadUrl:
            'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.2.0/home-os-mobile-v1.2.0.apk',
        sha256DownloadUrl:
            'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.2.0/home-os-mobile-v1.2.0.apk.sha256',
      );
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final connectivity = _FakeConnectivityMonitor(online: true);
      final updateGateway = _FakeAppUpdateGateway(
        isAndroid: true,
        installedVersion: '1.1.0',
        latestRelease: v120,
        canInstall: false,
      );
      addTearDown(() async {
        await connectivity.dispose();
        authGateway.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            dashboardGatewayProvider.overrideWithValue(
              const _FakeDashboardGateway(),
            ),
            appDatabaseProvider.overrideWithValue(db),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            appUpdateGatewayProvider.overrideWithValue(updateGateway),
            appUpdateStoreProvider.overrideWithValue(InMemoryAppUpdateStore()),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Missing unknown-sources permission
      expect(find.byKey(const Key('app_update_banner')), findsOneWidget);
      expect(find.text('Actualizar'), findsOneWidget);
      await tester.tap(find.byKey(const Key('app_update_install_button')));
      await tester.pumpAndSettle();

      expect(updateGateway.openSettingsCalls, 1);
      expect(updateGateway.downloadCalls, 0);
      expect(updateGateway.installCalls, 0);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('app_update_error_text')))
            .data,
        contains('Instalar apps desconocidas'),
      );

      // 2. Offline guard
      updateGateway.canInstall = true;
      connectivity.online = false;
      await tester.tap(find.byKey(const Key('app_update_install_button')));
      await tester.pumpAndSettle();

      expect(updateGateway.downloadCalls, 0);
      expect(updateGateway.installCalls, 0);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('app_update_error_text')))
            .data,
        contains('conexión'),
      );

      // 3. Checksum failure + retry label
      connectivity.online = true;
      updateGateway.downloadHandler = (_, _) async {
        throw const AppUpdateFailure(
          'El archivo descargado no pasó la verificación de seguridad.',
        );
      };
      await tester.tap(find.byKey(const Key('app_update_install_button')));
      await tester.pumpAndSettle();

      expect(updateGateway.downloadCalls, 1);
      expect(updateGateway.installCalls, 0);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('app_update_error_text')))
            .data,
        contains('verificación de seguridad'),
      );
      expect(find.text('Reintentar'), findsOneWidget);

      // 4. Retry succeeds with live download progress and launches installer
      final completer = Completer<String>();
      void Function(double? progress)? emitProgress;
      updateGateway.downloadHandler = (_, onProgress) {
        emitProgress = onProgress;
        return completer.future;
      };

      await tester.tap(find.byKey(const Key('app_update_install_button')));
      await tester.pump();
      emitProgress?.call(0.45);
      await tester.pump();

      final progressBar = tester.widget<LinearProgressIndicator>(
        find.byKey(const Key('app_update_progress_bar')),
      );
      expect(progressBar.value, 0.45);
      expect(find.text('Descargando v1.2.0... 45%'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('app_update_install_button')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const Key('app_update_dismiss_button')),
            )
            .onPressed,
        isNull,
      );

      completer.complete('/cache/updates/home-os-mobile-v1.2.0.apk');
      await tester.pumpAndSettle();

      expect(updateGateway.installCalls, 1);
      expect(
        updateGateway.lastInstalledPath,
        '/cache/updates/home-os-mobile-v1.2.0.apk',
      );
      expect(find.byKey(const Key('app_update_progress_bar')), findsNothing);
      expect(find.byKey(const Key('app_update_error_text')), findsNothing);
    },
  );
}
