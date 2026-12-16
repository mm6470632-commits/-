import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'daily_closing.dart';

abstract class DailyClosingRepository {
  Stream<List<DailyClosing>> watchClosings({String? distributorId});
  Future<void> submitClosing(DailyClosing closing);
  Future<void> confirmClosing({
    required DailyClosing closing,
    required double confirmedCash,
    String note = '',
  });
}

class FirestoreDailyClosingRepository implements DailyClosingRepository {
  final FirebaseFirestore _db;

  FirestoreDailyClosingRepository({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  @override
  Stream<List<DailyClosing>> watchClosings({String? distributorId}) {
    Query<Map<String, dynamic>> q = _db
        .collection('daily_closings')
        .orderBy('submittedAt', descending: true);
    if (distributorId != null) {
      q = q.where('distributorId', isEqualTo: distributorId);
    }
    return q
        .snapshots()
        .map((s) => s.docs.map((d) => DailyClosing.fromMap(d.data())).toList());
  }

  @override
  Future<void> submitClosing(DailyClosing closing) async {
    await _db
        .collection('daily_closings')
        .doc(closing.id)
        .set(closing.toMap());
  }

  @override
  Future<void> confirmClosing({
    required DailyClosing closing,
    required double confirmedCash,
    String note = '',
  }) async {
    final diff = confirmedCash - closing.expectedCash;
    final status = diff.abs() > 0.001
        ? ClosingStatus.discrepancy
        : ClosingStatus.confirmed;
    final updated = closing.copyWith(
      confirmedCash: confirmedCash,
      status: status,
      note: note.isNotEmpty ? note : closing.note,
      confirmedAt: DateTime.now(),
    );
    await _db
        .collection('daily_closings')
        .doc(closing.id)
        .update(updated.toMap());
  }
}

class InMemoryDailyClosingRepository implements DailyClosingRepository {
  final Map<String, DailyClosing> _items = {};
  final _ctrl = StreamController<List<DailyClosing>>.broadcast();

  List<DailyClosing> get snapshot => _items.values.toList();

  @override
  Stream<List<DailyClosing>> watchClosings({String? distributorId}) async* {
    yield _filter(distributorId);
    yield* _ctrl.stream.map((_) => _filter(distributorId));
  }

  List<DailyClosing> _filter(String? distributorId) {
    return _items.values
        .where((c) => distributorId == null || c.distributorId == distributorId)
        .toList()
      ..sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
  }

  @override
  Future<void> submitClosing(DailyClosing closing) async {
    _items[closing.id] = closing;
    _ctrl.add(_items.values.toList());
  }

  @override
  Future<void> confirmClosing({
    required DailyClosing closing,
    required double confirmedCash,
    String note = '',
  }) async {
    final diff = confirmedCash - closing.expectedCash;
    final status = diff.abs() > 0.001
        ? ClosingStatus.discrepancy
        : ClosingStatus.confirmed;
    _items[closing.id] = closing.copyWith(
      confirmedCash: confirmedCash,
      status: status,
      note: note.isNotEmpty ? note : closing.note,
      confirmedAt: DateTime.now(),
    );
    _ctrl.add(_items.values.toList());
  }
}
