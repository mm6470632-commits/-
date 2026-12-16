import 'package:flutter_test/flutter_test.dart';
import 'package:kurotak/core/models/app_user.dart';
import 'package:kurotak/core/models/distributor_permissions.dart';
import 'package:kurotak/core/models/grocery.dart';
import 'package:kurotak/core/models/ledger_transaction.dart';
import 'package:kurotak/core/models/user_role.dart';
import 'package:kurotak/core/services/ledger_calculator.dart';
import 'package:kurotak/features/backup/google_drive_backup_service.dart';
import 'package:kurotak/features/ledger/ledger_repository.dart';

void main() {
  group('Stage 3: Offline-first Sync, Idempotency & Ceiling Breach', () {
    test('Offline sale succeeds and duplicate UUID sync does not double-count',
        () async {
      final repo = InMemoryLedgerRepository();
      final dist = AppUser(
        uid: 'dist_1',
        name: 'موزع 1',
        phone: '777111111',
        email: 'd1@kurotak.app',
        role: UserRole.distributor,
        debtCeiling: 5000,
        permissions: DistributorPermissions.allEnabled,
        createdAt: DateTime(2026, 1, 1),
      );
      final grocery = Grocery(
        id: 'g_1',
        name: 'بقالة السلام',
        phone: '777222222',
        distributorId: dist.uid,
        creditCeiling: 1000,
        createdAt: DateTime(2026, 1, 1),
      );
      await repo.saveGrocery(grocery, dist);

      final offlineTx = LedgerTransaction(
        id: 'uuid-offline-001',
        type: TransactionType.sale,
        paymentMethod: PaymentMethod.credit,
        distributorId: dist.uid,
        distributorName: dist.name,
        groceryId: grocery.id,
        groceryName: grocery.name,
        amount: 600,
        debit: 600,
        credit: 0,
        deviceTimestamp: DateTime(2026, 1, 3, 10),
      );

      // Sync twice with the same UUID
      await repo.syncOfflineTransactions(
        offlineBatch: [offlineTx, offlineTx],
        actor: dist,
        groceryCeilings: {grocery.id: grocery.creditCeiling},
        distributorDebtCeiling: dist.debtCeiling,
      );

      final summary = LedgerCalculator.computeGrocerySummary(
        repo.transactionsSnapshot,
        grocery.id,
      );
      expect(repo.transactionsSnapshot.length, 1);
      expect(summary.balance, 600);
    });

    test('Offline sale exceeding ceiling upon sync is flagged for Owner',
        () async {
      final repo = InMemoryLedgerRepository();
      final dist = AppUser(
        uid: 'dist_1',
        name: 'موزع 1',
        phone: '777111111',
        email: 'd1@kurotak.app',
        role: UserRole.distributor,
        debtCeiling: 5000,
        permissions: DistributorPermissions.allEnabled,
        createdAt: DateTime(2026, 1, 1),
      );
      final grocery = Grocery(
        id: 'g_1',
        name: 'بقالة السلام',
        phone: '777222222',
        distributorId: dist.uid,
        creditCeiling: 1000,
        createdAt: DateTime(2026, 1, 1),
      );

      final tx1 = LedgerTransaction(
        id: 'uuid-1',
        type: TransactionType.sale,
        paymentMethod: PaymentMethod.credit,
        distributorId: dist.uid,
        distributorName: dist.name,
        groceryId: grocery.id,
        groceryName: grocery.name,
        amount: 700,
        debit: 700,
        credit: 0,
        deviceTimestamp: DateTime(2026, 1, 3, 10),
      );
      final tx2 = LedgerTransaction(
        id: 'uuid-2',
        type: TransactionType.sale,
        paymentMethod: PaymentMethod.credit,
        distributorId: dist.uid,
        distributorName: dist.name,
        groceryId: grocery.id,
        groceryName: grocery.name,
        amount: 500,
        debit: 500,
        credit: 0,
        deviceTimestamp: DateTime(2026, 1, 3, 11),
      );

      final synced = await repo.syncOfflineTransactions(
        offlineBatch: [tx1, tx2],
        actor: dist,
        groceryCeilings: {grocery.id: grocery.creditCeiling},
        distributorDebtCeiling: dist.debtCeiling,
      );

      expect(synced[0].exceededCeilingOffline, isFalse);
      expect(synced[1].exceededCeilingOffline, isTrue);
      expect(synced[1].ceilingWarningNote, contains('تجاوز سقف البقالة'));
    });

    test('Google Drive backup JSON round-trip preserves transactions', () {
      final payload = KurotakBackupPayload(
        exportedAt: DateTime(2026, 1, 3),
        denominations: const [],
        movements: const [],
        groceries: [
          Grocery(
            id: 'g1',
            name: 'بقالة الأمل',
            phone: '777000111',
            distributorId: 'd1',
            createdAt: DateTime(2026, 1, 1),
          ),
        ],
        transactions: [
          LedgerTransaction(
            id: 't1',
            type: TransactionType.sale,
            distributorId: 'd1',
            distributorName: 'موزع',
            groceryId: 'g1',
            groceryName: 'بقالة الأمل',
            amount: 500,
            debit: 500,
            credit: 0,
            deviceTimestamp: DateTime(2026, 1, 3),
          ),
        ],
      );

      final json = payload.toJsonString();
      final decoded = KurotakBackupPayload.fromJsonString(json);
      expect(decoded.groceries.length, 1);
      expect(decoded.transactions.length, 1);
      expect(decoded.transactions.first.id, 't1');
    });
  });
}
