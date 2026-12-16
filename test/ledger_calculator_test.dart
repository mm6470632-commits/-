import 'package:flutter_test/flutter_test.dart';
import 'package:kurotak/core/models/app_user.dart';
import 'package:kurotak/core/models/card_denomination.dart';
import 'package:kurotak/core/models/distributor_permissions.dart';
import 'package:kurotak/core/models/grocery.dart';
import 'package:kurotak/core/models/inventory_movement.dart';
import 'package:kurotak/core/models/ledger_transaction.dart';
import 'package:kurotak/core/models/user_role.dart';
import 'package:kurotak/core/services/ledger_calculator.dart';
import 'package:kurotak/features/ledger/ledger_repository.dart';

void main() {
  late AppUser owner;
  late AppUser dist;
  late Grocery grocery;
  late InMemoryLedgerRepository repo;

  setUp(() async {
    owner = AppUser(
      uid: 'owner_1',
      name: 'المالك',
      phone: '777000001',
      email: 'owner@kurotak.app',
      role: UserRole.owner,
      createdAt: DateTime(2026, 1, 1),
    );
    dist = AppUser(
      uid: 'dist_1',
      name: 'خالد الموزع',
      phone: '777222333',
      email: 'khaled@kurotak.app',
      role: UserRole.distributor,
      debtCeiling: 5000,
      defaultGroceryCeiling: 2000,
      permissions: DistributorPermissions.allEnabled,
      createdAt: DateTime(2026, 1, 1),
    );
    grocery = Grocery(
      id: 'groc_1',
      name: 'بقالة النور',
      phone: '777444555',
      distributorId: dist.uid,
      creditCeiling: 2000,
      createdAt: DateTime(2026, 1, 1),
    );
    repo = InMemoryLedgerRepository();
    await repo.saveDenomination(
      const CardDenomination(
        id: 'd_100',
        name: 'كرت 100',
        faceValue: 100,
        distributorPrice: 90,
        groceryPrice: 95,
        ownerStock: 200,
      ),
      owner,
    );
    await repo.saveGrocery(grocery, dist);
  });

  group('Stage 2: Balances, Ceilings, Reversal & Custody', () {
    test('Computes grocery balance from credit sale, cash sale, and collection',
        () async {
      // Credit sale of 10 cards * 95 = 950
      await repo.recordTransaction(
        LedgerTransaction(
          id: 'tx_1',
          type: TransactionType.sale,
          paymentMethod: PaymentMethod.credit,
          distributorId: dist.uid,
          distributorName: dist.name,
          groceryId: grocery.id,
          groceryName: grocery.name,
          items: const [
            SaleLineItem(
              denominationId: 'd_100',
              denominationName: 'كرت 100',
              quantity: 10,
              unitPrice: 95,
            ),
          ],
          amount: 950,
          debit: 950,
          credit: 0,
          deviceTimestamp: DateTime(2026, 1, 2, 10),
        ),
        dist,
      );

      // Cash sale of 5 cards * 95 = 475 (debit=475, credit=475 -> net 0)
      await repo.recordTransaction(
        LedgerTransaction(
          id: 'tx_2',
          type: TransactionType.sale,
          paymentMethod: PaymentMethod.cash,
          distributorId: dist.uid,
          distributorName: dist.name,
          groceryId: grocery.id,
          groceryName: grocery.name,
          items: const [
            SaleLineItem(
              denominationId: 'd_100',
              denominationName: 'كرت 100',
              quantity: 5,
              unitPrice: 95,
            ),
          ],
          amount: 475,
          debit: 475,
          credit: 475,
          deviceTimestamp: DateTime(2026, 1, 2, 11),
        ),
        dist,
      );

      // Collection of 450
      await repo.recordTransaction(
        LedgerTransaction(
          id: 'tx_3',
          type: TransactionType.collection,
          paymentMethod: PaymentMethod.cash,
          distributorId: dist.uid,
          distributorName: dist.name,
          groceryId: grocery.id,
          groceryName: grocery.name,
          amount: 450,
          debit: 0,
          credit: 450,
          deviceTimestamp: DateTime(2026, 1, 2, 12),
        ),
        dist,
      );

      final summary = LedgerCalculator.computeGrocerySummary(
        repo.transactionsSnapshot,
        grocery.id,
      );
      expect(summary.totalDebit, 1425);
      expect(summary.totalCredit, 925);
      expect(summary.balance, 500);
    });

    test('Rejects online sale exceeding grocery ceiling', () async {
      final tx = LedgerTransaction(
        id: 'tx_over',
        type: TransactionType.sale,
        paymentMethod: PaymentMethod.credit,
        distributorId: dist.uid,
        distributorName: dist.name,
        groceryId: grocery.id,
        groceryName: grocery.name,
        amount: 2500,
        debit: 2500,
        credit: 0,
        deviceTimestamp: DateTime(2026, 1, 2, 13),
      );

      expect(
        () => repo.recordTransaction(
          tx,
          dist,
          isOffline: false,
          groceryCeiling: grocery.creditCeiling,
          distributorDebtCeiling: dist.debtCeiling,
          currentGroceryBalance: 0,
          currentDistributorDebt: 0,
        ),
        throwsStateError,
      );
    });

    test('Reverse entry cancels balance effect without deleting original tx',
        () async {
      final tx = await repo.recordTransaction(
        LedgerTransaction(
          id: 'tx_sale',
          type: TransactionType.sale,
          paymentMethod: PaymentMethod.credit,
          distributorId: dist.uid,
          distributorName: dist.name,
          groceryId: grocery.id,
          groceryName: grocery.name,
          items: const [
            SaleLineItem(
              denominationId: 'd_100',
              denominationName: 'كرت 100',
              quantity: 10,
              unitPrice: 95,
            ),
          ],
          amount: 950,
          debit: 950,
          credit: 0,
          deviceTimestamp: DateTime(2026, 1, 2, 14),
        ),
        dist,
      );

      final reversal = await repo.reverseTransaction(
        target: tx,
        reason: 'خطأ في الكمية',
        actor: owner,
      );

      expect(reversal.type, TransactionType.reversal);
      expect(reversal.debit, 0);
      expect(reversal.credit, 950);

      final summary = LedgerCalculator.computeGrocerySummary(
        repo.transactionsSnapshot,
        grocery.id,
      );
      expect(summary.balance, 0);
      expect(repo.transactionsSnapshot.length, 2); // Both kept!
      expect(
        repo.transactionsSnapshot.firstWhere((t) => t.id == 'tx_sale').isReversed,
        isTrue,
      );
    });

    test('Computes distributor custody: received, sold, remaining, cash on hand',
        () async {
      await repo.recordInventoryMovement(
        InventoryMovement(
          id: 'mov_1',
          denominationId: 'd_100',
          denominationName: 'كرت 100',
          distributorId: dist.uid,
          distributorName: dist.name,
          type: MovementType.issueToDistributor,
          quantity: 100,
          unitPrice: 90,
          actorId: owner.uid,
          deviceTimestamp: DateTime(2026, 1, 2, 8),
        ),
        owner,
      );

      await repo.recordTransaction(
        LedgerTransaction(
          id: 'tx_s1',
          type: TransactionType.sale,
          paymentMethod: PaymentMethod.cash,
          distributorId: dist.uid,
          distributorName: dist.name,
          groceryId: grocery.id,
          groceryName: grocery.name,
          items: const [
            SaleLineItem(
              denominationId: 'd_100',
              denominationName: 'كرت 100',
              quantity: 30,
              unitPrice: 95,
            ),
          ],
          amount: 2850,
          debit: 2850,
          credit: 2850,
          deviceTimestamp: DateTime(2026, 1, 2, 9),
        ),
        dist,
      );

      await repo.recordTransaction(
        LedgerTransaction(
          id: 'tx_remit',
          type: TransactionType.withdrawal,
          paymentMethod: PaymentMethod.cash,
          distributorId: dist.uid,
          distributorName: dist.name,
          amount: 2000,
          debit: 0,
          credit: 0,
          deviceTimestamp: DateTime(2026, 1, 2, 18),
        ),
        owner,
      );

      final movs = await repo
          .watchInventoryMovements(distributorId: dist.uid)
          .first;
      final custody = LedgerCalculator.computeDistributorCustody(
        distributorId: dist.uid,
        movements: movs,
        transactions: repo.transactionsSnapshot,
      );

      expect(custody.totalReceivedCards, 100);
      expect(custody.totalSoldCards, 30);
      expect(custody.totalRemainingCards, 70);
      expect(custody.totalCollected, 2850);
      expect(custody.totalRemittedToOwner, 2000);
      expect(custody.cashOnHand, 850);
    });
  });
}
