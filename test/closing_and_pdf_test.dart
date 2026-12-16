import 'package:flutter_test/flutter_test.dart';
import 'package:kurotak/core/models/grocery.dart';
import 'package:kurotak/core/models/ledger_transaction.dart';
import 'package:kurotak/features/closing/daily_closing.dart';
import 'package:kurotak/features/closing/daily_closing_repository.dart';
import 'package:kurotak/features/reports/pdf_statement_service.dart';

void main() {
  group('Stage 5: Daily Closing & PDF Statement', () {
    test('Daily closing detects discrepancy and marks difference', () async {
      final repo = InMemoryDailyClosingRepository();
      final closing = DailyClosing(
        id: 'close_1',
        distributorId: 'dist_1',
        distributorName: 'خالد',
        dateKey: '2026-12-16',
        expectedCash: 5000,
        submittedCash: 4800,
        submittedAt: DateTime(2026, 12, 16, 21),
      );
      await repo.submitClosing(closing);
      await repo.confirmClosing(closing: closing, confirmedCash: 4800);

      final updated = repo.snapshot.first;
      expect(updated.status, ClosingStatus.discrepancy);
      expect(updated.hasDifference, isTrue);
      expect(updated.difference, -200);
    });

    test('Builds non-empty PDF statement bytes for a grocery', () async {
      final pdfService = PdfStatementService();
      final bytes = await pdfService.buildGroceryStatementPdf(
        grocery: Grocery(
          id: 'g1',
          name: 'بقالة النور',
          phone: '777111222',
          distributorId: 'd1',
          createdAt: DateTime(2026, 1, 1),
        ),
        transactions: [
          LedgerTransaction(
            id: 't1',
            type: TransactionType.sale,
            distributorId: 'd1',
            distributorName: 'خالد',
            groceryId: 'g1',
            groceryName: 'بقالة النور',
            amount: 1000,
            debit: 1000,
            credit: 0,
            deviceTimestamp: DateTime(2026, 12, 16, 10),
          ),
        ],
      );
      expect(bytes.length, greaterThan(100));
    });
  });
}
