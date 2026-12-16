enum TransactionType {
  sale('sale', 'بيع كروت'),
  collection('collection', 'تحصيل'),
  withdrawal('withdrawal', 'توريد للمالك'),
  discount('discount', 'خصم'),
  reversal('reversal', 'قيد عكسي');

  final String key;
  final String labelAr;
  const TransactionType(this.key, this.labelAr);

  static TransactionType fromKey(String? key) =>
      TransactionType.values.firstWhere(
        (t) => t.key == key,
        orElse: () => TransactionType.sale,
      );
}

enum PaymentMethod {
  cash('cash', 'نقد'),
  credit('credit', 'آجل');

  final String key;
  final String labelAr;
  const PaymentMethod(this.key, this.labelAr);

  static PaymentMethod fromKey(String? key) => PaymentMethod.values.firstWhere(
        (p) => p.key == key,
        orElse: () => PaymentMethod.credit,
      );
}

class SaleLineItem {
  final String denominationId;
  final String denominationName;
  final int quantity;
  final double unitPrice;

  const SaleLineItem({
    required this.denominationId,
    required this.denominationName,
    required this.quantity,
    required this.unitPrice,
  });

  double get lineTotal => quantity * unitPrice;

  Map<String, dynamic> toMap() => {
        'denominationId': denominationId,
        'denominationName': denominationName,
        'quantity': quantity,
        'unitPrice': unitPrice,
      };

  factory SaleLineItem.fromMap(Map<String, dynamic> map) {
    return SaleLineItem(
      denominationId: map['denominationId'] as String? ?? '',
      denominationName: map['denominationName'] as String? ?? '',
      quantity: (map['quantity'] as num?)?.toInt() ?? 0,
      unitPrice: (map['unitPrice'] as num?)?.toDouble() ?? 0,
    );
  }
}

class LedgerTransaction {
  final String id;
  final TransactionType type;
  final PaymentMethod paymentMethod;
  final String distributorId;
  final String distributorName;
  final String groceryId;
  final String groceryName;
  final List<SaleLineItem> items;
  final double amount;
  final double debit;
  final double credit;
  final String note;
  final DateTime deviceTimestamp;
  final DateTime? serverTimestamp;
  final bool isReversed;
  final String? reversalTxId;
  final String? reversalReason;
  final String? targetTxId;
  final bool exceededCeilingOffline;
  final String? ceilingWarningNote;

  const LedgerTransaction({
    required this.id,
    required this.type,
    this.paymentMethod = PaymentMethod.credit,
    required this.distributorId,
    required this.distributorName,
    this.groceryId = '',
    this.groceryName = '',
    this.items = const [],
    required this.amount,
    required this.debit,
    required this.credit,
    this.note = '',
    required this.deviceTimestamp,
    this.serverTimestamp,
    this.isReversed = false,
    this.reversalTxId,
    this.reversalReason,
    this.targetTxId,
    this.exceededCeilingOffline = false,
    this.ceilingWarningNote,
  });

  String get itemsSummary {
    if (items.isEmpty) return note.isNotEmpty ? note : type.labelAr;
    return items.map((i) => '${i.denominationName}×${i.quantity}').join('، ');
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'type': type.key,
        'paymentMethod': paymentMethod.key,
        'distributorId': distributorId,
        'distributorName': distributorName,
        'groceryId': groceryId,
        'groceryName': groceryName,
        'items': items.map((i) => i.toMap()).toList(),
        'amount': amount,
        'debit': debit,
        'credit': credit,
        'note': note,
        'deviceTimestamp': deviceTimestamp.toIso8601String(),
        if (serverTimestamp != null)
          'serverTimestamp': serverTimestamp!.toIso8601String(),
        'isReversed': isReversed,
        if (reversalTxId != null) 'reversalTxId': reversalTxId,
        if (reversalReason != null) 'reversalReason': reversalReason,
        if (targetTxId != null) 'targetTxId': targetTxId,
        'exceededCeilingOffline': exceededCeilingOffline,
        if (ceilingWarningNote != null)
          'ceilingWarningNote': ceilingWarningNote,
      };

  factory LedgerTransaction.fromMap(Map<String, dynamic> map) {
    final rawItems = map['items'] as List<dynamic>? ?? [];
    return LedgerTransaction(
      id: map['id'] as String? ?? '',
      type: TransactionType.fromKey(map['type'] as String?),
      paymentMethod: PaymentMethod.fromKey(map['paymentMethod'] as String?),
      distributorId: map['distributorId'] as String? ?? '',
      distributorName: map['distributorName'] as String? ?? '',
      groceryId: map['groceryId'] as String? ?? '',
      groceryName: map['groceryName'] as String? ?? '',
      items: rawItems
          .map((e) => SaleLineItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      debit: (map['debit'] as num?)?.toDouble() ?? 0,
      credit: (map['credit'] as num?)?.toDouble() ?? 0,
      note: map['note'] as String? ?? '',
      deviceTimestamp:
          DateTime.tryParse(map['deviceTimestamp'] as String? ?? '') ??
              DateTime.now(),
      serverTimestamp: map['serverTimestamp'] != null
          ? DateTime.tryParse(map['serverTimestamp'].toString())
          : null,
      isReversed: map['isReversed'] as bool? ?? false,
      reversalTxId: map['reversalTxId'] as String?,
      reversalReason: map['reversalReason'] as String?,
      targetTxId: map['targetTxId'] as String?,
      exceededCeilingOffline: map['exceededCeilingOffline'] as bool? ?? false,
      ceilingWarningNote: map['ceilingWarningNote'] as String?,
    );
  }

  LedgerTransaction copyWith({
    bool? isReversed,
    String? reversalTxId,
    String? reversalReason,
    bool? exceededCeilingOffline,
    String? ceilingWarningNote,
  }) {
    return LedgerTransaction(
      id: id,
      type: type,
      paymentMethod: paymentMethod,
      distributorId: distributorId,
      distributorName: distributorName,
      groceryId: groceryId,
      groceryName: groceryName,
      items: items,
      amount: amount,
      debit: debit,
      credit: credit,
      note: note,
      deviceTimestamp: deviceTimestamp,
      serverTimestamp: serverTimestamp,
      isReversed: isReversed ?? this.isReversed,
      reversalTxId: reversalTxId ?? this.reversalTxId,
      reversalReason: reversalReason ?? this.reversalReason,
      targetTxId: targetTxId,
      exceededCeilingOffline:
          exceededCeilingOffline ?? this.exceededCeilingOffline,
      ceilingWarningNote: ceilingWarningNote ?? this.ceilingWarningNote,
    );
  }
}
