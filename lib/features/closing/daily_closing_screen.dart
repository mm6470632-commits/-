import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../core/models/app_user.dart';
import '../../core/models/ledger_transaction.dart';
import '../../core/services/ledger_calculator.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/success_checkmark_dialog.dart';
import '../ledger/ledger_repository.dart';
import 'daily_closing.dart';
import 'daily_closing_repository.dart';

class DailyClosingScreen extends StatelessWidget {
  final AppUser currentUser;
  final DailyClosingRepository closingRepo;
  final LedgerRepository ledgerRepo;

  const DailyClosingScreen({
    super.key,
    required this.currentUser,
    required this.closingRepo,
    required this.ledgerRepo,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.##', 'en');
    final distFilter = currentUser.isOwner ? null : currentUser.uid;

    return Scaffold(
      appBar: AppBar(title: const Text('الإقفال اليومي')),
      floatingActionButton: !currentUser.isOwner
          ? FloatingActionButton.extended(
              backgroundColor: AppTheme.primaryBlue,
              foregroundColor: Colors.white,
              onPressed: () => _openSubmitClosingDialog(context),
              icon: const Icon(Icons.fact_check),
              label: const Text('تسليم اليومية'),
            )
          : null,
      body: StreamBuilder<List<DailyClosing>>(
        stream: closingRepo.watchClosings(distributorId: distFilter),
        builder: (context, snap) {
          final closings = snap.data ?? [];
          if (closings.isEmpty) {
            return const Center(
              child: Text('لا توجد إقفالات يومية مسجلة بعد'),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(top: 8, bottom: 80),
            itemCount: closings.length,
            itemBuilder: (ctx, i) {
              final c = closings[i];
              final hasDiff = c.hasDifference;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${c.distributorName} • ${c.dateKey}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.status == ClosingStatus.confirmed
                                  ? AppTheme.creditGreen
                                  : (c.status == ClosingStatus.discrepancy
                                      ? AppTheme.debitRed
                                      : AppTheme.warningAmber),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              c.status.labelAr,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text('المتوقع (نقد + تحصيل): ${fmt.format(c.expectedCash)}'),
                      Text('المسلّم من الموزع: ${fmt.format(c.submittedCash)}'),
                      if (c.confirmedCash != null)
                        Text('المؤكد من المالك: ${fmt.format(c.confirmedCash)}'),
                      if (hasDiff)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'الفرق: ${fmt.format(c.difference)}',
                            style: const TextStyle(
                              color: AppTheme.debitRed,
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      if (currentUser.isOwner &&
                          c.status == ClosingStatus.pending) ...[
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: ElevatedButton.icon(
                            onPressed: () => _openConfirmDialog(context, c),
                            icon: const Icon(Icons.verified),
                            label: const Text('تأكيد الاستلام'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _openSubmitClosingDialog(BuildContext context) async {
    final txs = await ledgerRepo
        .watchTransactions(distributorId: currentUser.uid)
        .first;
    final movs = await ledgerRepo
        .watchInventoryMovements(distributorId: currentUser.uid)
        .first;
    final custody = LedgerCalculator.computeDistributorCustody(
      distributorId: currentUser.uid,
      movements: movs,
      transactions: txs,
    );
    if (!context.mounted) return;

    final cashCtrl =
        TextEditingController(text: custody.cashOnHand.toStringAsFixed(0));
    final noteCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسليم الإقفال اليومي'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'المبلغ المتوقع حسب العمليات: ${custody.cashOnHand.toStringAsFixed(0)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: cashCtrl,
              keyboardType: TextInputType.number,
              decoration:
                  const InputDecoration(labelText: 'المبلغ المسلّم فعلياً'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'ملاحظات'),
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
              final now = DateTime.now();
              final dateKey = DateFormat('yyyy-MM-dd').format(now);
              final submitted = double.tryParse(cashCtrl.text) ?? 0;
              await closingRepo.submitClosing(
                DailyClosing(
                  id: const Uuid().v4(),
                  distributorId: currentUser.uid,
                  distributorName: currentUser.name,
                  dateKey: dateKey,
                  expectedCash: custody.cashOnHand,
                  submittedCash: submitted,
                  note: noteCtrl.text.trim(),
                  submittedAt: now,
                ),
              );
              if (ctx.mounted) {
                Navigator.pop(ctx);
                if (context.mounted) {
                  await SuccessCheckmarkDialog.show(
                    context,
                    'تم إرسال الإقفال للمالك',
                  );
                }
              }
            },
            child: const Text('إرسال'),
          ),
        ],
      ),
    );
  }

  Future<void> _openConfirmDialog(
      BuildContext context, DailyClosing closing) async {
    final ctrl =
        TextEditingController(text: closing.submittedCash.toStringAsFixed(0));
    final noteCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تأكيد استلام: ${closing.distributorName}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('المتوقع: ${closing.expectedCash.toStringAsFixed(0)}'),
            Text('المسلّم: ${closing.submittedCash.toStringAsFixed(0)}'),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'المبلغ المستلم فعلياً',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'ملاحظة'),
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
              final confirmed = double.tryParse(ctrl.text) ?? 0;
              await closingRepo.confirmClosing(
                closing: closing,
                confirmedCash: confirmed,
                note: noteCtrl.text.trim(),
              );
              if (confirmed > 0) {
                await ledgerRepo.recordTransaction(
                  LedgerTransaction(
                    id: const Uuid().v4(),
                    type: TransactionType.withdrawal,
                    paymentMethod: PaymentMethod.cash,
                    distributorId: closing.distributorId,
                    distributorName: closing.distributorName,
                    amount: confirmed,
                    debit: 0,
                    credit: 0,
                    note: 'توريد إقفال يومي (${closing.dateKey})',
                    deviceTimestamp: DateTime.now(),
                  ),
                  currentUser,
                );
              }
              if (ctx.mounted) {
                Navigator.pop(ctx);
                if (context.mounted) {
                  await SuccessCheckmarkDialog.show(context, 'تم تأكيد الإقفال');
                }
              }
            },
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
  }
}
