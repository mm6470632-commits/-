import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import '../../core/models/app_user.dart';
import '../../core/models/audit_log.dart';
import '../../core/models/card_denomination.dart';
import '../../core/models/grocery.dart';
import '../../core/models/inventory_movement.dart';
import '../../core/models/ledger_transaction.dart';
import '../../core/services/ledger_calculator.dart';

abstract class LedgerRepository {
  Stream<List<CardDenomination>> watchDenominations({String? networkId});
  Future<void> saveDenomination(CardDenomination denom, AppUser actor);

  Stream<List<InventoryMovement>> watchInventoryMovements({
    String? distributorId,
  });
  Future<void> recordInventoryMovement(
    InventoryMovement movement,
    AppUser actor,
  );

  Stream<List<Grocery>> watchGroceries({
    String? distributorId,
    String? networkId,
  });
  Future<void> saveGrocery(Grocery grocery, AppUser actor);

  Stream<List<LedgerTransaction>> watchTransactions({String? distributorId});
  Future<LedgerTransaction> recordTransaction(
    LedgerTransaction tx,
    AppUser actor, {
    bool isOffline = false,
    double? groceryCeiling,
    double? distributorDebtCeiling,
    double? currentGroceryBalance,
    double? currentDistributorDebt,
  });

  Future<LedgerTransaction> reverseTransaction({
    required LedgerTransaction target,
    required String reason,
    required AppUser actor,
  });

  Stream<List<AuditLog>> watchAuditLogs();
}

class FirestoreLedgerRepository implements LedgerRepository {
  final FirebaseFirestore _db;
  final Uuid _uuid = const Uuid();

  FirestoreLedgerRepository({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  @override
  Stream<List<CardDenomination>> watchDenominations({String? networkId}) {
    Query<Map<String, dynamic>> q = _db.collection('denominations');
    if (networkId != null && networkId.isNotEmpty) {
      q = q.where('networkId', isEqualTo: networkId);
    }
    return q.snapshots().map((s) {
      final list =
          s.docs.map((d) => CardDenomination.fromMap(d.data())).toList();
      list.sort((a, b) => a.faceValue.compareTo(b.faceValue));
      return list;
    });
  }

  @override
  Future<void> saveDenomination(CardDenomination denom, AppUser actor) async {
    await _db.collection('denominations').doc(denom.id).set(denom.toMap());
    await _writeAudit(
      actor: actor,
      action: 'save_denomination',
      targetId: denom.id,
      details:
          'فئة ${denom.name}: للموزع ${denom.distributorPrice}، للبقالة ${denom.groceryPrice}، مخزون ${denom.ownerStock}',
    );
  }

  @override
  Stream<List<InventoryMovement>> watchInventoryMovements({
    String? distributorId,
  }) {
    Query<Map<String, dynamic>> q = _db.collection('inventory_movements');
    if (distributorId != null) {
      q = q.where('distributorId', isEqualTo: distributorId);
    }
    return q.snapshots().map((s) {
      final list =
          s.docs.map((d) => InventoryMovement.fromMap(d.data())).toList();
      list.sort((a, b) => b.deviceTimestamp.compareTo(a.deviceTimestamp));
      return list;
    });
  }

  @override
  Future<void> recordInventoryMovement(
    InventoryMovement movement,
    AppUser actor,
  ) async {
    final batch = _db.batch();
    final movRef = _db.collection('inventory_movements').doc(movement.id);
    final movData = movement.toMap()
      ..['serverTimestamp'] = FieldValue.serverTimestamp();
    batch.set(movRef, movData);

    final denomRef =
        _db.collection('denominations').doc(movement.denominationId);
    int delta = 0;
    if (movement.type == MovementType.ownerRestock ||
        movement.type == MovementType.returnFromDistributor) {
      delta = movement.quantity;
    } else if (movement.type == MovementType.issueToDistributor ||
        movement.type == MovementType.damaged) {
      delta = -movement.quantity;
    }
    if (delta != 0) {
      batch.update(denomRef, {'ownerStock': FieldValue.increment(delta)});
    }
    await batch.commit();
    await _writeAudit(
      actor: actor,
      action: 'inventory_${movement.type.key}',
      targetId: movement.id,
      details:
          '${movement.type.labelAr}: ${movement.quantity} × ${movement.denominationName} (${movement.distributorName})',
    );
  }

  @override
  Stream<List<Grocery>> watchGroceries({
    String? distributorId,
    String? networkId,
  }) {
    Query<Map<String, dynamic>> q = _db.collection('groceries');
    if (distributorId != null) {
      q = q.where('distributorId', isEqualTo: distributorId);
    }
    if (networkId != null && networkId.isNotEmpty) {
      q = q.where('networkId', isEqualTo: networkId);
    }
    return q.snapshots().map((s) {
      final list = s.docs.map((d) => Grocery.fromMap(d.data())).toList();
      list.sort((a, b) => a.name.compareTo(b.name));
      return list;
    });
  }

  @override
  Future<void> saveGrocery(Grocery grocery, AppUser actor) async {
    await _db.collection('groceries').doc(grocery.id).set(grocery.toMap());
    await _writeAudit(
      actor: actor,
      action: 'save_grocery',
      targetId: grocery.id,
      details: 'بقالة: ${grocery.name} (سقف ${grocery.creditCeiling})',
    );
  }

  @override
  Stream<List<LedgerTransaction>> watchTransactions({String? distributorId}) {
    Query<Map<String, dynamic>> q = _db.collection('transactions');
    if (distributorId != null) {
      q = q.where('distributorId', isEqualTo: distributorId);
    }
    return q.snapshots().map((s) {
      final list =
          s.docs.map((d) => LedgerTransaction.fromMap(d.data())).toList();
      list.sort((a, b) => b.deviceTimestamp.compareTo(a.deviceTimestamp));
      return list;
    });
  }

  @override
  Future<LedgerTransaction> recordTransaction(
    LedgerTransaction tx,
    AppUser actor, {
    bool isOffline = false,
    double? groceryCeiling,
    double? distributorDebtCeiling,
    double? currentGroceryBalance,
    double? currentDistributorDebt,
  }) async {
    var finalTx = tx;
    final netNewDebt = tx.debit - tx.credit;
    if (netNewDebt > 0 &&
        groceryCeiling != null &&
        distributorDebtCeiling != null &&
        currentGroceryBalance != null &&
        currentDistributorDebt != null) {
      final breach = LedgerCalculator.checkCeilingViolation(
        currentGroceryBalance: currentGroceryBalance,
        groceryCeiling: groceryCeiling,
        currentDistributorDebt: currentDistributorDebt,
        distributorDebtCeiling: distributorDebtCeiling,
        newCreditDebitAmount: netNewDebt,
      );
      if (breach != null) {
        if (!isOffline) {
          throw StateError(breach);
        }
        finalTx = tx.copyWith(
          exceededCeilingOffline: true,
          ceilingWarningNote: breach,
        );
      }
    }

    final data = finalTx.toMap()
      ..['serverTimestamp'] = FieldValue.serverTimestamp();
    await _db.collection('transactions').doc(finalTx.id).set(data);
    await _writeAudit(
      actor: actor,
      action: 'tx_${finalTx.type.key}',
      targetId: finalTx.id,
      details:
          '${finalTx.type.labelAr} (${finalTx.groceryName}): ${finalTx.amount}',
    );
    return finalTx;
  }

  @override
  Future<LedgerTransaction> reverseTransaction({
    required LedgerTransaction target,
    required String reason,
    required AppUser actor,
  }) async {
    if (target.isReversed) {
      throw StateError('هذه العملية ملغاة بالفعل بقيد عكسي');
    }
    final reversalId = _uuid.v4();
    final reversal = LedgerCalculator.buildReversalTransaction(
      reversalId: reversalId,
      target: target,
      reason: reason,
      actorId: actor.uid,
      actorName: actor.name,
    );

    final batch = _db.batch();
    final revRef = _db.collection('transactions').doc(reversal.id);
    batch.set(
      revRef,
      reversal.toMap()..['serverTimestamp'] = FieldValue.serverTimestamp(),
    );
    final targetRef = _db.collection('transactions').doc(target.id);
    batch.update(targetRef, {
      'isReversed': true,
      'reversalTxId': reversal.id,
      'reversalReason': reason,
    });
    await batch.commit();

    await _writeAudit(
      actor: actor,
      action: 'reverse_tx',
      targetId: target.id,
      details: 'قيد عكسي للعملية ${target.id}: $reason',
    );
    return reversal;
  }

  @override
  Stream<List<AuditLog>> watchAuditLogs() {
    return _db
        .collection('audit_logs')
        .orderBy('deviceTimestamp', descending: true)
        .limit(200)
        .snapshots()
        .map((s) => s.docs.map((d) => AuditLog.fromMap(d.data())).toList());
  }

  Future<void> _writeAudit({
    required AppUser actor,
    required String action,
    required String targetId,
    required String details,
  }) async {
    final id = _uuid.v4();
    final log = AuditLog(
      id: id,
      actorId: actor.uid,
      actorName: actor.name,
      action: action,
      targetId: targetId,
      details: details,
      deviceTimestamp: DateTime.now(),
    );
    final data = log.toMap()..['serverTimestamp'] = FieldValue.serverTimestamp();
    await _db.collection('audit_logs').doc(id).set(data);
  }
}

class InMemoryLedgerRepository implements LedgerRepository {
  final Map<String, CardDenomination> _denoms = {};
  final Map<String, InventoryMovement> _movements = {};
  final Map<String, Grocery> _groceries = {};
  final Map<String, LedgerTransaction> _txs = {};
  final List<AuditLog> _audits = [];
  final _uuid = const Uuid();

  final _denomCtrl = StreamController<List<CardDenomination>>.broadcast();
  final _movCtrl = StreamController<List<InventoryMovement>>.broadcast();
  final _grocCtrl = StreamController<List<Grocery>>.broadcast();
  final _txCtrl = StreamController<List<LedgerTransaction>>.broadcast();
  final _auditCtrl = StreamController<List<AuditLog>>.broadcast();

  List<LedgerTransaction> get transactionsSnapshot => _txs.values.toList();
  List<AuditLog> get auditLogsSnapshot => List.unmodifiable(_audits);

  @override
  Stream<List<CardDenomination>> watchDenominations({String? networkId}) async* {
    yield _filterDenoms(networkId);
    yield* _denomCtrl.stream.map((_) => _filterDenoms(networkId));
  }

  List<CardDenomination> _filterDenoms(String? networkId) {
    return _denoms.values
        .where((d) =>
            networkId == null || networkId.isEmpty || d.networkId == networkId)
        .toList();
  }

  @override
  Future<void> saveDenomination(CardDenomination denom, AppUser actor) async {
    _denoms[denom.id] = denom;
    _denomCtrl.add(_denoms.values.toList());
    _addAudit(actor, 'save_denomination', denom.id, denom.name);
  }

  @override
  Stream<List<InventoryMovement>> watchInventoryMovements({
    String? distributorId,
  }) async* {
    yield _filterMovements(distributorId);
    yield* _movCtrl.stream.map((_) => _filterMovements(distributorId));
  }

  List<InventoryMovement> _filterMovements(String? distributorId) {
    return _movements.values
        .where((m) => distributorId == null || m.distributorId == distributorId)
        .toList()
      ..sort((a, b) => b.deviceTimestamp.compareTo(a.deviceTimestamp));
  }

  @override
  Future<void> recordInventoryMovement(
    InventoryMovement movement,
    AppUser actor,
  ) async {
    if (_movements.containsKey(movement.id)) return; // Idempotent
    _movements[movement.id] = movement;
    final denom = _denoms[movement.denominationId];
    if (denom != null) {
      int delta = 0;
      if (movement.type == MovementType.ownerRestock ||
          movement.type == MovementType.returnFromDistributor) {
        delta = movement.quantity;
      } else {
        delta = -movement.quantity;
      }
      _denoms[denom.id] = denom.copyWith(ownerStock: denom.ownerStock + delta);
      _denomCtrl.add(_denoms.values.toList());
    }
    _movCtrl.add(_movements.values.toList());
    _addAudit(actor, 'inventory_${movement.type.key}', movement.id,
        '${movement.quantity} ${movement.denominationName}');
  }

  @override
  Stream<List<Grocery>> watchGroceries({
    String? distributorId,
    String? networkId,
  }) async* {
    yield _filterGroceries(distributorId, networkId);
    yield* _grocCtrl.stream
        .map((_) => _filterGroceries(distributorId, networkId));
  }

  List<Grocery> _filterGroceries(String? distributorId, String? networkId) {
    return _groceries.values
        .where((g) =>
            (distributorId == null || g.distributorId == distributorId) &&
            (networkId == null || networkId.isEmpty || g.networkId == networkId))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<void> saveGrocery(Grocery grocery, AppUser actor) async {
    _groceries[grocery.id] = grocery;
    _grocCtrl.add(_groceries.values.toList());
    _addAudit(actor, 'save_grocery', grocery.id, grocery.name);
  }

  @override
  Stream<List<LedgerTransaction>> watchTransactions({
    String? distributorId,
  }) async* {
    yield _filterTxs(distributorId);
    yield* _txCtrl.stream.map((_) => _filterTxs(distributorId));
  }

  List<LedgerTransaction> _filterTxs(String? distributorId) {
    return _txs.values
        .where((t) => distributorId == null || t.distributorId == distributorId)
        .toList()
      ..sort((a, b) => b.deviceTimestamp.compareTo(a.deviceTimestamp));
  }

  @override
  Future<LedgerTransaction> recordTransaction(
    LedgerTransaction tx,
    AppUser actor, {
    bool isOffline = false,
    double? groceryCeiling,
    double? distributorDebtCeiling,
    double? currentGroceryBalance,
    double? currentDistributorDebt,
  }) async {
    // Idempotent: if tx.id already exists, return existing without duplicating
    if (_txs.containsKey(tx.id)) {
      return _txs[tx.id]!;
    }

    var finalTx = tx;
    final netNewDebt = tx.debit - tx.credit;
    if (netNewDebt > 0 &&
        groceryCeiling != null &&
        distributorDebtCeiling != null &&
        currentGroceryBalance != null &&
        currentDistributorDebt != null) {
      final breach = LedgerCalculator.checkCeilingViolation(
        currentGroceryBalance: currentGroceryBalance,
        groceryCeiling: groceryCeiling,
        currentDistributorDebt: currentDistributorDebt,
        distributorDebtCeiling: distributorDebtCeiling,
        newCreditDebitAmount: netNewDebt,
      );
      if (breach != null) {
        if (!isOffline) {
          throw StateError(breach);
        }
        finalTx = tx.copyWith(
          exceededCeilingOffline: true,
          ceilingWarningNote: breach,
        );
      }
    }

    _txs[finalTx.id] = finalTx;
    _txCtrl.add(_txs.values.toList());
    _addAudit(actor, 'tx_${finalTx.type.key}', finalTx.id,
        '${finalTx.groceryName}: ${finalTx.amount}');
    return finalTx;
  }

  /// Simulates syncing offline transactions against latest server ceilings.
  Future<List<LedgerTransaction>> syncOfflineTransactions({
    required List<LedgerTransaction> offlineBatch,
    required AppUser actor,
    required Map<String, double> groceryCeilings,
    required double distributorDebtCeiling,
  }) async {
    final synced = <LedgerTransaction>[];
    for (final tx in offlineBatch) {
      if (_txs.containsKey(tx.id)) {
        synced.add(_txs[tx.id]!);
        continue;
      }
      final grocSummary = LedgerCalculator.computeGrocerySummary(
        _txs.values.toList(),
        tx.groceryId,
      );
      final distSummary = LedgerCalculator.computeOverallSummary(
        _txs.values.toList(),
        distributorId: tx.distributorId,
      );
      final res = await recordTransaction(
        tx,
        actor,
        isOffline: true,
        groceryCeiling: groceryCeilings[tx.groceryId] ?? 0,
        distributorDebtCeiling: distributorDebtCeiling,
        currentGroceryBalance: grocSummary.balance,
        currentDistributorDebt: distSummary.balance,
      );
      synced.add(res);
    }
    return synced;
  }

  @override
  Future<LedgerTransaction> reverseTransaction({
    required LedgerTransaction target,
    required String reason,
    required AppUser actor,
  }) async {
    final currentTarget = _txs[target.id] ?? target;
    if (currentTarget.isReversed) {
      throw StateError('هذه العملية ملغاة بالفعل بقيد عكسي');
    }
    final reversal = LedgerCalculator.buildReversalTransaction(
      reversalId: _uuid.v4(),
      target: currentTarget,
      reason: reason,
      actorId: actor.uid,
      actorName: actor.name,
    );
    _txs[reversal.id] = reversal;
    _txs[currentTarget.id] = currentTarget.copyWith(
      isReversed: true,
      reversalTxId: reversal.id,
      reversalReason: reason,
    );
    _txCtrl.add(_txs.values.toList());
    _addAudit(actor, 'reverse_tx', currentTarget.id, reason);
    return reversal;
  }

  @override
  Stream<List<AuditLog>> watchAuditLogs() async* {
    yield List.unmodifiable(_audits);
    yield* _auditCtrl.stream;
  }

  void _addAudit(AppUser actor, String action, String targetId, String details) {
    _audits.insert(
      0,
      AuditLog(
        id: _uuid.v4(),
        actorId: actor.uid,
        actorName: actor.name,
        action: action,
        targetId: targetId,
        details: details,
        deviceTimestamp: DateTime.now(),
      ),
    );
    _auditCtrl.add(List.unmodifiable(_audits));
  }
}
