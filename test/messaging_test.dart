import 'package:flutter_test/flutter_test.dart';
import 'package:kurotak/core/models/grocery.dart';
import 'package:kurotak/core/models/ledger_transaction.dart';
import 'package:kurotak/features/messaging/messaging_service.dart';
import 'package:kurotak/features/messaging/sms_sender.dart';
import 'package:kurotak/features/messaging/whatsapp_sender.dart';

class FakeSmsSender implements SmsSender {
  bool shouldFail = false;
  final List<(String phone, String body)> sent = [];

  @override
  Future<void> sendSms({required String phone, required String message}) async {
    if (shouldFail) {
      throw StateError('No SIM signal');
    }
    sent.add((phone, message));
  }
}

class FakeWhatsAppSender implements WhatsAppSender {
  final List<(String phone, String body)> sent = [];

  @override
  Future<bool> sendMessage({
    required String phone,
    required String message,
  }) async {
    sent.add((phone, message));
    return true;
  }
}

void main() {
  group('Stage 4: Messaging, Templates, SMS & Failed Retry', () {
    test('Renders sale template and sends SMS to grocery and owner', () async {
      final sms = FakeSmsSender();
      final wa = FakeWhatsAppSender();
      final repo = InMemoryMessagingRepository();
      final service = MessagingService(
        smsSender: sms,
        whatsAppSender: wa,
        repo: repo,
      );

      final grocery = Grocery(
        id: 'g1',
        name: 'بقالة الفجر',
        phone: '777111222',
        distributorId: 'd1',
        createdAt: DateTime(2026, 1, 1),
      );
      final tx = LedgerTransaction(
        id: 'tx_12345678',
        type: TransactionType.sale,
        distributorId: 'd1',
        distributorName: 'محمد الموزع',
        groceryId: 'g1',
        groceryName: 'بقالة الفجر',
        items: const [
          SaleLineItem(
            denominationId: '100',
            denominationName: 'كرت 100',
            quantity: 10,
            unitPrice: 95,
          ),
        ],
        amount: 950,
        debit: 950,
        credit: 0,
        deviceTimestamp: DateTime(2026, 1, 4, 15, 30),
      );

      final rendered = await service.sendTransactionNotifications(
        tx: tx,
        grocery: grocery,
        ownerPhone: '777999000',
        previousBalance: 100,
        currentBalance: 1050,
      );

      expect(rendered, contains('محمد الموزع'));
      expect(rendered, contains('بقالة الفجر'));
      expect(rendered, contains('كرت 100×10'));
      expect(rendered, contains('950'));
      expect(rendered, contains('100'));
      expect(rendered, contains('1,050'));
      expect(rendered, contains('tx_12345'));
      expect(sms.sent.length, 2);
      expect(repo.failedSnapshot, isEmpty);
    });

    test('Logs failed SMS and removes from failed log on successful retry',
        () async {
      final sms = FakeSmsSender()..shouldFail = true;
      final wa = FakeWhatsAppSender();
      final repo = InMemoryMessagingRepository();
      final service = MessagingService(
        smsSender: sms,
        whatsAppSender: wa,
        repo: repo,
      );

      final grocery = Grocery(
        id: 'g1',
        name: 'بقالة الفجر',
        phone: '777111222',
        distributorId: 'd1',
        createdAt: DateTime(2026, 1, 1),
      );
      final tx = LedgerTransaction(
        id: 'tx_fail_1',
        type: TransactionType.collection,
        distributorId: 'd1',
        distributorName: 'محمد',
        groceryId: 'g1',
        groceryName: 'بقالة الفجر',
        amount: 500,
        debit: 0,
        credit: 500,
        deviceTimestamp: DateTime(2026, 1, 4, 16),
      );

      await service.sendTransactionNotifications(
        tx: tx,
        grocery: grocery,
        ownerPhone: '777999000',
        previousBalance: 1000,
        currentBalance: 500,
      );

      expect(repo.failedSnapshot.length, 2);

      // Signal restored -> retry first failed message
      sms.shouldFail = false;
      final ok = await service.retryFailedMessage(repo.failedSnapshot.first);
      expect(ok, isTrue);
      expect(repo.failedSnapshot.length, 1);
    });
  });
}
