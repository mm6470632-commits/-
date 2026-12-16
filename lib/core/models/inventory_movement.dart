enum MovementType {
  ownerRestock('owner_restock', 'تغذية مخزون المالك'),
  issueToDistributor('issue', 'صرف للموزع'),
  returnFromDistributor('return', 'إرجاع من الموزع'),
  damaged('damaged', 'تالف');

  final String key;
  final String labelAr;
  const MovementType(this.key, this.labelAr);

  static MovementType fromKey(String? key) => MovementType.values.firstWhere(
        (m) => m.key == key,
        orElse: () => MovementType.issueToDistributor,
      );
}

class InventoryMovement {
  final String id;
  final String denominationId;
  final String denominationName;
  final String distributorId;
  final String distributorName;
  final MovementType type;
  final int quantity;
  final double unitPrice;
  final String note;
  final String actorId;
  final DateTime deviceTimestamp;
  final DateTime? serverTimestamp;

  const InventoryMovement({
    required this.id,
    required this.denominationId,
    required this.denominationName,
    required this.distributorId,
    required this.distributorName,
    required this.type,
    required this.quantity,
    required this.unitPrice,
    this.note = '',
    required this.actorId,
    required this.deviceTimestamp,
    this.serverTimestamp,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'denominationId': denominationId,
        'denominationName': denominationName,
        'distributorId': distributorId,
        'distributorName': distributorName,
        'type': type.key,
        'quantity': quantity,
        'unitPrice': unitPrice,
        'note': note,
        'actorId': actorId,
        'deviceTimestamp': deviceTimestamp.toIso8601String(),
        if (serverTimestamp != null)
          'serverTimestamp': serverTimestamp!.toIso8601String(),
      };

  factory InventoryMovement.fromMap(Map<String, dynamic> map) {
    return InventoryMovement(
      id: map['id'] as String? ?? '',
      denominationId: map['denominationId'] as String? ?? '',
      denominationName: map['denominationName'] as String? ?? '',
      distributorId: map['distributorId'] as String? ?? '',
      distributorName: map['distributorName'] as String? ?? '',
      type: MovementType.fromKey(map['type'] as String?),
      quantity: (map['quantity'] as num?)?.toInt() ?? 0,
      unitPrice: (map['unitPrice'] as num?)?.toDouble() ?? 0,
      note: map['note'] as String? ?? '',
      actorId: map['actorId'] as String? ?? '',
      deviceTimestamp:
          DateTime.tryParse(map['deviceTimestamp'] as String? ?? '') ??
              DateTime.now(),
      serverTimestamp: map['serverTimestamp'] != null
          ? DateTime.tryParse(map['serverTimestamp'].toString())
          : null,
    );
  }
}
