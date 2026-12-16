class AuditLog {
  final String id;
  final String actorId;
  final String actorName;
  final String action;
  final String targetId;
  final String details;
  final DateTime deviceTimestamp;
  final DateTime? serverTimestamp;

  const AuditLog({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.action,
    required this.targetId,
    required this.details,
    required this.deviceTimestamp,
    this.serverTimestamp,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'actorId': actorId,
        'actorName': actorName,
        'action': action,
        'targetId': targetId,
        'details': details,
        'deviceTimestamp': deviceTimestamp.toIso8601String(),
        if (serverTimestamp != null)
          'serverTimestamp': serverTimestamp!.toIso8601String(),
      };

  factory AuditLog.fromMap(Map<String, dynamic> map) {
    return AuditLog(
      id: map['id'] as String? ?? '',
      actorId: map['actorId'] as String? ?? '',
      actorName: map['actorName'] as String? ?? '',
      action: map['action'] as String? ?? '',
      targetId: map['targetId'] as String? ?? '',
      details: map['details'] as String? ?? '',
      deviceTimestamp:
          DateTime.tryParse(map['deviceTimestamp'] as String? ?? '') ??
              DateTime.now(),
      serverTimestamp: map['serverTimestamp'] != null
          ? DateTime.tryParse(map['serverTimestamp'].toString())
          : null,
    );
  }
}
