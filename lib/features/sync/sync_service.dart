import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import '../../core/models/ledger_transaction.dart';

class SyncStatus {
  final bool isOffline;
  final int pendingWritesCount;

  const SyncStatus({
    required this.isOffline,
    required this.pendingWritesCount,
  });
}

class SyncService extends ChangeNotifier {
  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _pendingSub;

  bool _isOffline = false;
  int _pendingWritesCount = 0;

  bool get isOffline => _isOffline;
  int get pendingWritesCount => _pendingWritesCount;

  SyncService({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  static void enableFirestoreOfflinePersistence(FirebaseFirestore db) {
    db.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  }

  void startMonitoring({FirebaseFirestore? db, String? distributorId}) {
    _connSub?.cancel();
    _connSub = _connectivity.onConnectivityChanged.listen((results) {
      final offline = results.isEmpty ||
          results.every((r) => r == ConnectivityResult.none);
      if (offline != _isOffline) {
        _isOffline = offline;
        notifyListeners();
      }
    });

    if (db != null) {
      Query<Map<String, dynamic>> q = db.collection('transactions');
      if (distributorId != null) {
        q = q.where('distributorId', isEqualTo: distributorId);
      }
      _pendingSub?.cancel();
      _pendingSub = q.snapshots(includeMetadataChanges: true).listen((snap) {
        final pending =
            snap.docs.where((d) => d.metadata.hasPendingWrites).length;
        if (pending != _pendingWritesCount) {
          _pendingWritesCount = pending;
          notifyListeners();
        }
      });
    }
  }

  /// Checks a list of transactions for any offline ceiling breaches.
  static List<LedgerTransaction> findCeilingBreaches(
    List<LedgerTransaction> transactions,
  ) {
    return transactions.where((t) => t.exceededCeilingOffline).toList();
  }

  @override
  void dispose() {
    _connSub?.cancel();
    _pendingSub?.cancel();
    super.dispose();
  }
}
