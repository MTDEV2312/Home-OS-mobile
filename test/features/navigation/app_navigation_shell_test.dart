import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/documents/document_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

class _EmptyDocumentGateway implements DocumentGateway {
  const _EmptyDocumentGateway();

  @override
  Future<List<DocumentModel>> listDocuments(String householdId) async =>
      const [];

  @override
  Future<DocumentModel> uploadDocument({
    required String householdId,
    required UploadDocumentInput input,
  }) => throw UnimplementedError();

  @override
  Future<Uint8List> downloadDocument(String fileKey) =>
      throw UnimplementedError();

  @override
  Future<DocumentModel> updateDocument({
    required String householdId,
    required String documentId,
    required UpdateDocumentInput input,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteDocument({
    required String householdId,
    required String documentId,
    required String fileKey,
  }) => throw UnimplementedError();
}

void main() {
  testWidgets(
    'shows 5-tab bottom navigation bar on authenticated routes, highlights active destination, switches between Inicio, Tareas, Compras, and Gastos, and hides bar on auth and household setup routes',
    (tester) async {
      // Public auth route (/login) hides navbar
      final loggedOutAuth = FakeAuthGateway();
      addTearDown(loggedOutAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(loggedOutAuth),
            householdGatewayProvider.overrideWithValue(FakeHouseholdGateway()),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app_bottom_nav_bar')), findsNothing);

      // Household setup route (/household-setup) hides navbar
      final noHouseholdAuth = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      addTearDown(noHouseholdAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(noHouseholdAuth),
            householdGatewayProvider.overrideWithValue(FakeHouseholdGateway()),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app_bottom_nav_bar')), findsNothing);

      // Authenticated shell with active household shows 5-tab navbar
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
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      NavigationBar navBar() =>
          tester.widget<NavigationBar>(find.byKey(const Key('app_bottom_nav_bar')));

      expect(find.byKey(const Key('app_bottom_nav_bar')), findsOneWidget);
      expect(navBar().selectedIndex, 0);
      expect(find.byKey(const Key('nav_tab_home')), findsOneWidget);
      expect(find.byKey(const Key('nav_tab_tasks')), findsOneWidget);
      expect(find.byKey(const Key('nav_tab_shopping')), findsOneWidget);
      expect(find.byKey(const Key('nav_tab_expenses')), findsOneWidget);
      expect(find.byKey(const Key('nav_tab_more')), findsOneWidget);

      await tester.tap(find.byKey(const Key('nav_tab_tasks')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tasks_screen')), findsOneWidget);
      expect(navBar().selectedIndex, 1);

      await tester.tap(find.byKey(const Key('nav_tab_shopping')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shopping_screen')), findsOneWidget);
      expect(navBar().selectedIndex, 2);

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('expenses_screen')), findsOneWidget);
      expect(navBar().selectedIndex, 3);

      await tester.tap(find.byKey(const Key('nav_tab_home')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(navBar().selectedIndex, 0);

      // Adding a new household hides navbar
      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('create_additional_household_button')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app_bottom_nav_bar')), findsNothing);
    },
  );

  testWidgets(
    'opens grouped Más bottom sheet from navbar, navigates to secondary modules keeping Más highlighted, and keeps Dashboard household card uncluttered with only household identity and Cambiar hogar',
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
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            documentGatewayProvider.overrideWithValue(
              const _EmptyDocumentGateway(),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Dashboard household card only displays identity and Cambiar hogar
      expect(find.byKey(const Key('active_household_name')), findsOneWidget);
      expect(find.byKey(const Key('active_household_role')), findsOneWidget);
      expect(
        find.byKey(const Key('household_switcher_button')),
        findsOneWidget,
      );
      for (final oldKey in const [
        'open_tasks_button',
        'open_shopping_button',
        'open_expenses_button',
        'open_inventory_button',
        'open_maintenance_button',
        'open_documents_button',
        'open_reports_button',
        'open_members_button',
        'open_residence_button',
      ]) {
        expect(find.byKey(Key(oldKey)), findsNothing);
      }

      // Tap Más and verify grouped secondary modules
      await tester.tap(find.byKey(const Key('nav_tab_more')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('more_navigation_sheet')), findsOneWidget);
      expect(find.text('GESTIÓN DEL HOGAR'), findsOneWidget);
      expect(find.text('RESIDENCIA'), findsOneWidget);

      NavigationBar navBar() =>
          tester.widget<NavigationBar>(find.byKey(const Key('app_bottom_nav_bar')));

      final targets = <(String, String)>[
        ('open_inventory_button', 'inventory_screen'),
        ('open_maintenance_button', 'maintenance_screen'),
        ('open_documents_button', 'documents_screen'),
        ('open_reports_button', 'reports_screen'),
        ('open_members_button', 'members_screen'),
        ('open_residence_button', 'residence_screen'),
      ];

      // Close sheet before looping cleanly
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      for (final (buttonKey, screenKey) in targets) {
        await tester.tap(find.byKey(const Key('nav_tab_more')));
        await tester.pumpAndSettle();
        final tile = find.byKey(Key(buttonKey));
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();

        expect(find.byKey(Key(screenKey)), findsOneWidget);
        expect(navBar().selectedIndex, 4);
      }
    },
  );
}
