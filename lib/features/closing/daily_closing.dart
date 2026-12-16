enum ClosingStatus {
  pending('pending', 'بانتظار تأكيد المالك'),
  confirmed('confirmed', 'مؤكد ومطابق'),
  discrepancy('discrepancy', 'مؤكد مع وجود فرق');

  final String key;
  final String labelAr;
  const ClosingStatus(this.key, this.labelAr);

  static ClosingStatus fromKey(String? key) => ClosingStatus.values.firstWhere(
        (s) => s.key == key,
        orElse: () => ClosingStatus.pending,
      );
}

class DailyClosing {
  final String id;
  final String distributorId;
  final String distributorName;
  final String dateKey; // yyyy-MM-dd
  final double expectedCash;
  final double submittedCash;
  final double? confirmedCash;
  final ClosingStatus status;
  final String note;
  final DateTime submittedAt;
  final DateTime? confirmedAt;

  const DailyClosing({
    required this.id,
    required this.distributorId,
    required this.distributorName,
    required this.dateKey,
    required this.expectedCash,
    required this.submittedCash,
    this.confirmedCash,
    this.status = ClosingStatus.pending,
    this.note = '',
    required this.submittedAt,
    this.confirmedAt,
  });

  double get difference => (confirmedCash ?? submittedCash) - expectedCash;
  bool get hasDifference => difference.abs() > 0.001;

  Map<String, dynamic> toMap() => {
        'id': id,
        'distributorId': distributorId,
        'distributorName': distributorName,
        'dateKey': dateKey,
        'expectedCash': expectedCash,
        'submittedCash': submittedCash,
        if (confirmedCash != null) 'confirmedCash': confirmedCash,
        'status': status.key,
        'note': note,
        'submittedAt': submittedAt.toIso8601String(),
        if (confirmedAt != null) 'confirmedAt': confirmedAt!.toIso8601String(),
      };

  factory DailyClosing.fromMap(Map<String, dynamic> map) {
    return DailyClosing(
      id: map['id'] as String? ?? '',
      distributorId: map['distributorId'] as String? ?? '',
      distributorName: map['distributorName'] as String? ?? '',
      dateKey: map['dateKey'] as String? ?? '',
      expectedCash: (map['expectedCash'] as num?)?.toDouble() ?? 0,
      submittedCash: (map['submittedCash'] as num?)?.toDouble() ?? 0,
      confirmedCash: (map['confirmedCash'] as num?)?.toDouble(),
      status: ClosingStatus.fromKey(map['status'] as String?),
      note: map['note'] as String? ?? '',
      submittedAt:
          DateTime.tryParse(map['submittedAt'] as String? ?? '') ??
              DateTime.now(),
      confirmedAt: map['confirmedAt'] != null
          ? DateTime.tryParse(map['confirmedAt'].toString())
          : null,
    );
  }

  DailyClosing copyWith({
    double? confirmedCash,
    ClosingStatus? status,
    String? note,
    DateTime? confirmedAt,
  }) {
    return DailyClosing(
      id: id,
      distributorId: distributorId,
      distributorName: distributorName,
      dateKey: dateKey,
      expectedCash: expectedCash,
      submittedCash: submittedCash,
      confirmedCash: confirmedCash ?? this.confirmedCash,
      status: status ?? this.status,
      note: note ?? this.note,
      submittedAt: submittedAt,
      confirmedAt: confirmedAt ?? this.confirmedAt,
    );
  }
}
