class FailedMessage {
  final String id;
  final String recipientPhone;
  final String recipientLabel;
  final String channel; // 'sms' or 'whatsapp'
  final String body;
  final String error;
  final String distributorId;
  final String txId;
  final DateTime createdAt;
  final int retryCount;

  const FailedMessage({
    required this.id,
    required this.recipientPhone,
    required this.recipientLabel,
    required this.channel,
    required this.body,
    required this.error,
    required this.distributorId,
    required this.txId,
    required this.createdAt,
    this.retryCount = 0,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'recipientPhone': recipientPhone,
        'recipientLabel': recipientLabel,
        'channel': channel,
        'body': body,
        'error': error,
        'distributorId': distributorId,
        'txId': txId,
        'createdAt': createdAt.toIso8601String(),
        'retryCount': retryCount,
      };

  factory FailedMessage.fromMap(Map<String, dynamic> map) {
    return FailedMessage(
      id: map['id'] as String? ?? '',
      recipientPhone: map['recipientPhone'] as String? ?? '',
      recipientLabel: map['recipientLabel'] as String? ?? '',
      channel: map['channel'] as String? ?? 'sms',
      body: map['body'] as String? ?? '',
      error: map['error'] as String? ?? '',
      distributorId: map['distributorId'] as String? ?? '',
      txId: map['txId'] as String? ?? '',
      createdAt:
          DateTime.tryParse(map['createdAt'] as String? ?? '') ?? DateTime.now(),
      retryCount: (map['retryCount'] as num?)?.toInt() ?? 0,
    );
  }

  FailedMessage copyWith({int? retryCount, String? error}) {
    return FailedMessage(
      id: id,
      recipientPhone: recipientPhone,
      recipientLabel: recipientLabel,
      channel: channel,
      body: body,
      error: error ?? this.error,
      distributorId: distributorId,
      txId: txId,
      createdAt: createdAt,
      retryCount: retryCount ?? this.retryCount,
    );
  }
}
