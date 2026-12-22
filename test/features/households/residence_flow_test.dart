import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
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

void main() {
  testWidgets(
    'opens residence screen from dashboard, renames household and regenerates invite code online for owner/admin updating cache and dashboard, while keeping member read-only with copy and QR',
    (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              return null;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      // Part A: Owner can rename and regenerate code
      final ownerAuth = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final ownerHouseholds = FakeHouseholdGateway(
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
      final ownerStore = InMemoryActiveHouseholdStore('hh-1');
      addTearDown(ownerAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(ownerAuth),
            householdGatewayProvider.overrideWithValue(ownerHouseholds),
            activeHouseholdStoreProvider.overrideWithValue(ownerStore),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_residence_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('residence_screen')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('residence_name_display')))
            .data,
        'Casa Norte',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('residence_invite_code_text')))
            .data,
        'NORTE123',
      );

      // Empty name validation
      await tester.tap(find.byKey(const Key('residence_edit_name_button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('residence_name_input')), '');
      await tester.tap(find.byKey(const Key('residence_save_name_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('residence_error_banner')), findsOneWidget);
      expect(find.text('El nombre es requerido'), findsOneWidget);
      expect(ownerHouseholds.renameCalls, isEmpty);

      // Valid rename
      await tester.enterText(
        find.byKey(const Key('residence_name_input')),
        'Casa Renovada',
      );
      await tester.tap(find.byKey(const Key('residence_save_name_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('residence_error_banner')), findsNothing);
      expect(find.text('Nombre actualizado.'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('residence_name_display')))
            .data,
        'Casa Renovada',
      );
      expect(ownerHouseholds.renameCalls, [
        (householdId: 'hh-1', name: 'Casa Renovada'),
      ]);
      final cachedAfterRename = await db.getHouseholdsForUser('user-1');
      expect(cachedAfterRename.single.name, 'Casa Renovada');

      // Regenerate invite code
      await tester.tap(
        find.byKey(const Key('residence_regenerate_code_button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Código regenerado.'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('residence_invite_code_text')))
            .data,
        'NEWCODE1',
      );
      expect(ownerHouseholds.regenerateCodeCalls, ['hh-1']);
      final cachedAfterRegen = await db.getHouseholdsForUser('user-1');
      expect(cachedAfterRegen.single.inviteCode, 'NEWCODE1');

      // Dashboard reflects updated name
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('active_household_name')))
            .data,
        'Casa Renovada',
      );

      // Part B: Member is read-only, can copy code and open QR dialog
      final memberAuth = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-2',
          email: 'luis@test.invalid',
          name: 'Luis Gómez',
        ),
      );
      final memberHouseholds = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-2',
              name: 'Casa Compartida',
              inviteCode: 'COMP456',
              ownerId: 'owner-9',
            ),
            role: HouseholdRole.member,
          ),
        ],
      );
      final memberStore = InMemoryActiveHouseholdStore('hh-2');
      addTearDown(memberAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(memberAuth),
            householdGatewayProvider.overrideWithValue(memberHouseholds),
            activeHouseholdStoreProvider.overrideWithValue(memberStore),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_residence_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('residence_edit_name_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('residence_regenerate_code_button')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('residence_copy_code_button')));
      await tester.pumpAndSettle();
      expect(find.text('Código copiado.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('residence_show_qr_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('invite_dialog')), findsOneWidget);
      expect(find.byKey(const Key('invite_qr_view')), findsOneWidget);
    },
  );

  testWidgets(
    'allows non-owner member to leave household after confirmation switching to remaining household or redirecting to setup when last, and blocks owner from leaving',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      // Part A: Member with 2 households leaves active one and switches to remaining
      final auth1 = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final gw1 = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Uno',
              inviteCode: 'UNO11111',
              ownerId: 'owner-1',
            ),
            role: HouseholdRole.member,
          ),
          UserHousehold(
            household: Household(
              id: 'hh-2',
              name: 'Casa Dos',
              inviteCode: 'DOS22222',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final store1 = InMemoryActiveHouseholdStore('hh-1');
      addTearDown(auth1.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(auth1),
            householdGatewayProvider.overrideWithValue(gw1),
            activeHouseholdStoreProvider.overrideWithValue(store1),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_residence_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('residence_leave_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('residence_leave_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('confirm_leave_household_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('confirm_leave_household_dialog')),
        findsNothing,
      );
      expect(gw1.leaveCalls, isEmpty);

      await tester.tap(find.byKey(const Key('residence_leave_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_leave_household_button')));
      await tester.pumpAndSettle();

      expect(find.text('Abandonaste el hogar.'), findsOneWidget);
      expect(gw1.leaveCalls, [(householdId: 'hh-1', userId: 'user-1')]);
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('active_household_name')))
            .data,
        'Casa Dos',
      );
      expect(await store1.readActiveHouseholdId(), 'hh-2');
      expect(
        (await db.getHouseholdsForUser('user-1'))
            .map((r) => r.householdId)
            .toList(),
        ['hh-2'],
      );

      // Part B: Member leaves last household -> redirects to household setup
      final auth2 = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-2',
          email: 'luis@test.invalid',
          name: 'Luis Gómez',
        ),
      );
      final gw2 = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-3',
              name: 'Casa Sola',
              inviteCode: 'SOLA3333',
              ownerId: 'owner-2',
            ),
            role: HouseholdRole.member,
          ),
        ],
      );
      final store2 = InMemoryActiveHouseholdStore('hh-3');
      addTearDown(auth2.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(auth2),
            householdGatewayProvider.overrideWithValue(gw2),
            activeHouseholdStoreProvider.overrideWithValue(store2),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_residence_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('residence_leave_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('residence_leave_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_leave_household_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);
      expect(await store2.readActiveHouseholdId(), isNull);
      expect(await db.getHouseholdsForUser('user-2'), isEmpty);

      // Part C: Owner is blocked from leaving
      final auth3 = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-3',
          email: 'maria@test.invalid',
          name: 'María Paz',
        ),
      );
      final gw3 = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-4',
              name: 'Casa Propia',
              inviteCode: 'PROP4444',
              ownerId: 'user-3',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final store3 = InMemoryActiveHouseholdStore('hh-4');
      addTearDown(auth3.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(auth3),
            householdGatewayProvider.overrideWithValue(gw3),
            activeHouseholdStoreProvider.overrideWithValue(store3),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_residence_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('residence_leave_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('residence_leave_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_leave_household_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('residence_screen')), findsOneWidget);
      expect(find.byKey(const Key('residence_error_banner')), findsOneWidget);
      expect(
        find.text(
          'El propietario no puede abandonar el hogar. Debes eliminar el hogar primero.',
        ),
        findsOneWidget,
      );
      expect(gw3.leaveCalls, isEmpty);
    },
  );

  testWidgets(
    'allows owner to delete household after confirmation when alone, blocks deletion when other members remain, and hides delete action for non-owners',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      // Part A: Admin non-owner does not see delete button
      final adminAuth = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-admin',
          email: 'admin@test.invalid',
          name: 'Admin User',
        ),
      );
      final adminGw = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-a',
              name: 'Casa Admin',
              inviteCode: 'ADMIN111',
              ownerId: 'owner-1',
            ),
            role: HouseholdRole.admin,
          ),
        ],
      );
      addTearDown(adminAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(adminAuth),
            householdGatewayProvider.overrideWithValue(adminGw),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-a'),
            ),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_residence_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('residence_delete_button')), findsNothing);

      // Part B: Owner with other members is blocked from deleting
      final ownerBusyAuth = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final ownerBusyGw = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Compartida',
              inviteCode: 'COMP1111',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
        membersByHousehold: const {
          'hh-1': [
            HouseholdMemberDetails(
              memberId: 'm-1',
              userId: 'user-1',
              role: HouseholdRole.owner,
              name: 'Ana',
              email: 'ana@test.invalid',
            ),
            HouseholdMemberDetails(
              memberId: 'm-2',
              userId: 'user-2',
              role: HouseholdRole.member,
              name: 'Luis',
              email: 'luis@test.invalid',
            ),
          ],
        },
      );
      addTearDown(ownerBusyAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(ownerBusyAuth),
            householdGatewayProvider.overrideWithValue(ownerBusyGw),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_residence_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('residence_delete_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('residence_delete_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('confirm_delete_household_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(ownerBusyGw.deleteCalls, isEmpty);

      await tester.tap(find.byKey(const Key('residence_delete_button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('confirm_delete_household_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('residence_screen')), findsOneWidget);
      expect(find.byKey(const Key('residence_error_banner')), findsOneWidget);
      expect(
        find.text(
          'No se puede eliminar el hogar porque aún tiene otros miembros. Debes expulsarlos primero.',
        ),
        findsOneWidget,
      );
      expect(ownerBusyGw.deleteCalls, ['hh-1']);

      // Part C: Owner alone deletes hh-2 and switches to remaining hh-3
      final ownerMultiAuth = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-3',
          email: 'sol@test.invalid',
          name: 'Sol Ruiz',
        ),
      );
      final ownerMultiGw = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-2',
              name: 'Casa Dos',
              inviteCode: 'DOS22222',
              ownerId: 'user-3',
            ),
            role: HouseholdRole.owner,
          ),
          UserHousehold(
            household: Household(
              id: 'hh-3',
              name: 'Casa Tres',
              inviteCode: 'TRES3333',
              ownerId: 'user-3',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final multiStore = InMemoryActiveHouseholdStore('hh-2');
      addTearDown(ownerMultiAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(ownerMultiAuth),
            householdGatewayProvider.overrideWithValue(ownerMultiGw),
            activeHouseholdStoreProvider.overrideWithValue(multiStore),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_residence_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('residence_delete_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('residence_delete_button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('confirm_delete_household_button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hogar eliminado.'), findsOneWidget);
      expect(ownerMultiGw.deleteCalls, ['hh-2']);
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('active_household_name')))
            .data,
        'Casa Tres',
      );
      expect(await multiStore.readActiveHouseholdId(), 'hh-3');
      expect(
        (await db.getHouseholdsForUser('user-3'))
            .map((r) => r.householdId)
            .toList(),
        ['hh-3'],
      );

      // Part D: Owner deletes last household hh-4 -> redirects to setup
      final ownerLastAuth = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-4',
          email: 'last@test.invalid',
          name: 'Leo Paz',
        ),
      );
      final ownerLastGw = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-4',
              name: 'Casa Última',
              inviteCode: 'ULT44444',
              ownerId: 'user-4',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final lastStore = InMemoryActiveHouseholdStore('hh-4');
      addTearDown(ownerLastAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(ownerLastAuth),
            householdGatewayProvider.overrideWithValue(ownerLastGw),
            activeHouseholdStoreProvider.overrideWithValue(lastStore),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_residence_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('residence_delete_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('residence_delete_button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('confirm_delete_household_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('household_setup_screen')), findsOneWidget);
      expect(await lastStore.readActiveHouseholdId(), isNull);
      expect(await db.getHouseholdsForUser('user-4'), isEmpty);
    },
  );

  testWidgets(
    'blocks rename, code regeneration, leave, and delete when offline showing Spanish error without mutating data',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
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
      await db.replaceHouseholds('user-2', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-2',
          householdId: 'hh-2',
          name: 'Casa Sur',
          inviteCode: 'SUR45678',
          ownerId: 'owner-2',
          role: 'MEMBER',
        ),
      ]);

      final connectivity = FakeConnectivityMonitor(online: false);
      addTearDown(connectivity.dispose);

      // Part A: Owner offline
      final ownerAuth = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final ownerGw = FakeHouseholdGateway(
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
      addTearDown(ownerAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(ownerAuth),
            householdGatewayProvider.overrideWithValue(ownerGw),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_residence_button')));
      await tester.pumpAndSettle();

      // Rename offline
      await tester.tap(find.byKey(const Key('residence_edit_name_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('residence_name_input')),
        'Sin Red',
      );
      await tester.tap(find.byKey(const Key('residence_save_name_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('residence_error_banner')), findsOneWidget);
      expect(
        find.text('Se requiere conexión a internet para renombrar el hogar.'),
        findsOneWidget,
      );
      expect(ownerGw.renameCalls, isEmpty);

      await tester.tap(find.byKey(const Key('residence_cancel_name_button')));
      await tester.pumpAndSettle();

      // Regenerate offline
      await tester.tap(
        find.byKey(const Key('residence_regenerate_code_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('residence_error_banner')), findsOneWidget);
      expect(
        find.text(
          'Se requiere conexión a internet para regenerar el código de invitación.',
        ),
        findsOneWidget,
      );
      expect(ownerGw.regenerateCodeCalls, isEmpty);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('residence_invite_code_text')))
            .data,
        'NORTE123',
      );

      // Delete offline
      await tester.ensureVisible(
        find.byKey(const Key('residence_delete_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('residence_delete_button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('confirm_delete_household_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('residence_error_banner')), findsOneWidget);
      expect(
        find.text('Se requiere conexión a internet para eliminar el hogar.'),
        findsOneWidget,
      );
      expect(ownerGw.deleteCalls, isEmpty);
      expect(find.byKey(const Key('residence_screen')), findsOneWidget);

      // Part B: Member offline
      final memberAuth = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-2',
          email: 'luis@test.invalid',
          name: 'Luis Gómez',
        ),
      );
      final memberGw = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-2',
              name: 'Casa Sur',
              inviteCode: 'SUR45678',
              ownerId: 'owner-2',
            ),
            role: HouseholdRole.member,
          ),
        ],
      );
      addTearDown(memberAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(memberAuth),
            householdGatewayProvider.overrideWithValue(memberGw),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-2'),
            ),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_residence_button')));
      await tester.pumpAndSettle();

      // Leave offline
      await tester.ensureVisible(
        find.byKey(const Key('residence_leave_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('residence_leave_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_leave_household_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('residence_error_banner')), findsOneWidget);
      expect(
        find.text('Se requiere conexión a internet para abandonar el hogar.'),
        findsOneWidget,
      );
      expect(memberGw.leaveCalls, isEmpty);
      expect(find.byKey(const Key('residence_screen')), findsOneWidget);
    },
  );
}
