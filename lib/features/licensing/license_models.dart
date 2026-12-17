import 'dart:convert';
import 'package:crypto/crypto.dart';

class LicenseRecord {
  final String deviceId;
  final String codeHash;
  final int keyVersion;
  final String ownerId;
  final String ownerName;
  final DateTime activatedAt;
  final bool isRevoked;

  const LicenseRecord({
    required this.deviceId,
    required this.codeHash,
    required this.keyVersion,
    this.ownerId = '',
    this.ownerName = '',
    required this.activatedAt,
    this.isRevoked = false,
  });

  Map<String, dynamic> toMap() => {
        'deviceId': deviceId,
        'codeHash': codeHash,
        'keyVersion': keyVersion,
        'ownerId': ownerId,
        'ownerName': ownerName,
        'activatedAt': activatedAt.toIso8601String(),
        'isRevoked': isRevoked,
      };

  factory LicenseRecord.fromMap(Map<String, dynamic> map) {
    return LicenseRecord(
      deviceId: map['deviceId'] as String? ?? '',
      codeHash: map['codeHash'] as String? ?? '',
      keyVersion: (map['keyVersion'] as num?)?.toInt() ?? 1,
      ownerId: map['ownerId'] as String? ?? '',
      ownerName: map['ownerName'] as String? ?? '',
      activatedAt:
          DateTime.tryParse(map['activatedAt'] as String? ?? '') ??
              DateTime.now(),
      isRevoked: map['isRevoked'] as bool? ?? false,
    );
  }

  LicenseRecord copyWith({
    String? ownerId,
    String? ownerName,
    bool? isRevoked,
  }) {
    return LicenseRecord(
      deviceId: deviceId,
      codeHash: codeHash,
      keyVersion: keyVersion,
      ownerId: ownerId ?? this.ownerId,
      ownerName: ownerName ?? this.ownerName,
      activatedAt: activatedAt,
      isRevoked: isRevoked ?? this.isRevoked,
    );
  }
}

class AdminSecretCipher {
  /// Encrypts/decrypts the admin licensing secret with a key derived from adminUid.
  static String xorCipherBase64(String plainText, String adminUid) {
    final keyBytes = sha256.convert(utf8.encode('kurotak_admin_$adminUid')).bytes;
    final inputBytes = utf8.encode(plainText);
    final out = List<int>.generate(
      inputBytes.length,
      (i) => inputBytes[i] ^ keyBytes[i % keyBytes.length],
    );
    return base64Encode(out);
  }

  static String decryptBase64(String cipherBase64, String adminUid) {
    final keyBytes = sha256.convert(utf8.encode('kurotak_admin_$adminUid')).bytes;
    final cipherBytes = base64Decode(cipherBase64);
    final out = List<int>.generate(
      cipherBytes.length,
      (i) => cipherBytes[i] ^ keyBytes[i % keyBytes.length],
    );
    return utf8.decode(out);
  }
}
