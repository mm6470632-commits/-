import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'license_models.dart';

class LicenseCrypto {
  /// Generates a 16-char HMAC-SHA256 activation code bound to [deviceId] and [keyVersion].
  static String generateCode({
    required String secretKey,
    required String deviceId,
    required int keyVersion,
  }) {
    final hmac = Hmac(sha256, utf8.encode(secretKey));
    final digest = hmac.convert(utf8.encode('${deviceId.trim()}:v$keyVersion'));
    final hex = digest.toString().toUpperCase().substring(0, 16);
    return '${hex.substring(0, 4)}-${hex.substring(4, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}';
  }

  static String computeCodeHash(String code) {
    final normalized = code.trim().toUpperCase();
    return sha256.convert(utf8.encode(normalized)).toString();
  }
}

abstract class LicenseRepository {
  Future<bool> isDeviceLocallyActivated(String deviceId);
  Future<void> activateDevice({
    required String deviceId,
    required String enteredCode,
    String ownerId = '',
    String ownerName = '',
  });
  Future<bool> verifyActiveLicenseOnline({
    required String deviceId,
    String? ownerId,
  });

  // Admin-only operations
  Future<void> saveAdminSecret({
    required String adminUid,
    required String newSecret,
  });
  Future<String?> loadAdminSecret(String adminUid);
  Future<int> getActiveKeyVersion();
  Future<String> issueActivationCode({
    required String adminUid,
    required String targetDeviceId,
  });
  Stream<List<LicenseRecord>> watchAllLicenses();
  Future<void> setLicenseRevoked(String deviceId, bool revoked);
  Future<void> bindLicenseToOwner({
    required String deviceId,
    required String ownerId,
    required String ownerName,
  });
}

class FirestoreLicenseRepository implements LicenseRepository {
  final FirebaseFirestore _db;
  final SharedPreferences _prefs;

  static const _prefCodeHash = 'kurotak_license_code_hash';
  static const _prefDeviceId = 'kurotak_license_device_id';
  static const _prefKeyVersion = 'kurotak_license_key_version';

  FirestoreLicenseRepository({
    FirebaseFirestore? db,
    required SharedPreferences prefs,
  })  : _db = db ?? FirebaseFirestore.instance,
        _prefs = prefs;

  @override
  Future<bool> isDeviceLocallyActivated(String deviceId) async {
    final savedDevice = _prefs.getString(_prefDeviceId);
    final savedHash = _prefs.getString(_prefCodeHash);
    return savedDevice == deviceId &&
        savedHash != null &&
        savedHash.isNotEmpty;
  }

  Future<void> _ensureSignedIn() async {
    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
  }

  @override
  Future<void> activateDevice({
    required String deviceId,
    required String enteredCode,
    String ownerId = '',
    String ownerName = '',
  }) async {
    await _ensureSignedIn();
    final doc = await _db.collection('licenses').doc(deviceId).get();
    if (!doc.exists) {
      throw StateError('لا يوجد ترخيص صادر لهذا الجهاز. تواصل مع الأدمن.');
    }
    final record = LicenseRecord.fromMap(doc.data()!);
    if (record.isRevoked) {
      throw StateError('تم سحب الترخيص لهذا الجهاز.');
    }
    final activeVer = await getActiveKeyVersion();
    if (record.keyVersion != activeVer) {
      throw StateError('كود التفعيل قديم وتم إبطاله بعد تغيير المفتاح السري.');
    }
    final enteredHash = LicenseCrypto.computeCodeHash(enteredCode);
    if (enteredHash != record.codeHash) {
      throw StateError('كود التفعيل غير صحيح أو خاص بجهاز آخر.');
    }
    if (ownerId.isNotEmpty) {
      await _db.collection('licenses').doc(deviceId).update({
        'ownerId': ownerId,
        'ownerName': ownerName,
      });
    }
    await _prefs.setString(_prefDeviceId, deviceId);
    await _prefs.setString(_prefCodeHash, enteredHash);
    await _prefs.setInt(_prefKeyVersion, record.keyVersion);
  }

  @override
  Future<bool> verifyActiveLicenseOnline({
    required String deviceId,
    String? ownerId,
  }) async {
    try {
      await _ensureSignedIn();
      final activeVer = await getActiveKeyVersion();
      DocumentSnapshot<Map<String, dynamic>>? doc;
      if (ownerId != null && ownerId.isNotEmpty) {
        final q = await _db
            .collection('licenses')
            .where('ownerId', isEqualTo: ownerId)
            .limit(1)
            .get();
        if (q.docs.isNotEmpty) {
          doc = q.docs.first;
        }
      }
      // Fallback to deviceId doc so newly-bound owners don't race with bindLicenseToOwner
      if (doc == null || !doc.exists) {
        final byDevice = await _db.collection('licenses').doc(deviceId).get();
        if (byDevice.exists) {
          doc = byDevice;
        }
      }
      if (doc == null || !doc.exists) {
        debugPrint('[LICENSE_LOG] No license doc for device=$deviceId owner=$ownerId');
        return false;
      }
      final rec = LicenseRecord.fromMap(doc.data()!);
      if (rec.isRevoked || rec.keyVersion != activeVer) {
        debugPrint('[LICENSE_LOG] License invalid: revoked=${rec.isRevoked}, ver=${rec.keyVersion} vs active=$activeVer');
        await _prefs.remove(_prefCodeHash);
        return false;
      }
      debugPrint('[LICENSE_LOG] License verified active for device=${rec.deviceId}');
      return true;
    } catch (e) {
      debugPrint('[LICENSE_LOG] Online verify error (falling back to local): $e');
      return isDeviceLocallyActivated(deviceId);
    }
  }

  @override
  Future<int> getActiveKeyVersion() async {
    final snap =
        await _db.collection('license_config').doc('active').get();
    return (snap.data()?['activeKeyVersion'] as num?)?.toInt() ?? 1;
  }

  @override
  Future<void> saveAdminSecret({
    required String adminUid,
    required String newSecret,
  }) async {
    final currentVer = await getActiveKeyVersion();
    final nextVer = currentVer + 1;
    final encrypted = AdminSecretCipher.xorCipherBase64(newSecret, adminUid);
    await _db.collection('admin_secrets').doc('licensing').set({
      'cipher': encrypted,
      'keyVersion': nextVer,
      'updatedAt': DateTime.now().toIso8601String(),
    });
    await _db.collection('license_config').doc('active').set({
      'activeKeyVersion': nextVer,
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<String?> loadAdminSecret(String adminUid) async {
    final snap =
        await _db.collection('admin_secrets').doc('licensing').get();
    final cipher = snap.data()?['cipher'] as String?;
    if (cipher == null || cipher.isEmpty) return null;
    return AdminSecretCipher.decryptBase64(cipher, adminUid);
  }

  @override
  Future<String> issueActivationCode({
    required String adminUid,
    required String targetDeviceId,
  }) async {
    final secret = await loadAdminSecret(adminUid);
    if (secret == null || secret.isEmpty) {
      throw StateError('يرجى تعيين المفتاح السري من إعدادات الأدمن أولاً.');
    }
    final ver = await getActiveKeyVersion();
    final code = LicenseCrypto.generateCode(
      secretKey: secret,
      deviceId: targetDeviceId,
      keyVersion: ver,
    );
    final rec = LicenseRecord(
      deviceId: targetDeviceId.trim(),
      codeHash: LicenseCrypto.computeCodeHash(code),
      keyVersion: ver,
      activatedAt: DateTime.now(),
    );
    await _db
        .collection('licenses')
        .doc(targetDeviceId.trim())
        .set(rec.toMap());
    return code;
  }

  @override
  Stream<List<LicenseRecord>> watchAllLicenses() {
    return _db
        .collection('licenses')
        .orderBy('activatedAt', descending: true)
        .snapshots()
        .map((s) =>
            s.docs.map((d) => LicenseRecord.fromMap(d.data())).toList());
  }

  @override
  Future<void> setLicenseRevoked(String deviceId, bool revoked) async {
    await _db.collection('licenses').doc(deviceId).update({
      'isRevoked': revoked,
    });
  }

  @override
  Future<void> bindLicenseToOwner({
    required String deviceId,
    required String ownerId,
    required String ownerName,
  }) async {
    await _db.collection('licenses').doc(deviceId).update({
      'ownerId': ownerId,
      'ownerName': ownerName,
    });
  }
}

class InMemoryLicenseRepository implements LicenseRepository {
  String? _encryptedSecret;
  int _activeKeyVersion = 1;
  final Map<String, LicenseRecord> _licenses = {};
  final Map<String, String> _localActivated = {};
  final _ctrl = StreamController<List<LicenseRecord>>.broadcast();

  @override
  Future<bool> isDeviceLocallyActivated(String deviceId) async {
    return _localActivated.containsKey(deviceId);
  }

  @override
  Future<void> activateDevice({
    required String deviceId,
    required String enteredCode,
    String ownerId = '',
    String ownerName = '',
  }) async {
    final rec = _licenses[deviceId];
    if (rec == null) {
      throw StateError('لا يوجد ترخيص صادر لهذا الجهاز');
    }
    if (rec.isRevoked) {
      throw StateError('تم سحب الترخيص');
    }
    if (rec.keyVersion != _activeKeyVersion) {
      throw StateError('كود التفعيل قديم وتم إبطاله');
    }
    final hash = LicenseCrypto.computeCodeHash(enteredCode);
    if (hash != rec.codeHash) {
      throw StateError('كود التفعيل غير صحيح');
    }
    if (ownerId.isNotEmpty) {
      _licenses[deviceId] = rec.copyWith(
        ownerId: ownerId,
        ownerName: ownerName,
      );
      _ctrl.add(_licenses.values.toList());
    }
    _localActivated[deviceId] = hash;
  }

  @override
  Future<bool> verifyActiveLicenseOnline({
    required String deviceId,
    String? ownerId,
  }) async {
    LicenseRecord? rec;
    if (ownerId != null && ownerId.isNotEmpty) {
      final matches = _licenses.values.where((l) => l.ownerId == ownerId);
      if (matches.isNotEmpty) rec = matches.first;
    }
    rec ??= _licenses[deviceId];
    if (rec == null) return false;
    if (rec.isRevoked || rec.keyVersion != _activeKeyVersion) {
      _localActivated.remove(deviceId);
      return false;
    }
    return true;
  }

  @override
  Future<int> getActiveKeyVersion() async => _activeKeyVersion;

  @override
  Future<void> saveAdminSecret({
    required String adminUid,
    required String newSecret,
  }) async {
    _activeKeyVersion++;
    _encryptedSecret = AdminSecretCipher.xorCipherBase64(newSecret, adminUid);
  }

  @override
  Future<String?> loadAdminSecret(String adminUid) async {
    if (_encryptedSecret == null) return null;
    return AdminSecretCipher.decryptBase64(_encryptedSecret!, adminUid);
  }

  @override
  Future<String> issueActivationCode({
    required String adminUid,
    required String targetDeviceId,
  }) async {
    final secret = await loadAdminSecret(adminUid);
    if (secret == null || secret.isEmpty) {
      throw StateError('المفتاح السري غير مهيأ');
    }
    final code = LicenseCrypto.generateCode(
      secretKey: secret,
      deviceId: targetDeviceId,
      keyVersion: _activeKeyVersion,
    );
    _licenses[targetDeviceId] = LicenseRecord(
      deviceId: targetDeviceId,
      codeHash: LicenseCrypto.computeCodeHash(code),
      keyVersion: _activeKeyVersion,
      activatedAt: DateTime.now(),
    );
    _ctrl.add(_licenses.values.toList());
    return code;
  }

  @override
  Stream<List<LicenseRecord>> watchAllLicenses() async* {
    yield _licenses.values.toList();
    yield* _ctrl.stream;
  }

  @override
  Future<void> setLicenseRevoked(String deviceId, bool revoked) async {
    final rec = _licenses[deviceId];
    if (rec == null) return;
    _licenses[deviceId] = rec.copyWith(isRevoked: revoked);
    if (revoked) _localActivated.remove(deviceId);
    _ctrl.add(_licenses.values.toList());
  }

  @override
  Future<void> bindLicenseToOwner({
    required String deviceId,
    required String ownerId,
    required String ownerName,
  }) async {
    final rec = _licenses[deviceId];
    if (rec == null) return;
    _licenses[deviceId] = rec.copyWith(ownerId: ownerId, ownerName: ownerName);
    _ctrl.add(_licenses.values.toList());
  }
}
