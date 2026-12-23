import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
import 'package:home_os_mobile/features/expenses/expense_pdf_report.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

class FakeDashboardGateway implements DashboardGateway {
  const FakeDashboardGateway({this.expenseGateway});

  final FakeExpenseGateway? expenseGateway;

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    final gateway = expenseGateway;
    if (gateway == null) {
      return const DashboardSnapshot();
    }
    final data = await gateway.getExpensesData(householdId);
    return DashboardSnapshot(
      expenses: [
        for (final e in data.expenses)
          DashboardExpense(
            id: e.id,
            householdId: e.householdId,
            description: e.description,
            amount: e.amount,
            date: e.date,
            payerId: e.payerId,
            categoryId: e.categoryId,
            categoryName: e.categoryName,
            createdAt: e.createdAt,
          ),
      ],
      budgets: [
        for (final b in data.budgets)
          DashboardBudget(
            id: b.id,
            householdId: b.householdId,
            amount: b.amount,
            period: b.period,
            startDate: b.startDate,
          ),
      ],
    );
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

class FakeExpenseGateway implements ExpenseGateway {
  FakeExpenseGateway({
    Map<String, List<ExpenseModel>> expensesByHousehold = const {},
    Map<String, List<ExpenseBudgetModel>> budgetsByHousehold = const {},
    Map<String, List<ExpenseCategoryModel>> categoriesByHousehold = const {},
  }) : _expensesByHousehold = {
         for (final e in expensesByHousehold.entries) e.key: List.of(e.value),
       },
       _budgetsByHousehold = {
         for (final e in budgetsByHousehold.entries) e.key: List.of(e.value),
       },
       _categoriesByHousehold = {
         for (final e in categoriesByHousehold.entries) e.key: List.of(e.value),
       };

  final Map<String, List<ExpenseModel>> _expensesByHousehold;
  final Map<String, List<ExpenseBudgetModel>> _budgetsByHousehold;
  final Map<String, List<ExpenseCategoryModel>> _categoriesByHousehold;
  int createExpenseCalls = 0;
  int updateExpenseCalls = 0;
  int deleteExpenseCalls = 0;
  int setMonthlyBudgetCalls = 0;

  @override
  Future<ExpensesData> getExpensesData(String householdId) async {
    final expenses =
        List<ExpenseModel>.of(_expensesByHousehold[householdId] ?? const [])
          ..sort((a, b) => b.date.compareTo(a.date));
    final categories =
        List<ExpenseCategoryModel>.of(
          _categoriesByHousehold[householdId] ?? const [],
        )..sort((a, b) => a.name.compareTo(b.name));
    return ExpensesData(
      expenses: expenses,
      budgets: List.of(_budgetsByHousehold[householdId] ?? const []),
      categories: categories,
    );
  }

  @override
  Future<ExpenseModel> createExpense({
    required String householdId,
    required CreateExpenseInput input,
  }) async {
    createExpenseCalls++;
    final created = ExpenseModel(
      id: 'srv-exp-$createExpenseCalls',
      householdId: householdId,
      description: input.description,
      amount: input.amount,
      date: input.date,
      payerId: input.payerId,
      categoryId: input.categoryId,
      categoryName: input.categoryName,
    );
    _expensesByHousehold.putIfAbsent(householdId, () => []).add(created);
    return created;
  }

  @override
  Future<ExpenseModel> updateExpense({
    required String householdId,
    required String expenseId,
    required CreateExpenseInput input,
  }) async {
    updateExpenseCalls++;
    final list = _expensesByHousehold[householdId] ?? [];
    final index = list.indexWhere((e) => e.id == expenseId);
    if (index == -1) {
      throw const ExpenseFailure('Gasto no encontrado');
    }
    final updated = list[index].copyWith(
      description: input.description,
      amount: input.amount,
      date: input.date,
      payerId: input.payerId,
      categoryId: input.categoryId,
      categoryName: input.categoryName,
    );
    list[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteExpense({
    required String householdId,
    required String expenseId,
  }) async {
    deleteExpenseCalls++;
    _expensesByHousehold[householdId]?.removeWhere((e) => e.id == expenseId);
  }

  @override
  Future<ExpenseBudgetModel> setMonthlyBudget({
    required String householdId,
    required double amount,
    required int year,
    required int month,
  }) async {
    setMonthlyBudgetCalls++;
    final prefix = '$year-${month.toString().padLeft(2, '0')}';
    final budgets = _budgetsByHousehold.putIfAbsent(householdId, () => []);
    final index = budgets.indexWhere(
      (b) => b.period == 'MONTHLY' && b.startDate.startsWith(prefix),
    );
    if (index != -1) {
      final existing = budgets[index];
      final updated = ExpenseBudgetModel(
        id: existing.id,
        householdId: householdId,
        amount: amount,
        period: existing.period,
        startDate: existing.startDate,
      );
      budgets[index] = updated;
      return updated;
    }
    final created = ExpenseBudgetModel(
      id: 'srv-bud-$setMonthlyBudgetCalls',
      householdId: householdId,
      amount: amount,
      period: 'MONTHLY',
      startDate: '$prefix-01',
    );
    budgets.add(created);
    return created;
  }

  void removeExpenseExternally(String householdId, String expenseId) {
    _expensesByHousehold[householdId]?.removeWhere((e) => e.id == expenseId);
  }

  void addExpenseExternally(ExpenseModel expense) {
    _expensesByHousehold
        .putIfAbsent(expense.householdId, () => [])
        .add(expense);
  }
}

class FakeExpenseReportExporter implements ExpenseReportExporter {
  int exportCalls = 0;
  String? lastFilename;
  Uint8List? lastBytes;

  @override
  Future<void> exportPdf({
    required Uint8List bytes,
    required String filename,
  }) async {
    exportCalls++;
    lastBytes = bytes;
    lastFilename = filename;
  }
}

void main() {
  testWidgets(
    'navigates to expenses screen, displays monthly summary and expenses, switches months, and refreshes external changes',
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
        budgetsByHousehold: const {
          'hh-1': [
            ExpenseBudgetModel(
              id: 'bud-1',
              householdId: 'hh-1',
              amount: 1000,
              period: 'MONTHLY',
              startDate: '2026-12-01',
            ),
          ],
        },
        categoriesByHousehold: const {
          'hh-1': [
            ExpenseCategoryModel(
              id: 'cat-1',
              householdId: 'hh-1',
              name: 'Alimentación',
            ),
            ExpenseCategoryModel(
              id: 'cat-2',
              householdId: 'hh-1',
              name: 'Servicios',
            ),
            ExpenseCategoryModel(
              id: 'cat-3',
              householdId: 'hh-1',
              name: 'Salud',
            ),
          ],
        },
        expensesByHousehold: const {
          'hh-1': [
            ExpenseModel(
              id: 'exp-1',
              householdId: 'hh-1',
              description: 'Supermercado',
              amount: 310,
              date: '2026-12-18T12:00:00.000Z',
              categoryId: 'cat-1',
              categoryName: 'Alimentación',
              payerId: 'user-1',
            ),
            ExpenseModel(
              id: 'exp-2',
              householdId: 'hh-1',
              description: 'Internet',
              amount: 90,
              date: '2026-12-10T12:00:00.000Z',
              categoryId: 'cat-2',
              categoryName: 'Servicios',
              payerId: 'user-1',
            ),
            ExpenseModel(
              id: 'exp-3',
              householdId: 'hh-1',
              description: 'Luz',
              amount: 150,
              date: '2026-11-12T12:00:00.000Z',
              categoryId: 'cat-2',
              categoryName: 'Servicios',
              payerId: 'user-1',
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
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('expenses_screen')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('expenses_period_label')))
            .data,
        'Diciembre 2026',
      );
      expect(
        find.byKey(const Key('expenses_current_month_button')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_budget')),
          matching: find.text('\$ 1000'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 400'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 600'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_daily_avg')),
          matching: find.text('\$ 13'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_budget_progress')),
          matching: find.text('40% utilizado'),
        ),
        findsOneWidget,
      );
      expect(find.text('Supermercado'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Internet'),
        150,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Internet'), findsOneWidget);
      expect(find.text('Luz'), findsNothing);

      expect((await db.getExpensesForHousehold('hh-1')).length, 3);
      expect((await db.getBudgetsForHousehold('hh-1')).length, 1);
      expect((await db.getExpenseCategoriesForHousehold('hh-1')).length, 3);

      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.byKey(const Key('expenses_prev_month_button'))),
        alignment: 0.2,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('expenses_prev_month_button')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('expenses_period_label')))
            .data,
        'Noviembre 2026',
      );
      expect(
        find.byKey(const Key('expenses_current_month_button')),
        findsOneWidget,
      );
      expect(find.text('Luz'), findsOneWidget);
      expect(find.text('Supermercado'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 150'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 850'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_daily_avg')),
          matching: find.text('\$ 5'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_budget_progress')),
          matching: find.text('15% utilizado'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('expenses_current_month_button')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('expenses_period_label')))
            .data,
        'Diciembre 2026',
      );
      expect(find.text('Supermercado'), findsOneWidget);

      await tester.tap(find.byKey(const Key('expenses_next_month_button')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('expenses_period_label')))
            .data,
        'Enero 2027',
      );
      expect(find.text('No hay gastos en Enero 2027'), findsOneWidget);

      await tester.tap(find.byKey(const Key('expenses_current_month_button')));
      await tester.pumpAndSettle();

      expenseGateway.removeExpenseExternally('hh-1', 'exp-2');
      await tester.tap(find.byKey(const Key('expenses_refresh_button')));
      await tester.pumpAndSettle();

      expect(find.text('Internet'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 310'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expenseGateway.addExpenseExternally(
        const ExpenseModel(
          id: 'exp-4',
          householdId: 'hh-1',
          description: 'Farmacia',
          amount: 100,
          date: '2026-12-19T12:00:00.000Z',
          categoryId: 'cat-3',
          categoryName: 'Salud',
          payerId: 'user-1',
        ),
      );

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      expect(find.text('Farmacia'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 410'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'creates a new expense online, validates required amount and description, and updates monthly totals and dashboard',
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
        members: const [
          HouseholdMemberDetails(
            memberId: 'mem-1',
            userId: 'user-1',
            email: 'ana@test.invalid',
            name: 'Ana Terán',
            role: HouseholdRole.owner,
          ),
          HouseholdMemberDetails(
            memberId: 'mem-2',
            userId: 'user-2',
            email: 'luis@test.invalid',
            name: 'Luis Pérez',
            role: HouseholdRole.member,
          ),
        ],
      );
      final expenseGateway = FakeExpenseGateway(
        budgetsByHousehold: const {
          'hh-1': [
            ExpenseBudgetModel(
              id: 'bud-1',
              householdId: 'hh-1',
              amount: 1000,
              period: 'MONTHLY',
              startDate: '2026-12-01',
            ),
          ],
        },
        categoriesByHousehold: const {
          'hh-1': [
            ExpenseCategoryModel(
              id: 'cat-1',
              householdId: 'hh-1',
              name: 'Alimentación',
            ),
            ExpenseCategoryModel(
              id: 'cat-2',
              householdId: 'hh-1',
              name: 'Salud',
            ),
          ],
        },
        expensesByHousehold: const {
          'hh-1': [
            ExpenseModel(
              id: 'exp-1',
              householdId: 'hh-1',
              description: 'Supermercado',
              amount: 300,
              date: '2026-12-18T12:00:00.000Z',
              categoryId: 'cat-1',
              categoryName: 'Alimentación',
              payerId: 'user-1',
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
              FakeDashboardGateway(expenseGateway: expenseGateway),
            ),
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('new_expense_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();
      expect(find.text('Ingresa un monto válido'), findsOneWidget);
      expect(find.text('La descripción es requerida'), findsOneWidget);
      expect(expenseGateway.createExpenseCalls, 0);

      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '150',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Farmacia',
      );
      await tester.tap(find.byKey(const Key('expense_category_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salud').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('expense_payer_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Luis Pérez').last);
      await tester.pumpAndSettle();

      await _pickExpenseDate(tester, '20');
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      expect(expenseGateway.createExpenseCalls, 1);
      expect(find.text('Farmacia'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 450'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 550'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_budget_progress')),
          matching: find.text('45% utilizado'),
        ),
        findsOneWidget,
      );

      final cachedRow = (await db.getExpensesForHousehold('hh-1'))
          .firstWhere((e) => e.id == 'srv-exp-1');
      expect(cachedRow.description, 'Farmacia');
      expect(cachedRow.amount, 150.0);
      expect(cachedRow.payerId, 'user-2');
      expect(cachedRow.categoryId, 'cat-2');
      expect(cachedRow.categoryName, 'Salud');

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_expenses')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_spent')),
          matching: find.text('\$ 450'),
        ),
        findsOneWidget,
      );
      expect(find.text('Farmacia'), findsOneWidget);
    },
  );

  testWidgets(
    'views cached expenses and registers a new expense offline with local persistence and pending sync indicator',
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
      await db.replaceExpensesDataForHousehold(
        householdId: 'hh-1',
        expenses: [
          CachedExpensesCompanion.insert(
            id: 'exp-1',
            householdId: 'hh-1',
            description: 'Supermercado',
            amount: 300,
            date: '2026-12-18T12:00:00.000Z',
            payerId: const Value('user-1'),
            categoryId: const Value('cat-1'),
            categoryName: const Value('Alimentación'),
          ),
        ],
        budgets: [
          CachedBudgetsCompanion.insert(
            id: 'bud-1',
            householdId: 'hh-1',
            amount: 1000,
            period: 'MONTHLY',
            startDate: '2026-12-01',
          ),
        ],
        categories: [
          CachedExpenseCategoriesCompanion.insert(
            id: 'cat-1',
            householdId: 'hh-1',
            name: 'Alimentación',
          ),
          CachedExpenseCategoriesCompanion.insert(
            id: 'cat-2',
            householdId: 'hh-1',
            name: 'Salud',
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
      final expenseGateway = FakeExpenseGateway();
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
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('expenses_offline_banner')), findsOneWidget);
      expect(
        find.byKey(const Key('expenses_pending_sync_banner')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_budget')),
          matching: find.text('\$ 1000'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 300'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 700'),
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Supermercado'),
        150,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Supermercado'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('new_expense_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '200',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Farmacia',
      );
      await tester.tap(find.byKey(const Key('expense_category_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salud').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      expect(expenseGateway.createExpenseCalls, 0);
      expect(find.text('Farmacia'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 500'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 500'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_budget_progress')),
          matching: find.text('50% utilizado'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('expenses_pending_sync_banner')),
        findsOneWidget,
      );
      expect(find.text('1 cambio pendiente de sincronizar'), findsOneWidget);

      final cachedExpenses = await db.getExpensesForHousehold('hh-1');
      expect(cachedExpenses.length, 2);
      final localRow = cachedExpenses.firstWhere(
        (e) => e.description == 'Farmacia',
      );
      expect(localRow.id.startsWith('local-expense-'), isTrue);
      expect(localRow.amount, 200.0);
      expect(localRow.payerId, 'user-1');
      expect(localRow.categoryId, 'cat-2');
      expect(localRow.categoryName, 'Salud');

      final pendingOps = await db.getPendingSyncOperations(
        'hh-1',
        entityType: 'expense',
      );
      expect(pendingOps.length, 1);
      expect(pendingOps.single.operation, 'CREATE');
      expect(pendingOps.single.entityId, localRow.id);
      final payload =
          jsonDecode(pendingOps.single.payload) as Map<String, dynamic>;
      expect(payload['amount'], 200.0);
      expect(payload['description'], 'Farmacia');
      expect(payload['category_id'], 'cat-2');
      expect(payload['category_name'], 'Salud');
      expect(payload['payer_id'], 'user-1');
      expect(payload['date'], '2026-12-20T12:00:00.000Z');

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_expenses')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_spent')),
          matching: find.text('\$ 500'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'syncs queued offline expenses automatically on reconnect without duplicating records and refreshes dashboard',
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
      await db.replaceExpensesDataForHousehold(
        householdId: 'hh-1',
        expenses: [
          CachedExpensesCompanion.insert(
            id: 'exp-1',
            householdId: 'hh-1',
            description: 'Supermercado',
            amount: 300,
            date: '2026-12-18T12:00:00.000Z',
            payerId: const Value('user-1'),
            categoryId: const Value('cat-1'),
            categoryName: const Value('Alimentación'),
          ),
        ],
        budgets: [
          CachedBudgetsCompanion.insert(
            id: 'bud-1',
            householdId: 'hh-1',
            amount: 1000,
            period: 'MONTHLY',
            startDate: '2026-12-01',
          ),
        ],
        categories: [
          CachedExpenseCategoriesCompanion.insert(
            id: 'cat-1',
            householdId: 'hh-1',
            name: 'Alimentación',
          ),
          CachedExpenseCategoriesCompanion.insert(
            id: 'cat-2',
            householdId: 'hh-1',
            name: 'Salud',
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
      final expenseGateway = FakeExpenseGateway(
        expensesByHousehold: const {
          'hh-1': [
            ExpenseModel(
              id: 'exp-1',
              householdId: 'hh-1',
              description: 'Supermercado',
              amount: 300,
              date: '2026-12-18T12:00:00.000Z',
              payerId: 'user-1',
              categoryId: 'cat-1',
              categoryName: 'Alimentación',
            ),
          ],
        },
        budgetsByHousehold: const {
          'hh-1': [
            ExpenseBudgetModel(
              id: 'bud-1',
              householdId: 'hh-1',
              amount: 1000,
              period: 'MONTHLY',
              startDate: '2026-12-01',
            ),
          ],
        },
        categoriesByHousehold: const {
          'hh-1': [
            ExpenseCategoryModel(
              id: 'cat-1',
              householdId: 'hh-1',
              name: 'Alimentación',
            ),
            ExpenseCategoryModel(
              id: 'cat-2',
              householdId: 'hh-1',
              name: 'Salud',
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
              FakeDashboardGateway(expenseGateway: expenseGateway),
            ),
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      // 1. Register first offline expense.
      await tester.tap(find.byKey(const Key('new_expense_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '200',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Farmacia',
      );
      await tester.tap(find.byKey(const Key('expense_category_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salud').last);
      await tester.pumpAndSettle();
      await _pickExpenseDate(tester, '20');
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      // 2. Register second offline expense.
      await tester.tap(find.byKey(const Key('new_expense_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '50',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Café',
      );
      await tester.tap(find.byKey(const Key('expense_category_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alimentación').last);
      await tester.pumpAndSettle();
      await _pickExpenseDate(tester, '19');
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      expect(expenseGateway.createExpenseCalls, 0);
      expect(find.text('2 cambios pendientes de sincronizar'), findsOneWidget);

      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(expenseGateway.createExpenseCalls, 2);
      expect(find.byKey(const Key('expenses_offline_banner')), findsNothing);
      expect(
        find.byKey(const Key('expenses_pending_sync_banner')),
        findsNothing,
      );
      expect(
        await db.getPendingSyncOperations('hh-1', entityType: 'expense'),
        isEmpty,
      );

      final remote = await expenseGateway.getExpensesData('hh-1');
      expect(remote.expenses.map((e) => e.id).toSet(), {
        'exp-1',
        'srv-exp-1',
        'srv-exp-2',
      });
      final remoteExp1 = remote.expenses.firstWhere((e) => e.id == 'srv-exp-1');
      expect(remoteExp1.description, 'Farmacia');
      expect(remoteExp1.amount, 200.0);
      expect(remoteExp1.categoryId, 'cat-2');
      expect(remoteExp1.payerId, 'user-1');
      final remoteExp2 = remote.expenses.firstWhere((e) => e.id == 'srv-exp-2');
      expect(remoteExp2.description, 'Café');
      expect(remoteExp2.amount, 50.0);
      expect(remoteExp2.categoryId, 'cat-1');
      expect(remoteExp2.payerId, 'user-1');

      final cached = await db.getExpensesForHousehold('hh-1');
      expect(cached.map((e) => e.id).toSet(), {
        'exp-1',
        'srv-exp-1',
        'srv-exp-2',
      });
      expect(
        cached.firstWhere((e) => e.id == 'srv-exp-1').categoryId,
        'cat-2',
      );
      expect(
        cached.firstWhere((e) => e.id == 'srv-exp-1').payerId,
        'user-1',
      );
      expect(
        cached.firstWhere((e) => e.id == 'srv-exp-2').categoryId,
        'cat-1',
      );

      await tester.scrollUntilVisible(
        find.text('Café'),
        150,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Farmacia'), findsOneWidget);
      expect(find.text('Café'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 550'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 450'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_budget_progress')),
          matching: find.text('55% utilizado'),
        ),
        findsOneWidget,
      );

      // Idempotency on duplicate reconnect signal.
      connectivity.setOnline(true);
      await tester.pumpAndSettle();
      expect(expenseGateway.createExpenseCalls, 2);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_expenses')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_spent')),
          matching: find.text('\$ 550'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'edits and deletes expenses online with confirmation updating monthly metrics and dashboard',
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
        members: const [
          HouseholdMemberDetails(
            memberId: 'mem-1',
            userId: 'user-1',
            email: 'ana@test.invalid',
            name: 'Ana Terán',
            role: HouseholdRole.owner,
          ),
          HouseholdMemberDetails(
            memberId: 'mem-2',
            userId: 'user-2',
            email: 'luis@test.invalid',
            name: 'Luis Pérez',
            role: HouseholdRole.member,
          ),
        ],
      );
      final expenseGateway = FakeExpenseGateway(
        budgetsByHousehold: const {
          'hh-1': [
            ExpenseBudgetModel(
              id: 'bud-1',
              householdId: 'hh-1',
              amount: 1000,
              period: 'MONTHLY',
              startDate: '2026-12-01',
            ),
          ],
        },
        categoriesByHousehold: const {
          'hh-1': [
            ExpenseCategoryModel(
              id: 'cat-1',
              householdId: 'hh-1',
              name: 'Alimentación',
            ),
            ExpenseCategoryModel(
              id: 'cat-2',
              householdId: 'hh-1',
              name: 'Salud',
            ),
          ],
        },
        expensesByHousehold: const {
          'hh-1': [
            ExpenseModel(
              id: 'exp-1',
              householdId: 'hh-1',
              description: 'Supermercado',
              amount: 300,
              date: '2026-12-18T12:00:00.000Z',
              categoryId: 'cat-1',
              categoryName: 'Alimentación',
              payerId: 'user-1',
            ),
            ExpenseModel(
              id: 'exp-2',
              householdId: 'hh-1',
              description: 'Internet',
              amount: 100,
              date: '2026-12-10T12:00:00.000Z',
              categoryId: 'cat-1',
              categoryName: 'Alimentación',
              payerId: 'user-1',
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
              FakeDashboardGateway(expenseGateway: expenseGateway),
            ),
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 400'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('expense_edit_exp-1')));
      await tester.pumpAndSettle();
      expect(find.text('Editar gasto'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '350',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Super semanal',
      );
      await tester.tap(find.byKey(const Key('expense_category_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salud').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('expense_payer_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Luis Pérez').last);
      await tester.pumpAndSettle();

      await _pickExpenseDate(tester, '19');
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      expect(expenseGateway.updateExpenseCalls, 1);
      expect(find.text('Super semanal'), findsOneWidget);
      expect(find.text('Supermercado'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 450'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 550'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_budget_progress')),
          matching: find.text('45% utilizado'),
        ),
        findsOneWidget,
      );

      final editedRow = (await db.getExpensesForHousehold('hh-1'))
          .firstWhere((e) => e.id == 'exp-1');
      expect(editedRow.description, 'Super semanal');
      expect(editedRow.amount, 350.0);
      expect(editedRow.payerId, 'user-2');
      expect(editedRow.categoryId, 'cat-2');
      expect(editedRow.categoryName, 'Salud');

      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('expense_delete_exp-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cancel_delete_expense_button')));
      await tester.pumpAndSettle();
      expect(expenseGateway.deleteExpenseCalls, 0);
      expect(find.text('Internet'), findsOneWidget);

      await tester.tap(find.byKey(const Key('expense_delete_exp-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_expense_button')));
      await tester.pumpAndSettle();

      expect(expenseGateway.deleteExpenseCalls, 1);
      expect(find.text('Internet'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 350'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 650'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_budget_progress')),
          matching: find.text('35% utilizado'),
        ),
        findsOneWidget,
      );
      expect(
        (await db.getExpensesForHousehold('hh-1')).map((e) => e.id).toList(),
        ['exp-1'],
      );

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_expenses')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_spent')),
          matching: find.text('\$ 350'),
        ),
        findsOneWidget,
      );
      expect(find.text('Super semanal'), findsOneWidget);
      expect(find.text('Internet'), findsNothing);
    },
  );

  testWidgets(
    'sets and updates the monthly budget online for the selected period updating metrics and dashboard',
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
        expensesByHousehold: const {
          'hh-1': [
            ExpenseModel(
              id: 'exp-1',
              householdId: 'hh-1',
              description: 'Supermercado',
              amount: 400,
              date: '2026-12-18T12:00:00.000Z',
              categoryName: 'Alimentación',
              payerId: 'user-1',
            ),
            ExpenseModel(
              id: 'exp-2',
              householdId: 'hh-1',
              description: 'Luz',
              amount: 200,
              date: '2026-11-12T12:00:00.000Z',
              categoryName: 'Servicios',
              payerId: 'user-1',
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
              FakeDashboardGateway(expenseGateway: expenseGateway),
            ),
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_budget')),
          matching: find.text('Sin límite'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('expenses_budget_progress')), findsNothing);

      await tester.tap(find.byKey(const Key('edit_budget_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_budget_button')));
      await tester.pumpAndSettle();
      expect(find.text('Ingresa un presupuesto válido'), findsOneWidget);
      expect(expenseGateway.setMonthlyBudgetCalls, 0);

      await tester.enterText(
        find.byKey(const Key('budget_amount_field')),
        '1000',
      );
      await tester.tap(find.byKey(const Key('save_budget_button')));
      await tester.pumpAndSettle();

      expect(expenseGateway.setMonthlyBudgetCalls, 1);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_budget')),
          matching: find.text('\$ 1000'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 600'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_budget_progress')),
          matching: find.text('40% utilizado'),
        ),
        findsOneWidget,
      );
      final decBudgets = await db.getBudgetsForHousehold('hh-1');
      expect(decBudgets.length, 1);
      expect(decBudgets.single.startDate, '2026-12-01');
      expect(decBudgets.single.amount, 1000.0);

      await tester.tap(find.byKey(const Key('edit_budget_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('budget_amount_field')),
        '800',
      );
      await tester.tap(find.byKey(const Key('save_budget_button')));
      await tester.pumpAndSettle();

      expect(expenseGateway.setMonthlyBudgetCalls, 2);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_budget')),
          matching: find.text('\$ 800'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 400'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_budget_progress')),
          matching: find.text('50% utilizado'),
        ),
        findsOneWidget,
      );
      final updatedDec = await db.getBudgetsForHousehold('hh-1');
      expect(updatedDec.length, 1);
      expect(updatedDec.single.startDate, '2026-12-01');
      expect(updatedDec.single.amount, 800.0);

      await tester.tap(find.byKey(const Key('expenses_prev_month_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit_budget_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('budget_amount_field')),
        '500',
      );
      await tester.tap(find.byKey(const Key('save_budget_button')));
      await tester.pumpAndSettle();

      expect(expenseGateway.setMonthlyBudgetCalls, 3);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_budget')),
          matching: find.text('\$ 500'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 300'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_budget_progress')),
          matching: find.text('40% utilizado'),
        ),
        findsOneWidget,
      );

      final allBudgets = await db.getBudgetsForHousehold('hh-1');
      expect(allBudgets.length, 2);
      expect(
        allBudgets.firstWhere((b) => b.startDate == '2026-12-01').amount,
        800.0,
      );
      expect(
        allBudgets.firstWhere((b) => b.startDate == '2026-11-01').amount,
        500.0,
      );

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_budget')),
          matching: find.text('\$ 800'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'edits and deletes expenses and updates monthly budget offline, canceling queued ops for unsynced local expenses',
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
      await db.replaceExpensesDataForHousehold(
        householdId: 'hh-1',
        expenses: [
          CachedExpensesCompanion.insert(
            id: 'exp-1',
            householdId: 'hh-1',
            description: 'Supermercado',
            amount: 300,
            date: '2026-12-18T12:00:00.000Z',
            payerId: const Value('user-1'),
            categoryId: const Value('cat-1'),
            categoryName: const Value('Alimentación'),
          ),
          CachedExpensesCompanion.insert(
            id: 'exp-2',
            householdId: 'hh-1',
            description: 'Internet',
            amount: 100,
            date: '2026-12-10T12:00:00.000Z',
            payerId: const Value('user-1'),
            categoryId: const Value('cat-1'),
            categoryName: const Value('Alimentación'),
          ),
        ],
        budgets: [
          CachedBudgetsCompanion.insert(
            id: 'bud-1',
            householdId: 'hh-1',
            amount: 1000,
            period: 'MONTHLY',
            startDate: '2026-12-01',
          ),
        ],
        categories: [
          CachedExpenseCategoriesCompanion.insert(
            id: 'cat-1',
            householdId: 'hh-1',
            name: 'Alimentación',
          ),
          CachedExpenseCategoriesCompanion.insert(
            id: 'cat-2',
            householdId: 'hh-1',
            name: 'Salud',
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
      final expenseGateway = FakeExpenseGateway();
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
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      // 1. Edit remote expense offline.
      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('expense_edit_exp-1')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '350',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Super semanal',
      );
      await tester.tap(find.byKey(const Key('expense_category_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salud').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.text('1 cambio pendiente de sincronizar'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 450'),
        ),
        findsOneWidget,
      );

      // 2. Delete remote expense offline.
      await tester.scrollUntilVisible(
        find.byKey(const Key('expense_delete_exp-2')),
        150,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      await Scrollable.ensureVisible(
        tester.element(find.byKey(const Key('expense_delete_exp-2'))),
        alignment: 0.3,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('expense_delete_exp-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_expense_button')));
      await tester.pumpAndSettle();

      expect(find.text('Internet'), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(find.text('2 cambios pendientes de sincronizar'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 350'),
        ),
        findsOneWidget,
      );

      // 3 & 4. Update monthly budget twice offline -> deduplicated per period.
      await tester.tap(find.byKey(const Key('edit_budget_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('budget_amount_field')),
        '1200',
      );
      await tester.tap(find.byKey(const Key('save_budget_button')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_budget')),
          matching: find.text('\$ 1200'),
        ),
        findsOneWidget,
      );
      expect(find.text('3 cambios pendientes de sincronizar'), findsOneWidget);

      await tester.tap(find.byKey(const Key('edit_budget_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('budget_amount_field')),
        '1400',
      );
      await tester.tap(find.byKey(const Key('save_budget_button')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_budget')),
          matching: find.text('\$ 1400'),
        ),
        findsOneWidget,
      );
      expect(find.text('3 cambios pendientes de sincronizar'), findsOneWidget);

      // 5. Create local expense, edit it, and then delete it offline -> cancels queued ops.
      await tester.tap(find.byKey(const Key('new_expense_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '50',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Temporal',
      );
      await _pickExpenseDate(tester, '20');
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();
      expect(find.text('4 cambios pendientes de sincronizar'), findsOneWidget);

      final localExpenseId = (await db.getExpensesForHousehold('hh-1'))
          .firstWhere((e) => e.description == 'Temporal')
          .id;

      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('expense_edit_$localExpenseId')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '75',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Temporal editado',
      );
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.text('5 cambios pendientes de sincronizar'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -240));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('expense_delete_$localExpenseId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_expense_button')));
      await tester.pumpAndSettle();
      expect(find.text('Temporal editado'), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.text('3 cambios pendientes de sincronizar'), findsOneWidget);

      expect(expenseGateway.createExpenseCalls, 0);
      expect(expenseGateway.updateExpenseCalls, 0);
      expect(expenseGateway.deleteExpenseCalls, 0);
      expect(expenseGateway.setMonthlyBudgetCalls, 0);

      final cachedExpenses = await db.getExpensesForHousehold('hh-1');
      expect(cachedExpenses.map((e) => e.id).toList(), ['exp-1']);
      expect(cachedExpenses.single.description, 'Super semanal');
      expect(cachedExpenses.single.amount, 350.0);
      expect(cachedExpenses.single.categoryId, 'cat-2');
      expect(cachedExpenses.single.categoryName, 'Salud');

      final cachedBudgets = await db.getBudgetsForHousehold('hh-1');
      expect(cachedBudgets.map((b) => b.id).toList(), ['bud-1']);
      expect(cachedBudgets.single.startDate, '2026-12-01');
      expect(cachedBudgets.single.amount, 1400.0);

      final pendingOps = await db.getPendingSyncOperations(
        'hh-1',
        entityTypes: ['expense', 'budget'],
      );
      expect(
        pendingOps.map((o) => (o.entityType, o.entityId, o.operation)).toList(),
        [
          ('expense', 'exp-1', 'UPDATE'),
          ('expense', 'exp-2', 'DELETE'),
          ('budget', '2026-12', 'SET_MONTHLY_BUDGET'),
        ],
      );
      final budgetPayload =
          jsonDecode(pendingOps.last.payload) as Map<String, dynamic>;
      expect(budgetPayload['amount'], 1400.0);
      expect(budgetPayload['year'], 2026);
      expect(budgetPayload['month'], 12);
    },
  );

  testWidgets(
    'syncs queued offline expense edits, deletions, and monthly budget updates automatically on reconnect without duplicating or resurrecting records',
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
      await db.replaceExpensesDataForHousehold(
        householdId: 'hh-1',
        expenses: [
          CachedExpensesCompanion.insert(
            id: 'exp-1',
            householdId: 'hh-1',
            description: 'Supermercado',
            amount: 300,
            date: '2026-12-18T12:00:00.000Z',
            payerId: const Value('user-1'),
            categoryId: const Value('cat-1'),
            categoryName: const Value('Alimentación'),
          ),
          CachedExpensesCompanion.insert(
            id: 'exp-2',
            householdId: 'hh-1',
            description: 'Internet',
            amount: 100,
            date: '2026-12-10T12:00:00.000Z',
            payerId: const Value('user-1'),
            categoryId: const Value('cat-1'),
            categoryName: const Value('Alimentación'),
          ),
        ],
        budgets: [
          CachedBudgetsCompanion.insert(
            id: 'bud-1',
            householdId: 'hh-1',
            amount: 1000,
            period: 'MONTHLY',
            startDate: '2026-12-01',
          ),
        ],
        categories: [
          CachedExpenseCategoriesCompanion.insert(
            id: 'cat-1',
            householdId: 'hh-1',
            name: 'Alimentación',
          ),
          CachedExpenseCategoriesCompanion.insert(
            id: 'cat-2',
            householdId: 'hh-1',
            name: 'Salud',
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
      final expenseGateway = FakeExpenseGateway(
        expensesByHousehold: const {
          'hh-1': [
            ExpenseModel(
              id: 'exp-1',
              householdId: 'hh-1',
              description: 'Supermercado',
              amount: 300,
              date: '2026-12-18T12:00:00.000Z',
              payerId: 'user-1',
              categoryId: 'cat-1',
              categoryName: 'Alimentación',
            ),
            ExpenseModel(
              id: 'exp-2',
              householdId: 'hh-1',
              description: 'Internet',
              amount: 100,
              date: '2026-12-10T12:00:00.000Z',
              payerId: 'user-1',
              categoryId: 'cat-1',
              categoryName: 'Alimentación',
            ),
          ],
        },
        budgetsByHousehold: const {
          'hh-1': [
            ExpenseBudgetModel(
              id: 'bud-1',
              householdId: 'hh-1',
              amount: 1000,
              period: 'MONTHLY',
              startDate: '2026-12-01',
            ),
          ],
        },
        categoriesByHousehold: const {
          'hh-1': [
            ExpenseCategoryModel(
              id: 'cat-1',
              householdId: 'hh-1',
              name: 'Alimentación',
            ),
            ExpenseCategoryModel(
              id: 'cat-2',
              householdId: 'hh-1',
              name: 'Salud',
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
              FakeDashboardGateway(expenseGateway: expenseGateway),
            ),
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      // 1. Edit remote exp-1 offline.
      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('expense_edit_exp-1')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '350',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Super semanal',
      );
      await tester.tap(find.byKey(const Key('expense_category_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salud').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      // 2. Delete remote exp-2 offline.
      await tester.drag(find.byType(ListView), const Offset(0, -120));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('expense_delete_exp-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_expense_button')));
      await tester.pumpAndSettle();

      // 3. Edit December budget offline.
      await tester.drag(find.byType(ListView), const Offset(0, 350));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit_budget_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('budget_amount_field')),
        '1200',
      );
      await tester.tap(find.byKey(const Key('save_budget_button')));
      await tester.pumpAndSettle();

      // 4. Set November budget offline and return to December.
      await tester.tap(find.byKey(const Key('expenses_prev_month_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit_budget_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('budget_amount_field')),
        '600',
      );
      await tester.tap(find.byKey(const Key('save_budget_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('expenses_current_month_button')));
      await tester.pumpAndSettle();

      // 5. Create local expense and edit it offline.
      await tester.tap(find.byKey(const Key('new_expense_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '80',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Café',
      );
      await _pickExpenseDate(tester, '20');
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      final localExpenseId = (await db.getExpensesForHousehold('hh-1'))
          .firstWhere((e) => e.description == 'Café')
          .id;

      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('expense_edit_$localExpenseId')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '120',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Café y pan',
      );
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, 300));
      await tester.pumpAndSettle();

      expect(expenseGateway.createExpenseCalls, 0);
      expect(expenseGateway.updateExpenseCalls, 0);
      expect(expenseGateway.deleteExpenseCalls, 0);
      expect(expenseGateway.setMonthlyBudgetCalls, 0);
      expect(find.text('6 cambios pendientes de sincronizar'), findsOneWidget);

      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(expenseGateway.createExpenseCalls, 1);
      expect(expenseGateway.updateExpenseCalls, 2);
      expect(expenseGateway.deleteExpenseCalls, 1);
      expect(expenseGateway.setMonthlyBudgetCalls, 2);
      expect(find.byKey(const Key('expenses_offline_banner')), findsNothing);
      expect(
        find.byKey(const Key('expenses_pending_sync_banner')),
        findsNothing,
      );
      expect(
        await db.getPendingSyncOperations(
          'hh-1',
          entityTypes: ['expense', 'budget'],
        ),
        isEmpty,
      );

      final remote = await expenseGateway.getExpensesData('hh-1');
      expect(remote.expenses.map((e) => e.id).toSet(), {'exp-1', 'srv-exp-1'});
      final remoteExp1 = remote.expenses.firstWhere((e) => e.id == 'exp-1');
      expect(remoteExp1.description, 'Super semanal');
      expect(remoteExp1.amount, 350.0);
      expect(remoteExp1.categoryId, 'cat-2');
      final remoteNew = remote.expenses.firstWhere((e) => e.id == 'srv-exp-1');
      expect(remoteNew.description, 'Café y pan');
      expect(remoteNew.amount, 120.0);

      expect(remote.budgets.length, 2);
      expect(
        remote.budgets.firstWhere((b) => b.startDate == '2026-12-01').amount,
        1200.0,
      );
      expect(
        remote.budgets.firstWhere((b) => b.startDate == '2026-11-01').amount,
        600.0,
      );

      final cachedExpenses = await db.getExpensesForHousehold('hh-1');
      expect(cachedExpenses.map((e) => e.id).toSet(), {'exp-1', 'srv-exp-1'});
      final cachedBudgets = await db.getBudgetsForHousehold('hh-1');
      expect(cachedBudgets.length, 2);
      expect(
        cachedBudgets.every((b) => !b.id.startsWith('local-budget-')),
        isTrue,
      );
      expect(
        cachedBudgets.firstWhere((b) => b.startDate == '2026-12-01').amount,
        1200.0,
      );
      expect(
        cachedBudgets.firstWhere((b) => b.startDate == '2026-11-01').amount,
        600.0,
      );

      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_budget')),
          matching: find.text('\$ 1200'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 470'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 730'),
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Super semanal'),
        150,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Super semanal'), findsOneWidget);
      expect(find.text('Café y pan'), findsOneWidget);

      // Idempotency on duplicate reconnect signal.
      connectivity.setOnline(true);
      await tester.pumpAndSettle();
      expect(expenseGateway.createExpenseCalls, 1);
      expect(expenseGateway.updateExpenseCalls, 2);
      expect(expenseGateway.deleteExpenseCalls, 1);
      expect(expenseGateway.setMonthlyBudgetCalls, 2);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_budget')),
          matching: find.text('\$ 1200'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_expenses')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_spent')),
          matching: find.text('\$ 470'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'displays 6-month history cards and switches selected period when tapping a month card',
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
        budgetsByHousehold: const {
          'hh-1': [
            ExpenseBudgetModel(
              id: 'bud-dec',
              householdId: 'hh-1',
              amount: 1000,
              period: 'MONTHLY',
              startDate: '2026-12-01',
            ),
            ExpenseBudgetModel(
              id: 'bud-oct',
              householdId: 'hh-1',
              amount: 500,
              period: 'MONTHLY',
              startDate: '2026-10-01',
            ),
          ],
        },
        expensesByHousehold: const {
          'hh-1': [
            ExpenseModel(
              id: 'exp-dec',
              householdId: 'hh-1',
              description: 'Supermercado',
              amount: 300,
              date: '2026-12-18T12:00:00.000Z',
              categoryName: 'Alimentación',
              payerId: 'user-1',
            ),
            ExpenseModel(
              id: 'exp-oct',
              householdId: 'hh-1',
              description: 'Seguro auto',
              amount: 200,
              date: '2026-10-15T12:00:00.000Z',
              categoryName: 'Transporte',
              payerId: 'user-1',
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
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('expenses_history_section')), findsOneWidget);
      for (final periodKey in [
        '2026-07',
        '2026-08',
        '2026-09',
        '2026-10',
        '2026-11',
        '2026-12',
      ]) {
        expect(
          find.byKey(Key('expenses_history_card_$periodKey')),
          findsOneWidget,
        );
      }

      final decCard = find.byKey(const Key('expenses_history_card_2026-12'));
      await tester.ensureVisible(decCard);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: decCard, matching: find.text('Dic 2026')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: decCard, matching: find.text('Activo')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: decCard, matching: find.text('30%')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: decCard, matching: find.text('1 gasto')),
        findsOneWidget,
      );

      final octCard = find.byKey(const Key('expenses_history_card_2026-10'));
      await tester.ensureVisible(octCard);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: octCard, matching: find.text('Oct 2026')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: octCard, matching: find.text('40%')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: octCard, matching: find.text('1 gasto')),
        findsOneWidget,
      );

      await tester.tap(octCard);
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, 1200));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('expenses_period_label')))
            .data,
        'Octubre 2026',
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_budget')),
          matching: find.text('\$ 500'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_spent')),
          matching: find.text('\$ 200'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_metric_available')),
          matching: find.text('\$ 300'),
        ),
        findsOneWidget,
      );
      expect(find.text('Seguro auto'), findsOneWidget);
      expect(find.text('Supermercado'), findsNothing);
    },
  );

  testWidgets(
    'displays trend and category charts with empty states and exports the selected month PDF report',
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
        members: const [
          HouseholdMemberDetails(
            memberId: 'mem-1',
            userId: 'user-1',
            email: 'ana@test.invalid',
            name: 'Ana Terán',
            role: HouseholdRole.owner,
          ),
          HouseholdMemberDetails(
            memberId: 'mem-2',
            userId: 'user-2',
            email: 'luis@test.invalid',
            name: 'Luis Pérez',
            role: HouseholdRole.member,
          ),
        ],
      );
      final expenseGateway = FakeExpenseGateway(
        budgetsByHousehold: const {
          'hh-1': [
            ExpenseBudgetModel(
              id: 'bud-dec',
              householdId: 'hh-1',
              amount: 1000,
              period: 'MONTHLY',
              startDate: '2026-12-01',
            ),
          ],
        },
        expensesByHousehold: const {
          'hh-1': [
            ExpenseModel(
              id: 'exp-nov',
              householdId: 'hh-1',
              description: 'Luz',
              amount: 200,
              date: '2026-11-10T12:00:00.000Z',
              categoryName: 'Servicios',
              payerId: 'user-1',
            ),
            ExpenseModel(
              id: 'exp-dec-1',
              householdId: 'hh-1',
              description: 'Supermercado',
              amount: 300,
              date: '2026-12-18T12:00:00.000Z',
              categoryName: 'Alimentación',
              payerId: 'user-1',
            ),
            ExpenseModel(
              id: 'exp-dec-2',
              householdId: 'hh-1',
              description: 'Farmacia',
              amount: 150,
              date: '2026-12-20T12:00:00.000Z',
              categoryName: 'Salud',
              payerId: 'user-2',
            ),
          ],
        },
      );
      final connectivity = FakeConnectivityMonitor(online: true);
      final fakeExporter = FakeExpenseReportExporter();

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
            expenseReportExporterProvider.overrideWithValue(fakeExporter),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      final verticalScroll = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first;

      await tester.scrollUntilVisible(
        find.byKey(const Key('expenses_trend_chart_card')),
        250,
        scrollable: verticalScroll,
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_trend_chart_card')),
          matching: find.byType(LineChart),
        ),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.byKey(const Key('expenses_category_chart_card')),
        250,
        scrollable: verticalScroll,
      );
      await tester.pumpAndSettle();
      final categoryCard = find.byKey(const Key('expenses_category_chart_card'));
      expect(
        find.descendant(of: categoryCard, matching: find.byType(BarChart)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: categoryCard, matching: find.text('Alimentación')),
        findsWidgets,
      );
      expect(
        find.descendant(of: categoryCard, matching: find.text('\$ 300')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: categoryCard, matching: find.text('Salud')),
        findsWidgets,
      );
      expect(
        find.descendant(of: categoryCard, matching: find.text('\$ 150')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('export_expenses_pdf_button')));
      await tester.pumpAndSettle();
      expect(fakeExporter.exportCalls, 1);
      expect(fakeExporter.lastFilename, 'reporte-gastos-2026-12.pdf');
      expect(fakeExporter.lastBytes, isNotNull);
      expect(fakeExporter.lastBytes, isNotEmpty);
      expect(latin1.decode(fakeExporter.lastBytes!.take(5).toList()), '%PDF-');

      await tester.drag(find.byType(ListView), const Offset(0, 1800));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('expenses_next_month_button')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('expenses_category_chart_card')),
        250,
        scrollable: verticalScroll,
      );
      await tester.pumpAndSettle();
      expect(find.text('Sin gastos en Enero 2027'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('expenses_trend_chart_card')),
          matching: find.byType(LineChart),
        ),
        findsOneWidget,
      );

      expenseGateway.removeExpenseExternally('hh-1', 'exp-nov');
      expenseGateway.removeExpenseExternally('hh-1', 'exp-dec-1');
      expenseGateway.removeExpenseExternally('hh-1', 'exp-dec-2');
      await tester.tap(find.byKey(const Key('expenses_refresh_button')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('expenses_trend_chart_card')),
        250,
        scrollable: verticalScroll,
      );
      await tester.pumpAndSettle();
      expect(
        find.text('No hay suficientes datos de gastos para graficar tendencias.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'registers expense with date chosen from Spanish calendar online and offline without allowing manual typing or clearing',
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
        categoriesByHousehold: const {
          'hh-1': [
            ExpenseCategoryModel(
              id: 'cat-1',
              householdId: 'hh-1',
              name: 'Alimentación',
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
              FakeDashboardGateway(expenseGateway: expenseGateway),
            ),
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      // Online creation
      await tester.tap(find.byKey(const Key('new_expense_button')));
      await tester.pumpAndSettle();

      final dateField = find.byKey(const Key('expense_date_field'));
      expect(
        find.descendant(of: dateField, matching: find.text('2026-12-20')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: dateField, matching: find.byIcon(Icons.clear)),
        findsNothing,
      );

      await tester.enterText(dateField, '99/99/9999');
      await tester.pumpAndSettle();
      expect(find.text('99/99/9999'), findsNothing);
      expect(
        find.descendant(of: dateField, matching: find.text('2026-12-20')),
        findsOneWidget,
      );

      await tester.ensureVisible(dateField);
      await tester.pumpAndSettle();
      await tester.tap(dateField);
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
        find.descendant(of: calendarDialog, matching: find.text('14')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: dateField, matching: find.text('2026-12-14')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '120',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Verdulería',
      );
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      expect(expenseGateway.createExpenseCalls, 1);
      final remoteOnline = (await expenseGateway.getExpensesData('hh-1'))
          .expenses
          .firstWhere((e) => e.description == 'Verdulería');
      expect(remoteOnline.date, '2026-12-14T12:00:00.000Z');
      final cachedOnline = (await db.getExpensesForHousehold('hh-1'))
          .firstWhere((e) => e.description == 'Verdulería');
      expect(cachedOnline.date, '2026-12-14T12:00:00.000Z');

      // Offline creation and reconnect sync
      connectivity.setOnline(false);
      await tester.tap(find.byKey(const Key('new_expense_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('expense_amount_field')),
        '65',
      );
      await tester.enterText(
        find.byKey(const Key('expense_description_field')),
        'Panadería',
      );
      await _pickExpenseDate(tester, '18');
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      expect(expenseGateway.createExpenseCalls, 1);
      expect(
        find.text('1 cambio pendiente de sincronizar'),
        findsOneWidget,
      );
      final cachedOffline = (await db.getExpensesForHousehold('hh-1'))
          .firstWhere((e) => e.description == 'Panadería');
      expect(cachedOffline.date, '2026-12-18T12:00:00.000Z');

      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      final remoteOffline = (await expenseGateway.getExpensesData('hh-1'))
          .expenses
          .firstWhere((e) => e.description == 'Panadería');
      expect(remoteOffline.date, '2026-12-18T12:00:00.000Z');
    },
  );

  testWidgets(
    'edits expense date from calendar preselected on existing expense date',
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
        expensesByHousehold: const {
          'hh-1': [
            ExpenseModel(
              id: 'exp-nov',
              householdId: 'hh-1',
              description: 'Seguro auto',
              amount: 200,
              date: '2026-11-10T12:00:00.000Z',
              categoryName: 'Alimentación',
              payerId: 'user-1',
            ),
          ],
        },
        categoriesByHousehold: const {
          'hh-1': [
            ExpenseCategoryModel(
              id: 'cat-1',
              householdId: 'hh-1',
              name: 'Alimentación',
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
              FakeDashboardGateway(expenseGateway: expenseGateway),
            ),
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_expenses')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('expenses_prev_month_button')));
      await tester.pumpAndSettle();

      final editButton = find.byKey(const Key('expense_edit_exp-nov'));
      await tester.ensureVisible(editButton);
      await tester.pumpAndSettle();
      await tester.tap(editButton);
      await tester.pumpAndSettle();

      final dateField = find.byKey(const Key('expense_date_field'));
      expect(
        find.descendant(of: dateField, matching: find.text('2026-11-10')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: dateField, matching: find.byIcon(Icons.clear)),
        findsNothing,
      );

      await tester.ensureVisible(dateField);
      await tester.pumpAndSettle();
      await tester.tap(dateField);
      await tester.pumpAndSettle();

      final calendarDialog = find.byType(DatePickerDialog);
      expect(calendarDialog, findsOneWidget);
      expect(
        find.descendant(
          of: calendarDialog,
          matching: find.textContaining(
            RegExp('noviembre', caseSensitive: false),
          ),
        ),
        findsWidgets,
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
        find.descendant(of: dateField, matching: find.text('2026-11-25')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      expect(expenseGateway.updateExpenseCalls, 1);
      final remoteUpdated = (await expenseGateway.getExpensesData('hh-1'))
          .expenses
          .firstWhere((e) => e.id == 'exp-nov');
      expect(remoteUpdated.date, '2026-11-25T12:00:00.000Z');
      final cachedUpdated = (await db.getExpensesForHousehold('hh-1'))
          .firstWhere((e) => e.id == 'exp-nov');
      expect(cachedUpdated.date, '2026-11-25T12:00:00.000Z');
    },
  );
}

Future<void> _pickExpenseDate(WidgetTester tester, String day) async {
  final field = find.byKey(const Key('expense_date_field'));
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  final calendarDialog = find.byType(DatePickerDialog);
  await tester.tap(
    find.descendant(of: calendarDialog, matching: find.text(day)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('ACEPTAR'));
  await tester.pumpAndSettle();
}
