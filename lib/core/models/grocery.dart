class Grocery {
  final String id;
  final String name;
  final String phone;
  final String whatsappPhone;
  final String address;
  final String distributorId;
  final double creditCeiling;
  final DateTime createdAt;

  const Grocery({
    required this.id,
    required this.name,
    required this.phone,
    String? whatsappPhone,
    this.address = '',
    required this.distributorId,
    this.creditCeiling = 0,
    required this.createdAt,
  }) : whatsappPhone = whatsappPhone ?? phone;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'whatsappPhone': whatsappPhone,
        'address': address,
        'distributorId': distributorId,
        'creditCeiling': creditCeiling,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Grocery.fromMap(Map<String, dynamic> map) {
    final phone = map['phone'] as String? ?? '';
    return Grocery(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      phone: phone,
      whatsappPhone: map['whatsappPhone'] as String? ?? phone,
      address: map['address'] as String? ?? '',
      distributorId: map['distributorId'] as String? ?? '',
      creditCeiling: (map['creditCeiling'] as num?)?.toDouble() ?? 0,
      createdAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Grocery copyWith({
    String? name,
    String? phone,
    String? whatsappPhone,
    String? address,
    String? distributorId,
    double? creditCeiling,
  }) {
    return Grocery(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      whatsappPhone: whatsappPhone ?? this.whatsappPhone,
      address: address ?? this.address,
      distributorId: distributorId ?? this.distributorId,
      creditCeiling: creditCeiling ?? this.creditCeiling,
      createdAt: createdAt,
    );
  }
}
