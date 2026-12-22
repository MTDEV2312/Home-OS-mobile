import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/households/invite_qr_scanner.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

class FakeConnectivityMonitor implements ConnectivityMonitor {
  FakeConnectivityMonitor({this.online = true});

  bool online;
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  void setOnline(bool value) {
    online = value;
    _controller.add(value);
  }

  void dispose() {
    _controller.close();
  }
}

class FakeInviteQrScanner implements InviteQrScanner {
  FakeInviteQrScanner([List<String?> responses = const []])
    : _responses = List.of(responses);

  final List<String?> _responses;

  @override
  Future<String?> scanInviteCode(BuildContext context) async {
    if (_responses.isEmpty) return null;
    return _responses.removeAt(0);
  }
}

void main() {
  testWidgets(
    'shows household setup when authenticated user belongs to no households',
    (tester) async {
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(households: const []);
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);
      expect(find.text('Tu hogar'), findsOneWidget);
      expect(find.byKey(const Key('household_name_field')), findsOneWidget);
      expect(find.byKey(const Key('household_create_button')), findsOneWidget);
      expect(find.byKey(const Key('auth_home_screen')), findsNothing);
    },
  );

  testWidgets(
    'validates empty or short household name before creating',
    (tester) async {
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(households: const []);
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('household_create_button')));
      await tester.pumpAndSettle();

      expect(find.text('El nombre es requerido'), findsOneWidget);
      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('household_name_field')),
        'A',
      );
      await tester.tap(find.byKey(const Key('household_create_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('El nombre debe tener al menos 2 caracteres'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);
    },
  );

  testWidgets(
    'creates first household, persists active selection, and opens authenticated home',
    (tester) async {
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(households: const []);
      final store = InMemoryActiveHouseholdStore();
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(store),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('household_name_field')),
        'Casa Terán',
      );
      await tester.tap(find.byKey(const Key('household_create_button')));
      await tester.pumpAndSettle();

      expect(householdGateway.createCalls, 1);
      expect(await store.readActiveHouseholdId(), 'hh-1');
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(find.byKey(const Key('household_setup_screen')), findsNothing);
    },
  );

  testWidgets(
    'shows active household name and role on startup, restoring last selected household',
    (tester) async {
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
          UserHousehold(
            household: Household(
              id: 'hh-2',
              name: 'Depto Centro',
              inviteCode: 'CENTRO99',
              ownerId: 'user-2',
            ),
            role: HouseholdRole.admin,
          ),
        ],
      );
      final store = InMemoryActiveHouseholdStore('hh-2');
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(store),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(find.byKey(const Key('active_household_name')), findsOneWidget);
      expect(find.text('Depto Centro'), findsOneWidget);
      expect(find.byKey(const Key('active_household_role')), findsOneWidget);
      expect(find.text('Administrador'), findsOneWidget);
      expect(find.text('Casa Norte'), findsNothing);
    },
  );

  testWidgets(
    'switches active household from selector and persists new choice',
    (tester) async {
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
          UserHousehold(
            household: Household(
              id: 'hh-2',
              name: 'Depto Centro',
              inviteCode: 'CENTRO99',
              ownerId: 'user-2',
            ),
            role: HouseholdRole.admin,
          ),
        ],
      );
      final store = InMemoryActiveHouseholdStore('hh-1');
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(store),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Casa Norte'), findsOneWidget);
      expect(find.text('Propietario'), findsOneWidget);

      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('household_option_hh-2')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('active_household_name')), findsOneWidget);
      expect(find.text('Depto Centro'), findsOneWidget);
      expect(find.byKey(const Key('active_household_role')), findsOneWidget);
      expect(find.text('Administrador'), findsOneWidget);
      expect(await store.readActiveHouseholdId(), 'hh-2');
    },
  );

  testWidgets(
    'creates an additional household from selector and switches to it',
    (tester) async {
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
      final store = InMemoryActiveHouseholdStore('hh-1');
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(store),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Casa Norte'), findsOneWidget);

      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('create_additional_household_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('household_name_field')),
        'Quinta Sur',
      );
      await tester.tap(find.byKey(const Key('household_create_button')));
      await tester.pumpAndSettle();

      expect(householdGateway.createCalls, 1);
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(find.text('Quinta Sur'), findsOneWidget);
      expect(find.text('Propietario'), findsOneWidget);
      expect(await store.readActiveHouseholdId(), 'hh-2');
    },
  );

  testWidgets(
    'switches to join mode on household setup, joins an existing household by code, persists active selection and cache, and opens dashboard',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [],
        joinableByInviteCode: const {
          'FAMILIA8': Household(
            id: 'hh-9',
            name: 'Casa Familia',
            inviteCode: 'FAMILIA8',
            ownerId: 'owner-2',
          ),
        },
      );
      final store = InMemoryActiveHouseholdStore();
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(store),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);
      expect(find.byKey(const Key('household_name_field')), findsOneWidget);

      await tester.tap(find.byKey(const Key('household_mode_join_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('household_invite_code_field')),
        '  familia8  ',
      );
      await tester.tap(find.byKey(const Key('household_join_button')));
      await tester.pumpAndSettle();

      expect(householdGateway.joinCalls, ['FAMILIA8']);
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(find.text('Casa Familia'), findsOneWidget);
      expect(find.text('Miembro'), findsOneWidget);
      expect(await store.readActiveHouseholdId(), 'hh-9');
      expect(
        (await db.getHouseholdsForUser('user-1'))
            .map((row) => row.householdId)
            .toList(),
        ['hh-9'],
      );
    },
  );

  testWidgets(
    'scans a QR code (raw code or web invite URL) to populate invite code and join an additional household from the dashboard switcher',
    (tester) async {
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
        joinableByInviteCode: const {
          'VERANO99': Household(
            id: 'hh-10',
            name: 'Casa Verano',
            inviteCode: 'VERANO99',
            ownerId: 'owner-3',
          ),
        },
      );
      final qrScanner = FakeInviteQrScanner([
        'https://example.com/not-an-invite',
        'https://homeos.mathiast.me/invite/verano99/?ref=qr',
      ]);
      final store = InMemoryActiveHouseholdStore('hh-1');
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(store),
            inviteQrScannerProvider.overrideWithValue(qrScanner),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('join_additional_household_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);
      expect(
        find.byKey(const Key('household_invite_code_field')),
        findsOneWidget,
      );

      // Invalid QR payload
      await tester.tap(find.byKey(const Key('household_scan_qr_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_error')), findsOneWidget);
      expect(
        find.text('El código QR escaneado no contiene una invitación válida.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('household_invite_code_field')),
            )
            .controller
            ?.text,
        '',
      );

      // Valid web invite URL QR
      await tester.tap(find.byKey(const Key('household_scan_qr_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_error')), findsNothing);
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('household_invite_code_field')),
            )
            .controller
            ?.text,
        'VERANO99',
      );

      await tester.tap(find.byKey(const Key('household_join_button')));
      await tester.pumpAndSettle();

      expect(householdGateway.joinCalls, ['VERANO99']);
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(find.text('Casa Verano'), findsOneWidget);
      expect(find.text('Miembro'), findsOneWidget);
      expect(await store.readActiveHouseholdId(), 'hh-10');
    },
  );

  testWidgets(
    'validates empty code, shows Spanish error for invalid code or existing membership, and blocks joining when offline',
    (tester) async {
      final connectivity = FakeConnectivityMonitor(online: true);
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
      addTearDown(connectivity.dispose);
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            connectivityMonitorProvider.overrideWithValue(connectivity),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('join_additional_household_button')),
      );
      await tester.pumpAndSettle();

      // Empty code
      await tester.tap(find.byKey(const Key('household_join_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('El código de invitación es requerido'),
        findsOneWidget,
      );
      expect(householdGateway.joinCalls, isEmpty);

      // Unknown code
      await tester.enterText(
        find.byKey(const Key('household_invite_code_field')),
        'NOEXISTE',
      );
      await tester.tap(find.byKey(const Key('household_join_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_error')), findsOneWidget);
      expect(
        find.text('Código de invitación no válido o hogar no encontrado.'),
        findsOneWidget,
      );
      expect(householdGateway.joinCalls, ['NOEXISTE']);
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('household_invite_code_field')),
            )
            .controller
            ?.text,
        'NOEXISTE',
      );

      // Already member
      await tester.enterText(
        find.byKey(const Key('household_invite_code_field')),
        'NORTE123',
      );
      await tester.tap(find.byKey(const Key('household_join_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_error')), findsOneWidget);
      expect(find.text('Ya eres miembro de este hogar.'), findsOneWidget);
      expect(householdGateway.joinCalls, ['NOEXISTE', 'NORTE123']);

      // Offline guard
      connectivity.setOnline(false);
      await tester.enterText(
        find.byKey(const Key('household_invite_code_field')),
        'FAMILIA8',
      );
      await tester.tap(find.byKey(const Key('household_join_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_error')), findsOneWidget);
      expect(
        find.text('Se requiere conexión a internet para unirte a un hogar.'),
        findsOneWidget,
      );
      expect(householdGateway.joinCalls, ['NOEXISTE', 'NORTE123']);
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('household_invite_code_field')),
            )
            .controller
            ?.text,
        'FAMILIA8',
      );
    },
  );
}
