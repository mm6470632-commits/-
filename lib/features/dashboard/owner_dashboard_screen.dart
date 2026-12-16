import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_user.dart';
import '../../core/models/card_denomination.dart';
import '../../core/models/ledger_transaction.dart';
import '../../core/theme/app_theme.dart';
import '../closing/daily_closing.dart';
import '../closing/daily_closing_repository.dart';
import '../ledger/ledger_repository.dart';

class OwnerDashboardScreen extends StatelessWidget {
  final AppUser owner;
  final LedgerRepository ledgerRepo;
  final DailyClosingRepository closingRepo;
  final VoidCallback onOpenClosings;
  final VoidCallback onOpenMessages;
  final VoidCallback onOpenReports;

  const OwnerDashboardScreen({
    super.key,
    required this.owner,
    required this.ledgerRepo,
    required this.closingRepo,
    required this.onOpenClosings,
    required this.onOpenMessages,
    required this.onOpenReports,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.##', 'en');
    final todayKey = DateFormat('yyyy-MM-dd').format(DateTime.now());

    return Scaffold(
      appBar: AppBar(
        title: const Text('كروتك - لوحة اليوم'),
        actions: [
          IconButton(
            icon: const Icon(Icons.fact_check_outlined),
            tooltip: 'الإقفال اليومي',
            onPressed: onOpenClosings,
          ),
          IconButton(
            icon: const Icon(Icons.mark_chat_unread_outlined),
            tooltip: 'الرسائل الفاشلة والقوالب',
            onPressed: onOpenMessages,
          ),
        ],
      ),
      body: StreamBuilder<List<LedgerTransaction>>(
        stream: ledgerRepo.watchTransactions(),
        builder: (context, txSnap) {
          final allTxs = txSnap.data ?? [];
          final todayTxs = allTxs.where((t) {
            return DateFormat('yyyy-MM-dd').format(t.deviceTimestamp) ==
                todayKey;
          }).toList();

          double todaySales = 0;
          double todayCash = 0;
          for (final t in todayTxs) {
            if (t.isReversed || t.type == TransactionType.reversal) continue;
            if (t.type == TransactionType.sale) {
              todaySales += t.amount;
              if (t.paymentMethod == PaymentMethod.cash) {
                todayCash += t.amount;
              }
            } else if (t.type == TransactionType.collection) {
              todayCash += t.amount;
            }
          }

          final offlineBreaches =
              allTxs.where((t) => t.exceededCeilingOffline).length;

          return StreamBuilder<List<CardDenomination>>(
            stream: ledgerRepo.watchDenominations(),
            builder: (context, denomSnap) {
              final lowStock =
                  (denomSnap.data ?? []).where((d) => d.isLowStock).toList();

              return StreamBuilder<List<DailyClosing>>(
                stream: closingRepo.watchClosings(),
                builder: (context, closeSnap) {
                  final pendingClosings = (closeSnap.data ?? [])
                      .where((c) => c.status == ClosingStatus.pending)
                      .length;

                  return ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _statCard(
                              title: 'مبيعات اليوم',
                              value: fmt.format(todaySales),
                              color: AppTheme.primaryBlue,
                              icon: Icons.point_of_sale,
                            ),
                          ),
                          Expanded(
                            child: _statCard(
                              title: 'تحصيل اليوم',
                              value: fmt.format(todayCash),
                              color: AppTheme.creditGreen,
                              icon: Icons.payments,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (pendingClosings > 0)
                        Card(
                          color: const Color(0xFFFFF3E0),
                          child: ListTile(
                            leading: const Icon(Icons.fact_check,
                                color: AppTheme.warningAmber),
                            title: Text(
                              'يوجد $pendingClosings إقفال يومي بانتظار تأكيدك',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            trailing: const Icon(Icons.arrow_forward_ios,
                                size: 16),
                            onTap: onOpenClosings,
                          ),
                        ),
                      if (offlineBreaches > 0)
                        Card(
                          color: const Color(0xFFFFEBEE),
                          child: ListTile(
                            leading: const Icon(Icons.warning_amber_rounded,
                                color: AppTheme.debitRed),
                            title: Text(
                              '$offlineBreaches عملية أوفلاين تجاوزت السقف عند المزامنة',
                              style: const TextStyle(
                                color: AppTheme.debitRed,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            trailing: const Icon(Icons.arrow_forward_ios,
                                size: 16),
                            onTap: onOpenReports,
                          ),
                        ),
                      if (lowStock.isNotEmpty)
                        Card(
                          color: const Color(0xFFFFF8E1),
                          child: ListTile(
                            leading: const Icon(Icons.inventory_2,
                                color: AppTheme.warningAmber),
                            title: Text(
                              'تنبيه نفاد المخزون: ${lowStock.map((d) => d.name).join('، ')}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          'آخر عمليات اليوم',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (todayTxs.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: Center(
                              child: Text('لا توجد عمليات مسجلة اليوم'),
                            ),
                          ),
                        )
                      else
                        ...todayTxs.take(15).map((tx) => Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor:
                                      tx.type == TransactionType.collection
                                          ? AppTheme.creditGreen
                                          : AppTheme.primaryBlue,
                                  child: Icon(
                                    tx.type == TransactionType.collection
                                        ? Icons.arrow_downward
                                        : Icons.sim_card,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                                title: Text(
                                  '${tx.groceryName.isEmpty ? tx.distributorName : tx.groceryName} (${fmt.format(tx.amount)})',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text(
                                  '${tx.distributorName} • ${tx.itemsSummary}',
                                ),
                                trailing: Text(
                                  DateFormat('HH:mm')
                                      .format(tx.deviceTimestamp),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            )),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _statCard({
    required String title,
    required String value,
    required Color color,
    required IconData icon,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 6),
            Text(title, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
