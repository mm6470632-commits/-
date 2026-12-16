import 'package:intl/intl.dart';
import '../../core/models/ledger_transaction.dart';

class MessageTemplates {
  final String saleTemplate;
  final String collectionTemplate;

  const MessageTemplates({
    this.saleTemplate = defaultSaleTemplate,
    this.collectionTemplate = defaultCollectionTemplate,
  });

  static const String defaultSaleTemplate =
      'كروتك - إشعار بيع\n'
      'الموزع: {distributor}\n'
      'البقالة: {grocery}\n'
      'التفاصيل: {items}\n'
      'المبلغ: {amount}\n'
      'الرصيد السابق: {previousBalance}\n'
      'الرصيد الحالي: {currentBalance}\n'
      'التاريخ: {date}\n'
      'رقم العملية: {txId}';

  static const String defaultCollectionTemplate =
      'كروتك - إشعار تحصيل\n'
      'الموزع: {distributor}\n'
      'البقالة: {grocery}\n'
      'المبلغ المحصّل: {amount}\n'
      'الرصيد السابق: {previousBalance}\n'
      'الرصيد الحالي: {currentBalance}\n'
      'التاريخ: {date}\n'
      'رقم العملية: {txId}';

  String render({
    required LedgerTransaction tx,
    required double previousBalance,
    required double currentBalance,
  }) {
    final fmt = NumberFormat('#,##0.##', 'en');
    final dateFmt = DateFormat('yyyy-MM-dd HH:mm');
    final raw = tx.type == TransactionType.collection
        ? collectionTemplate
        : saleTemplate;
    return raw
        .replaceAll('{distributor}', tx.distributorName)
        .replaceAll('{grocery}', tx.groceryName)
        .replaceAll('{items}', tx.itemsSummary)
        .replaceAll('{amount}', fmt.format(tx.amount))
        .replaceAll('{previousBalance}', fmt.format(previousBalance))
        .replaceAll('{currentBalance}', fmt.format(currentBalance))
        .replaceAll('{date}', dateFmt.format(tx.deviceTimestamp))
        .replaceAll(
          '{txId}',
          tx.id.length > 8 ? tx.id.substring(0, 8) : tx.id,
        );
  }

  Map<String, dynamic> toMap() => {
        'saleTemplate': saleTemplate,
        'collectionTemplate': collectionTemplate,
      };

  factory MessageTemplates.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const MessageTemplates();
    return MessageTemplates(
      saleTemplate: map['saleTemplate'] as String? ?? defaultSaleTemplate,
      collectionTemplate:
          map['collectionTemplate'] as String? ?? defaultCollectionTemplate,
    );
  }

  MessageTemplates copyWith({
    String? saleTemplate,
    String? collectionTemplate,
  }) {
    return MessageTemplates(
      saleTemplate: saleTemplate ?? this.saleTemplate,
      collectionTemplate: collectionTemplate ?? this.collectionTemplate,
    );
  }
}
