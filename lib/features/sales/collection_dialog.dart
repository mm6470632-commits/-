import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../core/models/app_user.dart';
import '../../core/models/grocery.dart';
import '../../core/models/ledger_transaction.dart';
import '../../core/services/ledger_calculator.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/success_checkmark_dialog.dart';
import '../ledger/ledger_repository.dart';
import 'quick_sale_sheet.dart';

class CollectionDialog {
  static Future<void> show(
    BuildContext context, {
    required AppUser currentUser,
    required LedgerRepository ledgerRepo,
    required Grocery grocery,
    TransactionType initialType = TransactionType.collection,
    OnTransactionSaved? onSaved,
  }) async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    var type = initialType;
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          titlePadding: const EdgeInsets.only(top: 16),
          title: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.primaryBlue,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                type == TransactionType.discount
                    ? 'إضافة خصم'
                    : 'تحصيل من ${grocery.name}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'المبلغ',
                  prefixIcon: Icon(Icons.calculate, color: AppTheme.primaryBlue),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'التفاصيل',
                  prefixIcon: Icon(Icons.notes, color: AppTheme.primaryBlue),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: RadioListTile<TransactionType>(
                      dense: true,
                      title: const Text(
                        'له (تحصيل)',
                        style: TextStyle(
                          color: AppTheme.creditGreen,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      value: TransactionType.collection,
                      groupValue: type,
                      activeColor: AppTheme.creditGreen,
                      onChanged: (v) {
                        if (v != null) setState(() => type = v);
                      },
                    ),
                  ),
                  if (currentUser.hasPermission((p) => p.canDiscount))
                    Expanded(
                      child: RadioListTile<TransactionType>(
                        dense: true,
                        title: const Text('خصم'),
                        value: TransactionType.discount,
                        groupValue: type,
                        onChanged: (v) {
                          if (v != null) setState(() => type = v);
                        },
                      ),
                    ),
                ],
              ),
              if (error != null)
                Text(
                  error!,
                  style: const TextStyle(color: AppTheme.debitRed),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                final amt = double.tryParse(amountCtrl.text) ?? 0;
                if (amt <= 0) {
                  setState(() => error = 'أدخل مبلغاً صحيحاً');
                  return;
                }
                if (type == TransactionType.collection &&
                    !currentUser.hasPermission((p) => p.canCollect)) {
                  setState(() => error = 'ليس لديك صلاحية التحصيل');
                  return;
                }
                final txs = await ledgerRepo
                    .watchTransactions(
                      distributorId: currentUser.isOwner
                          ? null
                          : currentUser.uid,
                    )
                    .first;
                final prevBal =
                    LedgerCalculator.computeGrocerySummary(txs, grocery.id)
                        .balance;
                final tx = LedgerTransaction(
                  id: const Uuid().v4(),
                  type: type,
                  paymentMethod: PaymentMethod.cash,
                  distributorId: currentUser.isOwner
                      ? grocery.distributorId
                      : currentUser.uid,
                  distributorName: currentUser.name,
                  groceryId: grocery.id,
                  groceryName: grocery.name,
                  amount: amt,
                  debit: 0,
                  credit: amt,
                  note: noteCtrl.text.trim().isEmpty
                      ? type.labelAr
                      : noteCtrl.text.trim(),
                  deviceTimestamp: DateTime.now(),
                );
                await ledgerRepo.recordTransaction(tx, currentUser);
                if (onSaved != null) {
                  await onSaved(tx, grocery, prevBal, prevBal - amt);
                }
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  if (context.mounted) {
                    await SuccessCheckmarkDialog.show(
                      context,
                      'تم تسجيل ${type.labelAr} بنجاح',
                    );
                  }
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }
}
