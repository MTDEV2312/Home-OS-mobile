import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_gateway.dart';
import 'package:home_os_mobile/features/reports/reports_controller.dart';
import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';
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

class FakeExpenseGateway extends EmptyExpenseGateway {
  FakeExpenseGateway({
    List<ExpenseModel> expenses = const [],
    List<ExpenseBudgetModel> budgets = const [],
  }) : _expenses = List.of(expenses),
       _budgets = List.of(budgets);

  final List<ExpenseModel> _expenses;
  final List<ExpenseBudgetModel> _budgets;

  @override
  Future<ExpensesData> getExpensesData(String householdId) async {
    return ExpensesData(
      expenses: List.of(_expenses.where((e) => e.householdId == householdId)),
      budgets: List.of(_budgets.where((b) => b.householdId == householdId)),
    );
  }

  void addExpense(ExpenseModel expense) => _expenses.add(expense);

  void clear() {
    _expenses.clear();
    _budgets.clear();
  }
}

class FakeTaskGateway extends EmptyTaskGateway {
  FakeTaskGateway({List<HouseholdTask> tasks = const []})
    : _tasks = List.of(tasks);

  final List<HouseholdTask> _tasks;

  @override
  Future<List<HouseholdTask>> getTasks(String householdId) async {
    return List.of(_tasks.where((t) => t.householdId == householdId));
  }

  void markCompleted(String taskId) {
    final index = _tasks.indexWhere((t) => t.id == taskId);
    if (index >= 0) {
      _tasks[index] = _tasks[index].copyWith(status: 'COMPLETED');
    }
  }

  void clear() => _tasks.clear();
}

class FakeShoppingGateway extends EmptyShoppingGateway {
  FakeShoppingGateway({List<ShoppingItemModel> items = const []})
    : _items = List.of(items);

  final List<ShoppingItemModel> _items;

  @override
  Future<ShoppingData> getShoppingData(String householdId) async {
    return ShoppingData(
      items: List.of(_items.where((i) => i.householdId == householdId)),
    );
  }

  void clear() => _items.clear();
}

class FakeMaintenanceGateway extends EmptyMaintenanceGateway {
  FakeMaintenanceGateway({List<AssetModel> assets = const []})
    : _assets = List.of(assets);

  final List<AssetModel> _assets;

  @override
  Future<MaintenanceData> getMaintenanceData(String householdId) async {
    return MaintenanceData(
      assets: List.of(_assets.where((a) => a.householdId == householdId)),
    );
  }

  void addAsset(AssetModel asset) => _assets.add(asset);

  void clear() => _assets.clear();
}

class FakeHouseholdReportExporter implements HouseholdReportExporter {
  FakeHouseholdReportExporter({this.shouldSave = true});

  final bool shouldSave;
  final List<({String fileName, String csvContent})> exports = [];

  @override
  Future<bool> exportCsv({
    required String fileName,
    required String csvContent,
  }) async {
    exports.add((fileName: fileName, csvContent: csvContent));
    return shouldSave;
  }
}

void main() {
  testWidgets(
    'navigates to reports screen, displays KPIs, charts, top shopping items, and empty states, and refreshes external changes',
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
      final expenseGateway = FakeExpenseGateway(
        expenses: const [
          ExpenseModel(
            id: 'e1',
            householdId: 'hh-1',
            description: 'Super',
            amount: 300,
            date: '2026-12-10',
          ),
          ExpenseModel(
            id: 'e2',
            householdId: 'hh-1',
            description: 'Luz',
            amount: 100,
            date: '2026-11-05',
          ),
        ],
        budgets: const [
          ExpenseBudgetModel(
            id: 'b1',
            householdId: 'hh-1',
            amount: 500,
            period: 'MONTHLY',
            startDate: '2026-12-01',
          ),
        ],
      );
      final taskGateway = FakeTaskGateway(
        tasks: const [
          HouseholdTask(
            id: 't1',
            householdId: 'hh-1',
            title: 'Limpiar',
            status: 'COMPLETED',
            dueDate: '2026-12-12',
          ),
          HouseholdTask(
            id: 't2',
            householdId: 'hh-1',
            title: 'Regar',
            status: 'COMPLETED',
            dueDate: '2026-12-15',
          ),
          HouseholdTask(
            id: 't3',
            householdId: 'hh-1',
            title: 'Pagar',
            status: 'PENDING',
            dueDate: '2026-12-18',
          ),
        ],
      );
      final shoppingGateway = FakeShoppingGateway(
        items: const [
          ShoppingItemModel(
            id: 's1',
            listId: 'l1',
            householdId: 'hh-1',
            itemName: 'Leche',
          ),
          ShoppingItemModel(
            id: 's2',
            listId: 'l1',
            householdId: 'hh-1',
            itemName: 'Leche',
          ),
          ShoppingItemModel(
            id: 's3',
            listId: 'l1',
            householdId: 'hh-1',
            itemName: 'Pan',
          ),
        ],
      );
      final maintenanceGateway = FakeMaintenanceGateway(
        assets: const [
          AssetModel(
            id: 'a1',
            householdId: 'hh-1',
            name: 'Heladera',
            category: AssetCategory.appliance,
          ),
          AssetModel(
            id: 'a2',
            householdId: 'hh-1',
            name: 'Caldera',
            category: AssetCategory.appliance,
          ),
        ],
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
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            shoppingGatewayProvider.overrideWithValue(shoppingGateway),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('open_reports_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_reports_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reports_screen')), findsOneWidget);

      final avgCard = find.byKey(const Key('reports_kpi_avg_spend'));
      expect(
        find.descendant(of: avgCard, matching: find.text(r'$ 200')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: avgCard, matching: find.text('2 gastos totales')),
        findsOneWidget,
      );

      final tasksCard = find.byKey(const Key('reports_kpi_tasks'));
      expect(
        find.descendant(of: tasksCard, matching: find.text('2 / 3')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tasksCard, matching: find.text('67% tasa de éxito')),
        findsOneWidget,
      );

      expect(
        find.descendant(
          of: find.byKey(const Key('reports_kpi_assets')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('reports_kpi_shopping')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('reports_spend_chart_card')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('reports_spend_chart_card')),
          matching: find.byType(LineChart),
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('reports_tasks_chart_card')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('reports_tasks_chart_card')),
          matching: find.byType(BarChart),
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('reports_top_shopping_card')),
      );
      await tester.pumpAndSettle();
      final topCard = find.byKey(const Key('reports_top_shopping_card'));
      expect(
        find.descendant(of: topCard, matching: find.text('Leche')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: topCard, matching: find.text('Pan')),
        findsOneWidget,
      );

      // External mutations + refresh
      expenseGateway.addExpense(
        const ExpenseModel(
          id: 'e3',
          householdId: 'hh-1',
          description: 'Internet',
          amount: 200,
          date: '2026-12-19',
        ),
      );
      taskGateway.markCompleted('t3');
      maintenanceGateway.addAsset(
        const AssetModel(
          id: 'a3',
          householdId: 'hh-1',
          name: 'Auto',
          category: AssetCategory.vehicle,
        ),
      );

      await tester.tap(find.byKey(const Key('reports_refresh_button')));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: avgCard, matching: find.text(r'$ 300')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: avgCard, matching: find.text('3 gastos totales')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tasksCard, matching: find.text('3 / 3')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: tasksCard,
          matching: find.text('100% tasa de éxito'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('reports_kpi_assets')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );

      // Empty states
      expenseGateway.clear();
      taskGateway.clear();
      shoppingGateway.clear();
      maintenanceGateway.clear();

      await tester.tap(find.byKey(const Key('reports_refresh_button')));
      await tester.pumpAndSettle();

      expect(find.byType(LineChart), findsNothing);
      expect(find.byType(BarChart), findsNothing);

      await tester.ensureVisible(
        find.byKey(const Key('reports_spend_chart_card')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('No hay gastos registrados para graficar.'),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('reports_tasks_chart_card')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('No hay tareas registradas para analizar.'),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('reports_top_shopping_card')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Aún no hay compras registradas en tus listas.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'switches report period between 3m, 6m, and 1a recalculating KPIs and monthly charts',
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
      final expenseGateway = FakeExpenseGateway(
        expenses: const [
          ExpenseModel(
            id: 'e1',
            householdId: 'hh-1',
            description: 'Super',
            amount: 300,
            date: '2026-12-10',
          ),
          ExpenseModel(
            id: 'e2',
            householdId: 'hh-1',
            description: 'Luz',
            amount: 100,
            date: '2026-11-05',
          ),
          ExpenseModel(
            id: 'e3',
            householdId: 'hh-1',
            description: 'Gas',
            amount: 200,
            date: '2026-08-15',
          ),
          ExpenseModel(
            id: 'e4',
            householdId: 'hh-1',
            description: 'Seguro Anual',
            amount: 600,
            date: '2026-02-01',
          ),
        ],
      );
      final taskGateway = FakeTaskGateway(
        tasks: const [
          HouseholdTask(
            id: 't1',
            householdId: 'hh-1',
            title: 'Limpiar',
            status: 'COMPLETED',
            dueDate: '2026-12-12',
          ),
          HouseholdTask(
            id: 't2',
            householdId: 'hh-1',
            title: 'Pagar',
            status: 'PENDING',
            dueDate: '2026-12-18',
          ),
          HouseholdTask(
            id: 't3',
            householdId: 'hh-1',
            title: 'Podar',
            status: 'COMPLETED',
            dueDate: '2026-08-10',
          ),
          HouseholdTask(
            id: 't4',
            householdId: 'hh-1',
            title: 'Pintar',
            status: 'PENDING',
            dueDate: '2026-03-01',
          ),
        ],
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
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            shoppingGatewayProvider.overrideWithValue(FakeShoppingGateway()),
            maintenanceGatewayProvider.overrideWithValue(
              FakeMaintenanceGateway(),
            ),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('open_reports_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_reports_button')));
      await tester.pumpAndSettle();

      final avgCard = find.byKey(const Key('reports_kpi_avg_spend'));
      final tasksCard = find.byKey(const Key('reports_kpi_tasks'));

      // Default 6m
      expect(
        tester.widget<ChoiceChip>(find.byKey(const Key('reports_period_6m'))).selected,
        isTrue,
      );
      expect(
        find.descendant(of: avgCard, matching: find.text(r'$ 200')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: avgCard, matching: find.text('3 gastos totales')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tasksCard, matching: find.text('2 / 3')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tasksCard, matching: find.text('67% tasa de éxito')),
        findsOneWidget,
      );

      // Switch to 3m
      await tester.tap(find.byKey(const Key('reports_period_3m')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: avgCard, matching: find.text(r'$ 200')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: avgCard, matching: find.text('2 gastos totales')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tasksCard, matching: find.text('1 / 2')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tasksCard, matching: find.text('50% tasa de éxito')),
        findsOneWidget,
      );

      // Switch to 1a
      await tester.tap(find.byKey(const Key('reports_period_1a')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: avgCard, matching: find.text(r'$ 300')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: avgCard, matching: find.text('4 gastos totales')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tasksCard, matching: find.text('2 / 4')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: tasksCard,
          matching: find.text('50% tasa de éxito'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'displays cached reports offline with offline banner and exports CSV report or warns when empty',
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
      await db.replaceDashboardSnapshot(
        householdId: 'hh-1',
        tasks: [
          CachedTasksCompanion.insert(
            id: 't1',
            householdId: 'hh-1',
            title: 'Revisar caldera',
            priority: 'MEDIUM',
            status: 'COMPLETED',
            dueDate: const Value('2026-12-14'),
          ),
        ],
        expenses: [
          CachedExpensesCompanion.insert(
            id: 'e1',
            householdId: 'hh-1',
            description: 'Internet',
            amount: 120.0,
            date: '2026-12-10',
          ),
        ],
        budgets: [
          CachedBudgetsCompanion.insert(
            id: 'b1',
            householdId: 'hh-1',
            amount: 400.0,
            period: 'MONTHLY',
            startDate: '2026-12-01',
          ),
        ],
      );
      await db.replaceShoppingDataForHousehold(
        householdId: 'hh-1',
        lists: [
          CachedShoppingListsCompanion.insert(
            id: 'l1',
            householdId: 'hh-1',
            name: 'Super',
          ),
        ],
        items: [
          CachedShoppingListItemsCompanion.insert(
            id: 's1',
            listId: 'l1',
            householdId: 'hh-1',
            itemName: 'Café',
          ),
        ],
      );
      await db.replaceMaintenanceDataForHousehold(
        householdId: 'hh-1',
        assets: [
          CachedAssetsCompanion.insert(
            id: 'a1',
            householdId: 'hh-1',
            name: 'Caldera',
            category: 'APPLIANCE',
          ),
        ],
        logs: const [],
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
      final exporter = FakeHouseholdReportExporter();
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
            expenseGatewayProvider.overrideWithValue(FakeExpenseGateway()),
            taskGatewayProvider.overrideWithValue(FakeTaskGateway()),
            shoppingGatewayProvider.overrideWithValue(FakeShoppingGateway()),
            maintenanceGatewayProvider.overrideWithValue(
              FakeMaintenanceGateway(),
            ),
            householdReportExporterProvider.overrideWithValue(exporter),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('open_reports_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_reports_button')));
      await tester.pumpAndSettle();

      final offlineBanner = find.byKey(const Key('reports_offline_banner'));
      expect(offlineBanner, findsOneWidget);
      expect(
        find.descendant(
          of: offlineBanner,
          matching: find.text('Modo sin conexión · Mostrando datos guardados'),
        ),
        findsOneWidget,
      );

      final avgCard = find.byKey(const Key('reports_kpi_avg_spend'));
      expect(
        find.descendant(of: avgCard, matching: find.text(r'$ 120')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: avgCard, matching: find.text('1 gastos totales')),
        findsOneWidget,
      );

      final tasksCard = find.byKey(const Key('reports_kpi_tasks'));
      expect(
        find.descendant(of: tasksCard, matching: find.text('1 / 1')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: tasksCard,
          matching: find.text('100% tasa de éxito'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('reports_kpi_assets')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('reports_kpi_shopping')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      // Export CSV
      await tester.tap(find.byKey(const Key('reports_export_button')));
      await tester.pumpAndSettle();

      expect(find.text('Reporte exportado exitosamente.'), findsOneWidget);
      expect(exporter.exports, hasLength(1));
      expect(exporter.exports.single.fileName, endsWith('.csv'));
      expect(exporter.exports.single.fileName, contains('6m'));
      expect(
        exporter.exports.single.csvContent,
        startsWith('Tipo,Descripcion,Monto/Estado,Fecha'),
      );
      expect(
        exporter.exports.single.csvContent,
        contains('Gasto,"Internet",120.0,2026-12-10'),
      );
      expect(
        exporter.exports.single.csvContent,
        contains('Tarea,"Revisar caldera",COMPLETED,2026-12-14'),
      );

      // Clear cached exportable data -> warn on export
      await db.replaceDashboardSnapshot(
        householdId: 'hh-1',
        tasks: const [],
        expenses: const [],
        budgets: const [],
      );
      await tester.tap(find.byKey(const Key('reports_refresh_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('reports_export_button')));
      await tester.pumpAndSettle();

      expect(find.text('No hay datos para exportar.'), findsOneWidget);
      expect(exporter.exports, hasLength(1));
    },
  );
}
