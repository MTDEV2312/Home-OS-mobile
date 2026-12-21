import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/expenses/expense_pdf_report.dart';
import 'package:home_os_mobile/features/expenses/expenses_controller.dart';

String _extractPdfText(String raw) {
  final tjBlocks = RegExp(r'\[([^\]]*)\]TJ').allMatches(raw);
  final words = <String>[];
  for (final block in tjBlocks) {
    for (final part in RegExp(r'\(([^()]*)\)').allMatches(block.group(1)!)) {
      words.add(part.group(1)!);
    }
  }
  return words.join(' ');
}

void main() {
  test(
    'generates a valid PDF monthly expense report with household summary, category breakdown, and itemized transactions',
    () async {
      final data = MonthlyExpenseReportData(
        householdName: 'Casa Norte',
        periodLabel: 'Diciembre 2026',
        periodKey: '2026-12',
        allocatedBudget: 1000,
        totalSpent: 450,
        remainingBudget: 550,
        usedPercentage: 45,
        generatedAt: DateTime(2026, 12, 20, 14, 30),
        categoryBreakdown: const [
          CategoryBreakdownEntry(
            name: 'Alimentación',
            amount: 300,
            percentage: 67,
          ),
          CategoryBreakdownEntry(
            name: 'Salud',
            amount: 150,
            percentage: 33,
          ),
        ],
        expenses: const [
          MonthlyExpenseReportRow(
            date: '18/12/2026',
            category: 'Alimentación',
            description: 'Supermercado',
            paidBy: 'Ana Terán',
            amount: 300,
          ),
          MonthlyExpenseReportRow(
            date: '20/12/2026',
            category: 'Salud',
            description: 'Farmacia',
            paidBy: 'Luis Pérez',
            amount: 150,
          ),
        ],
      );

      final uncompressed = await buildMonthlyExpenseReportPdf(
        data,
        compress: false,
      );
      final raw = latin1.decode(uncompressed);
      final text = _extractPdfText(raw);

      expect(raw.startsWith('%PDF-'), isTrue);
      expect(raw.contains('%%EOF'), isTrue);
      expect(text.contains('HomeOS'), isTrue);
      expect(text.contains('Casa Norte'), isTrue);
      expect(text.contains('Diciembre 2026'), isTrue);
      expect(text.contains('\$ 1000'), isTrue);
      expect(text.contains('\$ 450'), isTrue);
      expect(text.contains('\$ 550'), isTrue);
      expect(text.contains('45%'), isTrue);
      expect(text.contains('Supermercado'), isTrue);
      expect(text.contains('Farmacia'), isTrue);
      expect(text.contains('Luis'), isTrue);

      final compressed = await buildMonthlyExpenseReportPdf(data);
      expect(compressed, isNotEmpty);
      expect(latin1.decode(compressed.take(5).toList()), '%PDF-');

      final emptyBytes = await buildMonthlyExpenseReportPdf(
        MonthlyExpenseReportData(
          householdName: 'Casa Norte',
          periodLabel: 'Enero 2027',
          periodKey: '2027-01',
          allocatedBudget: 0,
          totalSpent: 0,
          remainingBudget: 0,
          usedPercentage: 0,
          generatedAt: DateTime(2027, 1, 10, 9, 0),
          categoryBreakdown: const [],
          expenses: const [],
        ),
        compress: false,
      );
      final emptyRaw = latin1.decode(emptyBytes);
      final emptyText = _extractPdfText(emptyRaw);
      expect(emptyRaw.startsWith('%PDF-'), isTrue);
      expect(emptyText.contains('No hay gastos registrados en este'), isTrue);
    },
  );
}
