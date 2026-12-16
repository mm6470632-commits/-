import '../models/inventory_movement.dart';
import '../models/ledger_transaction.dart';

class AccountSummary {
  final double totalDebit;
  final double totalCredit;
  final int txCount;

  const AccountSummary({
    required this.totalDebit,
    required this.totalCredit,
    required this.txCount,
  });

  double get balance => totalDebit - totalCredit;
}

class DistributorCustodySummary {
  final Map<String, int> receivedByDenom;
  final Map<String, int> soldByDenom;
  final Map<String, int> remainingByDenom;
  final double totalSoldValue;
  final double totalCollected;
  final double totalRemittedToOwner;

  const DistributorCustodySummary({
    required this.receivedByDenom,
    required this.soldByDenom,
    required this.remainingByDenom,
    required this.totalSoldValue,
    required this.totalCollected,
    required this.totalRemittedToOwner,
  });

  int get totalReceivedCards =>
      receivedByDenom.values.fold(0, (a, b) => a + b);
  int get totalSoldCards => soldByDenom.values.fold(0, (a, b) => a + b);
  int get totalRemainingCards =>
      remainingByDenom.values.fold(0, (a, b) => a + b);

  double get cashOnHand => totalCollected - totalRemittedToOwner;
}

class LedgerCalculator {
  static AccountSummary computeGrocerySummary(
    List<LedgerTransaction> transactions,
    String groceryId,
  ) {
    double debit = 0;
    double credit = 0;
    int count = 0;
    for (final tx in transactions) {
      if (tx.groceryId != groceryId) continue;
      debit += tx.debit;
      credit += tx.credit;
      count++;
    }
    return AccountSummary(
      totalDebit: debit,
      totalCredit: credit,
      txCount: count,
    );
  }

  static AccountSummary computeOverallSummary(
    List<LedgerTransaction> transactions, {
    String? distributorId,
  }) {
    double debit = 0;
    double credit = 0;
    int count = 0;
    for (final tx in transactions) {
      if (tx.groceryId.isEmpty) continue;
      if (distributorId != null && tx.distributorId != distributorId) continue;
      debit += tx.debit;
      credit += tx.credit;
      count++;
    }
    return AccountSummary(
      totalDebit: debit,
      totalCredit: credit,
      txCount: count,
    );
  }

  /// Computes running balance for each transaction of a grocery in chronological order.
  static List<double> computeRunningBalances(
    List<LedgerTransaction> groceryTxsAsc,
  ) {
    double running = 0;
    final result = <double>[];
    for (final tx in groceryTxsAsc) {
      running += (tx.debit - tx.credit);
      result.add(running);
    }
    return result;
  }

  static DistributorCustodySummary computeDistributorCustody({
    required String distributorId,
    required List<InventoryMovement> movements,
    required List<LedgerTransaction> transactions,
  }) {
    final received = <String, int>{};
    final sold = <String, int>{};

    for (final m in movements) {
      if (m.distributorId != distributorId) continue;
      if (m.type == MovementType.issueToDistributor) {
        received[m.denominationId] =
            (received[m.denominationId] ?? 0) + m.quantity;
      } else if (m.type == MovementType.returnFromDistributor ||
          m.type == MovementType.damaged) {
        received[m.denominationId] =
            (received[m.denominationId] ?? 0) - m.quantity;
      }
    }

    double totalSoldVal = 0;
    double totalCollected = 0;
    double totalRemitted = 0;

    for (final tx in transactions) {
      if (tx.distributorId != distributorId) continue;
      if (tx.type == TransactionType.reversal) {
        // Reversal undoes cash/remittance/card effects via targetTxId handling or negative values
        continue;
      }
      if (tx.isReversed) continue;

      if (tx.type == TransactionType.sale) {
        totalSoldVal += tx.amount;
        if (tx.paymentMethod == PaymentMethod.cash) {
          totalCollected += tx.amount;
        }
        for (final item in tx.items) {
          sold[item.denominationId] =
              (sold[item.denominationId] ?? 0) + item.quantity;
        }
      } else if (tx.type == TransactionType.collection) {
        totalCollected += tx.amount;
      } else if (tx.type == TransactionType.withdrawal) {
        totalRemitted += tx.amount;
      }
    }

    final remaining = <String, int>{};
    final allDenoms = {...received.keys, ...sold.keys};
    for (final d in allDenoms) {
      remaining[d] = (received[d] ?? 0) - (sold[d] ?? 0);
    }

    return DistributorCustodySummary(
      receivedByDenom: received,
      soldByDenom: sold,
      remainingByDenom: remaining,
      totalSoldValue: totalSoldVal,
      totalCollected: totalCollected,
      totalRemittedToOwner: totalRemitted,
    );
  }

  /// Checks if a proposed credit sale would exceed grocery ceiling or distributor debt ceiling.
  /// Returns null if OK, or an Arabic error/warning message if exceeded.
  static String? checkCeilingViolation({
    required double currentGroceryBalance,
    required double groceryCeiling,
    required double currentDistributorDebt,
    required double distributorDebtCeiling,
    required double newCreditDebitAmount,
  }) {
    if (newCreditDebitAmount <= 0) return null;
    if (groceryCeiling > 0 &&
        (currentGroceryBalance + newCreditDebitAmount) > groceryCeiling) {
      return 'تجاوز سقف البقالة (${groceryCeiling.toStringAsFixed(0)})';
    }
    if (distributorDebtCeiling > 0 &&
        (currentDistributorDebt + newCreditDebitAmount) >
            distributorDebtCeiling) {
      return 'تجاوز سقف دين الموزع (${distributorDebtCeiling.toStringAsFixed(0)})';
    }
    return null;
  }

  static LedgerTransaction buildReversalTransaction({
    required String reversalId,
    required LedgerTransaction target,
    required String reason,
    required String actorId,
    required String actorName,
    DateTime? timestamp,
  }) {
    return LedgerTransaction(
      id: reversalId,
      type: TransactionType.reversal,
      paymentMethod: target.paymentMethod,
      distributorId: target.distributorId,
      distributorName: target.distributorName,
      groceryId: target.groceryId,
      groceryName: target.groceryName,
      items: target.items,
      amount: target.amount,
      debit: target.credit,
      credit: target.debit,
      note: 'قيد عكسي (#${target.id.substring(0, target.id.length >= 6 ? 6 : target.id.length)}): $reason',
      deviceTimestamp: timestamp ?? DateTime.now(),
      targetTxId: target.id,
      reversalReason: reason,
    );
  }
}
