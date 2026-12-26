import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_gateway.dart';
import 'package:home_os_mobile/features/notifications/local_notifications_gateway.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:home_os_mobile/features/notifications/remote_push_gateway.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

class _FakeRemotePushGateway implements RemotePushGateway {
  _FakeRemotePushGateway({
    this.permissionGranted = true,
    this.initialToken,
    this.initialTapPayload,
    this.platform = 'android',
  });

  bool permissionGranted;
  String? initialToken;
  NotificationTapPayload? initialTapPayload;
  @override
  final String platform;

  final _tokenRefreshController = StreamController<String>.broadcast();
  final _messageOpenedController =
      StreamController<NotificationTapPayload>.broadcast();

  @override
  Future<bool> initialize() async => permissionGranted;

  @override
  Future<String?> getToken() async => initialToken;

  @override
  Stream<String> get onTokenRefresh => _tokenRefreshController.stream;

  @override
  Future<NotificationTapPayload?> getInitialTapPayload() async {
    final payload = initialTapPayload;
    initialTapPayload = null;
    return payload;
  }

  @override
  Stream<NotificationTapPayload> get onMessageOpenedApp =>
      _messageOpenedController.stream;

  @override
  Future<void> deleteToken() async {
    initialToken = null;
  }

  void emitTokenRefresh(String token) {
    _tokenRefreshController.add(token);
  }

  void emitMessageOpenedApp(NotificationTapPayload payload) {
    _messageOpenedController.add(payload);
  }

  void dispose() {
    _tokenRefreshController.close();
    _messageOpenedController.close();
  }
}

class _FakeTaskGateway implements TaskGateway {
  _FakeTaskGateway({List<HouseholdTask> initialTasks = const []})
    : _tasks = List.of(initialTasks);

  final List<HouseholdTask> _tasks;

  void addRemoteTask(HouseholdTask task) {
    _tasks.add(task);
  }

  @override
  Future<List<HouseholdTask>> getTasks(String householdId) async {
    return _tasks.where((t) => t.householdId == householdId).toList();
  }

  @override
  Future<HouseholdTask> createTask({
    required String householdId,
    required String creatorId,
    required CreateTaskInput input,
  }) => throw UnimplementedError();

  @override
  Future<HouseholdTask> updateTask({
    required String householdId,
    required String taskId,
    required CreateTaskInput input,
  }) => throw UnimplementedError();

  @override
  Future<HouseholdTask> updateTaskStatus({
    required String householdId,
    required String taskId,
    required String status,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteTask({
    required String householdId,
    required String taskId,
  }) => throw UnimplementedError();
}

class _FakeShoppingGateway implements ShoppingGateway {
  _FakeShoppingGateway({
    List<ShoppingListModel> initialLists = const [],
    List<ShoppingItemModel> initialItems = const [],
  }) : _lists = List.of(initialLists),
       _items = List.of(initialItems);

  final List<ShoppingListModel> _lists;
  final List<ShoppingItemModel> _items;

  void addRemoteItem(ShoppingItemModel item) {
    _items.add(item);
  }

  @override
  Future<ShoppingData> getShoppingData(String householdId) async {
    return ShoppingData(
      lists: _lists.where((l) => l.householdId == householdId).toList(),
      items: _items.where((i) => i.householdId == householdId).toList(),
    );
  }

  @override
  Future<ShoppingListModel> createShoppingList({
    required String householdId,
    required String name,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingListModel> updateShoppingList({
    required String householdId,
    required String listId,
    String? name,
    bool? isArchived,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteShoppingList({
    required String householdId,
    required String listId,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingItemModel> addShoppingItem({
    required String householdId,
    required String listId,
    required String addedBy,
    required CreateShoppingItemInput input,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingItemModel> updateItemPurchased({
    required String householdId,
    required String itemId,
    required bool isPurchased,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingItemModel> updateShoppingItem({
    required String householdId,
    required String itemId,
    required CreateShoppingItemInput input,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteShoppingItem({
    required String householdId,
    required String itemId,
  }) => throw UnimplementedError();
}

class _FakeExpenseGateway implements ExpenseGateway {
  _FakeExpenseGateway({
    List<ExpenseModel> initialExpenses = const [],
    List<ExpenseBudgetModel> initialBudgets = const [],
  }) : _expenses = List.of(initialExpenses),
       _budgets = List.of(initialBudgets);

  final List<ExpenseModel> _expenses;
  final List<ExpenseBudgetModel> _budgets;

  void addRemoteExpense(ExpenseModel expense) {
    _expenses.add(expense);
  }

  @override
  Future<ExpensesData> getExpensesData(String householdId) async {
    return ExpensesData(
      expenses: _expenses.where((e) => e.householdId == householdId).toList(),
      budgets: _budgets.where((b) => b.householdId == householdId).toList(),
    );
  }

  @override
  Future<ExpenseModel> createExpense({
    required String householdId,
    required CreateExpenseInput input,
  }) => throw UnimplementedError();

  @override
  Future<ExpenseModel> updateExpense({
    required String householdId,
    required String expenseId,
    required CreateExpenseInput input,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteExpense({
    required String householdId,
    required String expenseId,
  }) => throw UnimplementedError();

  @override
  Future<ExpenseBudgetModel> setMonthlyBudget({
    required String householdId,
    required double amount,
    required int year,
    required int month,
  }) => throw UnimplementedError();
}

class _FakeMaintenanceGateway implements MaintenanceGateway {
  _FakeMaintenanceGateway({
    List<AssetModel> initialAssets = const [],
    List<MaintenanceLogModel> initialLogs = const [],
  }) : _assets = List.of(initialAssets),
       _logs = List.of(initialLogs);

  final List<AssetModel> _assets;
  final List<MaintenanceLogModel> _logs;

  void addRemoteAsset(AssetModel asset) {
    _assets.add(asset);
  }

  @override
  Future<MaintenanceData> getMaintenanceData(String householdId) async {
    return MaintenanceData(
      assets: _assets.where((a) => a.householdId == householdId).toList(),
      logs: _logs.where((l) => l.householdId == householdId).toList(),
    );
  }

  @override
  Future<AssetModel> createAsset({
    required String householdId,
    required CreateAssetInput input,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteAsset({
    required String householdId,
    required String assetId,
  }) => throw UnimplementedError();

  @override
  Future<MaintenanceLogModel> createMaintenanceLog({
    required String householdId,
    required CreateMaintenanceLogInput input,
  }) => throw UnimplementedError();

  @override
  Future<MaintenanceLogModel> updateMaintenanceLog({
    required String householdId,
    required String logId,
    required CreateMaintenanceLogInput input,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteMaintenanceLog({
    required String householdId,
    required String logId,
  }) => throw UnimplementedError();
}

class _FakeDeviceTokenGateway implements DeviceTokenGateway {
  final List<({String userId, String token, String platform})> upserts = [];

  @override
  Future<void> upsertToken({
    required String userId,
    required String token,
    required String platform,
  }) async {
    upserts.add((userId: userId, token: token, platform: platform));
  }

  @override
  Future<void> deleteToken({
    required String userId,
    required String token,
  }) async {}
}

void main() {
  testWidgets(
    'registers the device push token for the signed-in user once notification permission is granted and updates it on token refresh without re-registering unchanged tokens',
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
      final pushGateway = _FakeRemotePushGateway(
        permissionGranted: true,
        initialToken: 'fcm-token-1',
        platform: 'android',
      );
      final tokenGateway = _FakeDeviceTokenGateway();
      addTearDown(authGateway.dispose);
      addTearDown(pushGateway.dispose);

      Widget buildApp({
        required RemotePushGateway remotePush,
        required DeviceTokenGateway deviceTokens,
      }) {
        return ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            notificationsStoreProvider.overrideWithValue(
              InMemoryNotificationsStore(),
            ),
            settingsPreferencesStoreProvider.overrideWithValue(
              InMemorySettingsPreferencesStore(),
            ),
            remotePushGatewayProvider.overrideWithValue(remotePush),
            deviceTokenGatewayProvider.overrideWithValue(deviceTokens),
          ],
          child: const HomeOsApp(),
        );
      }

      await tester.pumpWidget(
        buildApp(remotePush: pushGateway, deviceTokens: tokenGateway),
      );
      await tester.pumpAndSettle();

      expect(tokenGateway.upserts, [
        (userId: 'user-1', token: 'fcm-token-1', platform: 'android'),
      ]);

      // Same token emitted again must not trigger duplicate upsert.
      pushGateway.emitTokenRefresh('fcm-token-1');
      await tester.pumpAndSettle();
      expect(tokenGateway.upserts, hasLength(1));

      // New refreshed token triggers upsert.
      pushGateway.emitTokenRefresh('fcm-token-2');
      await tester.pumpAndSettle();
      expect(tokenGateway.upserts, [
        (userId: 'user-1', token: 'fcm-token-1', platform: 'android'),
        (userId: 'user-1', token: 'fcm-token-2', platform: 'android'),
      ]);

      // Denied permission registers no token.
      final deniedPush = _FakeRemotePushGateway(
        permissionGranted: false,
        initialToken: 'fcm-denied',
        platform: 'android',
      );
      final deniedTokens = _FakeDeviceTokenGateway();
      addTearDown(deniedPush.dispose);

      await tester.pumpWidget(
        buildApp(remotePush: deniedPush, deviceTokens: deniedTokens),
      );
      await tester.pumpAndSettle();
      expect(deniedTokens.upserts, isEmpty);
    },
  );

  testWidgets(
    'navigates directly to the Tasks screen and refreshes household tasks when the app cold-launches or resumes from tapping a remote task push notification',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final authGateway = FakeAuthGateway(
        initialUser: null,
        signedInUser: const AuthUser(
          id: 'user-b',
          email: 'bruno@test.invalid',
          name: 'Bruno Paz',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-b',
            ),
            role: HouseholdRole.member,
          ),
        ],
      );
      final taskGateway = _FakeTaskGateway(
        initialTasks: const [
          HouseholdTask(
            id: 't-1',
            householdId: 'hh-1',
            title: 'Comprar lámpara',
            priority: 'MEDIUM',
            status: 'PENDING',
          ),
        ],
      );
      final pushGateway = _FakeRemotePushGateway(
        permissionGranted: true,
        initialToken: 'fcm-user-b',
        initialTapPayload: const NotificationTapPayload(route: '/tasks'),
      );
      final tokenGateway = _FakeDeviceTokenGateway();
      addTearDown(authGateway.dispose);
      addTearDown(pushGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            taskGatewayProvider.overrideWithValue(taskGateway),
            notificationsStoreProvider.overrideWithValue(
              InMemoryNotificationsStore(),
            ),
            settingsPreferencesStoreProvider.overrideWithValue(
              InMemorySettingsPreferencesStore(),
            ),
            remotePushGatewayProvider.overrideWithValue(pushGateway),
            deviceTokenGatewayProvider.overrideWithValue(tokenGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pump();

      // Part A: Cold launch tap waits for async session restore then opens /tasks.
      await authGateway.signIn(email: 'bruno@test.invalid', password: 'secret');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tasks_screen')), findsOneWidget);
      expect(find.text('Comprar lámpara'), findsOneWidget);

      // Part B: Resume from background tap navigates to /tasks and refreshes remote tasks.
      await tester.tap(find.byKey(const Key('nav_tab_home')));
      await tester.pumpAndSettle();

      taskGateway.addRemoteTask(
        const HouseholdTask(
          id: 't-2',
          householdId: 'hh-1',
          title: 'Arreglar canilla',
          priority: 'HIGH',
          status: 'PENDING',
        ),
      );
      pushGateway.emitMessageOpenedApp(
        const NotificationTapPayload(route: '/tasks'),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tasks_screen')), findsOneWidget);
      expect(find.text('Arreglar canilla'), findsOneWidget);
    },
  );

  testWidgets(
    'navigates directly to the Shopping screen and refreshes shopping lists and items when the app cold-launches or resumes from tapping a remote shopping push notification',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final authGateway = FakeAuthGateway(
        initialUser: null,
        signedInUser: const AuthUser(
          id: 'user-b',
          email: 'bruno@test.invalid',
          name: 'Bruno Paz',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-b',
            ),
            role: HouseholdRole.member,
          ),
        ],
      );
      final shoppingGateway = _FakeShoppingGateway(
        initialLists: const [
          ShoppingListModel(
            id: 'list-1',
            householdId: 'hh-1',
            name: 'Supermercado',
          ),
        ],
        initialItems: const [
          ShoppingItemModel(
            id: 'item-1',
            listId: 'list-1',
            householdId: 'hh-1',
            itemName: 'Leche',
            quantity: '2 litros',
          ),
        ],
      );
      final pushGateway = _FakeRemotePushGateway(
        permissionGranted: true,
        initialToken: 'fcm-user-b',
        initialTapPayload: const NotificationTapPayload(route: '/shopping'),
      );
      final tokenGateway = _FakeDeviceTokenGateway();
      addTearDown(authGateway.dispose);
      addTearDown(pushGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            shoppingGatewayProvider.overrideWithValue(shoppingGateway),
            notificationsStoreProvider.overrideWithValue(
              InMemoryNotificationsStore(),
            ),
            settingsPreferencesStoreProvider.overrideWithValue(
              InMemorySettingsPreferencesStore(),
            ),
            remotePushGatewayProvider.overrideWithValue(pushGateway),
            deviceTokenGatewayProvider.overrideWithValue(tokenGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pump();

      // Part A: Cold launch tap waits for async session restore then opens /shopping.
      await authGateway.signIn(email: 'bruno@test.invalid', password: 'secret');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('shopping_screen')), findsOneWidget);
      expect(find.text('Leche'), findsOneWidget);

      // Part B: Resume from background tap navigates to /shopping and refreshes items.
      await tester.tap(find.byKey(const Key('nav_tab_home')));
      await tester.pumpAndSettle();

      shoppingGateway.addRemoteItem(
        const ShoppingItemModel(
          id: 'item-2',
          listId: 'list-1',
          householdId: 'hh-1',
          itemName: 'Pan integral',
          quantity: '1 paquete',
        ),
      );
      pushGateway.emitMessageOpenedApp(
        const NotificationTapPayload(route: '/shopping'),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('shopping_screen')), findsOneWidget);
      expect(find.text('Pan integral'), findsOneWidget);
    },
  );

  testWidgets(
    'navigates directly to the Expenses screen and refreshes expenses and budget progress when the app cold-launches or resumes from tapping a remote expense push notification',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final authGateway = FakeAuthGateway(
        initialUser: null,
        signedInUser: const AuthUser(
          id: 'user-b',
          email: 'bruno@test.invalid',
          name: 'Bruno Paz',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-b',
            ),
            role: HouseholdRole.member,
          ),
        ],
      );
      final expenseGateway = _FakeExpenseGateway(
        initialExpenses: const [
          ExpenseModel(
            id: 'exp-1',
            householdId: 'hh-1',
            description: 'Supermercado Norte',
            amount: 850,
            date: '2026-06-10',
          ),
        ],
        initialBudgets: const [
          ExpenseBudgetModel(
            id: 'bud-1',
            householdId: 'hh-1',
            amount: 1000,
            period: 'MONTHLY',
            startDate: '2026-06-01',
          ),
        ],
      );
      final pushGateway = _FakeRemotePushGateway(
        permissionGranted: true,
        initialToken: 'fcm-user-b',
        initialTapPayload: const NotificationTapPayload(route: '/expenses'),
      );
      final tokenGateway = _FakeDeviceTokenGateway();
      addTearDown(authGateway.dispose);
      addTearDown(pushGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 6, 15)),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            notificationsStoreProvider.overrideWithValue(
              InMemoryNotificationsStore(),
            ),
            settingsPreferencesStoreProvider.overrideWithValue(
              InMemorySettingsPreferencesStore(),
            ),
            remotePushGatewayProvider.overrideWithValue(pushGateway),
            deviceTokenGatewayProvider.overrideWithValue(tokenGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pump();

      // Part A: Cold launch tap waits for async session restore then opens /expenses.
      await authGateway.signIn(email: 'bruno@test.invalid', password: 'secret');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('expenses_screen')), findsOneWidget);
      expect(find.text('Supermercado Norte'), findsOneWidget);

      // Part B: Resume from background tap while already on /expenses refreshes remote data.
      expenseGateway.addRemoteExpense(
        const ExpenseModel(
          id: 'exp-2',
          householdId: 'hh-1',
          description: 'Farmacia Central',
          amount: 200,
          date: '2026-06-14',
        ),
      );
      pushGateway.emitMessageOpenedApp(
        const NotificationTapPayload(route: '/expenses'),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('expenses_screen')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Farmacia Central'),
        200,
        scrollable: find.descendant(
          of: find.byKey(const Key('expenses_screen')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Farmacia Central'), findsOneWidget);
    },
  );

  testWidgets(
    'navigates directly to the Maintenance screen and refreshes assets and logs when the app cold-launches or resumes from tapping a remote maintenance push notification',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final authGateway = FakeAuthGateway(
        initialUser: null,
        signedInUser: const AuthUser(
          id: 'user-b',
          email: 'bruno@test.invalid',
          name: 'Bruno Paz',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-b',
            ),
            role: HouseholdRole.member,
          ),
        ],
      );
      final maintenanceGateway = _FakeMaintenanceGateway(
        initialAssets: const [
          AssetModel(
            id: 'a-1',
            householdId: 'hh-1',
            name: 'Caldera',
            category: AssetCategory.hvac,
          ),
        ],
      );
      final pushGateway = _FakeRemotePushGateway(
        permissionGranted: true,
        initialToken: 'fcm-user-b',
        initialTapPayload: const NotificationTapPayload(route: '/maintenance'),
      );
      final tokenGateway = _FakeDeviceTokenGateway();
      addTearDown(authGateway.dispose);
      addTearDown(pushGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            notificationsStoreProvider.overrideWithValue(
              InMemoryNotificationsStore(),
            ),
            settingsPreferencesStoreProvider.overrideWithValue(
              InMemorySettingsPreferencesStore(),
            ),
            remotePushGatewayProvider.overrideWithValue(pushGateway),
            deviceTokenGatewayProvider.overrideWithValue(tokenGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pump();

      // Part A: Cold launch tap waits for async session restore then opens /maintenance.
      await authGateway.signIn(email: 'bruno@test.invalid', password: 'secret');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('maintenance_screen')), findsOneWidget);
      expect(find.text('Caldera'), findsOneWidget);

      // Part B: Resume from background tap while already on /maintenance refreshes data.
      maintenanceGateway.addRemoteAsset(
        const AssetModel(
          id: 'a-2',
          householdId: 'hh-1',
          name: 'Aire acondicionado',
          category: AssetCategory.hvac,
        ),
      );
      pushGateway.emitMessageOpenedApp(
        const NotificationTapPayload(route: '/maintenance'),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('maintenance_screen')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Aire acondicionado'),
        200,
        scrollable: find.descendant(
          of: find.byKey(const Key('maintenance_screen')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Aire acondicionado'), findsOneWidget);
    },
  );
}
