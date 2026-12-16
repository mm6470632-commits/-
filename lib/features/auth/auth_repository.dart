import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../../core/models/app_user.dart';
import '../../core/models/distributor_permissions.dart';
import '../../core/models/user_role.dart';

abstract class AuthRepository {
  Stream<AppUser?> watchCurrentUser();
  Future<AppUser?> signIn(String email, String password);
  Future<void> signOut();
  Future<AppUser> registerOwner({
    required String name,
    required String phone,
    required String email,
    required String password,
  });
  Future<AppUser> createDistributorAccount({
    required String name,
    required String phone,
    required String email,
    required String password,
    required double debtCeiling,
    required double defaultGroceryCeiling,
    required DistributorPermissions permissions,
  });
  Stream<List<AppUser>> watchDistributors();
  Future<void> updateDistributor(AppUser distributor);
}

class FirebaseAuthRepository implements AuthRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? db,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseFirestore.instance;

  @override
  Stream<AppUser?> watchCurrentUser() {
    return _auth.authStateChanges().asyncExpand((firebaseUser) {
      if (firebaseUser == null) {
        return Stream.value(null);
      }
      return _db
          .collection('users')
          .doc(firebaseUser.uid)
          .snapshots()
          .map((snap) {
        final data = snap.data();
        if (data == null) return null;
        return AppUser.fromMap(data);
      });
    });
  }

  @override
  Future<AppUser?> signIn(String email, String password) async {
    final cred = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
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
    if (user.isFrozen) {
      await _auth.signOut();
      throw StateError('تم تجميد هذا الحساب من قبل المالك');
    }
    return user;
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<AppUser> registerOwner({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final uid = cred.user!.uid;
    final owner = AppUser(
      uid: uid,
      name: name.trim(),
      phone: phone.trim(),
      email: email.trim(),
      role: UserRole.owner,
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
    required String email,
    required String password,
    required double debtCeiling,
    required double defaultGroceryCeiling,
    required DistributorPermissions permissions,
  }) async {
    // Use a secondary FirebaseApp so the Owner stays logged in.
    final secondaryApp = await Firebase.initializeApp(
      name: 'kurotak_secondary_${DateTime.now().millisecondsSinceEpoch}',
      options: Firebase.app().options,
    );
    try {
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final cred = await secondaryAuth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final uid = cred.user!.uid;
      final distributor = AppUser(
        uid: uid,
        name: name.trim(),
        phone: phone.trim(),
        email: email.trim(),
        role: UserRole.distributor,
        debtCeiling: debtCeiling,
        defaultGroceryCeiling: defaultGroceryCeiling,
        permissions: permissions,
        createdAt: DateTime.now(),
      );
      await _db.collection('users').doc(uid).set(distributor.toMap());
      await secondaryAuth.signOut();
      return distributor;
    } finally {
      await secondaryApp.delete();
    }
  }

  @override
  Stream<List<AppUser>> watchDistributors() {
    return _db
        .collection('users')
        .where('role', isEqualTo: UserRole.distributor.key)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => AppUser.fromMap(d.data())).toList());
  }

  @override
  Future<void> updateDistributor(AppUser distributor) async {
    await _db
        .collection('users')
        .doc(distributor.uid)
        .update(distributor.toMap());
  }
}

class InMemoryAuthRepository implements AuthRepository {
  final Map<String, AppUser> _users = {};
  final Map<String, String> _passwords = {};
  final _currentCtrl = StreamController<AppUser?>.broadcast();
  final _distCtrl = StreamController<List<AppUser>>.broadcast();
  AppUser? _currentUser;

  AppUser? get currentUser => _currentUser;

  void seedUser(AppUser user, {String password = 'password123'}) {
    _users[user.uid] = user;
    _passwords[user.email.toLowerCase()] = password;
    _emitDistributors();
  }

  void _emitDistributors() {
    _distCtrl.add(
      _users.values.where((u) => u.role == UserRole.distributor).toList(),
    );
  }

  @override
  Stream<AppUser?> watchCurrentUser() async* {
    yield _currentUser;
    yield* _currentCtrl.stream;
  }

  @override
  Future<AppUser?> signIn(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    final found = _users.values.where(
      (u) => u.email.toLowerCase() == normalized,
    );
    if (found.isEmpty || _passwords[normalized] != password) {
      throw StateError('بيانات الدخول غير صحيحة');
    }
    final user = found.first;
    if (user.isFrozen) {
      throw StateError('تم تجميد هذا الحساب من قبل المالك');
    }
    _currentUser = user;
    _currentCtrl.add(user);
    return user;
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
  }) async {
    final uid = 'owner_${_users.length + 1}';
    final owner = AppUser(
      uid: uid,
      name: name,
      phone: phone,
      email: email,
      role: UserRole.owner,
      permissions: DistributorPermissions.allEnabled,
      createdAt: DateTime.now(),
    );
    _users[uid] = owner;
    _passwords[email.toLowerCase()] = password;
    _currentUser = owner;
    _currentCtrl.add(owner);
    return owner;
  }

  @override
  Future<AppUser> createDistributorAccount({
    required String name,
    required String phone,
    required String email,
    required String password,
    required double debtCeiling,
    required double defaultGroceryCeiling,
    required DistributorPermissions permissions,
  }) async {
    final uid = 'dist_${_users.length + 1}';
    final dist = AppUser(
      uid: uid,
      name: name,
      phone: phone,
      email: email,
      role: UserRole.distributor,
      debtCeiling: debtCeiling,
      defaultGroceryCeiling: defaultGroceryCeiling,
      permissions: permissions,
      createdAt: DateTime.now(),
    );
    _users[uid] = dist;
    _passwords[email.toLowerCase()] = password;
    _emitDistributors();
    return dist;
  }

  @override
  Stream<List<AppUser>> watchDistributors() async* {
    yield _users.values.where((u) => u.role == UserRole.distributor).toList();
    yield* _distCtrl.stream;
  }

  @override
  Future<void> updateDistributor(AppUser distributor) async {
    _users[distributor.uid] = distributor;
    if (_currentUser?.uid == distributor.uid) {
      _currentUser = distributor;
      _currentCtrl.add(distributor);
    }
    _emitDistributors();
  }
}
