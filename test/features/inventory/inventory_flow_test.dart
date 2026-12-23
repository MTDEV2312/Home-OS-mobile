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
import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';
import '../../helpers/navigation_helpers.dart';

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
  int updateItemCalls = 0;
  int deleteItemCalls = 0;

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

  @override
  Future<InventoryItemModel> updateInventoryItem({
    required String householdId,
    required String itemId,
    required CreateInventoryItemInput input,
  }) async {
    updateItemCalls++;
    final items = _itemsByHousehold.putIfAbsent(householdId, () => []);
    final index = items.indexWhere((i) => i.id == itemId);
    final existing = items[index];
    final updated = InventoryItemModel(
      id: existing.id,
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
      lastRestockedAt: input.lastRestockedAt ?? existing.lastRestockedAt,
      createdAt: existing.createdAt,
    );
    items[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteInventoryItem({
    required String householdId,
    required String itemId,
  }) async {
    deleteItemCalls++;
    _itemsByHousehold[householdId]?.removeWhere((i) => i.id == itemId);
  }

  void removeItemExternally(String householdId, String itemId) {
    _itemsByHousehold[householdId]?.removeWhere((item) => item.id == itemId);
  }

  void addItemExternally(InventoryItemModel item) {
    _itemsByHousehold.putIfAbsent(item.householdId, () => []).add(item);
  }
}

class FakeShoppingGateway extends EmptyShoppingGateway {
  FakeShoppingGateway({
    Map<String, List<ShoppingListModel>> listsByHousehold = const {},
    Map<String, List<ShoppingItemModel>> itemsByHousehold = const {},
  }) : _listsByHousehold = {
         for (final e in listsByHousehold.entries) e.key: List.of(e.value),
       },
       _itemsByHousehold = {
         for (final e in itemsByHousehold.entries) e.key: List.of(e.value),
       };

  final Map<String, List<ShoppingListModel>> _listsByHousehold;
  final Map<String, List<ShoppingItemModel>> _itemsByHousehold;
  int createListCalls = 0;
  int addItemCalls = 0;

  @override
  Future<ShoppingData> getShoppingData(String householdId) async {
    return ShoppingData(
      lists: List<ShoppingListModel>.of(
        _listsByHousehold[householdId] ?? const [],
      ),
      items: List<ShoppingItemModel>.of(
        _itemsByHousehold[householdId] ?? const [],
      ),
    );
  }

  @override
  Future<ShoppingListModel> createShoppingList({
    required String householdId,
    required String name,
  }) async {
    createListCalls++;
    final created = ShoppingListModel(
      id: 'srv-list-$createListCalls',
      householdId: householdId,
      name: name,
    );
    _listsByHousehold.putIfAbsent(householdId, () => []).insert(0, created);
    return created;
  }

  @override
  Future<ShoppingItemModel> addShoppingItem({
    required String householdId,
    required String listId,
    required String addedBy,
    required CreateShoppingItemInput input,
  }) async {
    addItemCalls++;
    final created = ShoppingItemModel(
      id: 'srv-shop-item-$addItemCalls',
      listId: listId,
      householdId: householdId,
      addedBy: addedBy,
      itemName: input.itemName,
      quantity: input.quantity,
      category: input.category,
    );
    _itemsByHousehold.putIfAbsent(householdId, () => []).add(created);
    return created;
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

      await openSecondaryModule(tester, 'open_inventory_button');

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
      await tester.scrollUntilVisible(
        find.byKey(const Key('inventory_item_inv-3')),
        150,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_inv-3')),
          matching: find.text('Por vencer'),
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('inventory_item_inv-4')),
        150,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_inv-4')),
          matching: find.text('Agotado'),
        ),
        findsOneWidget,
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, 400));
      await tester.pumpAndSettle();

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

      await openSecondaryModule(tester, 'open_inventory_button');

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

      await openSecondaryModule(tester, 'open_inventory_button');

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

      // Validation 3: manual typing in expiration date is blocked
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
      await tester.pumpAndSettle();

      expect(find.text('2026-02-30'), findsNothing);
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
      await _pickInventoryExpiryDate(tester, '25');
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

      await openSecondaryModule(tester, 'open_inventory_button');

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
      await _pickInventoryExpiryDate(tester, '26');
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

      await openSecondaryModule(tester, 'open_inventory_button');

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
      await _pickInventoryExpiryDate(tester, '26');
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

  testWidgets(
    'edits and deletes inventory items online with confirmation updating restock timestamp, stats, and cache',
    (tester) async {
      final now = DateTime(2026, 12, 20, 15, 30);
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
        itemsByHousehold: {
          'hh-1': [
            InventoryItemModel(
              id: 'inv-1',
              householdId: 'hh-1',
              categoryId: 'cat-1',
              categoryName: 'Despensa',
              name: 'Aceite',
              brand: 'Cocinero',
              currentQuantity: 1,
              unit: 'litros',
              minimumThreshold: 2,
              location: 'Alacena',
              lastRestockedAt: DateTime(2026, 12, 1),
            ),
            const InventoryItemModel(
              id: 'inv-2',
              householdId: 'hh-1',
              categoryId: 'cat-1',
              categoryName: 'Despensa',
              name: 'Yogur',
              currentQuantity: 2,
              unit: 'unidades',
              minimumThreshold: 1,
              expirationDate: '2026-12-23',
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
            clockProvider.overrideWithValue(() => now),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_inventory_button');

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

      // Edit inv-1: increase quantity 1 -> 5, rename, change category to 'Otros'
      await tester.tap(find.byKey(const Key('inventory_edit_inv-1')));
      await tester.pumpAndSettle();

      expect(find.text('Editar producto'), findsOneWidget);
      final nameField = tester.widget<TextField>(
        find.byKey(const Key('inventory_name_field')),
      );
      expect(nameField.controller?.text, 'Aceite');

      await tester.ensureVisible(
        find.byKey(const Key('inventory_name_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Aceite de oliva',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_quantity_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_quantity_field')),
        '5',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_category_dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inventory_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otros').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(inventoryGateway.updateItemCalls, 1);
      expect(inventoryGateway.createCategoryCalls, 1);
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_inv-1')),
          matching: find.text('Aceite de oliva'),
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
          of: find.byKey(const Key('inventory_stat_total')),
          matching: find.text('2'),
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
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      var cachedItems = await db.getInventoryItemsForHousehold('hh-1');
      var aceite = cachedItems.firstWhere((i) => i.id == 'inv-1');
      expect(aceite.name, 'Aceite de oliva');
      expect(aceite.currentQuantity, 5);
      expect(aceite.categoryName, 'Otros');
      expect(aceite.categoryId, 'srv-cat-1');
      expect(aceite.lastRestockedAt, now);

      // Edit inv-1 decreasing quantity (5 -> 4): must NOT overwrite lastRestockedAt
      await tester.tap(find.byKey(const Key('inventory_edit_inv-1')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('inventory_quantity_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_quantity_field')),
        '4',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(inventoryGateway.updateItemCalls, 2);
      cachedItems = await db.getInventoryItemsForHousehold('hh-1');
      aceite = cachedItems.firstWhere((i) => i.id == 'inv-1');
      expect(aceite.currentQuantity, 4);
      expect(aceite.lastRestockedAt, now);

      // Delete inv-2: cancel first, then confirm
      await tester.tap(find.byKey(const Key('inventory_delete_inv-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('cancel_delete_inventory_button')),
      );
      await tester.pumpAndSettle();

      expect(inventoryGateway.deleteItemCalls, 0);
      expect(find.byKey(const Key('inventory_item_inv-2')), findsOneWidget);

      await tester.tap(find.byKey(const Key('inventory_delete_inv-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('confirm_delete_inventory_button')),
      );
      await tester.pumpAndSettle();

      expect(inventoryGateway.deleteItemCalls, 1);
      expect(find.byKey(const Key('inventory_item_inv-2')), findsNothing);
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

      cachedItems = await db.getInventoryItemsForHousehold('hh-1');
      expect(cachedItems.map((i) => i.id), ['inv-1']);
    },
  );

  testWidgets(
    'sends an inventory item to the first active shopping list or creates Lista General online and offline',
    (tester) async {
      // Part 1: Online with archived + active shopping list
      final db1 = AppDatabase.inMemory();
      final auth1 = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final households1 = FakeHouseholdGateway(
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
      final inventory1 = FakeInventoryGateway(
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
      final shopping1 = FakeShoppingGateway(
        listsByHousehold: const {
          'hh-1': [
            ShoppingListModel(
              id: 'list-archived',
              householdId: 'hh-1',
              name: 'Vieja',
              isArchived: true,
            ),
            ShoppingListModel(
              id: 'list-active',
              householdId: 'hh-1',
              name: 'Super semanal',
            ),
          ],
        },
      );
      final connectivity1 = FakeConnectivityMonitor(online: true);

      addTearDown(db1.close);
      addTearDown(auth1.dispose);
      addTearDown(connectivity1.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('online-active'),
          overrides: [
            authGatewayProvider.overrideWithValue(auth1),
            householdGatewayProvider.overrideWithValue(households1),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db1),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            inventoryGatewayProvider.overrideWithValue(inventory1),
            shoppingGatewayProvider.overrideWithValue(shopping1),
            connectivityMonitorProvider.overrideWithValue(connectivity1),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_inventory_button');

      await tester.tap(find.byKey(const Key('inventory_send_shopping_inv-1')));
      await tester.pumpAndSettle();

      expect(shopping1.createListCalls, 0);
      expect(shopping1.addItemCalls, 1);
      expect(
        find.text('"Arroz" agregado a "Super semanal".'),
        findsOneWidget,
      );

      final cachedItems1 = await db1.getShoppingItemsForHousehold('hh-1');
      expect(cachedItems1, hasLength(1));
      expect(cachedItems1.single.listId, 'list-active');
      expect(cachedItems1.single.itemName, 'Arroz');
      expect(cachedItems1.single.quantity, '4 kg');
      expect(cachedItems1.single.category, 'Despensa');

      // Part 2: Online with NO active shopping lists (only archived)
      final db2 = AppDatabase.inMemory();
      final auth2 = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final inventory2 = FakeInventoryGateway(
        itemsByHousehold: const {
          'hh-1': [
            InventoryItemModel(
              id: 'inv-1',
              householdId: 'hh-1',
              categoryId: 'cat-1',
              categoryName: 'Despensa',
              name: 'Arroz',
              currentQuantity: 1.5,
              unit: 'kg',
              minimumThreshold: 1,
            ),
          ],
        },
      );
      final shopping2 = FakeShoppingGateway(
        listsByHousehold: const {
          'hh-1': [
            ShoppingListModel(
              id: 'list-old',
              householdId: 'hh-1',
              name: 'Vieja',
              isArchived: true,
            ),
          ],
        },
      );
      final connectivity2 = FakeConnectivityMonitor(online: true);

      addTearDown(db2.close);
      addTearDown(auth2.dispose);
      addTearDown(connectivity2.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('online-empty'),
          overrides: [
            authGatewayProvider.overrideWithValue(auth2),
            householdGatewayProvider.overrideWithValue(households1),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db2),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            inventoryGatewayProvider.overrideWithValue(inventory2),
            shoppingGatewayProvider.overrideWithValue(shopping2),
            connectivityMonitorProvider.overrideWithValue(connectivity2),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_inventory_button');

      await tester.tap(find.byKey(const Key('inventory_send_shopping_inv-1')));
      await tester.pumpAndSettle();

      expect(shopping2.createListCalls, 1);
      expect(shopping2.addItemCalls, 1);
      expect(
        find.text('"Arroz" agregado a "Lista General".'),
        findsOneWidget,
      );

      final cachedLists2 = await db2.getShoppingListsForHousehold('hh-1');
      expect(cachedLists2.any((l) => l.id == 'srv-list-1'), isTrue);
      expect(
        cachedLists2.firstWhere((l) => l.id == 'srv-list-1').name,
        'Lista General',
      );
      final cachedItems2 = await db2.getShoppingItemsForHousehold('hh-1');
      expect(cachedItems2, hasLength(1));
      expect(cachedItems2.single.listId, 'srv-list-1');
      expect(cachedItems2.single.itemName, 'Arroz');
      expect(cachedItems2.single.quantity, '1.5 kg');
      expect(cachedItems2.single.category, 'Despensa');

      // Part 3: Offline with NO cached shopping lists + reconnect sync
      final db3 = AppDatabase.inMemory();
      await db3.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);
      await db3.replaceInventoryDataForHousehold(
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
            name: 'Aceite',
            currentQuantity: 1,
            unit: 'litros',
            minimumThreshold: 2,
          ),
        ],
      );
      final auth3 = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final inventory3 = FakeInventoryGateway();
      final shopping3 = FakeShoppingGateway();
      final connectivity3 = FakeConnectivityMonitor(online: false);

      addTearDown(db3.close);
      addTearDown(auth3.dispose);
      addTearDown(connectivity3.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('offline-empty'),
          overrides: [
            authGatewayProvider.overrideWithValue(auth3),
            householdGatewayProvider.overrideWithValue(households1),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db3),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            inventoryGatewayProvider.overrideWithValue(inventory3),
            shoppingGatewayProvider.overrideWithValue(shopping3),
            connectivityMonitorProvider.overrideWithValue(connectivity3),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_inventory_button');

      await tester.tap(find.byKey(const Key('inventory_send_shopping_inv-1')));
      await tester.pumpAndSettle();

      expect(shopping3.createListCalls, 0);
      expect(shopping3.addItemCalls, 0);
      expect(
        find.text('"Aceite" agregado a "Lista General".'),
        findsOneWidget,
      );

      final localLists = await db3.getShoppingListsForHousehold('hh-1');
      expect(localLists, hasLength(1));
      expect(localLists.single.id, startsWith('local-list-'));
      expect(localLists.single.name, 'Lista General');

      final localItems = await db3.getShoppingItemsForHousehold('hh-1');
      expect(localItems, hasLength(1));
      expect(localItems.single.listId, localLists.single.id);
      expect(localItems.single.itemName, 'Aceite');
      expect(localItems.single.quantity, '1 litros');
      expect(localItems.single.category, 'Despensa');

      final pendingShoppingOps = await db3.getPendingSyncOperations(
        'hh-1',
        entityTypes: ['shopping_list', 'shopping_list_item'],
      );
      expect(pendingShoppingOps, hasLength(2));
      expect(
        pendingShoppingOps.map((o) => '${o.entityType}:${o.operation}').toList(),
        ['shopping_list:CREATE', 'shopping_list_item:CREATE'],
      );

      connectivity3.setOnline(true);
      await tester.pumpAndSettle();

      expect(shopping3.createListCalls, 1);
      expect(shopping3.addItemCalls, 1);
      expect(
        await db3.getPendingSyncOperations(
          'hh-1',
          entityTypes: ['shopping_list', 'shopping_list_item'],
        ),
        isEmpty,
      );
    },
  );

  testWidgets(
    'edits and deletes inventory items offline, persists locally, and cancels queued ops for unsynced local items',
    (tester) async {
      final now = DateTime(2026, 12, 20, 16, 0);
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
            name: 'Aceite',
            currentQuantity: 1,
            unit: 'litros',
            minimumThreshold: 2,
            lastRestockedAt: Value(DateTime(2026, 12, 1)),
          ),
          CachedInventoryItemsCompanion.insert(
            id: 'inv-2',
            householdId: 'hh-1',
            categoryId: const Value('cat-1'),
            categoryName: const Value('Despensa'),
            name: 'Yogur',
            currentQuantity: 2,
            unit: 'unidades',
            minimumThreshold: 1,
            expirationDate: const Value('2026-12-23'),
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
            clockProvider.overrideWithValue(() => now),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_inventory_button');

      // 1. Edit synced item inv-1 offline (qty 1 -> 4, rename, category 'Otros')
      await tester.tap(find.byKey(const Key('inventory_edit_inv-1')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('inventory_name_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Aceite girasol',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_quantity_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_quantity_field')),
        '4',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_category_dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inventory_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otros').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(inventoryGateway.updateItemCalls, 0);
      expect(inventoryGateway.createCategoryCalls, 0);
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_inv-1')),
          matching: find.text('Aceite girasol'),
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
          of: find.byKey(const Key('inventory_pending_sync_banner')),
          matching: find.text('1 cambio pendiente de sincronizar'),
        ),
        findsOneWidget,
      );

      var cachedItems = await db.getInventoryItemsForHousehold('hh-1');
      final aceite = cachedItems.firstWhere((i) => i.id == 'inv-1');
      expect(aceite.name, 'Aceite girasol');
      expect(aceite.currentQuantity, 4);
      expect(aceite.categoryName, 'Otros');
      expect(aceite.categoryId, isNull);
      expect(aceite.lastRestockedAt, now);

      // 2. Create local item 'Sal' offline, edit it offline, then delete it offline
      await tester.tap(find.byKey(const Key('new_inventory_item_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('inventory_name_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Sal',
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
        '1',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_pending_sync_banner')),
          matching: find.text('2 cambios pendientes de sincronizar'),
        ),
        findsOneWidget,
      );

      cachedItems = await db.getInventoryItemsForHousehold('hh-1');
      final salRow = cachedItems.firstWhere((i) => i.name == 'Sal');
      expect(salRow.id, startsWith('local-inv-'));
      final localId = salRow.id;

      await tester.ensureVisible(find.byKey(Key('inventory_edit_$localId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('inventory_edit_$localId')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('inventory_quantity_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_quantity_field')),
        '3',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_pending_sync_banner')),
          matching: find.text('3 cambios pendientes de sincronizar'),
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(find.byKey(Key('inventory_delete_$localId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('inventory_delete_$localId')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('confirm_delete_inventory_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(Key('inventory_item_$localId')), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_pending_sync_banner')),
          matching: find.text('1 cambio pendiente de sincronizar'),
        ),
        findsOneWidget,
      );
      final opsAfterLocalDelete = await db.getPendingSyncOperations(
        'hh-1',
        entityType: 'inventory_item',
      );
      expect(opsAfterLocalDelete.any((o) => o.entityId == localId), isFalse);

      // 3. Delete synced item inv-2 offline
      await tester.ensureVisible(
        find.byKey(const Key('inventory_delete_inv-2')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inventory_delete_inv-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('confirm_delete_inventory_button')),
      );
      await tester.pumpAndSettle();

      expect(inventoryGateway.deleteItemCalls, 0);
      expect(find.byKey(const Key('inventory_item_inv-2')), findsNothing);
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
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_pending_sync_banner')),
          matching: find.text('2 cambios pendientes de sincronizar'),
        ),
        findsOneWidget,
      );

      cachedItems = await db.getInventoryItemsForHousehold('hh-1');
      expect(cachedItems.map((i) => i.id), ['inv-1']);

      final pendingOps = await db.getPendingSyncOperations(
        'hh-1',
        entityType: 'inventory_item',
      );
      expect(pendingOps, hasLength(2));
      expect(pendingOps[0].entityId, 'inv-1');
      expect(pendingOps[0].operation, 'UPDATE');
      final updatePayload =
          jsonDecode(pendingOps[0].payload) as Map<String, dynamic>;
      expect(updatePayload['name'], 'Aceite girasol');
      expect(updatePayload['current_quantity'], 4);
      expect(updatePayload['category_name'], 'Otros');
      expect(updatePayload['last_restocked_at'], now.toIso8601String());

      expect(pendingOps[1].entityId, 'inv-2');
      expect(pendingOps[1].operation, 'DELETE');
    },
  );

  testWidgets(
    'syncs queued offline inventory edits and deletions automatically on reconnect without duplicating or resurrecting records',
    (tester) async {
      final now = DateTime(2026, 12, 20, 17, 0);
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
            name: 'Aceite',
            currentQuantity: 1,
            unit: 'litros',
            minimumThreshold: 2,
          ),
          CachedInventoryItemsCompanion.insert(
            id: 'inv-2',
            householdId: 'hh-1',
            categoryId: const Value('cat-1'),
            categoryName: const Value('Despensa'),
            name: 'Yogur',
            currentQuantity: 2,
            unit: 'unidades',
            minimumThreshold: 1,
            expirationDate: const Value('2026-12-23'),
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
              name: 'Aceite',
              currentQuantity: 1,
              unit: 'litros',
              minimumThreshold: 2,
            ),
            InventoryItemModel(
              id: 'inv-2',
              householdId: 'hh-1',
              categoryId: 'cat-1',
              categoryName: 'Despensa',
              name: 'Yogur',
              currentQuantity: 2,
              unit: 'unidades',
              minimumThreshold: 1,
              expirationDate: '2026-12-23',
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
            clockProvider.overrideWithValue(() => now),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_inventory_button');

      // 1. Edit inv-1 offline -> 'Aceite de oliva', qty 5, category 'Otros'
      await tester.tap(find.byKey(const Key('inventory_edit_inv-1')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('inventory_name_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Aceite de oliva',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_quantity_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_quantity_field')),
        '5',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_category_dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inventory_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otros').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      // 2. Delete inv-2 offline
      await tester.ensureVisible(
        find.byKey(const Key('inventory_delete_inv-2')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inventory_delete_inv-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('confirm_delete_inventory_button')),
      );
      await tester.pumpAndSettle();

      // 3. Create local 'Sal', then edit offline to qty 3 and category 'Otros'
      await tester.tap(find.byKey(const Key('new_inventory_item_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('inventory_name_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Sal',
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
        '1',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      var cachedItems = await db.getInventoryItemsForHousehold('hh-1');
      final salLocalId = cachedItems.firstWhere((i) => i.name == 'Sal').id;

      await tester.ensureVisible(find.byKey(Key('inventory_edit_$salLocalId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('inventory_edit_$salLocalId')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('inventory_quantity_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_quantity_field')),
        '3',
      );
      await tester.ensureVisible(
        find.byKey(const Key('inventory_category_dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inventory_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otros').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      // 4. Create local 'Fantasma', then delete offline (cancels queued CREATE)
      await tester.tap(find.byKey(const Key('new_inventory_item_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('inventory_name_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Fantasma',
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
        '1',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_inventory_item_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      cachedItems = await db.getInventoryItemsForHousehold('hh-1');
      final fantasmaLocalId =
          cachedItems.firstWhere((i) => i.name == 'Fantasma').id;

      await tester.ensureVisible(
        find.byKey(Key('inventory_delete_$fantasmaLocalId')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('inventory_delete_$fantasmaLocalId')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('confirm_delete_inventory_button')),
      );
      await tester.pumpAndSettle();

      expect(inventoryGateway.createCategoryCalls, 0);
      expect(inventoryGateway.createItemCalls, 0);
      expect(inventoryGateway.updateItemCalls, 0);
      expect(inventoryGateway.deleteItemCalls, 0);
      expect(
        await db.getPendingSyncOperations('hh-1', entityType: 'inventory_item'),
        hasLength(4),
      );

      // Reconnect triggers automatic FIFO sync
      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(inventoryGateway.createCategoryCalls, 1);
      expect(inventoryGateway.createItemCalls, 1);
      expect(inventoryGateway.updateItemCalls, 2);
      expect(inventoryGateway.deleteItemCalls, 1);

      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('inventory_offline_banner')), findsNothing);
      expect(
        find.byKey(const Key('inventory_pending_sync_banner')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory_item_inv-1')),
          matching: find.text('Aceite de oliva'),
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
          of: find.byKey(const Key('inventory_item_srv-inv-1')),
          matching: find.text('Sal'),
        ),
        findsOneWidget,
      );
      expect(find.text('Yogur'), findsNothing);
      expect(find.text('Fantasma'), findsNothing);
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

      expect(
        await db.getPendingSyncOperations('hh-1', entityType: 'inventory_item'),
        isEmpty,
      );

      cachedItems = await db.getInventoryItemsForHousehold('hh-1');
      expect(cachedItems, hasLength(2));
      expect(cachedItems.any((i) => i.id.startsWith('local-inv-')), isFalse);
      final syncedAceite = cachedItems.firstWhere((i) => i.id == 'inv-1');
      expect(syncedAceite.name, 'Aceite de oliva');
      expect(syncedAceite.currentQuantity, 5);
      expect(syncedAceite.categoryId, 'srv-cat-1');
      expect(syncedAceite.categoryName, 'Otros');
      expect(syncedAceite.lastRestockedAt, now);

      final syncedSal = cachedItems.firstWhere((i) => i.id == 'srv-inv-1');
      expect(syncedSal.name, 'Sal');
      expect(syncedSal.currentQuantity, 3);
      expect(syncedSal.categoryId, 'srv-cat-1');
      expect(syncedSal.categoryName, 'Otros');

      // Idempotency check
      connectivity.setOnline(true);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inventory_refresh_button')));
      await tester.pumpAndSettle();

      expect(inventoryGateway.createCategoryCalls, 1);
      expect(inventoryGateway.createItemCalls, 1);
      expect(inventoryGateway.updateItemCalls, 2);
      expect(inventoryGateway.deleteItemCalls, 1);
      expect(find.text('Yogur'), findsNothing);
      expect(find.text('Fantasma'), findsNothing);
      expect(await db.getInventoryItemsForHousehold('hh-1'), hasLength(2));
    },
  );

  testWidgets(
    'creates inventory item with expiration date chosen from Spanish calendar online and offline without allowing manual typing',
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
      final inventoryGateway = FakeInventoryGateway();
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

      await openSecondaryModule(tester, 'open_inventory_button');

      // Online creation
      await tester.tap(find.byKey(const Key('new_inventory_item_button')));
      await tester.pumpAndSettle();

      final expiryField = find.byKey(const Key('inventory_expiry_field'));
      await tester.ensureVisible(expiryField);
      await tester.pumpAndSettle();
      await tester.enterText(expiryField, '2026-02-30');
      await tester.pumpAndSettle();
      expect(find.text('2026-02-30'), findsNothing);

      await tester.tap(expiryField);
      await tester.pumpAndSettle();

      final calendarDialog = find.byType(DatePickerDialog);
      expect(calendarDialog, findsOneWidget);
      expect(
        find.descendant(
          of: calendarDialog,
          matching: find.textContaining(
            RegExp('diciembre', caseSensitive: false),
          ),
        ),
        findsWidgets,
      );
      expect(
        find.descendant(of: calendarDialog, matching: find.text('ACEPTAR')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: calendarDialog, matching: find.text('Cancelar')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: calendarDialog, matching: find.byIcon(Icons.edit)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: calendarDialog,
          matching: find.byIcon(Icons.edit_outlined),
        ),
        findsNothing,
      );

      await tester.tap(
        find.descendant(of: calendarDialog, matching: find.text('25')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: calendarDialog, matching: find.text('ACEPTAR')),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: expiryField, matching: find.text('2026-12-25')),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('inventory_name_field')),
      );
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Leche',
      );
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(inventoryGateway.createItemCalls, 1);
      final remoteOnline = (await inventoryGateway.getInventoryData('hh-1'))
          .items
          .firstWhere((i) => i.name == 'Leche');
      expect(remoteOnline.expirationDate, '2026-12-25');
      final cachedOnline = (await db.getInventoryItemsForHousehold('hh-1'))
          .firstWhere((i) => i.name == 'Leche');
      expect(cachedOnline.expirationDate, '2026-12-25');

      // Offline creation and reconnect sync
      connectivity.setOnline(false);
      await tester.tap(find.byKey(const Key('new_inventory_item_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('inventory_name_field')),
        'Yogur',
      );
      await _pickInventoryExpiryDate(tester, '28');
      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(inventoryGateway.createItemCalls, 1);
      final cachedOffline = (await db.getInventoryItemsForHousehold('hh-1'))
          .firstWhere((i) => i.name == 'Yogur');
      expect(cachedOffline.expirationDate, '2026-12-28');

      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      final remoteOffline = (await inventoryGateway.getInventoryData('hh-1'))
          .items
          .firstWhere((i) => i.name == 'Yogur');
      expect(remoteOffline.expirationDate, '2026-12-28');
    },
  );

  testWidgets(
    'edits inventory item expiration date from calendar preselected on existing date and clears it to save without expiration date',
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
        itemsByHousehold: const {
          'hh-1': [
            InventoryItemModel(
              id: 'inv-1',
              householdId: 'hh-1',
              name: 'Harina',
              currentQuantity: 2,
              unit: 'kg',
              minimumThreshold: 1,
              expirationDate: '2026-09-10',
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

      await openSecondaryModule(tester, 'open_inventory_button');

      final editButton = find.byKey(const Key('inventory_edit_inv-1'));
      await tester.ensureVisible(editButton);
      await tester.pumpAndSettle();
      await tester.tap(editButton);
      await tester.pumpAndSettle();

      final expiryField = find.byKey(const Key('inventory_expiry_field'));
      await tester.ensureVisible(expiryField);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: expiryField, matching: find.text('2026-09-10')),
        findsOneWidget,
      );

      await tester.tap(expiryField);
      await tester.pumpAndSettle();

      final calendarDialog = find.byType(DatePickerDialog);
      expect(calendarDialog, findsOneWidget);
      expect(
        find.descendant(
          of: calendarDialog,
          matching: find.textContaining(
            RegExp('septiembre', caseSensitive: false),
          ),
        ),
        findsWidgets,
      );

      await tester.tap(
        find.descendant(of: calendarDialog, matching: find.text('18')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: calendarDialog, matching: find.text('ACEPTAR')),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: expiryField, matching: find.text('2026-09-18')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(inventoryGateway.updateItemCalls, 1);
      final remoteUpdated = (await inventoryGateway.getInventoryData('hh-1'))
          .items
          .firstWhere((i) => i.id == 'inv-1');
      expect(remoteUpdated.expirationDate, '2026-09-18');
      final cachedUpdated = (await db.getInventoryItemsForHousehold('hh-1'))
          .firstWhere((i) => i.id == 'inv-1');
      expect(cachedUpdated.expirationDate, '2026-09-18');

      // Clear optional expiration date
      await tester.tap(find.byKey(const Key('inventory_edit_inv-1')));
      await tester.pumpAndSettle();

      final clearButton = find.byKey(const Key('inventory_expiry_clear_button'));
      await tester.ensureVisible(clearButton);
      await tester.pumpAndSettle();
      await tester.tap(clearButton);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_inventory_item_button')));
      await tester.pumpAndSettle();

      expect(inventoryGateway.updateItemCalls, 2);
      final remoteCleared = (await inventoryGateway.getInventoryData('hh-1'))
          .items
          .firstWhere((i) => i.id == 'inv-1');
      expect(remoteCleared.expirationDate, isNull);
      final cachedCleared = (await db.getInventoryItemsForHousehold('hh-1'))
          .firstWhere((i) => i.id == 'inv-1');
      expect(cachedCleared.expirationDate, isNull);
    },
  );
}

Future<void> _pickInventoryExpiryDate(WidgetTester tester, String day) async {
  final field = find.byKey(const Key('inventory_expiry_field'));
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  final calendarDialog = find.byType(DatePickerDialog);
  await tester.tap(
    find.descendant(of: calendarDialog, matching: find.text(day)),
  );
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(of: calendarDialog, matching: find.text('ACEPTAR')),
  );
  await tester.pumpAndSettle();
}
