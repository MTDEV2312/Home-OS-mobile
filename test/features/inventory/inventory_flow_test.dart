import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/inventory/inventory_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({AuthUser? initialUser}) : _currentUser = initialUser;

  AuthUser? _currentUser;
  final _controller = StreamController<AuthUser?>.broadcast();

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Stream<AuthUser?> get onAuthStateChange => _controller.stream;

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
  }
}

class FakeHouseholdGateway implements HouseholdGateway {
  FakeHouseholdGateway({List<UserHousehold> households = const []})
    : _households = List.of(households);

  final List<UserHousehold> _households;

  @override
  Future<List<UserHousehold>> getUserHouseholds(String userId) async {
    return List.of(_households);
  }

  @override
  Future<UserHousehold> createHousehold({
    required String name,
    required String userId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<List<HouseholdMemberDetails>> getHouseholdMembers(
    String householdId,
  ) async {
    return const [];
  }

  @override
  Future<void> updateMemberRole({
    required String householdId,
    required String userId,
    required HouseholdRole newRole,
  }) async {}

  @override
  Future<void> removeMember({
    required String householdId,
    required String userId,
  }) async {}
}

class FakeDashboardGateway implements DashboardGateway {
  const FakeDashboardGateway();

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    return const DashboardSnapshot();
  }
}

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

class FakeInventoryGateway implements InventoryGateway {
  FakeInventoryGateway({
    Map<String, List<InventoryItemModel>> itemsByHousehold = const {},
    Map<String, List<InventoryCategoryModel>> categoriesByHousehold = const {},
  }) : _itemsByHousehold = {
         for (final e in itemsByHousehold.entries) e.key: List.of(e.value),
       },
       _categoriesByHousehold = {
         for (final e in categoriesByHousehold.entries) e.key: List.of(e.value),
       };

  final Map<String, List<InventoryItemModel>> _itemsByHousehold;
  final Map<String, List<InventoryCategoryModel>> _categoriesByHousehold;
  int createItemCalls = 0;
  int createCategoryCalls = 0;

  @override
  Future<InventoryData> getInventoryData(String householdId) async {
    return InventoryData(
      items: List<InventoryItemModel>.of(
        _itemsByHousehold[householdId] ?? const [],
      ),
      categories: List<InventoryCategoryModel>.of(
        _categoriesByHousehold[householdId] ?? const [],
      ),
    );
  }

  @override
  Future<InventoryCategoryModel> createInventoryCategory({
    required String householdId,
    required String name,
    String icon = 'Package',
  }) async {
    createCategoryCalls++;
    final created = InventoryCategoryModel(
      id: 'srv-cat-$createCategoryCalls',
      householdId: householdId,
      name: name,
      icon: icon,
    );
    _categoriesByHousehold.putIfAbsent(householdId, () => []).add(created);
    return created;
  }

  @override
  Future<InventoryItemModel> createInventoryItem({
    required String householdId,
    required CreateInventoryItemInput input,
  }) async {
    createItemCalls++;
    final created = InventoryItemModel(
      id: 'srv-inv-$createItemCalls',
      householdId: householdId,
      categoryId: input.categoryId,
      categoryName: input.categoryName,
      name: input.name,
      brand: input.brand,
      currentQuantity: input.currentQuantity,
      unit: input.unit,
      minimumThreshold: input.minimumThreshold,
      expirationDate: input.expirationDate,
      location: input.location,
      lastRestockedAt: input.lastRestockedAt,
    );
    _itemsByHousehold.putIfAbsent(householdId, () => []).add(created);
    return created;
  }

  void removeItemExternally(String householdId, String itemId) {
    _itemsByHousehold[householdId]?.removeWhere((item) => item.id == itemId);
  }

  void addItemExternally(InventoryItemModel item) {
    _itemsByHousehold.putIfAbsent(item.householdId, () => []).add(item);
  }
}

void main() {
  testWidgets(
    'navigates to inventory screen, displays stats, status badges, category filter, and refreshes external changes',
    (tester) async {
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
      final inventoryGateway = FakeInventoryGateway(
        categoriesByHousehold: const {
          'hh-1': [
            InventoryCategoryModel(
              id: 'cat-1',
              householdId: 'hh-1',
              name: 'Despensa',
            ),
            InventoryCategoryModel(
              id: 'cat-2',
              householdId: 'hh-1',
              name: 'Limpieza',
            ),
          ],
        },
        itemsByHousehold: const {
          'hh-1': [
            InventoryItemModel(
              id: 'inv-1',
              householdId: 'hh-1',
              categoryId: 'cat-1',
              categoryName: 'Despensa',
              name: 'Arroz',
              brand: 'Gallo',
              currentQuantity: 4,
              unit: 'kg',
              minimumThreshold: 1,
              expirationDate: '2027-06-01',
            ),
            InventoryItemModel(
              id: 'inv-2',
              householdId: 'hh-1',
              categoryId: 'cat-1',
              categoryName: 'Despensa',
              name: 'Aceite',
              currentQuantity: 1,
              unit: 'litros',
              minimumThreshold: 2,
              expirationDate: '2027-08-01',
            ),
            InventoryItemModel(
              id: 'inv-3',
              householdId: 'hh-1',
              categoryId: 'cat-1',
              categoryName: 'Despensa',
              name: 'Yogur',
              currentQuantity: 3,
              unit: 'unidades',
              minimumThreshold: 1,
              expirationDate: '2026-12-24',
            ),
            InventoryItemModel(
              id: 'inv-4',
              householdId: 'hh-1',
              categoryId: 'cat-2',
              categoryName: 'Limpieza',
              name: 'Lavandina',
              currentQuantity: 0,
              unit: 'litros',
              minimumThreshold: 1,
            ),
          ],
        },
      );
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            inventoryGatewayProvider.overrideWithValue(inventoryGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_inventory_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('inventory_screen')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_total')),
          matching: find.text('4'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_low')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_expiring')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_inv-1')),
          matching: find.text('Normal'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_inv-2')),
          matching: find.text('Stock bajo'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_inv-3')),
          matching: find.text('Por vencer'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_inv-4')),
          matching: find.text('Agotado'),
        ),
        findsOneWidget,
      );

      final cachedItems = await db.getInventoryItemsForHousehold('hh-1');
      final cachedCategories = await db.getInventoryCategoriesForHousehold(
        'hh-1',
      );
      expect(cachedItems, hasLength(4));
      expect(cachedCategories, hasLength(2));

      await tester.tap(find.byKey(const Key('inventory_filter_Limpieza')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('inventory_item_inv-4')), findsOneWidget);
      expect(find.byKey(const Key('inventory_item_inv-1')), findsNothing);
      expect(find.byKey(const Key('inventory_item_inv-2')), findsNothing);
      expect(find.byKey(const Key('inventory_item_inv-3')), findsNothing);

      await tester.tap(find.byKey(const Key('inventory_filter_Todos')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('inventory_item_inv-1')), findsOneWidget);

      inventoryGateway.removeItemExternally('hh-1', 'inv-1');
      await tester.tap(find.byKey(const Key('inventory_refresh_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('inventory_item_inv-1')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_total')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      inventoryGateway.addItemExternally(
        const InventoryItemModel(
          id: 'inv-5',
          householdId: 'hh-1',
          categoryId: 'cat-2',
          categoryName: 'Limpieza',
          name: 'Jabón',
          currentQuantity: 2,
          unit: 'unidades',
          minimumThreshold: 1,
        ),
      );

      await tester.tap(find.byKey(const Key('open_inventory_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('inventory_item_inv-5')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_total')),
          matching: find.text('4'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'creates a new inventory item online, validates required fields, and updates stats and cache',
    (tester) async {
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
      final inventoryGateway = FakeInventoryGateway(
        categoriesByHousehold: const {
          'hh-1': [
            InventoryCategoryModel(
              id: 'cat-1',
              householdId: 'hh-1',
              name: 'Despensa',
            ),
          ],
        },
        itemsByHousehold: const {
          'hh-1': [
            InventoryItemModel(
              id: 'inv-1',
              householdId: 'hh-1',
              categoryId: 'cat-1',
              categoryName: 'Despensa',
              name: 'Arroz',
              currentQuantity: 4,
              unit: 'kg',
              minimumThreshold: 1,
            ),
          ],
        },
      );
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            inventoryGatewayProvider.overrideWithValue(inventoryGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_inventory_button')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_total')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_low')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_expiring')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('new_inventory_item_button')));
      await tester.pumpAndSettle();

      // Validation 1: empty name
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('inventory_form_error')))
            .data,
        contains('El nombre del producto es obligatorio'),
      );
      expect(inventoryGateway.createItemCalls, 0);

      // Validation 2: negative quantity
      await tester.ensureVisible(
        find.byKey(const Key('inventory_name_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Leche',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_quantity_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_quantity_field')),
        '-2',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('inventory_form_error')))
            .data,
        contains('La cantidad debe ser mayor o igual a 0'),
      );
      expect(inventoryGateway.createItemCalls, 0);

      // Validation 3: invalid expiration date
      await tester.ensureVisible(
        find.byKey(const Key('inventory_quantity_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_quantity_field')),
        '1',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_expiry_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_expiry_field')),
        '2026-02-30',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('inventory_form_error')))
            .data,
        contains('La fecha de vencimiento'),
      );
      expect(inventoryGateway.createItemCalls, 0);

      // Valid submission with new category 'Botiquín'
      await tester.ensureVisible(
        find.byKey(const Key('inventory_name_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Alcohol',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_brand_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_brand_field')),
        'Porta',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_quantity_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_quantity_field')),
        '1',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_min_stock_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_min_stock_field')),
        '2',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_expiry_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_expiry_field')),
        '2026-12-25',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_location_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_location_field')),
        'Baño',
      );

      await tester.ensureVisible(
        find.byKey(const Key('inventory_unit_dropdown')),
      );
      await tester.tap(find.byKey(const Key('inventory_unit_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ml').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('inventory_category_dropdown')),
      );
      await tester.tap(find.byKey(const Key('inventory_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Botiquín').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('save_inventory_item_button')), findsNothing);
      expect(inventoryGateway.createCategoryCalls, 1);
      expect(inventoryGateway.createItemCalls, 1);

      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_srv-inv-1')),
          matching: find.text('Alcohol'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_srv-inv-1')),
          matching: find.text('Por vencer'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_total')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_low')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_expiring')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('inventory_filter_Botiquín')),
        findsOneWidget,
      );

      final cachedItems = await db.getInventoryItemsForHousehold('hh-1');
      final cachedCategories = await db.getInventoryCategoriesForHousehold(
        'hh-1',
      );
      expect(cachedItems, hasLength(2));
      expect(cachedCategories, hasLength(2));
      expect(
        cachedCategories.map((c) => c.name).toList(),
        ['Botiquín', 'Despensa'],
      );
      final alcohol = cachedItems.firstWhere((item) => item.name == 'Alcohol');
      expect(alcohol.brand, 'Porta');
      expect(alcohol.unit, 'ml');
      expect(alcohol.location, 'Baño');
      expect(alcohol.expirationDate, '2026-12-25');
      expect(alcohol.categoryId, 'srv-cat-1');
      expect(alcohol.categoryName, 'Botiquín');
    },
  );

  testWidgets(
    'views cached inventory and adds a new item offline with local persistence and pending sync indicator',
    (tester) async {
      final db = AppDatabase.inMemory();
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
      await db.replaceInventoryDataForHousehold(
        householdId: 'hh-1',
        categories: [
          CachedInventoryCategoriesCompanion.insert(
            id: 'cat-1',
            householdId: 'hh-1',
            name: 'Despensa',
          ),
        ],
        items: [
          CachedInventoryItemsCompanion.insert(
            id: 'inv-1',
            householdId: 'hh-1',
            categoryId: const Value('cat-1'),
            categoryName: const Value('Despensa'),
            name: 'Fideos',
            currentQuantity: 3,
            unit: 'paquetes',
            minimumThreshold: 1,
          ),
        ],
      );

      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway();
      final inventoryGateway = FakeInventoryGateway();
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            inventoryGatewayProvider.overrideWithValue(inventoryGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_inventory_button')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_offline_banner')),
          matching: find.text('Modo sin conexión · Mostrando datos guardados'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('inventory_pending_sync_banner')),
        findsNothing,
      );
      expect(find.byKey(const Key('inventory_item_inv-1')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_total')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('new_inventory_item_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('inventory_name_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Detergente',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_brand_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_brand_field')),
        'Magistral',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_quantity_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_quantity_field')),
        '1',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_min_stock_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_min_stock_field')),
        '2',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_expiry_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_expiry_field')),
        '2026-12-26',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_location_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_location_field')),
        'Cocina',
      );

      await tester.ensureVisible(
        find.byKey(const Key('inventory_unit_dropdown')),
      );
      await tester.tap(find.byKey(const Key('inventory_unit_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('litros').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('inventory_category_dropdown')),
      );
      await tester.tap(find.byKey(const Key('inventory_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Limpieza').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(inventoryGateway.createItemCalls, 0);
      expect(inventoryGateway.createCategoryCalls, 0);

      expect(find.text('Detergente'), findsOneWidget);
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Detergente'),
            matching: find.byType(Card),
          ),
          matching: find.text('Por vencer'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_total')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_low')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_expiring')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_pending_sync_banner')),
          matching: find.text('1 cambio pendiente de sincronizar'),
        ),
        findsOneWidget,
      );

      final cachedItems = await db.getInventoryItemsForHousehold('hh-1');
      expect(cachedItems, hasLength(2));
      final detergenteRow = cachedItems.firstWhere(
        (item) => item.name == 'Detergente',
      );
      expect(detergenteRow.id, startsWith('local-inv-'));
      expect(detergenteRow.brand, 'Magistral');
      expect(detergenteRow.unit, 'litros');
      expect(detergenteRow.location, 'Cocina');
      expect(detergenteRow.categoryName, 'Limpieza');
      expect(detergenteRow.categoryId, isNull);
      expect(detergenteRow.expirationDate, '2026-12-26');

      final pendingOps = await db.getPendingSyncOperations(
        'hh-1',
        entityType: 'inventory_item',
      );
      expect(pendingOps, hasLength(1));
      expect(pendingOps.single.operation, 'CREATE');
      expect(pendingOps.single.entityId, detergenteRow.id);
      final payload =
          jsonDecode(pendingOps.single.payload) as Map<String, dynamic>;
      expect(payload['name'], 'Detergente');
      expect(payload['category_name'], 'Limpieza');
      expect(payload['current_quantity'], 1);
      expect(payload['minimum_threshold'], 2);
      expect(payload['unit'], 'litros');
      expect(payload['brand'], 'Magistral');
      expect(payload['location'], 'Cocina');
      expect(payload['expiration_date'], '2026-12-26');
    },
  );

  testWidgets(
    'syncs queued offline inventory items automatically on reconnect without duplicating records',
    (tester) async {
      final db = AppDatabase.inMemory();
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
      await db.replaceInventoryDataForHousehold(
        householdId: 'hh-1',
        categories: [
          CachedInventoryCategoriesCompanion.insert(
            id: 'cat-1',
            householdId: 'hh-1',
            name: 'Despensa',
          ),
        ],
        items: [
          CachedInventoryItemsCompanion.insert(
            id: 'inv-1',
            householdId: 'hh-1',
            categoryId: const Value('cat-1'),
            categoryName: const Value('Despensa'),
            name: 'Fideos',
            currentQuantity: 3,
            unit: 'paquetes',
            minimumThreshold: 1,
          ),
        ],
      );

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
      final inventoryGateway = FakeInventoryGateway(
        categoriesByHousehold: const {
          'hh-1': [
            InventoryCategoryModel(
              id: 'cat-1',
              householdId: 'hh-1',
              name: 'Despensa',
            ),
          ],
        },
        itemsByHousehold: const {
          'hh-1': [
            InventoryItemModel(
              id: 'inv-1',
              householdId: 'hh-1',
              categoryId: 'cat-1',
              categoryName: 'Despensa',
              name: 'Fideos',
              currentQuantity: 3,
              unit: 'paquetes',
              minimumThreshold: 1,
            ),
          ],
        },
      );
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            inventoryGatewayProvider.overrideWithValue(inventoryGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_inventory_button')));
      await tester.pumpAndSettle();

      // Offline item 1: Detergente in 'Limpieza'
      await tester.tap(find.byKey(const Key('new_inventory_item_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('inventory_name_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Detergente',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_brand_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_brand_field')),
        'Magistral',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_quantity_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_quantity_field')),
        '1',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_min_stock_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_min_stock_field')),
        '2',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_expiry_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_expiry_field')),
        '2026-12-26',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_location_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_location_field')),
        'Cocina',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_unit_dropdown')),
      );
      await tester.tap(find.byKey(const Key('inventory_unit_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('litros').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('inventory_category_dropdown')),
      );
      await tester.tap(find.byKey(const Key('inventory_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Limpieza').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      // Offline item 2: Esponja in the same new category 'Limpieza'
      await tester.tap(find.byKey(const Key('new_inventory_item_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('inventory_name_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Esponja',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_quantity_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_quantity_field')),
        '4',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_min_stock_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_min_stock_field')),
        '1',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_location_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_location_field')),
        'Cocina',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_category_dropdown')),
      );
      await tester.tap(find.byKey(const Key('inventory_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Limpieza').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(inventoryGateway.createItemCalls, 0);
      expect(inventoryGateway.createCategoryCalls, 0);
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_pending_sync_banner')),
          matching: find.text('2 cambios pendientes de sincronizar'),
        ),
        findsOneWidget,
      );
      expect(
        await db.getPendingSyncOperations('hh-1', entityType: 'inventory_item'),
        hasLength(2),
      );

      // Reconnect triggers automatic FIFO sync without duplicate category/items
      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(inventoryGateway.createCategoryCalls, 1);
      expect(inventoryGateway.createItemCalls, 2);
      expect(find.byKey(const Key('inventory_offline_banner')), findsNothing);
      expect(
        find.byKey(const Key('inventory_pending_sync_banner')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_srv-inv-1')),
          matching: find.text('Detergente'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_srv-inv-2')),
          matching: find.text('Esponja'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_stat_total')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
      expect(
        await db.getPendingSyncOperations('hh-1', entityType: 'inventory_item'),
        isEmpty,
      );

      final syncedItems = await db.getInventoryItemsForHousehold('hh-1');
      expect(syncedItems, hasLength(3));
      expect(syncedItems.any((i) => i.id.startsWith('local-inv-')), isFalse);
      final detergente = syncedItems.firstWhere((i) => i.name == 'Detergente');
      final esponja = syncedItems.firstWhere((i) => i.name == 'Esponja');
      expect(detergente.categoryId, 'srv-cat-1');
      expect(detergente.categoryName, 'Limpieza');
      expect(esponja.categoryId, 'srv-cat-1');
      expect(esponja.categoryName, 'Limpieza');

      final syncedCategories = await db.getInventoryCategoriesForHousehold(
        'hh-1',
      );
      expect(
        syncedCategories.map((c) => c.name).toList(),
        ['Despensa', 'Limpieza'],
      );

      // Idempotency check on repeated online signal and manual refresh
      connectivity.setOnline(true);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inventory_refresh_button')));
      await tester.pumpAndSettle();

      expect(inventoryGateway.createItemCalls, 2);
      expect(inventoryGateway.createCategoryCalls, 1);
      expect(await db.getInventoryItemsForHousehold('hh-1'), hasLength(3));
    },
  );
}
