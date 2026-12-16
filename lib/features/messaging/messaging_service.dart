import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import '../../core/models/grocery.dart';
import '../../core/models/ledger_transaction.dart';
import 'failed_message.dart';
import 'message_template.dart';
import 'sms_sender.dart';
import 'whatsapp_sender.dart';

abstract class MessagingRepository {
  Stream<MessageTemplates> watchTemplates();
  Future<void> saveTemplates(MessageTemplates templates);
  Stream<List<FailedMessage>> watchFailedMessages({String? distributorId});
  Future<void> logFailedMessage(FailedMessage msg);
  Future<void> removeFailedMessage(String id);
  Future<void> updateFailedMessage(FailedMessage msg);
}

class FirestoreMessagingRepository implements MessagingRepository {
  final FirebaseFirestore _db;

  FirestoreMessagingRepository({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  @override
  Stream<MessageTemplates> watchTemplates() {
    return _db
        .collection('message_templates')
        .doc('default')
        .snapshots()
        .map((s) => MessageTemplates.fromMap(s.data()));
  }

  @override
  Future<void> saveTemplates(MessageTemplates templates) async {
    await _db
        .collection('message_templates')
        .doc('default')
        .set(templates.toMap());
  }

  @override
  Stream<List<FailedMessage>> watchFailedMessages({String? distributorId}) {
    Query<Map<String, dynamic>> q = _db
        .collection('failed_messages')
        .orderBy('createdAt', descending: true);
    if (distributorId != null) {
      q = q.where('distributorId', isEqualTo: distributorId);
    }
    return q.snapshots().map(
        (s) => s.docs.map((d) => FailedMessage.fromMap(d.data())).toList());
  }

  @override
  Future<void> logFailedMessage(FailedMessage msg) async {
    await _db.collection('failed_messages').doc(msg.id).set(msg.toMap());
  }

  @override
  Future<void> removeFailedMessage(String id) async {
    await _db.collection('failed_messages').doc(id).delete();
  }

  @override
  Future<void> updateFailedMessage(FailedMessage msg) async {
    await _db.collection('failed_messages').doc(msg.id).update(msg.toMap());
  }
}

class InMemoryMessagingRepository implements MessagingRepository {
  MessageTemplates _templates = const MessageTemplates();
  final Map<String, FailedMessage> _failed = {};
  final _tplCtrl = StreamController<MessageTemplates>.broadcast();
  final _failedCtrl = StreamController<List<FailedMessage>>.broadcast();

  List<FailedMessage> get failedSnapshot => _failed.values.toList();

  @override
  Stream<MessageTemplates> watchTemplates() async* {
    yield _templates;
    yield* _tplCtrl.stream;
  }

  @override
  Future<void> saveTemplates(MessageTemplates templates) async {
    _templates = templates;
    _tplCtrl.add(_templates);
  }

  @override
  Stream<List<FailedMessage>> watchFailedMessages({
    String? distributorId,
  }) async* {
    yield _filter(distributorId);
    yield* _failedCtrl.stream.map((_) => _filter(distributorId));
  }

  List<FailedMessage> _filter(String? distributorId) {
    return _failed.values
        .where((m) => distributorId == null || m.distributorId == distributorId)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<void> logFailedMessage(FailedMessage msg) async {
    _failed[msg.id] = msg;
    _failedCtrl.add(_failed.values.toList());
  }

  @override
  Future<void> removeFailedMessage(String id) async {
    _failed.remove(id);
    _failedCtrl.add(_failed.values.toList());
  }

  @override
  Future<void> updateFailedMessage(FailedMessage msg) async {
    _failed[msg.id] = msg;
    _failedCtrl.add(_failed.values.toList());
  }
}

class MessagingService {
  final SmsSender smsSender;
  WhatsAppSender whatsAppSender;
  final MessagingRepository repo;
  final _uuid = const Uuid();

  MessagingService({
    required this.smsSender,
    required this.whatsAppSender,
    required this.repo,
  });

  Future<String> sendTransactionNotifications({
    required LedgerTransaction tx,
    required Grocery grocery,
    required String ownerPhone,
    required double previousBalance,
    required double currentBalance,
    bool autoSmsEnabled = true,
  }) async {
    final templates = await repo.watchTemplates().first;
    final body = templates.render(
      tx: tx,
      previousBalance: previousBalance,
      currentBalance: currentBalance,
    );

    if (autoSmsEnabled) {
      await _trySendSms(
        phone: grocery.phone,
        label: 'البقالة: ${grocery.name}',
        body: body,
        tx: tx,
      );
      if (ownerPhone.isNotEmpty) {
        await _trySendSms(
          phone: ownerPhone,
          label: 'المالك',
          body: body,
          tx: tx,
        );
      }
    }
    return body;
  }

  Future<void> _trySendSms({
    required String phone,
    required String label,
    required String body,
    required LedgerTransaction tx,
  }) async {
    if (phone.trim().isEmpty) return;
    try {
      await smsSender.sendSms(phone: phone, message: body);
    } catch (e) {
      await repo.logFailedMessage(
        FailedMessage(
          id: _uuid.v4(),
          recipientPhone: phone,
          recipientLabel: label,
          channel: 'sms',
          body: body,
          error: e.toString(),
          distributorId: tx.distributorId,
          txId: tx.id,
          createdAt: DateTime.now(),
        ),
      );
    }
  }

  Future<bool> retryFailedMessage(FailedMessage msg) async {
    try {
      if (msg.channel == 'whatsapp') {
        final ok = await whatsAppSender.sendMessage(
          phone: msg.recipientPhone,
          message: msg.body,
        );
        if (!ok) throw StateError('تعذر فتح واتساب');
      } else {
        await smsSender.sendSms(
          phone: msg.recipientPhone,
          message: msg.body,
        );
      }
      await repo.removeFailedMessage(msg.id);
      return true;
    } catch (e) {
      await repo.updateFailedMessage(
        msg.copyWith(
          retryCount: msg.retryCount + 1,
          error: e.toString(),
        ),
      );
      return false;
    }
  }
}
