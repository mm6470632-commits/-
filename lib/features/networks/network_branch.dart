import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';

class NetworkBranch {
  final String id;
  final String ownerId;
  final String name;
  final DateTime createdAt;

  const NetworkBranch({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'ownerId': ownerId,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
      };

  factory NetworkBranch.fromMap(Map<String, dynamic> map) {
    return NetworkBranch(
      id: map['id'] as String? ?? '',
      ownerId: map['ownerId'] as String? ?? '',
      name: map['name'] as String? ?? '',
      createdAt:
          DateTime.tryParse(map['createdAt'] as String? ?? '') ??
              DateTime.now(),
    );
  }
}

abstract class NetworkRepository {
  Stream<List<NetworkBranch>> watchNetworks(String ownerId);
  Future<void> saveNetwork(NetworkBranch network);
}

class FirestoreNetworkRepository implements NetworkRepository {
  final FirebaseFirestore _db;

  FirestoreNetworkRepository({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  @override
  Stream<List<NetworkBranch>> watchNetworks(String ownerId) {
    return _db
        .collection('networks')
        .where('ownerId', isEqualTo: ownerId)
        .snapshots()
        .map((s) =>
            s.docs.map((d) => NetworkBranch.fromMap(d.data())).toList());
  }

  @override
  Future<void> saveNetwork(NetworkBranch network) async {
    await _db.collection('networks').doc(network.id).set(network.toMap());
  }
}

class InMemoryNetworkRepository implements NetworkRepository {
  final Map<String, NetworkBranch> _items = {};
  final _ctrl = StreamController<List<NetworkBranch>>.broadcast();

  @override
  Stream<List<NetworkBranch>> watchNetworks(String ownerId) async* {
    yield _items.values.where((n) => n.ownerId == ownerId).toList();
    yield* _ctrl.stream.map(
      (_) => _items.values.where((n) => n.ownerId == ownerId).toList(),
    );
  }

  @override
  Future<void> saveNetwork(NetworkBranch network) async {
    _items[network.id] = network;
    _ctrl.add(_items.values.toList());
  }
}
