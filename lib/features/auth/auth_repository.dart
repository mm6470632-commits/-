import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../../core/models/app_user.dart';
import '../../core/models/distributor_permissions.dart';
import '../../core/models/user_role.dart';

class PasswordHasher {
  static String hash(String username, String password) {
    final normalized = username.trim().toLowerCase();
    final bytes = utf8.encode('kurotak_v1:$normalized:$password');
    return sha256.convert(bytes).toString();
  }
}

abstract class AuthRepository {
  Stream<AppUser?> watchCurrentUser();
  Future<AppUser?> signIn(String identifier, String password, {String deviceId = ''});
  Future<AppUser> signInAsAdminDirect();
  Future<void> signOut();
  Future<AppUser> registerOwner({
    required String name,
    required String phone,
    required String email,
    required String password,
    String deviceId = '',
  });
  Future<AppUser> createDistributorAccount({
    required String name,
    required String phone,
    required String username,
    required String password,
    required String ownerId,
    String networkId = 'default',
    required double debtCeiling,
    required double defaultGroceryCeiling,
    required DistributorPermissions permissions,
  });
  Stream<List<AppUser>> watchDistributors({String? ownerId, String? networkId});
  Stream<List<AppUser>> watchOwners();
  Future<void> updateDistributor(AppUser distributor);
  Future<void> unlockUser(String uid);
}

class FirebaseAuthRepository implements AuthRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final _localSessionCtrl = StreamController<AppUser?>.broadcast();
  AppUser? _localDistributorSession;

  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? db,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseFirestore.instance;

  @override
  Stream<AppUser?> watchCurrentUser() {
    late final StreamController<AppUser?> out;
    StreamSubscription<User?>? authSub;
    StreamSubscription<AppUser?>? localSub;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? docSub;

    void listenUserDoc(String uid, {AppUser? fallback}) {
      docSub?.cancel();
      docSub = _db.collection('users').doc(uid).snapshots().listen(
        (snap) {
          final data = snap.data();
          if (data == null) {
            debugPrint('[AUTH_LOG] users/$uid doc missing');
            out.add(fallback);
          } else {
            final user = AppUser.fromMap(data);
            debugPrint('[AUTH_LOG] Loaded user ${user.name} role=${user.role.key}');
            out.add(user);
          }
        },
        onError: (Object e) {
          debugPrint('[AUTH_LOG] Firestore read error on users/$uid: $e');
          if (fallback != null) {
            out.add(fallback);
          } else {
            out.addError(e);
          }
        },
      );
    }

    out = StreamController<AppUser?>(
      onListen: () {
        if (_localDistributorSession != null) {
          out.add(_localDistributorSession);
          listenUserDoc(
            _localDistributorSession!.uid,
            fallback: _localDistributorSession,
          );
        }

        localSub = _localSessionCtrl.stream.listen((localUser) {
          if (localUser != null) {
            debugPrint('[AUTH_LOG] Local session activated: ${localUser.name} (${localUser.role.key})');
            out.add(localUser);
            listenUserDoc(localUser.uid, fallback: localUser);
          } else {
            docSub?.cancel();
            out.add(null);
          }
        });

        authSub = _auth.authStateChanges().listen((firebaseUser) {
          if (_localDistributorSession != null) {
            return;
          }
          if (firebaseUser == null) {
            docSub?.cancel();
            debugPrint('[AUTH_LOG] authStateChanges -> null (signed out)');
            out.add(null);
            return;
          }
          if (firebaseUser.isAnonymous) {
            docSub?.cancel();
            debugPrint('[AUTH_LOG] Anonymous FirebaseAuth user (${firebaseUser.uid})');
            out.add(null);
            return;
          }
          debugPrint('[AUTH_LOG] authStateChanges -> uid=${firebaseUser.uid}');
          listenUserDoc(firebaseUser.uid);
        });
      },
      onCancel: () async {
        await authSub?.cancel();
        await localSub?.cancel();
        await docSub?.cancel();
      },
    );
    return out.stream;
  }

  @override
  Future<AppUser?> signIn(
    String identifier,
    String password, {
    String deviceId = '',
  }) async {
    final trimmed = identifier.trim();
    if (trimmed.contains('@')) {
      return _signInWithEmail(trimmed, password, deviceId: deviceId);
    }
    return _signInDistributorUsername(trimmed, password, deviceId: deviceId);
  }

  Future<AppUser?> _signInWithEmail(
    String email,
    String password, {
    String deviceId = '',
  }) async {
    // Check if account exists by email to track lockout
    final query = await _db
        .collection('users')
        .where('email', isEqualTo: email)
        .limit(1)
        .get();
    AppUser? existing;
    if (query.docs.isNotEmpty) {
      existing = AppUser.fromMap(query.docs.first.data());
      if (existing.isLocked) {
        throw StateError('تم قفل حسابك، تواصل مع المسؤول');
      }
      if (existing.isFrozen) {
        throw StateError('تم تجميد هذا الحساب');
      }
    }

    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user?.uid;
      if (uid == null) return null;
      final snap = await _db.collection('users').doc(uid).get();
      final data = snap.data();
      if (data == null) {
        throw StateError('لم يتم العثور على ملف المستخدم في قاعدة البيانات');
      }
      final user = AppUser.fromMap(data);
      if (user.isLocked) {
        await _auth.signOut();
        throw StateError('تم قفل حسابك، تواصل مع المسؤول');
      }
      if (user.isFrozen) {
        await _auth.signOut();
        throw StateError('تم تجميد هذا الحساب');
      }
      if (user.failedLoginAttempts > 0) {
        await _db.collection('users').doc(uid).update({
          'failedLoginAttempts': 0,
        });
      }
      return user;
    } on FirebaseAuthException catch (e) {
      if (existing != null &&
          (e.code == 'wrong-password' || e.code == 'invalid-credential')) {
        await _recordFailedAttempt(existing, deviceId: deviceId);
      }
      rethrow;
    }
  }

  Future<AppUser?> _signInDistributorUsername(
    String username,
    String password, {
    String deviceId = '',
  }) async {
    // Sign in anonymously first so Firestore Security Rules allow reading users.
    if (_auth.currentUser == null) {
      await _auth.signInAnonymously();
    }
    final normalized = username.trim().toLowerCase();
    final snap = await _db
        .collection('users')
        .where('username', isEqualTo: normalized)
        .where('role', isEqualTo: UserRole.distributor.key)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) {
      throw StateError('بيانات الدخول غير صحيحة');
    }
    final dist = AppUser.fromMap(snap.docs.first.data());
    if (dist.isLocked) {
      throw StateError('تم قفل حسابك، تواصل مع المسؤول');
    }
    if (dist.isFrozen) {
      throw StateError('تم تجميد هذا الحساب من قبل المالك');
    }
    final expectedHash = PasswordHasher.hash(normalized, password);
    if (dist.passwordHash != expectedHash) {
      await _recordFailedAttempt(dist, deviceId: deviceId);
      throw StateError('كلمة المرور غير صحيحة');
    }
    if (dist.failedLoginAttempts > 0) {
      await _db.collection('users').doc(dist.uid).update({
        'failedLoginAttempts': 0,
      });
    }
    _localDistributorSession = dist;
    _localSessionCtrl.add(dist);
    return dist;
  }

  @override
  Future<AppUser> signInAsAdminDirect() async {
    if (_auth.currentUser == null) {
      await _auth.signInAnonymously();
    }
    final uid = _auth.currentUser!.uid;
    final admin = AppUser(
      uid: uid,
      name: 'Asus',
      phone: '967781108737',
      username: 'asus',
      role: UserRole.admin,
      permissions: DistributorPermissions.allEnabled,
      createdAt: DateTime.now(),
    );
    await _db.collection('users').doc(uid).set(admin.toMap());
    _localDistributorSession = admin;
    _localSessionCtrl.add(admin);
    return admin;
  }

  Future<void> _recordFailedAttempt(
    AppUser user, {
    required String deviceId,
  }) async {
    final attempts = user.failedLoginAttempts + 1;
    final locked = attempts >= 2;
    final now = DateTime.now();
    await _db.collection('users').doc(user.uid).update({
      'failedLoginAttempts': attempts,
      'isLocked': locked,
      'lastFailedAttemptAt': now.toIso8601String(),
      if (deviceId.isNotEmpty) 'deviceId': deviceId,
    });
    if (locked && user.isOwner) {
      await _db.collection('admin_alerts').add({
        'type': 'owner_lockout',
        'userId': user.uid,
        'accountName': user.name,
        'deviceId': deviceId,
        'attempts': attempts,
        'timestamp': now.toIso8601String(),
        'read': false,
      });
    }
    if (locked) {
      throw StateError('تم قفل حسابك، تواصل مع المسؤول');
    }
  }

  @override
  Future<void> signOut() async {
    _localDistributorSession = null;
    _localSessionCtrl.add(null);
    await _auth.signOut();
  }

  @override
  Future<AppUser> registerOwner({
    required String name,
    required String phone,
    required String email,
    required String password,
    String deviceId = '',
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final uid = cred.user!.uid;
    final isAsus = name.trim().toLowerCase() == 'asus';
    final owner = AppUser(
      uid: uid,
      name: name.trim(),
      phone: phone.trim(),
      email: email.trim(),
      username: isAsus ? 'asus' : '',
      role: isAsus ? UserRole.admin : UserRole.owner,
      deviceId: deviceId,
      permissions: DistributorPermissions.allEnabled,
      createdAt: DateTime.now(),
    );
    await _db.collection('users').doc(uid).set(owner.toMap());
    return owner;
  }

  @override
  Future<AppUser> createDistributorAccount({
    required String name,
    required String phone,
    required String username,
    required String password,
    required String ownerId,
    String networkId = 'default',
    required double debtCeiling,
    required double defaultGroceryCeiling,
    required DistributorPermissions permissions,
  }) async {
    final normalizedUser = username.trim().toLowerCase();
    final existing = await _db
        .collection('users')
        .where('username', isEqualTo: normalizedUser)
        .limit(1)
        .get();
    if (existing.docs.isNotEmpty) {
      throw StateError('معرف الدخول مستخدم بالفعل، اختر معرفاً آخر');
    }
    final uid = const Uuid().v4();
    final distributor = AppUser(
      uid: uid,
      name: name.trim(),
      phone: phone.trim(),
      username: normalizedUser,
      passwordHash: PasswordHasher.hash(normalizedUser, password),
      role: UserRole.distributor,
      ownerId: ownerId,
      networkId: networkId,
      debtCeiling: debtCeiling,
      defaultGroceryCeiling: defaultGroceryCeiling,
      permissions: permissions,
      createdAt: DateTime.now(),
    );
    await _db.collection('users').doc(uid).set(distributor.toMap());
    return distributor;
  }

  @override
  Stream<List<AppUser>> watchDistributors({
    String? ownerId,
    String? networkId,
  }) {
    Query<Map<String, dynamic>> q = _db
        .collection('users')
        .where('role', isEqualTo: UserRole.distributor.key);
    if (ownerId != null && ownerId.isNotEmpty) {
      q = q.where('ownerId', isEqualTo: ownerId);
    }
    if (networkId != null && networkId.isNotEmpty) {
      q = q.where('networkId', isEqualTo: networkId);
    }
    return q.snapshots().map(
          (snap) => snap.docs.map((d) => AppUser.fromMap(d.data())).toList(),
        );
  }

  @override
  Stream<List<AppUser>> watchOwners() {
    return _db
        .collection('users')
        .where('role', isEqualTo: UserRole.owner.key)
        .snapshots()
        .map(
          (snap) => snap.docs.map((d) => AppUser.fromMap(d.data())).toList(),
        );
  }

  @override
  Future<void> updateDistributor(AppUser distributor) async {
    await _db
        .collection('users')
        .doc(distributor.uid)
        .update(distributor.toMap());
  }

  @override
  Future<void> unlockUser(String uid) async {
    await _db.collection('users').doc(uid).update({
      'isLocked': false,
      'failedLoginAttempts': 0,
    });
  }
}

class InMemoryAdminAlert {
  final String userId;
  final String accountName;
  final String deviceId;
  final int attempts;
  final DateTime timestamp;

  const InMemoryAdminAlert({
    required this.userId,
    required this.accountName,
    required this.deviceId,
    required this.attempts,
    required this.timestamp,
  });
}

class InMemoryAuthRepository implements AuthRepository {
  final Map<String, AppUser> _users = {};
  final Map<String, String> _emailPasswords = {};
  final List<InMemoryAdminAlert> adminAlerts = [];
  final _currentCtrl = StreamController<AppUser?>.broadcast();
  final _distCtrl = StreamController<List<AppUser>>.broadcast();
  final _ownerCtrl = StreamController<List<AppUser>>.broadcast();
  AppUser? _currentUser;

  AppUser? get currentUser => _currentUser;

  void seedUser(AppUser user, {String password = 'password123'}) {
    var seeded = user;
    if (user.isDistributor && user.passwordHash.isEmpty) {
      seeded = user.copyWith(
        passwordHash: PasswordHasher.hash(user.username, password),
      );
    }
    _users[seeded.uid] = seeded;
    if (seeded.email.isNotEmpty) {
      _emailPasswords[seeded.email.toLowerCase()] = password;
    }
    _emitAll();
  }

  void _emitAll() {
    _distCtrl.add(
      _users.values.where((u) => u.isDistributor).toList(),
    );
    _ownerCtrl.add(
      _users.values.where((u) => u.isOwner).toList(),
    );
  }

  @override
  Stream<AppUser?> watchCurrentUser() async* {
    yield _currentUser;
    yield* _currentCtrl.stream;
  }

  @override
  Future<AppUser?> signIn(
    String identifier,
    String password, {
    String deviceId = '',
  }) async {
    final trimmed = identifier.trim().toLowerCase();
    AppUser? found;
    bool passwordOk = false;

    if (trimmed.contains('@')) {
      final matches =
          _users.values.where((u) => u.email.toLowerCase() == trimmed);
      if (matches.isNotEmpty) {
        found = matches.first;
        passwordOk = _emailPasswords[trimmed] == password;
      }
    } else {
      final matches = _users.values.where(
        (u) => u.isDistributor && u.username.toLowerCase() == trimmed,
      );
      if (matches.isNotEmpty) {
        found = matches.first;
        passwordOk =
            found.passwordHash == PasswordHasher.hash(trimmed, password);
      }
    }

    if (found == null) {
      throw StateError('بيانات الدخول غير صحيحة');
    }
    if (found.isLocked) {
      throw StateError('تم قفل حسابك، تواصل مع المسؤول');
    }
    if (found.isFrozen) {
      throw StateError('تم تجميد هذا الحساب من قبل المالك');
    }

    if (!passwordOk) {
      final attempts = found.failedLoginAttempts + 1;
      final locked = attempts >= 2;
      final now = DateTime.now();
      final updated = found.copyWith(
        failedLoginAttempts: attempts,
        isLocked: locked,
        lastFailedAttemptAt: now,
        deviceId: deviceId.isNotEmpty ? deviceId : found.deviceId,
      );
      _users[found.uid] = updated;
      _emitAll();
      if (locked && found.isOwner) {
        adminAlerts.add(
          InMemoryAdminAlert(
            userId: found.uid,
            accountName: found.name,
            deviceId: deviceId,
            attempts: attempts,
            timestamp: now,
          ),
        );
      }
      if (locked) {
        throw StateError('تم قفل حسابك، تواصل مع المسؤول');
      }
      throw StateError('بيانات الدخول غير صحيحة');
    }

    if (found.failedLoginAttempts > 0) {
      found = found.copyWith(failedLoginAttempts: 0);
      _users[found.uid] = found;
      _emitAll();
    }

    _currentUser = found;
    _currentCtrl.add(found);
    return found;
  }

  @override
  Future<AppUser> signInAsAdminDirect() async {
    final admin = AppUser(
      uid: 'asus_admin',
      name: 'Asus',
      phone: '967781108737',
      username: 'asus',
      role: UserRole.admin,
      permissions: DistributorPermissions.allEnabled,
      createdAt: DateTime.now(),
    );
    _users[admin.uid] = admin;
    _currentUser = admin;
    _currentCtrl.add(admin);
    return admin;
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _currentCtrl.add(null);
  }

  @override
  Future<AppUser> registerOwner({
    required String name,
    required String phone,
    required String email,
    required String password,
    String deviceId = '',
  }) async {
    final uid = 'owner_${_users.length + 1}';
    final isAsus = name.trim().toLowerCase() == 'asus';
    final owner = AppUser(
      uid: uid,
      name: name,
      phone: phone,
      email: email,
      username: isAsus ? 'asus' : '',
      role: isAsus ? UserRole.admin : UserRole.owner,
      deviceId: deviceId,
      permissions: DistributorPermissions.allEnabled,
      createdAt: DateTime.now(),
    );
    _users[uid] = owner;
    _emailPasswords[email.toLowerCase()] = password;
    _currentUser = owner;
    _currentCtrl.add(owner);
    _emitAll();
    return owner;
  }

  @override
  Future<AppUser> createDistributorAccount({
    required String name,
    required String phone,
    required String username,
    required String password,
    required String ownerId,
    String networkId = 'default',
    required double debtCeiling,
    required double defaultGroceryCeiling,
    required DistributorPermissions permissions,
  }) async {
    final normalized = username.trim().toLowerCase();
    if (_users.values.any((u) => u.username.toLowerCase() == normalized)) {
      throw StateError('معرف الدخول مستخدم بالفعل');
    }
    final uid = 'dist_${_users.length + 1}';
    final dist = AppUser(
      uid: uid,
      name: name,
      phone: phone,
      username: normalized,
      passwordHash: PasswordHasher.hash(normalized, password),
      role: UserRole.distributor,
      ownerId: ownerId,
      networkId: networkId,
      debtCeiling: debtCeiling,
      defaultGroceryCeiling: defaultGroceryCeiling,
      permissions: permissions,
      createdAt: DateTime.now(),
    );
    _users[uid] = dist;
    _emitAll();
    return dist;
  }

  @override
  Stream<List<AppUser>> watchDistributors({
    String? ownerId,
    String? networkId,
  }) async* {
    yield _filterDist(ownerId, networkId);
    yield* _distCtrl.stream.map((_) => _filterDist(ownerId, networkId));
  }

  List<AppUser> _filterDist(String? ownerId, String? networkId) {
    return _users.values.where((u) {
      if (!u.isDistributor) return false;
      if (ownerId != null && ownerId.isNotEmpty && u.ownerId != ownerId) {
        return false;
      }
      if (networkId != null &&
          networkId.isNotEmpty &&
          u.networkId != networkId) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Stream<List<AppUser>> watchOwners() async* {
    yield _users.values.where((u) => u.isOwner).toList();
    yield* _ownerCtrl.stream;
  }

  @override
  Future<void> updateDistributor(AppUser distributor) async {
    _users[distributor.uid] = distributor;
    if (_currentUser?.uid == distributor.uid) {
      _currentUser = distributor;
      _currentCtrl.add(distributor);
    }
    _emitAll();
  }

  @override
  Future<void> unlockUser(String uid) async {
    final u = _users[uid];
    if (u == null) return;
    _users[uid] = u.copyWith(isLocked: false, failedLoginAttempts: 0);
    _emitAll();
  }
}
