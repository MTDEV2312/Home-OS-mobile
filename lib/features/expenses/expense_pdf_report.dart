import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/features/expenses/expenses_controller.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Single itemized transaction row rendered in the monthly PDF report.
class MonthlyExpenseReportRow {
  const MonthlyExpenseReportRow({
    required this.date,
    required this.category,
    required this.description,
    required this.paidBy,
    required this.amount,
  });

  final String date;
  final String category;
  final String description;
  final String paidBy;
  final double amount;
}

/// Complete payload used to render a monthly household expense PDF report.
class MonthlyExpenseReportData {
  const MonthlyExpenseReportData({
    required this.householdName,
    required this.periodLabel,
    required this.periodKey,
    required this.allocatedBudget,
    required this.totalSpent,
    required this.remainingBudget,
    required this.usedPercentage,
    required this.generatedAt,
    required this.categoryBreakdown,
    required this.expenses,
  });

  final String householdName;
  final String periodLabel;
  final String periodKey;
  final double allocatedBudget;
  final double totalSpent;
  final double remainingBudget;
  final int usedPercentage;
  final DateTime generatedAt;
  final List<CategoryBreakdownEntry> categoryBreakdown;
  final List<MonthlyExpenseReportRow> expenses;
}

/// Port for sharing or printing generated PDF bytes.
abstract class ExpenseReportExporter {
  Future<void> exportPdf({
    required Uint8List bytes,
    required String filename,
  });
}

/// Default exporter delegating to the platform share/print sheet.
class PrintingExpenseReportExporter implements ExpenseReportExporter {
  const PrintingExpenseReportExporter();

  @override
  Future<void> exportPdf({
    required Uint8List bytes,
    required String filename,
  }) async {
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }
}

/// Provides the active [ExpenseReportExporter] implementation.
final expenseReportExporterProvider = Provider<ExpenseReportExporter>(
  (ref) => const PrintingExpenseReportExporter(),
);

String _formatPdfAmount(double amount) {
  if (amount == amount.roundToDouble()) {
    return '\$ ${amount.toInt()}';
  }
  return '\$ ${amount.toStringAsFixed(2)}';
}

String _formatTimestamp(DateTime dt) {
  final d = dt.day.toString().padLeft(2, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final h = dt.hour.toString().padLeft(2, '0');
  final min = dt.minute.toString().padLeft(2, '0');
  return '$d/$m/${dt.year} $h:$min';
}

/// Generates an A4 portrait PDF report for the given monthly expense [data].
Future<Uint8List> buildMonthlyExpenseReportPdf(
  MonthlyExpenseReportData data, {
  bool compress = true,
}) async {
  final doc = pw.Document(compress: compress);

  const ink = PdfColor.fromInt(0xFF181817);
  const muted = PdfColor.fromInt(0xFF77766E);
  const line = PdfColor.fromInt(0xFFD9D8D0);
  const cardBg = PdfColor.fromInt(0xFFF5F4EF);
  const primary = PdfColor.fromInt(0xFF9D9652);
  const error = PdfColor.fromInt(0xFFC97963);
  const progressBg = PdfColor.fromInt(0xFFECEADB);

  final fillRatio = data.allocatedBudget > 0
      ? (data.totalSpent / data.allocatedBudget).clamp(0.0, 1.0)
      : 0.0;
  final progressColor = data.usedPercentage > 100 ? error : primary;

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      footer: (context) => pw.Container(
        padding: const pw.EdgeInsets.only(top: 8),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: line, width: 0.5)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'HomeOS - Sistema de Gestión del Hogar',
              style: const pw.TextStyle(fontSize: 8, color: muted),
            ),
            pw.Text(
              'Página ${context.pageNumber} de ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: muted),
            ),
          ],
        ),
      ),
      build: (context) => [
        pw.Container(height: 6, color: primary),
        pw.SizedBox(height: 14),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'HomeOS',
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                    color: ink,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Reporte de Gastos y Presupuestos',
                  style: const pw.TextStyle(fontSize: 11, color: muted),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  'Hogar: ${data.householdName.isNotEmpty ? data.householdName : 'Hogar'}',
                  style: const pw.TextStyle(fontSize: 10, color: ink),
                ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'Período: ${data.periodLabel}',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: primary,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Emitido: ${_formatTimestamp(data.generatedAt)}',
                  style: const pw.TextStyle(fontSize: 8, color: muted),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Divider(color: line, thickness: 0.7),
        pw.SizedBox(height: 12),
        pw.Row(
          children: [
            _buildKpiBox(
              label: 'Presupuesto',
              value: data.allocatedBudget > 0
                  ? _formatPdfAmount(data.allocatedBudget)
                  : '-',
              bg: cardBg,
              border: line,
              labelColor: muted,
              valueColor: ink,
            ),
            pw.SizedBox(width: 6),
            _buildKpiBox(
              label: 'Total Gastado',
              value: _formatPdfAmount(data.totalSpent),
              bg: cardBg,
              border: line,
              labelColor: muted,
              valueColor: ink,
            ),
            pw.SizedBox(width: 6),
            _buildKpiBox(
              label: 'Restante',
              value: data.allocatedBudget > 0
                  ? _formatPdfAmount(data.remainingBudget)
                  : '-',
              bg: cardBg,
              border: line,
              labelColor: muted,
              valueColor:
                  data.allocatedBudget > 0 && data.remainingBudget <= 0
                  ? error
                  : ink,
            ),
            pw.SizedBox(width: 6),
            _buildKpiBox(
              label: '% Utilizado',
              value: '${data.usedPercentage}%',
              bg: cardBg,
              border: line,
              labelColor: muted,
              valueColor: data.usedPercentage > 100 ? error : ink,
            ),
            pw.SizedBox(width: 6),
            _buildKpiBox(
              label: 'Gastos',
              value: '${data.expenses.length}',
              bg: cardBg,
              border: line,
              labelColor: muted,
              valueColor: ink,
            ),
          ],
        ),
        if (data.allocatedBudget > 0) ...[
          pw.SizedBox(height: 12),
          pw.Row(
            children: [
              pw.Text(
                'Progreso del presupuesto mensual:',
                style: const pw.TextStyle(fontSize: 8.5, color: muted),
              ),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: pw.LayoutBuilder(
                  builder: (context, constraints) {
                    final maxW = constraints?.maxWidth ?? 200;
                    return pw.Stack(
                      children: [
                        pw.Container(
                          width: maxW,
                          height: 6,
                          decoration: pw.BoxDecoration(
                            color: progressBg,
                            borderRadius: pw.BorderRadius.circular(3),
                          ),
                        ),
                        if (fillRatio > 0)
                          pw.Container(
                            width: (maxW * fillRatio).clamp(4.0, maxW),
                            height: 6,
                            decoration: pw.BoxDecoration(
                              color: progressColor,
                              borderRadius: pw.BorderRadius.circular(3),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ],
        pw.SizedBox(height: 18),
        pw.Text(
          'Desglose por Categorías',
          style: pw.TextStyle(
            fontSize: 11,
            fontWeight: pw.FontWeight.bold,
            color: ink,
          ),
        ),
        pw.SizedBox(height: 6),
        if (data.categoryBreakdown.isEmpty)
          pw.Text(
            'No hay gastos registrados en este período.',
            style: pw.TextStyle(
              fontSize: 9,
              fontStyle: pw.FontStyle.italic,
              color: muted,
            ),
          )
        else
          pw.TableHelper.fromTextArray(
            headers: const ['Categoría', 'Total Gastado', '% del Total'],
            data: [
              for (final cat in data.categoryBreakdown)
                [
                  cat.name,
                  _formatPdfAmount(cat.amount),
                  '${cat.percentage}%',
                ],
            ],
            headerStyle: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: ink),
            cellStyle: const pw.TextStyle(fontSize: 8.5, color: ink),
            rowDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: line, width: 0.4)),
            ),
            cellAlignments: const {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
            },
          ),
        pw.SizedBox(height: 18),
        pw.Text(
          'Listado Detallado de Gastos',
          style: pw.TextStyle(
            fontSize: 11,
            fontWeight: pw.FontWeight.bold,
            color: ink,
          ),
        ),
        pw.SizedBox(height: 6),
        if (data.expenses.isEmpty)
          pw.Text(
            'No hay transacciones registradas para este mes.',
            style: pw.TextStyle(
              fontSize: 9,
              fontStyle: pw.FontStyle.italic,
              color: muted,
            ),
          )
        else
          pw.TableHelper.fromTextArray(
            headers: const [
              'Fecha',
              'Categoría',
              'Descripción',
              'Pagado por',
              'Monto',
            ],
            data: [
              for (final row in data.expenses)
                [
                  row.date,
                  row.category.isNotEmpty ? row.category : 'Varios',
                  row.description.isNotEmpty
                      ? row.description
                      : 'Sin descripción',
                  row.paidBy.isNotEmpty ? row.paidBy : '-',
                  _formatPdfAmount(row.amount),
                ],
            ],
            headerStyle: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: ink),
            cellStyle: const pw.TextStyle(fontSize: 8.5, color: ink),
            rowDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: line, width: 0.4)),
            ),
            cellAlignments: const {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerLeft,
              2: pw.Alignment.centerLeft,
              3: pw.Alignment.centerLeft,
              4: pw.Alignment.centerRight,
            },
          ),
      ],
    ),
  );

  return doc.save();
}

pw.Widget _buildKpiBox({
  required String label,
  required String value,
  required PdfColor bg,
  required PdfColor border,
  required PdfColor labelColor,
  required PdfColor valueColor,
}) {
  return pw.Expanded(
    child: pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: pw.BoxDecoration(
        color: bg,
        border: pw.Border.all(color: border, width: 0.6),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(fontSize: 7.5, color: labelColor),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: valueColor,
            ),
          ),
        ],
      ),
    ),
  );
}
