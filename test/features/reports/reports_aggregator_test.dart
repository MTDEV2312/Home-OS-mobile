import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_gateway.dart';
import 'package:home_os_mobile/features/reports/reports_aggregator.dart';
import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';

void main() {
  test(
    'computes household report metrics, period filtering, monthly series, top shopping items, and CSV payload',
    () {
      final referenceDate = DateTime(2026, 12, 20);
      const expenses = [
        ExpenseModel(
          id: 'e1',
          householdId: 'hh-1',
          description: 'Supermercado "Central"',
          amount: 300.0,
          date: '2026-12-10',
        ),
        ExpenseModel(
          id: 'e2',
          householdId: 'hh-1',
          description: 'Luz',
          amount: 100.0,
          date: '2026-11-05',
        ),
        ExpenseModel(
          id: 'e3',
          householdId: 'hh-1',
          description: 'Gas',
          amount: 200.0,
          date: '2026-08-15',
        ),
        ExpenseModel(
          id: 'e4',
          householdId: 'hh-1',
          description: 'Seguro Anual',
          amount: 600.0,
          date: '2026-02-01',
        ),
      ];
      const budgets = [
        ExpenseBudgetModel(
          id: 'b1',
          householdId: 'hh-1',
          amount: 500.0,
          period: 'MONTHLY',
          startDate: '2026-11-01',
        ),
        ExpenseBudgetModel(
          id: 'b2',
          householdId: 'hh-1',
          amount: 800.0,
          period: 'MONTHLY',
          startDate: '2026-12-01',
        ),
      ];
      const tasks = [
        HouseholdTask(
          id: 't1',
          householdId: 'hh-1',
          title: 'Limpiar filtro',
          status: 'COMPLETED',
          dueDate: '2026-12-12',
        ),
        HouseholdTask(
          id: 't2',
          householdId: 'hh-1',
          title: 'Pagar internet',
          status: 'PENDING',
          dueDate: '2026-12-18',
        ),
        HouseholdTask(
          id: 't3',
          householdId: 'hh-1',
          title: 'Podar jardín',
          status: 'COMPLETED',
          dueDate: '2026-08-10',
        ),
        HouseholdTask(
          id: 't4',
          householdId: 'hh-1',
          title: 'Pintar reja',
          status: 'PENDING',
          dueDate: '2026-03-01',
        ),
      ];
      const shoppingItems = [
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
          itemName: 'leche ',
        ),
        ShoppingItemModel(
          id: 's3',
          listId: 'l1',
          householdId: 'hh-1',
          itemName: 'Leche',
        ),
        ShoppingItemModel(
          id: 's4',
          listId: 'l1',
          householdId: 'hh-1',
          itemName: 'Pan',
        ),
        ShoppingItemModel(
          id: 's5',
          listId: 'l1',
          householdId: 'hh-1',
          itemName: 'Pan',
        ),
        ShoppingItemModel(
          id: 's6',
          listId: 'l1',
          householdId: 'hh-1',
          itemName: 'Huevos',
        ),
        ShoppingItemModel(
          id: 's7',
          listId: 'l1',
          householdId: 'hh-1',
          itemName: 'Café',
        ),
        ShoppingItemModel(
          id: 's8',
          listId: 'l1',
          householdId: 'hh-1',
          itemName: 'Arroz',
        ),
        ShoppingItemModel(
          id: 's9',
          listId: 'l1',
          householdId: 'hh-1',
          itemName: 'Sal',
        ),
      ];
      const assets = [
        AssetModel(
          id: 'a1',
          householdId: 'hh-1',
          name: 'Caldera',
          category: AssetCategory.appliance,
        ),
        AssetModel(
          id: 'a2',
          householdId: 'hh-1',
          name: 'Auto',
          category: AssetCategory.vehicle,
        ),
      ];

      final summary6m = buildHouseholdReportSummary(
        period: ReportPeriod.sixMonths,
        referenceDate: referenceDate,
        expenses: expenses,
        budgets: budgets,
        tasks: tasks,
        shoppingItems: shoppingItems,
        assets: assets,
      );

      expect(summary6m.expensesCount, 3);
      expect(summary6m.totalSpent, 600.0);
      expect(summary6m.avgMonthlySpend, 200.0);
      expect(summary6m.budgetTotal, 800.0);
      expect(summary6m.monthlySpend.map((p) => p.label), ['Ago', 'Nov', 'Dic']);
      expect(summary6m.monthlySpend.map((p) => p.total), [200.0, 100.0, 300.0]);
      expect(summary6m.monthlySpend.map((p) => p.budget), [800.0, 800.0, 800.0]);
      expect(summary6m.completedTasksCount, 2);
      expect(summary6m.totalTasksCount, 3);
      expect(summary6m.taskCompletionPercent, 67);
      expect(summary6m.monthlyTasks.map((p) => p.label), ['Ago', 'Dic']);
      expect(summary6m.monthlyTasks.map((p) => p.total), [1, 2]);
      expect(summary6m.monthlyTasks.map((p) => p.completed), [1, 1]);
      expect(summary6m.assetsCount, 2);
      expect(summary6m.shoppingItemsCount, 9);
      expect(summary6m.topShoppingItems, hasLength(5));
      expect(
        summary6m.topShoppingItems.map((i) => (i.name, i.count)).toList(),
        [
          ('Leche', 3),
          ('Pan', 2),
          ('Arroz', 1),
          ('Café', 1),
          ('Huevos', 1),
        ],
      );
      expect(summary6m.hasExportableData, isTrue);

      final summary3m = buildHouseholdReportSummary(
        period: ReportPeriod.threeMonths,
        referenceDate: referenceDate,
        expenses: expenses,
        budgets: budgets,
        tasks: tasks,
        shoppingItems: shoppingItems,
        assets: assets,
      );
      expect(summary3m.expensesCount, 2);
      expect(summary3m.totalSpent, 400.0);
      expect(summary3m.avgMonthlySpend, 200.0);
      expect(summary3m.completedTasksCount, 1);
      expect(summary3m.totalTasksCount, 2);
      expect(summary3m.taskCompletionPercent, 50);

      final summary1y = buildHouseholdReportSummary(
        period: ReportPeriod.oneYear,
        referenceDate: referenceDate,
        expenses: expenses,
        budgets: budgets,
        tasks: tasks,
        shoppingItems: shoppingItems,
        assets: assets,
      );
      expect(summary1y.expensesCount, 4);
      expect(summary1y.totalSpent, 1200.0);
      expect(summary1y.avgMonthlySpend, 300.0);
      expect(summary1y.completedTasksCount, 2);
      expect(summary1y.totalTasksCount, 4);
      expect(summary1y.taskCompletionPercent, 50);

      final csv = buildHouseholdReportCsv(summary3m);
      final lines = csv.split('\n');
      expect(lines.first, 'Tipo,Descripcion,Monto/Estado,Fecha');
      expect(csv, contains('Gasto,"Supermercado ""Central""",300.0,2026-12-10'));
      expect(csv, contains('Gasto,"Luz",100.0,2026-11-05'));
      expect(csv, contains('Tarea,"Limpiar filtro",COMPLETED,2026-12-12'));
      expect(csv, isNot(contains('Seguro Anual')));

      final empty = buildHouseholdReportSummary(
        period: ReportPeriod.sixMonths,
        referenceDate: referenceDate,
        expenses: const [],
        budgets: const [],
        tasks: const [],
        shoppingItems: const [],
        assets: const [],
      );
      expect(empty.hasExportableData, isFalse);
      expect(empty.avgMonthlySpend, 0.0);
      expect(empty.taskCompletionPercent, 0);
      expect(empty.monthlySpend, isEmpty);
      expect(empty.monthlyTasks, isEmpty);
      expect(empty.topShoppingItems, isEmpty);
    },
  );
}
