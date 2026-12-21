import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
import 'package:home_os_mobile/features/expenses/expenses_controller.dart';

void main() {
  test(
    'computes 6-month history, chronological trend series, and selected-month category breakdown from household expenses and budgets',
    () {
      final state = ExpensesState(
        selectedYear: 2026,
        selectedMonth: 2,
        referenceDate: DateTime(2026, 2, 15),
        budgets: const [
          ExpenseBudgetModel(
            id: 'bud-feb',
            householdId: 'hh-1',
            amount: 1000,
            period: 'MONTHLY',
            startDate: '2026-02-01',
          ),
          ExpenseBudgetModel(
            id: 'bud-jan',
            householdId: 'hh-1',
            amount: 500,
            period: 'MONTHLY',
            startDate: '2026-01-01',
          ),
        ],
        expenses: const [
          ExpenseModel(
            id: 'exp-dec',
            householdId: 'hh-1',
            description: 'Super Dic',
            amount: 250,
            date: '2025-12-10T12:00:00.000Z',
            categoryName: 'Alimentación',
          ),
          ExpenseModel(
            id: 'exp-jan',
            householdId: 'hh-1',
            description: 'Alquiler',
            amount: 600,
            date: '2026-01-05T12:00:00.000Z',
            categoryName: 'Vivienda',
          ),
          ExpenseModel(
            id: 'exp-feb-1',
            householdId: 'hh-1',
            description: 'Super Feb',
            amount: 300,
            date: '2026-02-02T12:00:00.000Z',
            categoryName: 'Alimentación',
          ),
          ExpenseModel(
            id: 'exp-feb-2',
            householdId: 'hh-1',
            description: 'Verdulería',
            amount: 100,
            date: '2026-02-10T12:00:00.000Z',
            categoryName: 'Alimentación',
          ),
          ExpenseModel(
            id: 'exp-feb-3',
            householdId: 'hh-1',
            description: 'Otros gastos',
            amount: 100,
            date: '2026-02-14T12:00:00.000Z',
            categoryName: null,
          ),
        ],
      );

      final history = state.historyLast6Months;
      expect(history.length, 6);
      expect(history.map((h) => h.periodKey).toList(), [
        '2025-09',
        '2025-10',
        '2025-11',
        '2025-12',
        '2026-01',
        '2026-02',
      ]);
      expect(history.first.shortLabel, 'Sep 2025');
      expect(history.last.shortLabel, 'Feb 2026');

      final sep = history.firstWhere((h) => h.periodKey == '2025-09');
      expect(sep.spent, 0);
      expect(sep.count, 0);

      final dec = history.firstWhere((h) => h.periodKey == '2025-12');
      expect(dec.spent, 250);
      expect(dec.budget, 1000);
      expect(dec.remaining, 750);
      expect(dec.usedPercent, 25);
      expect(dec.count, 1);

      final jan = history.firstWhere((h) => h.periodKey == '2026-01');
      expect(jan.spent, 600);
      expect(jan.budget, 500);
      expect(jan.remaining, 0);
      expect(jan.usedPercent, 120);
      expect(jan.count, 1);

      final feb = history.firstWhere((h) => h.periodKey == '2026-02');
      expect(feb.spent, 500);
      expect(feb.budget, 1000);
      expect(feb.remaining, 500);
      expect(feb.usedPercent, 50);
      expect(feb.count, 3);

      expect(
        state.monthlyTrend
            .map((p) => (p.periodKey, p.shortMonth, p.total))
            .toList(),
        [
          ('2025-12', 'Dic', 250.0),
          ('2026-01', 'Ene', 600.0),
          ('2026-02', 'Feb', 500.0),
        ],
      );

      expect(
        state.categoryBreakdown
            .map((c) => (c.name, c.amount, c.percentage))
            .toList(),
        [
          ('Alimentación', 400.0, 80),
          ('Varios', 100.0, 20),
        ],
      );

      final empty = ExpensesState(
        selectedYear: 2026,
        selectedMonth: 2,
        referenceDate: DateTime(2026, 2, 15),
      );
      expect(empty.historyLast6Months.length, 6);
      expect(
        empty.historyLast6Months.every(
          (h) =>
              h.spent == 0 && h.budget == 0 && h.usedPercent == 0 && h.count == 0,
        ),
        isTrue,
      );
      expect(empty.monthlyTrend, isEmpty);
      expect(empty.categoryBreakdown, isEmpty);
    },
  );
}
