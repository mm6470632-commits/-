class CardDenomination {
  final String id;
  final String networkId;
  final String name;
  final double faceValue;
  final double distributorPrice;
  final double groceryPrice;
  final int ownerStock;
  final int lowStockThreshold;
  final bool isActive;

  const CardDenomination({
    required this.id,
    this.networkId = 'default',
    required this.name,
    required this.faceValue,
    required this.distributorPrice,
    required this.groceryPrice,
    this.ownerStock = 0,
    this.lowStockThreshold = 20,
    this.isActive = true,
  });

  bool get isLowStock => ownerStock <= lowStockThreshold;

  Map<String, dynamic> toMap() => {
        'id': id,
        'networkId': networkId,
        'name': name,
        'faceValue': faceValue,
        'distributorPrice': distributorPrice,
        'groceryPrice': groceryPrice,
        'ownerStock': ownerStock,
        'lowStockThreshold': lowStockThreshold,
        'isActive': isActive,
      };

  factory CardDenomination.fromMap(Map<String, dynamic> map) {
    return CardDenomination(
      id: map['id'] as String? ?? '',
      networkId: map['networkId'] as String? ?? 'default',
      name: map['name'] as String? ?? '',
      faceValue: (map['faceValue'] as num?)?.toDouble() ?? 0,
      distributorPrice: (map['distributorPrice'] as num?)?.toDouble() ?? 0,
      groceryPrice: (map['groceryPrice'] as num?)?.toDouble() ?? 0,
      ownerStock: (map['ownerStock'] as num?)?.toInt() ?? 0,
      lowStockThreshold: (map['lowStockThreshold'] as num?)?.toInt() ?? 20,
      isActive: map['isActive'] as bool? ?? true,
    );
  }

  CardDenomination copyWith({
    String? networkId,
    String? name,
    double? faceValue,
    double? distributorPrice,
    double? groceryPrice,
    int? ownerStock,
    int? lowStockThreshold,
    bool? isActive,
  }) {
    return CardDenomination(
      id: id,
      networkId: networkId ?? this.networkId,
      name: name ?? this.name,
      faceValue: faceValue ?? this.faceValue,
      distributorPrice: distributorPrice ?? this.distributorPrice,
      groceryPrice: groceryPrice ?? this.groceryPrice,
      ownerStock: ownerStock ?? this.ownerStock,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      isActive: isActive ?? this.isActive,
    );
  }
}
