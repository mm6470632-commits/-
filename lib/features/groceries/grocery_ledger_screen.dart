import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_user.dart';
import '../../core/models/grocery.dart';
import '../../core/models/ledger_transaction.dart';
import '../../core/services/ledger_calculator.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/debt_summary_bar.dart';
import '../ledger/ledger_repository.dart';
import '../sales/collection_dialog.dart';
import '../sales/quick_sale_sheet.dart';

class GroceryLedgerScreen extends StatelessWidget {
  final AppUser currentUser;
  final Grocery grocery;
  final LedgerRepository ledgerRepo;
  final bool isOffline;
  final OnTransactionSaved? onTxSaved;
  final Future<void> Function(Grocery grocery, List<LedgerTransaction> txs)?
      onExportPdfWhatsApp;

  const GroceryLedgerScreen({
    super.key,
    required this.currentUser,
    required this.grocery,
    required this.ledgerRepo,
    this.isOffline = false,
    this.onTxSaved,
    this.onExportPdfWhatsApp,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.##', 'en');
    final dateFmt = DateFormat('yyyy-MM-dd HH:mm');

    return Scaffold(
      appBar: AppBar(
        title: Text(grocery.name),
        actions: [
          if (onExportPdfWhatsApp != null &&
              currentUser.hasPermission((p) => p.canExport))
            IconButton(
              icon: const Icon(Icons.picture_as_pdf),
              tooltip: 'كشف حساب PDF وإرسال واتساب',
              onPressed: () async {
                final txs = await ledgerRepo
                    .watchTransactions(
                      distributorId:
                          currentUser.isOwner ? null : currentUser.uid,
                    )
                    .first;
                final grocTxs =
                    txs.where((t) => t.groceryId == grocery.id).toList();
                await onExportPdfWhatsApp!(grocery, grocTxs);
              },
            ),
        ],
      ),
      body: StreamBuilder<List<LedgerTransaction>>(
        stream: ledgerRepo.watchTransactions(
          distributorId: currentUser.isOwner ? null : currentUser.uid,
        ),
        builder: (context, snap) {
          final allTxs = (snap.data ?? [])
              .where((t) => t.groceryId == grocery.id)
              .toList();
          // Sort ascending for running balance calculation, then display descending
          final asc = [...allTxs]
            ..sort((a, b) => a.deviceTimestamp.compareTo(b.deviceTimestamp));
          final runningAsc = LedgerCalculator.computeRunningBalances(asc);
          final summary = LedgerCalculator.computeGrocerySummary(
            allTxs,
            grocery.id,
          );

          final rows = List.generate(asc.length, (i) {
            return (tx: asc[i], running: runningAsc[i]);
          }).reversed.toList();

          return Column(
            children: [
              // Quick action bar matching screenshot 7
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    if (currentUser.hasPermission((p) => p.canCollect))
                      _quickActionBtn(
                        icon: Icons.attach_money,
                        label: 'تحصيل',
                        color: AppTheme.creditGreen,
                        onTap: () => CollectionDialog.show(
                          context,
                          currentUser: currentUser,
                          ledgerRepo: ledgerRepo,
                          grocery: grocery,
                          onSaved: onTxSaved,
                        ),
                      ),
                    const SizedBox(width: 8),
                    if (currentUser.hasPermission((p) => p.canSell))
                      _quickActionBtn(
                        icon: Icons.add_shopping_cart,
                        label: 'بيع كروت',
                        color: AppTheme.primaryBlue,
                        onTap: () => QuickSaleSheet.show(
                          context,
                          currentUser: currentUser,
                          ledgerRepo: ledgerRepo,
                          preselectedGrocery: grocery,
                          isOffline: isOffline,
                          onSaved: onTxSaved,
                        ),
                      ),
                    const Spacer(),
                    if (grocery.creditCeiling > 0)
                      Text(
                        'السقف: ${fmt.format(grocery.creditCeiling)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.black54,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                ),
              ),
              // Blue table header matching screenshot 7
              Container(
                color: AppTheme.primaryBlue,
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                child: const Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        'التاريخ',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'المبلغ',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'التفاصيل',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'الرصيد',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: rows.isEmpty
                    ? const Center(child: Text('لا توجد عمليات بعد'))
                    : ListView.separated(
                        itemCount: rows.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (ctx, idx) {
                          final row = rows[idx];
                          final tx = row.tx;
                          final net = tx.debit - tx.credit;
                          final isCreditRow =
                              tx.type == TransactionType.collection ||
                                  tx.type == TransactionType.discount ||
                                  (tx.type == TransactionType.reversal &&
                                      net < 0);

                          return InkWell(
                            onLongPress: (!tx.isReversed &&
                                    tx.type != TransactionType.reversal &&
                                    currentUser.hasPermission(
                                        (p) => p.canCancelInvoice))
                                ? () => _confirmReverse(context, tx)
                                : null,
                            child: Container(
                              color: tx.exceededCeilingOffline
                                  ? const Color(0xFFFFF8E1)
                                  : Colors.white,
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 6,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      dateFmt.format(tx.deviceTimestamp),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                        horizontal: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isCreditRow
                                            ? AppTheme.creditPillGreen
                                            : AppTheme.debitPillRed,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        fmt.format(tx.amount),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      child: Text(
                                        tx.isReversed
                                            ? '${tx.itemsSummary} (ملغى بقيد عكسي)'
                                            : tx.itemsSummary,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12,
                                          decoration: tx.isReversed
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                        horizontal: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: row.running >= 0
                                            ? AppTheme.debitPillRed
                                            : AppTheme.creditPillGreen,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        fmt.format(row.running),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              DebtSummaryBar(
                totalDebit: summary.totalDebit,
                totalCredit: summary.totalCredit,
                onAddTap: currentUser.hasPermission((p) => p.canSell)
                    ? () => QuickSaleSheet.show(
                          context,
                          currentUser: currentUser,
                          ledgerRepo: ledgerRepo,
                          preselectedGrocery: grocery,
                          isOffline: isOffline,
                          onSaved: onTxSaved,
                        )
                    : null,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _quickActionBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  Future<void> _confirmReverse(
      BuildContext context, LedgerTransaction tx) async {
    final reasonCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء بقيد عكسي'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('لا يوجد حذف نهائي. سيتم إنشاء قيد عكسي مع تسجيل السبب:'),
            const SizedBox(height: 8),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'سبب الإلغاء'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('تراجع'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.debitRed),
            onPressed: () async {
              final reason = reasonCtrl.text.trim();
              if (reason.isEmpty) return;
              await ledgerRepo.reverseTransaction(
                target: tx,
                reason: reason,
                actor: currentUser,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('تأكيد القيد العكسي'),
          ),
        ],
      ),
    );
  }
}
