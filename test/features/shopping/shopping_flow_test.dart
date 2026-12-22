import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';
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
  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> resendVerificationEmail({required String email}) async {}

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

class FakeShoppingGateway implements ShoppingGateway {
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
  int updateListCalls = 0;
  int deleteListCalls = 0;
  int addItemCalls = 0;
  int updateItemCalls = 0;
  int deleteItemCalls = 0;
  int toggleCalls = 0;

  @override
  Future<ShoppingData> getShoppingData(String householdId) async {
    return ShoppingData(
      lists: List.of(_listsByHousehold[householdId] ?? const []),
      items: List.of(_itemsByHousehold[householdId] ?? const []),
    );
  }

  @override
  Future<ShoppingListModel> createShoppingList({
    required String householdId,
    required String name,
  }) async {
    createListCalls++;
    final list = ShoppingListModel(
      id: 'srv-list-$createListCalls',
      householdId: householdId,
      name: name,
    );
    _listsByHousehold.putIfAbsent(householdId, () => []).insert(0, list);
    return list;
  }

  @override
  Future<ShoppingListModel> updateShoppingList({
    required String householdId,
    required String listId,
    String? name,
    bool? isArchived,
  }) async {
    updateListCalls++;
    final lists = _listsByHousehold[householdId] ?? [];
    final index = lists.indexWhere((l) => l.id == listId);
    if (index == -1) {
      throw const ShoppingFailure('Lista no encontrada');
    }
    final updated = lists[index].copyWith(
      name: name ?? lists[index].name,
      isArchived: isArchived ?? lists[index].isArchived,
    );
    lists[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteShoppingList({
    required String householdId,
    required String listId,
  }) async {
    deleteListCalls++;
    _itemsByHousehold[householdId]?.removeWhere((i) => i.listId == listId);
    _listsByHousehold[householdId]?.removeWhere((l) => l.id == listId);
  }

  @override
  Future<ShoppingItemModel> addShoppingItem({
    required String householdId,
    required String listId,
    required String addedBy,
    required CreateShoppingItemInput input,
  }) async {
    addItemCalls++;
    final item = ShoppingItemModel(
      id: 'srv-item-$addItemCalls',
      listId: listId,
      householdId: householdId,
      addedBy: addedBy,
      itemName: input.itemName,
      quantity: input.quantity,
      category: input.category,
      isPurchased: false,
    );
    _itemsByHousehold.putIfAbsent(householdId, () => []).add(item);
    return item;
  }

  @override
  Future<ShoppingItemModel> updateItemPurchased({
    required String householdId,
    required String itemId,
    required bool isPurchased,
  }) async {
    toggleCalls++;
    final list = _itemsByHousehold[householdId] ?? [];
    final index = list.indexWhere((i) => i.id == itemId);
    if (index == -1) {
      throw const ShoppingFailure('Ítem no encontrado');
    }
    final updated = list[index].copyWith(isPurchased: isPurchased);
    list[index] = updated;
    return updated;
  }

  @override
  Future<ShoppingItemModel> updateShoppingItem({
    required String householdId,
    required String itemId,
    required CreateShoppingItemInput input,
  }) async {
    updateItemCalls++;
    final list = _itemsByHousehold[householdId] ?? [];
    final index = list.indexWhere((i) => i.id == itemId);
    if (index == -1) {
      throw const ShoppingFailure('Ítem no encontrado');
    }
    final updated = list[index].copyWith(
      itemName: input.itemName,
      quantity: input.quantity,
      category: input.category,
    );
    list[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteShoppingItem({
    required String householdId,
    required String itemId,
  }) async {
    deleteItemCalls++;
    _itemsByHousehold[householdId]?.removeWhere((i) => i.id == itemId);
  }

  void removeItemExternally(String householdId, String itemId) {
    _itemsByHousehold[householdId]?.removeWhere((i) => i.id == itemId);
  }

  void addItemExternally(ShoppingItemModel item) {
    _itemsByHousehold.putIfAbsent(item.householdId, () => []).add(item);
  }
}

void main() {
  testWidgets(
    'navigates to shopping screen, displays household lists with progress, switches active list, and refreshes external changes',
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
      final shoppingGateway = FakeShoppingGateway(
        listsByHousehold: const {
          'hh-1': [
            ShoppingListModel(
              id: 'list-1',
              householdId: 'hh-1',
              name: 'Supermercado',
            ),
            ShoppingListModel(
              id: 'list-2',
              householdId: 'hh-1',
              name: 'Farmacia',
            ),
          ],
        },
        itemsByHousehold: const {
          'hh-1': [
            ShoppingItemModel(
              id: 'item-1',
              listId: 'list-1',
              householdId: 'hh-1',
              itemName: 'Leche',
              quantity: '2 litros',
              category: 'Supermercado',
              isPurchased: true,
            ),
            ShoppingItemModel(
              id: 'item-2',
              listId: 'list-1',
              householdId: 'hh-1',
              itemName: 'Pan',
              quantity: '1 unidad',
              category: 'Supermercado',
              isPurchased: false,
            ),
            ShoppingItemModel(
              id: 'item-3',
              listId: 'list-2',
              householdId: 'hh-1',
              itemName: 'Alcohol',
              quantity: '1 unidad',
              category: 'Farmacia',
              isPurchased: false,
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
            shoppingGatewayProvider.overrideWithValue(shoppingGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_shopping_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('shopping_screen')), findsOneWidget);
      expect(find.text('Supermercado (1/2)'), findsOneWidget);
      expect(find.text('Farmacia (0/1)'), findsOneWidget);
      expect(find.text('Leche'), findsOneWidget);
      expect(find.text('Pan'), findsOneWidget);
      expect(find.text('Alcohol'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('1/2 comprados'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('shopping_list_chip_list-2')));
      await tester.pumpAndSettle();

      expect(find.text('Alcohol'), findsOneWidget);
      expect(find.text('Leche'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('0/1 comprados'),
        ),
        findsOneWidget,
      );

      expect((await db.getShoppingListsForHousehold('hh-1')).length, 2);
      expect((await db.getShoppingItemsForHousehold('hh-1')).length, 3);

      shoppingGateway.removeItemExternally('hh-1', 'item-3');
      await tester.tap(find.byKey(const Key('shopping_refresh_button')));
      await tester.pumpAndSettle();

      expect(find.text('Alcohol'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('0/0 comprados'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      shoppingGateway.addItemExternally(
        const ShoppingItemModel(
          id: 'item-4',
          listId: 'list-2',
          householdId: 'hh-1',
          itemName: 'Ibuprofeno',
          quantity: '1 caja',
          category: 'Farmacia',
          isPurchased: false,
        ),
      );

      await tester.tap(find.byKey(const Key('open_shopping_button')));
      await tester.pumpAndSettle();

      expect(find.text('Ibuprofeno'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('0/1 comprados'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'creates a new shopping list online, validates required name, and selects it',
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
      final shoppingGateway = FakeShoppingGateway();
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
            shoppingGatewayProvider.overrideWithValue(shoppingGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_shopping_button')));
      await tester.pumpAndSettle();

      expect(find.text('No hay listas de compras'), findsOneWidget);

      await tester.tap(find.byKey(const Key('new_shopping_list_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_shopping_list_button')));
      await tester.pumpAndSettle();
      expect(find.text('El nombre es requerido'), findsOneWidget);
      expect(shoppingGateway.createListCalls, 0);

      await tester.enterText(
        find.byKey(const Key('shopping_list_name_field')),
        'Verdulería',
      );
      await tester.tap(find.byKey(const Key('save_shopping_list_button')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.createListCalls, 1);
      expect(find.text('Verdulería (0/0)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('Verdulería'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('0/0 comprados'),
        ),
        findsOneWidget,
      );
      expect(
        (await db.getShoppingListsForHousehold('hh-1')).single.name,
        'Verdulería',
      );

      await tester.tap(find.byKey(const Key('new_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_list_name_field')),
        'Limpieza',
      );
      await tester.tap(find.byKey(const Key('save_shopping_list_button')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.createListCalls, 2);
      expect(find.text('Limpieza (0/0)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('Limpieza'),
        ),
        findsOneWidget,
      );
      expect((await db.getShoppingListsForHousehold('hh-1')).length, 2);
    },
  );

  testWidgets(
    'adds a shopping item with quantity, unit, and category and toggles purchased status online updating progress',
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
      final shoppingGateway = FakeShoppingGateway(
        listsByHousehold: const {
          'hh-1': [
            ShoppingListModel(
              id: 'list-1',
              householdId: 'hh-1',
              name: 'Supermercado',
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
            shoppingGatewayProvider.overrideWithValue(shoppingGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_shopping_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_shopping_item_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_shopping_item_button')));
      await tester.pumpAndSettle();
      expect(find.text('El producto es requerido'), findsOneWidget);
      expect(shoppingGateway.addItemCalls, 0);

      await tester.enterText(
        find.byKey(const Key('shopping_item_name_field')),
        'Tomates',
      );
      await tester.enterText(
        find.byKey(const Key('shopping_item_qty_field')),
        '2',
      );
      await tester.tap(find.byKey(const Key('shopping_item_unit_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('kg').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('shopping_item_category_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verdulería').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_shopping_item_button')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.addItemCalls, 1);
      expect(find.text('Tomates'), findsOneWidget);
      expect(find.text('2 kg'), findsOneWidget);
      expect(find.text('Verdulería'), findsOneWidget);
      expect(find.text('Supermercado (0/1)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('0/1 comprados'),
        ),
        findsOneWidget,
      );

      final row = (await db.getShoppingItemsForHousehold('hh-1')).single;
      expect(row.itemName, 'Tomates');
      expect(row.quantity, '2 kg');
      expect(row.category, 'Verdulería');
      expect(row.isPurchased, false);

      await tester.tap(find.byKey(const Key('shopping_item_toggle_srv-item-1')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.toggleCalls, 1);
      expect(
        tester
            .widget<Checkbox>(
              find.byKey(const Key('shopping_item_toggle_srv-item-1')),
            )
            .value,
        true,
      );
      expect(find.text('Supermercado (1/1)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('1/1 comprados'),
        ),
        findsOneWidget,
      );
      expect(
        (await db.getShoppingItemsForHousehold('hh-1')).single.isPurchased,
        true,
      );

      await tester.tap(find.byKey(const Key('shopping_item_toggle_srv-item-1')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.toggleCalls, 2);
      expect(
        tester
            .widget<Checkbox>(
              find.byKey(const Key('shopping_item_toggle_srv-item-1')),
            )
            .value,
        false,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('0/1 comprados'),
        ),
        findsOneWidget,
      );
      expect(
        (await db.getShoppingItemsForHousehold('hh-1')).single.isPurchased,
        false,
      );
    },
  );

  testWidgets(
    'creates lists, adds items, and toggles purchased status offline with local persistence and pending sync indicator',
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
      await db.upsertShoppingList(
        CachedShoppingListsCompanion.insert(
          id: 'list-1',
          householdId: 'hh-1',
          name: 'Supermercado',
        ),
      );
      await db.upsertShoppingListItem(
        CachedShoppingListItemsCompanion.insert(
          id: 'item-1',
          listId: 'list-1',
          householdId: 'hh-1',
          itemName: 'Leche',
          quantity: const Value('1 litros'),
          category: const Value('Supermercado'),
          isPurchased: const Value(false),
        ),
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
      final shoppingGateway = FakeShoppingGateway();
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
            shoppingGatewayProvider.overrideWithValue(shoppingGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_shopping_button')));
      await tester.pumpAndSettle();

      expect(find.text('Supermercado (0/1)'), findsOneWidget);
      expect(find.text('Leche'), findsOneWidget);
      expect(
        find.byKey(const Key('shopping_pending_sync_banner')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('shopping_item_toggle_item-1')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.toggleCalls, 0);
      expect(
        tester
            .widget<Checkbox>(
              find.byKey(const Key('shopping_item_toggle_item-1')),
            )
            .value,
        true,
      );
      expect(find.text('Supermercado (1/1)'), findsOneWidget);
      expect(find.text('1 cambio pendiente de sincronizar'), findsOneWidget);

      await tester.tap(find.byKey(const Key('new_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_list_name_field')),
        'Farmacia',
      );
      await tester.tap(find.byKey(const Key('save_shopping_list_button')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.createListCalls, 0);
      expect(find.text('Farmacia (0/0)'), findsOneWidget);
      expect(find.text('2 cambios pendientes de sincronizar'), findsOneWidget);

      await tester.tap(find.byKey(const Key('add_shopping_item_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_item_name_field')),
        'Alcohol',
      );
      await tester.tap(find.byKey(const Key('shopping_item_category_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Farmacia').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_shopping_item_button')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.addItemCalls, 0);
      expect(find.text('Alcohol'), findsOneWidget);
      expect(find.text('Farmacia (0/1)'), findsOneWidget);
      expect(find.text('3 cambios pendientes de sincronizar'), findsOneWidget);

      final cachedLists = await db.getShoppingListsForHousehold('hh-1');
      expect(cachedLists.length, 2);
      final localList = cachedLists.firstWhere((l) => l.name == 'Farmacia');
      expect(localList.id.startsWith('local-list-'), true);

      final cachedItems = await db.getShoppingItemsForHousehold('hh-1');
      expect(cachedItems.length, 2);
      expect(
        cachedItems.firstWhere((i) => i.id == 'item-1').isPurchased,
        true,
      );
      final localItem = cachedItems.firstWhere((i) => i.itemName == 'Alcohol');
      expect(localItem.id.startsWith('local-item-'), true);
      expect(localItem.listId, localList.id);

      final pendingOps = await db.getPendingSyncOperations(
        'hh-1',
        entityTypes: ['shopping_list', 'shopping_list_item'],
      );
      expect(
        pendingOps.map((o) => (o.entityType, o.operation)).toList(),
        [
          ('shopping_list_item', 'TOGGLE_PURCHASED'),
          ('shopping_list', 'CREATE'),
          ('shopping_list_item', 'CREATE'),
        ],
      );
    },
  );

  testWidgets(
    'syncs queued offline shopping lists, child items, and purchased toggles automatically on reconnect without duplicating records',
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
      await db.upsertShoppingList(
        CachedShoppingListsCompanion.insert(
          id: 'list-1',
          householdId: 'hh-1',
          name: 'Supermercado',
        ),
      );
      await db.upsertShoppingListItem(
        CachedShoppingListItemsCompanion.insert(
          id: 'item-1',
          listId: 'list-1',
          householdId: 'hh-1',
          itemName: 'Leche',
          quantity: const Value('1 litros'),
          category: const Value('Supermercado'),
          isPurchased: const Value(false),
        ),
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
      final shoppingGateway = FakeShoppingGateway(
        listsByHousehold: const {
          'hh-1': [
            ShoppingListModel(
              id: 'list-1',
              householdId: 'hh-1',
              name: 'Supermercado',
            ),
          ],
        },
        itemsByHousehold: const {
          'hh-1': [
            ShoppingItemModel(
              id: 'item-1',
              listId: 'list-1',
              householdId: 'hh-1',
              itemName: 'Leche',
              quantity: '1 litros',
              category: 'Supermercado',
              isPurchased: false,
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
            shoppingGatewayProvider.overrideWithValue(shoppingGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_shopping_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('shopping_item_toggle_item-1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('new_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_list_name_field')),
        'Farmacia',
      );
      await tester.tap(find.byKey(const Key('save_shopping_list_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_shopping_item_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_item_name_field')),
        'Alcohol',
      );
      await tester.tap(find.byKey(const Key('shopping_item_category_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Farmacia').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_shopping_item_button')));
      await tester.pumpAndSettle();

      final localItemId = (await db.getShoppingItemsForHousehold('hh-1'))
          .firstWhere((i) => i.itemName == 'Alcohol')
          .id;
      await tester.tap(
        find.byKey(Key('shopping_item_toggle_$localItemId')),
      );
      await tester.pumpAndSettle();

      expect(shoppingGateway.createListCalls, 0);
      expect(shoppingGateway.addItemCalls, 0);
      expect(shoppingGateway.toggleCalls, 0);
      expect(find.text('4 cambios pendientes de sincronizar'), findsOneWidget);

      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(shoppingGateway.createListCalls, 1);
      expect(shoppingGateway.addItemCalls, 1);
      expect(shoppingGateway.toggleCalls, 2);
      expect(
        find.byKey(const Key('shopping_pending_sync_banner')),
        findsNothing,
      );
      expect(
        await db.getPendingSyncOperations(
          'hh-1',
          entityTypes: ['shopping_list', 'shopping_list_item'],
        ),
        isEmpty,
      );

      final remote = await shoppingGateway.getShoppingData('hh-1');
      expect(remote.lists.map((l) => l.id).toSet(), {'list-1', 'srv-list-1'});
      expect(remote.items.length, 2);
      expect(
        remote.items.firstWhere((i) => i.id == 'item-1').isPurchased,
        true,
      );
      final syncedItem = remote.items.firstWhere(
        (i) => i.itemName == 'Alcohol',
      );
      expect(syncedItem.id, 'srv-item-1');
      expect(syncedItem.listId, 'srv-list-1');
      expect(syncedItem.isPurchased, true);

      final cachedLists = await db.getShoppingListsForHousehold('hh-1');
      expect(cachedLists.map((l) => l.id).toSet(), {'list-1', 'srv-list-1'});

      final cachedItems = await db.getShoppingItemsForHousehold('hh-1');
      expect(cachedItems.map((i) => i.id).toSet(), {'item-1', 'srv-item-1'});
      expect(
        cachedItems.firstWhere((i) => i.id == 'srv-item-1').listId,
        'srv-list-1',
      );
      expect(cachedItems.every((i) => i.isPurchased), true);

      expect(find.text('Farmacia (1/1)'), findsOneWidget);
      expect(find.text('Alcohol'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('1/1 comprados'),
        ),
        findsOneWidget,
      );

      connectivity.setOnline(true);
      await tester.pumpAndSettle();
      expect(shoppingGateway.createListCalls, 1);
      expect(shoppingGateway.addItemCalls, 1);
      expect(shoppingGateway.toggleCalls, 2);
    },
  );

  testWidgets(
    'renames, archives, restores, and deletes shopping lists online with confirmation',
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
      final shoppingGateway = FakeShoppingGateway(
        listsByHousehold: const {
          'hh-1': [
            ShoppingListModel(
              id: 'list-1',
              householdId: 'hh-1',
              name: 'Super',
            ),
            ShoppingListModel(
              id: 'list-2',
              householdId: 'hh-1',
              name: 'Farmacia',
            ),
          ],
        },
        itemsByHousehold: const {
          'hh-1': [
            ShoppingItemModel(
              id: 'item-1',
              listId: 'list-1',
              householdId: 'hh-1',
              itemName: 'Leche',
              quantity: '1 litros',
              category: 'Supermercado',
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
            shoppingGatewayProvider.overrideWithValue(shoppingGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_shopping_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('rename_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_list_name_field')),
        '',
      );
      await tester.tap(find.byKey(const Key('save_shopping_list_button')));
      await tester.pumpAndSettle();
      expect(find.text('El nombre es requerido'), findsOneWidget);
      expect(shoppingGateway.updateListCalls, 0);

      await tester.enterText(
        find.byKey(const Key('shopping_list_name_field')),
        'Super semanal',
      );
      await tester.tap(find.byKey(const Key('save_shopping_list_button')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.updateListCalls, 1);
      expect(find.text('Super semanal (0/1)'), findsOneWidget);
      expect(
        (await db.getShoppingListsForHousehold('hh-1'))
            .firstWhere((l) => l.id == 'list-1')
            .name,
        'Super semanal',
      );

      await tester.tap(find.byKey(const Key('archive_shopping_list_button')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.updateListCalls, 2);
      expect(find.text('Super semanal (0/1)'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('Farmacia'),
        ),
        findsOneWidget,
      );
      expect(
        (await db.getShoppingListsForHousehold('hh-1'))
            .firstWhere((l) => l.id == 'list-1')
            .isArchived,
        true,
      );

      await tester.tap(find.byKey(const Key('shopping_filter_archived')));
      await tester.pumpAndSettle();
      expect(find.text('Super semanal (0/1)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('archive_shopping_list_button')));
      await tester.pumpAndSettle();
      expect(shoppingGateway.updateListCalls, 3);
      expect(find.text('No hay listas archivadas'), findsOneWidget);
      expect(
        (await db.getShoppingListsForHousehold('hh-1'))
            .firstWhere((l) => l.id == 'list-1')
            .isArchived,
        false,
      );

      await tester.tap(find.byKey(const Key('shopping_filter_active')));
      await tester.pumpAndSettle();
      expect(find.text('Super semanal (0/1)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('shopping_list_chip_list-1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('delete_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cancel_delete_list_button')));
      await tester.pumpAndSettle();
      expect(shoppingGateway.deleteListCalls, 0);
      expect(find.text('Super semanal (0/1)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('delete_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_list_button')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.deleteListCalls, 1);
      expect(find.text('Super semanal (0/1)'), findsNothing);
      expect(find.text('Leche'), findsNothing);
      expect(
        (await db.getShoppingListsForHousehold('hh-1'))
            .map((l) => l.id)
            .toList(),
        ['list-2'],
      );
      expect(await db.getShoppingItemsForHousehold('hh-1'), isEmpty);
    },
  );

  testWidgets(
    'edits and deletes shopping items online updating list progress and cache',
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
      final shoppingGateway = FakeShoppingGateway(
        listsByHousehold: const {
          'hh-1': [
            ShoppingListModel(
              id: 'list-1',
              householdId: 'hh-1',
              name: 'Super',
            ),
          ],
        },
        itemsByHousehold: const {
          'hh-1': [
            ShoppingItemModel(
              id: 'item-1',
              listId: 'list-1',
              householdId: 'hh-1',
              itemName: 'Leche',
              quantity: '1 litros',
              category: 'Supermercado',
              isPurchased: true,
            ),
            ShoppingItemModel(
              id: 'item-2',
              listId: 'list-1',
              householdId: 'hh-1',
              itemName: 'Pan',
              quantity: '1 unidades',
              category: 'Supermercado',
              isPurchased: false,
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
            shoppingGatewayProvider.overrideWithValue(shoppingGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_shopping_button')));
      await tester.pumpAndSettle();

      expect(find.text('Super (1/2)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('1/2 comprados'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('shopping_item_edit_item-2')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_item_name_field')),
        'Pan integral',
      );
      await tester.enterText(
        find.byKey(const Key('shopping_item_qty_field')),
        '2',
      );
      await tester.tap(find.byKey(const Key('shopping_item_unit_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('paquetes').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('shopping_item_category_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otros').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_shopping_item_button')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.updateItemCalls, 1);
      expect(find.text('Pan integral'), findsOneWidget);
      expect(find.text('2 paquetes'), findsOneWidget);
      expect(find.text('Otros'), findsOneWidget);
      expect(find.text('Pan'), findsNothing);

      final editedRow = (await db.getShoppingItemsForHousehold('hh-1'))
          .firstWhere((i) => i.id == 'item-2');
      expect(editedRow.itemName, 'Pan integral');
      expect(editedRow.quantity, '2 paquetes');
      expect(editedRow.category, 'Otros');

      await tester.tap(find.byKey(const Key('shopping_item_delete_item-1')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.deleteItemCalls, 1);
      expect(find.text('Leche'), findsNothing);
      expect(find.text('Super (0/1)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('shopping_list_progress')),
          matching: find.text('0/1 comprados'),
        ),
        findsOneWidget,
      );
      expect(
        (await db.getShoppingItemsForHousehold('hh-1'))
            .map((i) => i.id)
            .toList(),
        ['item-2'],
      );
    },
  );

  testWidgets(
    'edits, archives, and deletes shopping lists and items offline, canceling queued ops for unsynced local records',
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
      await db.upsertShoppingList(
        CachedShoppingListsCompanion.insert(
          id: 'list-1',
          householdId: 'hh-1',
          name: 'Super',
          createdAt: Value(DateTime(2026, 12, 20, 10)),
        ),
      );
      await db.upsertShoppingList(
        CachedShoppingListsCompanion.insert(
          id: 'list-2',
          householdId: 'hh-1',
          name: 'Farmacia',
          createdAt: Value(DateTime(2026, 12, 20, 9)),
        ),
      );
      await db.upsertShoppingListItem(
        CachedShoppingListItemsCompanion.insert(
          id: 'item-1',
          listId: 'list-1',
          householdId: 'hh-1',
          itemName: 'Leche',
          quantity: const Value('1 litros'),
          category: const Value('Supermercado'),
          isPurchased: const Value(false),
        ),
      );
      await db.upsertShoppingListItem(
        CachedShoppingListItemsCompanion.insert(
          id: 'item-2',
          listId: 'list-1',
          householdId: 'hh-1',
          itemName: 'Pan',
          quantity: const Value('1 unidades'),
          category: const Value('Supermercado'),
          isPurchased: const Value(false),
        ),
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
      final shoppingGateway = FakeShoppingGateway();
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
            shoppingGatewayProvider.overrideWithValue(shoppingGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20, 12)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_shopping_button')));
      await tester.pumpAndSettle();

      // 1. Rename remote list offline.
      await tester.tap(find.byKey(const Key('rename_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_list_name_field')),
        'Super semanal',
      );
      await tester.tap(find.byKey(const Key('save_shopping_list_button')));
      await tester.pumpAndSettle();
      expect(find.text('Super semanal (0/2)'), findsOneWidget);
      expect(find.text('1 cambio pendiente de sincronizar'), findsOneWidget);

      // 2. Edit remote item offline.
      await tester.tap(find.byKey(const Key('shopping_item_edit_item-1')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_item_name_field')),
        'Leche entera',
      );
      await tester.tap(find.byKey(const Key('save_shopping_item_button')));
      await tester.pumpAndSettle();
      expect(find.text('Leche entera'), findsOneWidget);
      expect(find.text('2 cambios pendientes de sincronizar'), findsOneWidget);

      // 3. Delete remote item offline.
      await tester.tap(find.byKey(const Key('shopping_item_delete_item-2')));
      await tester.pumpAndSettle();
      expect(find.text('Pan'), findsNothing);
      expect(find.text('3 cambios pendientes de sincronizar'), findsOneWidget);

      // 4. Switch to second remote list and archive it offline.
      await tester.tap(find.byKey(const Key('shopping_list_chip_list-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('archive_shopping_list_button')));
      await tester.pumpAndSettle();
      expect(find.text('Farmacia (0/0)'), findsNothing);
      expect(find.text('4 cambios pendientes de sincronizar'), findsOneWidget);

      // 5. Create local list and local child item offline.
      await tester.tap(find.byKey(const Key('new_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_list_name_field')),
        'Temporal',
      );
      await tester.tap(find.byKey(const Key('save_shopping_list_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_shopping_item_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_item_name_field')),
        'Chicle',
      );
      await tester.tap(find.byKey(const Key('save_shopping_item_button')));
      await tester.pumpAndSettle();
      expect(find.text('Chicle'), findsOneWidget);
      expect(find.text('6 cambios pendientes de sincronizar'), findsOneWidget);

      // 6. Delete local list offline — cancels queued CREATE ops for list and child.
      await tester.tap(find.byKey(const Key('delete_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_list_button')));
      await tester.pumpAndSettle();
      expect(find.text('Temporal (0/1)'), findsNothing);
      expect(find.text('Chicle'), findsNothing);
      expect(find.text('4 cambios pendientes de sincronizar'), findsOneWidget);

      // 7. Add and delete local item inside remote list — cancels its queued CREATE op.
      await tester.tap(find.byKey(const Key('add_shopping_item_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_item_name_field')),
        'Descartar',
      );
      await tester.tap(find.byKey(const Key('save_shopping_item_button')));
      await tester.pumpAndSettle();
      expect(find.text('Descartar'), findsOneWidget);
      expect(find.text('5 cambios pendientes de sincronizar'), findsOneWidget);

      final localItemId = (await db.getShoppingItemsForHousehold('hh-1'))
          .firstWhere((i) => i.itemName == 'Descartar')
          .id;
      await tester.tap(
        find.byKey(Key('shopping_item_delete_$localItemId')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Descartar'), findsNothing);
      expect(find.text('4 cambios pendientes de sincronizar'), findsOneWidget);

      expect(shoppingGateway.createListCalls, 0);
      expect(shoppingGateway.updateListCalls, 0);
      expect(shoppingGateway.deleteListCalls, 0);
      expect(shoppingGateway.addItemCalls, 0);
      expect(shoppingGateway.updateItemCalls, 0);
      expect(shoppingGateway.deleteItemCalls, 0);

      final cachedLists = await db.getShoppingListsForHousehold('hh-1');
      expect(cachedLists.length, 2);
      final list1 = cachedLists.firstWhere((l) => l.id == 'list-1');
      expect(list1.name, 'Super semanal');
      expect(list1.isArchived, false);
      final list2 = cachedLists.firstWhere((l) => l.id == 'list-2');
      expect(list2.isArchived, true);

      final cachedItems = await db.getShoppingItemsForHousehold('hh-1');
      expect(cachedItems.map((i) => i.id).toList(), ['item-1']);
      expect(cachedItems.single.itemName, 'Leche entera');

      final pendingOps = await db.getPendingSyncOperations(
        'hh-1',
        entityTypes: ['shopping_list', 'shopping_list_item'],
      );
      expect(
        pendingOps.map((o) => (o.entityType, o.entityId, o.operation)).toList(),
        [
          ('shopping_list', 'list-1', 'UPDATE'),
          ('shopping_list_item', 'item-1', 'UPDATE'),
          ('shopping_list_item', 'item-2', 'DELETE'),
          ('shopping_list', 'list-2', 'UPDATE'),
        ],
      );
    },
  );

  testWidgets(
    'syncs queued offline shopping list and item edits, archives, and deletions automatically on reconnect without duplicating or resurrecting records',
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
      await db.upsertShoppingList(
        CachedShoppingListsCompanion.insert(
          id: 'list-1',
          householdId: 'hh-1',
          name: 'Super',
          createdAt: Value(DateTime(2026, 12, 20, 10)),
        ),
      );
      await db.upsertShoppingList(
        CachedShoppingListsCompanion.insert(
          id: 'list-2',
          householdId: 'hh-1',
          name: 'Farmacia',
          createdAt: Value(DateTime(2026, 12, 20, 9)),
        ),
      );
      await db.upsertShoppingList(
        CachedShoppingListsCompanion.insert(
          id: 'list-3',
          householdId: 'hh-1',
          name: 'Ferretería',
          createdAt: Value(DateTime(2026, 12, 20, 8)),
        ),
      );
      await db.upsertShoppingListItem(
        CachedShoppingListItemsCompanion.insert(
          id: 'item-1',
          listId: 'list-1',
          householdId: 'hh-1',
          itemName: 'Leche',
          quantity: const Value('1 litros'),
          category: const Value('Supermercado'),
          isPurchased: const Value(false),
        ),
      );
      await db.upsertShoppingListItem(
        CachedShoppingListItemsCompanion.insert(
          id: 'item-2',
          listId: 'list-1',
          householdId: 'hh-1',
          itemName: 'Pan',
          quantity: const Value('1 unidades'),
          category: const Value('Supermercado'),
          isPurchased: const Value(false),
        ),
      );
      await db.upsertShoppingListItem(
        CachedShoppingListItemsCompanion.insert(
          id: 'item-3',
          listId: 'list-3',
          householdId: 'hh-1',
          itemName: 'Clavos',
          quantity: const Value('1 cajas'),
          category: const Value('Ferretería'),
          isPurchased: const Value(false),
        ),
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
      final shoppingGateway = FakeShoppingGateway(
        listsByHousehold: const {
          'hh-1': [
            ShoppingListModel(
              id: 'list-1',
              householdId: 'hh-1',
              name: 'Super',
            ),
            ShoppingListModel(
              id: 'list-2',
              householdId: 'hh-1',
              name: 'Farmacia',
            ),
            ShoppingListModel(
              id: 'list-3',
              householdId: 'hh-1',
              name: 'Ferretería',
            ),
          ],
        },
        itemsByHousehold: const {
          'hh-1': [
            ShoppingItemModel(
              id: 'item-1',
              listId: 'list-1',
              householdId: 'hh-1',
              itemName: 'Leche',
              quantity: '1 litros',
              category: 'Supermercado',
              isPurchased: false,
            ),
            ShoppingItemModel(
              id: 'item-2',
              listId: 'list-1',
              householdId: 'hh-1',
              itemName: 'Pan',
              quantity: '1 unidades',
              category: 'Supermercado',
              isPurchased: false,
            ),
            ShoppingItemModel(
              id: 'item-3',
              listId: 'list-3',
              householdId: 'hh-1',
              itemName: 'Clavos',
              quantity: '1 cajas',
              category: 'Ferretería',
              isPurchased: false,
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
            shoppingGatewayProvider.overrideWithValue(shoppingGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20, 12)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_shopping_button')));
      await tester.pumpAndSettle();

      // 1. Rename list-1 offline.
      await tester.tap(find.byKey(const Key('rename_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_list_name_field')),
        'Super semanal',
      );
      await tester.tap(find.byKey(const Key('save_shopping_list_button')));
      await tester.pumpAndSettle();

      // 2. Edit item-1 offline.
      await tester.tap(find.byKey(const Key('shopping_item_edit_item-1')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_item_name_field')),
        'Leche entera',
      );
      await tester.tap(find.byKey(const Key('save_shopping_item_button')));
      await tester.pumpAndSettle();

      // 3. Delete item-2 offline.
      await tester.tap(find.byKey(const Key('shopping_item_delete_item-2')));
      await tester.pumpAndSettle();

      // 4. Archive list-2 offline.
      await tester.tap(find.byKey(const Key('shopping_list_chip_list-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('archive_shopping_list_button')));
      await tester.pumpAndSettle();

      // 5. Delete list-3 offline.
      await tester.tap(find.byKey(const Key('shopping_list_chip_list-3')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('delete_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_list_button')));
      await tester.pumpAndSettle();

      // 6. Create local list, rename it, add local item, and edit it offline.
      await tester.tap(find.byKey(const Key('new_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_list_name_field')),
        'Viaje',
      );
      await tester.tap(find.byKey(const Key('save_shopping_list_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('rename_shopping_list_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_list_name_field')),
        'Viaje largo',
      );
      await tester.tap(find.byKey(const Key('save_shopping_list_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_shopping_item_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_item_name_field')),
        'Agua',
      );
      await tester.tap(find.byKey(const Key('save_shopping_item_button')));
      await tester.pumpAndSettle();

      final localItemId = (await db.getShoppingItemsForHousehold('hh-1'))
          .firstWhere((i) => i.itemName == 'Agua')
          .id;
      await tester.tap(find.byKey(Key('shopping_item_edit_$localItemId')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shopping_item_name_field')),
        'Agua mineral',
      );
      await tester.tap(find.byKey(const Key('save_shopping_item_button')));
      await tester.pumpAndSettle();

      expect(shoppingGateway.createListCalls, 0);
      expect(shoppingGateway.updateListCalls, 0);
      expect(shoppingGateway.deleteListCalls, 0);
      expect(shoppingGateway.addItemCalls, 0);
      expect(shoppingGateway.updateItemCalls, 0);
      expect(shoppingGateway.deleteItemCalls, 0);
      expect(find.text('9 cambios pendientes de sincronizar'), findsOneWidget);

      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(shoppingGateway.createListCalls, 1);
      expect(shoppingGateway.updateListCalls, 3);
      expect(shoppingGateway.deleteListCalls, 1);
      expect(shoppingGateway.addItemCalls, 1);
      expect(shoppingGateway.updateItemCalls, 2);
      expect(shoppingGateway.deleteItemCalls, 1);
      expect(
        find.byKey(const Key('shopping_pending_sync_banner')),
        findsNothing,
      );
      expect(
        await db.getPendingSyncOperations(
          'hh-1',
          entityTypes: ['shopping_list', 'shopping_list_item'],
        ),
        isEmpty,
      );

      final remote = await shoppingGateway.getShoppingData('hh-1');
      expect(remote.lists.map((l) => l.id).toSet(), {
        'list-1',
        'list-2',
        'srv-list-1',
      });
      expect(
        remote.lists.firstWhere((l) => l.id == 'list-1').name,
        'Super semanal',
      );
      expect(
        remote.lists.firstWhere((l) => l.id == 'list-2').isArchived,
        true,
      );
      expect(
        remote.lists.firstWhere((l) => l.id == 'srv-list-1').name,
        'Viaje largo',
      );

      expect(remote.items.map((i) => i.id).toSet(), {'item-1', 'srv-item-1'});
      expect(
        remote.items.firstWhere((i) => i.id == 'item-1').itemName,
        'Leche entera',
      );
      final syncedItem = remote.items.firstWhere((i) => i.id == 'srv-item-1');
      expect(syncedItem.itemName, 'Agua mineral');
      expect(syncedItem.listId, 'srv-list-1');

      final cachedLists = await db.getShoppingListsForHousehold('hh-1');
      expect(cachedLists.map((l) => l.id).toSet(), {
        'list-1',
        'list-2',
        'srv-list-1',
      });
      expect(
        cachedLists.firstWhere((l) => l.id == 'list-1').name,
        'Super semanal',
      );
      expect(
        cachedLists.firstWhere((l) => l.id == 'list-2').isArchived,
        true,
      );
      expect(
        cachedLists.firstWhere((l) => l.id == 'srv-list-1').name,
        'Viaje largo',
      );

      final cachedItems = await db.getShoppingItemsForHousehold('hh-1');
      expect(cachedItems.map((i) => i.id).toSet(), {'item-1', 'srv-item-1'});
      expect(
        cachedItems.firstWhere((i) => i.id == 'item-1').itemName,
        'Leche entera',
      );
      expect(
        cachedItems.firstWhere((i) => i.id == 'srv-item-1').itemName,
        'Agua mineral',
      );
      expect(
        cachedItems.firstWhere((i) => i.id == 'srv-item-1').listId,
        'srv-list-1',
      );

      expect(find.text('Viaje largo (0/1)'), findsOneWidget);
      expect(find.text('Agua mineral'), findsOneWidget);

      // Idempotency on duplicate reconnect signal.
      connectivity.setOnline(true);
      await tester.pumpAndSettle();
      expect(shoppingGateway.createListCalls, 1);
      expect(shoppingGateway.updateListCalls, 3);
      expect(shoppingGateway.deleteListCalls, 1);
      expect(shoppingGateway.addItemCalls, 1);
      expect(shoppingGateway.updateItemCalls, 2);
      expect(shoppingGateway.deleteItemCalls, 1);
    },
  );
}
