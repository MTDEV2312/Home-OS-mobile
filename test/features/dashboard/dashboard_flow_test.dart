import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

class FakeDashboardGateway implements DashboardGateway {
  FakeDashboardGateway({
    Map<String, DashboardSnapshot> snapshots = const {},
    this.shouldFail = false,
  }) : _snapshots = Map.of(snapshots);

  final Map<String, DashboardSnapshot> _snapshots;
  bool shouldFail;

  void setSnapshot(String householdId, DashboardSnapshot snapshot) {
    _snapshots[householdId] = snapshot;
  }

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    if (shouldFail) throw Exception('No internet');
    return _snapshots[householdId] ?? const DashboardSnapshot();
  }
}

class FakeConnectivityMonitor implements ConnectivityMonitor {
  FakeConnectivityMonitor({this.online = true});

  bool online;
  final _controller = StreamController<bool>.broadcast();

  void setOnline(bool value) {
    online = value;
    _controller.add(value);
  }

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  void dispose() {
    _controller.close();
  }
}

void main() {
  testWidgets(
    'loads online dashboard summary showing monthly metrics, pending tasks, and recent expenses and saves them to local cache',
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
      final dashboardGateway = FakeDashboardGateway(
        snapshots: const {
          'hh-1': DashboardSnapshot(
            tasks: [
              DashboardTask(
                id: 'task-1',
                householdId: 'hh-1',
                title: 'Lavar ropa',
                priority: 'HIGH',
                status: 'PENDING',
              ),
              DashboardTask(
                id: 'task-2',
                householdId: 'hh-1',
                title: 'Pagar luz',
                priority: 'URGENT',
                status: 'PENDING',
              ),
              DashboardTask(
                id: 'task-3',
                householdId: 'hh-1',
                title: 'Sacar basura',
                priority: 'LOW',
                status: 'COMPLETED',
              ),
            ],
            expenses: [
              DashboardExpense(
                id: 'exp-1',
                householdId: 'hh-1',
                description: 'Supermercado',
                amount: 120.5,
                date: '2026-12-16',
                categoryName: 'Comida',
              ),
              DashboardExpense(
                id: 'exp-2',
                householdId: 'hh-1',
                description: 'Farmacia',
                amount: 30.0,
                date: '2026-12-10',
                categoryName: 'Salud',
              ),
              DashboardExpense(
                id: 'exp-3',
                householdId: 'hh-1',
                description: 'Gasto anterior',
                amount: 999.0,
                date: '2026-11-20',
                categoryName: 'Varios',
              ),
            ],
            budgets: [
              DashboardBudget(
                id: 'bud-1',
                householdId: 'hh-1',
                amount: 500.0,
                period: 'MONTHLY',
                startDate: '2026-12-01',
              ),
            ],
          ),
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
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 16)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('2'),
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
          of: find.byKey(const Key('metric_monthly_budget')),
          matching: find.text(r'$ 500'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_spent')),
          matching: find.text(r'$ 150.50'),
        ),
        findsOneWidget,
      );

      expect(find.text('Lavar ropa'), findsOneWidget);
      expect(find.text('Pagar luz'), findsOneWidget);
      expect(find.text('Sacar basura'), findsNothing);

      expect(find.text('Supermercado'), findsOneWidget);
      expect(find.text('Farmacia'), findsOneWidget);
      expect(find.text('Gasto anterior'), findsNothing);

      expect((await db.getTasksForHousehold('hh-1')).length, 3);
      expect((await db.getExpensesForHousehold('hh-1')).length, 3);
      expect((await db.getBudgetsForHousehold('hh-1')).length, 1);
    },
  );

  testWidgets(
    'opens active household and displays cached dashboard summary with offline banner when offline',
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
      await db.replaceDashboardSnapshot(
        householdId: 'hh-1',
        tasks: [
          CachedTasksCompanion.insert(
            id: 'task-1',
            householdId: 'hh-1',
            title: 'Revisar caldera',
            priority: 'URGENT',
            status: 'PENDING',
          ),
        ],
        expenses: [
          CachedExpensesCompanion.insert(
            id: 'exp-1',
            householdId: 'hh-1',
            description: 'Panadería',
            amount: 25.0,
            date: '2026-12-16',
            categoryName: const Value('Comida'),
          ),
        ],
        budgets: [
          CachedBudgetsCompanion.insert(
            id: 'bud-1',
            householdId: 'hh-1',
            amount: 400.0,
            period: 'MONTHLY',
            startDate: '2026-12-01',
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
      final householdGateway = FakeHouseholdGateway(shouldFail: true);
      final dashboardGateway = FakeDashboardGateway(shouldFail: true);
      final connectivity = FakeConnectivityMonitor(online: false);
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
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 16)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('auth_home_screen')), findsOneWidget);
      expect(find.byKey(const Key('household_setup_screen')), findsNothing);
      expect(find.text('Casa Norte'), findsOneWidget);
      expect(find.text('Propietario'), findsOneWidget);

      expect(find.byKey(const Key('offline_banner')), findsOneWidget);
      expect(find.textContaining('Modo sin conexión'), findsOneWidget);

      expect(find.text('Revisar caldera'), findsOneWidget);
      expect(find.text('Panadería'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_budget')),
          matching: find.text(r'$ 400'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_spent')),
          matching: find.text(r'$ 25'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'switches dashboard data when changing active household without leaking data between households',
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
      final dashboardGateway = FakeDashboardGateway(
        snapshots: const {
          'hh-1': DashboardSnapshot(
            tasks: [
              DashboardTask(
                id: 'task-1',
                householdId: 'hh-1',
                title: 'Lavar auto',
                priority: 'MEDIUM',
                status: 'PENDING',
              ),
            ],
            expenses: [
              DashboardExpense(
                id: 'exp-1',
                householdId: 'hh-1',
                description: 'Ferretería',
                amount: 80.0,
                date: '2026-12-16',
              ),
            ],
            budgets: [
              DashboardBudget(
                id: 'bud-1',
                householdId: 'hh-1',
                amount: 500.0,
                period: 'MONTHLY',
                startDate: '2026-12-01',
              ),
            ],
          ),
          'hh-2': DashboardSnapshot(
            tasks: [
              DashboardTask(
                id: 'task-2',
                householdId: 'hh-2',
                title: 'Regar plantas',
                priority: 'LOW',
                status: 'PENDING',
              ),
            ],
            expenses: [
              DashboardExpense(
                id: 'exp-2',
                householdId: 'hh-2',
                description: 'Verdulería',
                amount: 40.0,
                date: '2026-12-16',
              ),
            ],
            budgets: [
              DashboardBudget(
                id: 'bud-2',
                householdId: 'hh-2',
                amount: 250.0,
                period: 'MONTHLY',
                startDate: '2026-12-01',
              ),
            ],
          ),
        },
      );
      final connectivity = FakeConnectivityMonitor(online: true);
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
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 16)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Casa Norte'), findsOneWidget);
      expect(find.text('Lavar auto'), findsOneWidget);
      expect(find.text('Ferretería'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_budget')),
          matching: find.text(r'$ 500'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_spent')),
          matching: find.text(r'$ 80'),
        ),
        findsOneWidget,
      );
      expect(find.text('Regar plantas'), findsNothing);
      expect(find.text('Verdulería'), findsNothing);

      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('household_option_hh-2')));
      await tester.pumpAndSettle();

      expect(find.text('Depto Centro'), findsOneWidget);
      expect(find.text('Regar plantas'), findsOneWidget);
      expect(find.text('Verdulería'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_budget')),
          matching: find.text(r'$ 250'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('metric_monthly_spent')),
          matching: find.text(r'$ 40'),
        ),
        findsOneWidget,
      );
      expect(find.text('Lavar auto'), findsNothing);
      expect(find.text('Ferretería'), findsNothing);

      expect(
        (await db.getTasksForHousehold('hh-1')).map((t) => t.title),
        ['Lavar auto'],
      );
      expect(
        (await db.getTasksForHousehold('hh-2')).map((t) => t.title),
        ['Regar plantas'],
      );
    },
  );

  testWidgets(
    'refreshes dashboard and updates local cache when connectivity returns or user triggers refresh',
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
      await db.replaceDashboardSnapshot(
        householdId: 'hh-1',
        tasks: [
          CachedTasksCompanion.insert(
            id: 'task-1',
            householdId: 'hh-1',
            title: 'Dato viejo',
            priority: 'MEDIUM',
            status: 'PENDING',
          ),
        ],
        expenses: [
          CachedExpensesCompanion.insert(
            id: 'exp-1',
            householdId: 'hh-1',
            description: 'Café',
            amount: 10.0,
            date: '2026-12-16',
          ),
        ],
        budgets: [
          CachedBudgetsCompanion.insert(
            id: 'bud-1',
            householdId: 'hh-1',
            amount: 400.0,
            period: 'MONTHLY',
            startDate: '2026-12-01',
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
      final dashboardGateway = FakeDashboardGateway(shouldFail: true);
      final connectivity = FakeConnectivityMonitor(online: false);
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
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 16)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('offline_banner')), findsOneWidget);
      expect(find.text('Dato viejo'), findsOneWidget);

      dashboardGateway.shouldFail = false;
      dashboardGateway.setSnapshot(
        'hh-1',
        const DashboardSnapshot(
          tasks: [
            DashboardTask(
              id: 'task-2',
              householdId: 'hh-1',
              title: 'Dato sincronizado',
              priority: 'HIGH',
              status: 'PENDING',
            ),
          ],
          expenses: [
            DashboardExpense(
              id: 'exp-2',
              householdId: 'hh-1',
              description: 'Super nuevo',
              amount: 95.0,
              date: '2026-12-16',
            ),
          ],
          budgets: [
            DashboardBudget(
              id: 'bud-2',
              householdId: 'hh-1',
              amount: 600.0,
              period: 'MONTHLY',
              startDate: '2026-12-01',
            ),
          ],
        ),
      );

      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('offline_banner')), findsNothing);
      expect(find.text('Dato sincronizado'), findsOneWidget);
      expect(find.text('Super nuevo'), findsOneWidget);
      expect(find.text('Dato viejo'), findsNothing);
      expect((await db.getTasksForHousehold('hh-1')).map((t) => t.title), [
        'Dato sincronizado',
      ]);

      dashboardGateway.setSnapshot(
        'hh-1',
        const DashboardSnapshot(
          tasks: [
            DashboardTask(
              id: 'task-3',
              householdId: 'hh-1',
              title: 'Dato actualizado manualmente',
              priority: 'LOW',
              status: 'PENDING',
            ),
          ],
        ),
      );

      await tester.tap(find.byKey(const Key('dashboard_refresh_button')));
      await tester.pumpAndSettle();

      expect(find.text('Dato actualizado manualmente'), findsOneWidget);
      expect((await db.getTasksForHousehold('hh-1')).map((t) => t.title), [
        'Dato actualizado manualmente',
      ]);
    },
  );

  testWidgets(
    'opens task detail sheet from dashboard pending tasks card and toggles completion updating dashboard metrics',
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
      final taskGateway = _MutableTaskGateway(
        tasksByHousehold: const {
          'hh-1': [
            HouseholdTask(
              id: 't-1',
              householdId: 'hh-1',
              title: 'Revisar calefón',
              description: 'Revisar piloto y presión de gas',
              priority: 'HIGH',
              status: 'PENDING',
              dueDate: '2026-12-20',
            ),
          ],
        },
      );
      final dashboardGateway = _TaskBackedDashboardGateway(taskGateway);
      final connectivity = FakeConnectivityMonitor(online: true);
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
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      final taskRow = find.byKey(const Key('dashboard_task_open_detail_t-1'));
      await tester.ensureVisible(taskRow);
      await tester.tap(taskRow);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('task_detail_sheet')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('task_detail_title'))).data,
        'Revisar calefón',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('task_detail_description')))
            .data,
        'Revisar piloto y presión de gas',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('task_detail_status'))).data,
        'Pendiente',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('task_detail_priority'))).data,
        'Alta',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('task_detail_due_date'))).data,
        '2026-12-20',
      );

      final toggleButton = find.byKey(
        const Key('task_detail_toggle_status_button'),
      );
      await tester.ensureVisible(toggleButton);
      await tester.tap(toggleButton);
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('task_detail_status'))).data,
        'Completada',
      );

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('metric_pending_tasks')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(find.text('No hay tareas pendientes.'), findsOneWidget);
    },
  );
}

class _MutableTaskGateway extends EmptyTaskGateway {
  _MutableTaskGateway({Map<String, List<HouseholdTask>> tasksByHousehold = const {}})
    : _tasks = {
        for (final entry in tasksByHousehold.entries)
          entry.key: List.of(entry.value),
      };

  final Map<String, List<HouseholdTask>> _tasks;

  @override
  Future<List<HouseholdTask>> getTasks(String householdId) async {
    return List.of(_tasks[householdId] ?? const []);
  }

  @override
  Future<HouseholdTask> updateTaskStatus({
    required String householdId,
    required String taskId,
    required String status,
  }) async {
    final list = _tasks[householdId]!;
    final index = list.indexWhere((t) => t.id == taskId);
    final updated = list[index].copyWith(status: status);
    list[index] = updated;
    return updated;
  }
}

class _TaskBackedDashboardGateway implements DashboardGateway {
  _TaskBackedDashboardGateway(this._tasks);

  final _MutableTaskGateway _tasks;

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    final list = await _tasks.getTasks(householdId);
    return DashboardSnapshot(
      tasks: [
        for (final t in list)
          DashboardTask(
            id: t.id,
            householdId: t.householdId,
            title: t.title,
            description: t.description,
            priority: t.priority,
            status: t.status,
            dueDate: t.dueDate,
            assignedTo: t.assignedTo,
            isRecurring: t.isRecurring,
            recurrenceRule: t.recurrenceRule,
          ),
      ],
    );
  }
}
