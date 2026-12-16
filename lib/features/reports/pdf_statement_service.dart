import 'dart:io';
import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../../core/models/grocery.dart';
import '../../core/models/ledger_transaction.dart';
import '../../core/services/ledger_calculator.dart';

class PdfStatementService {
  Future<Uint8List> buildGroceryStatementPdf({
    required Grocery grocery,
    required List<LedgerTransaction> transactions,
  }) async {
    final doc = pw.Document();
    final fmt = NumberFormat('#,##0.##', 'en');
    final dateFmt = DateFormat('yyyy-MM-dd HH:mm');
    final asc = [...transactions]
      ..sort((a, b) => a.deviceTimestamp.compareTo(b.deviceTimestamp));
    final running = LedgerCalculator.computeRunningBalances(asc);
    final summary = LedgerCalculator.computeGrocerySummary(
      transactions,
      grocery.id,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Kurotak - Account Statement',
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(dateFmt.format(DateTime.now())),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text('Account: ${grocery.name} (${grocery.phone})'),
          pw.Text(
            'Total Debit: ${fmt.format(summary.totalDebit)} | Total Credit: ${fmt.format(summary.totalCredit)} | Balance: ${fmt.format(summary.balance)}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: const ['Date', 'Type', 'Debit', 'Credit', 'Balance'],
            data: List.generate(asc.length, (i) {
              final tx = asc[i];
              return [
                dateFmt.format(tx.deviceTimestamp),
                tx.type.key,
                fmt.format(tx.debit),
                fmt.format(tx.credit),
                fmt.format(running[i]),
              ];
            }),
          ),
        ],
      ),
    );

    return doc.save();
  }

  Future<void> shareStatementPdf({
    required Grocery grocery,
    required List<LedgerTransaction> transactions,
  }) async {
    final bytes = await buildGroceryStatementPdf(
      grocery: grocery,
      transactions: transactions,
    );
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/statement_${grocery.id}.pdf');
    await file.writeAsBytes(bytes, flush: true);

    final summary = LedgerCalculator.computeGrocerySummary(
      transactions,
      grocery.id,
    );
    final fmt = NumberFormat('#,##0.##', 'en');
    await Share.shareXFiles(
      [XFile(file.path)],
      text:
          'كشف حساب ${grocery.name}\nعليه: ${fmt.format(summary.totalDebit)}\nله: ${fmt.format(summary.totalCredit)}\nالرصيد: ${fmt.format(summary.balance)}',
    );
  }
}
