import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/audit_log.dart';
import '../../core/models/ledger_transaction.dart';
import '../../core/theme/app_theme.dart';
import '../ledger/ledger_repository.dart';

class ReportsScreen extends StatelessWidget {
  final LedgerRepository ledgerRepo;

  const ReportsScreen({super.key, required this.ledgerRepo});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.##', 'en');
    final dateFmt = DateFormat('yyyy-MM-dd HH:mm');

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('التقارير وسجل التدقيق'),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'ملخص المبيعات والتنبيهات'),
              Tab(text: 'سجل التدقيق'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            StreamBuilder<List<LedgerTransaction>>(
              stream: ledgerRepo.watchTransactions(),
              builder: (context, snap) {
                final txs = snap.data ?? [];
                double cashSales = 0;
                double creditSales = 0;
                double collections = 0;
                final breaches = <LedgerTransaction>[];

                for (final t in txs) {
                  if (t.exceededCeilingOffline) breaches.add(t);
                  if (t.isReversed || t.type == TransactionType.reversal) {
                    continue;
                  }
                  if (t.type == TransactionType.sale) {
                    if (t.paymentMethod == PaymentMethod.cash) {
                      cashSales += t.amount;
                    } else {
                      creditSales += t.amount;
                    }
                  } else if (t.type == TransactionType.collection) {
                    collections += t.amount;
                  }
                }

                return ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            _row('إجمالي المبيعات النقدية',
                                fmt.format(cashSales), AppTheme.creditGreen),
                            _row('إجمالي المبيعات الآجلة',
                                fmt.format(creditSales), AppTheme.debitRed),
                            _row('إجمالي التحصيلات', fmt.format(collections),
                                AppTheme.primaryBlue),
                            _row('عدد العمليات الكلي', '${txs.length}', null),
                          ],
                        ),
                      ),
                    ),
                    if (breaches.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: Text(
                          'تنبيهات تجاوز السقف (عمليات أوفلاين)',
                          style: TextStyle(
                            color: AppTheme.debitRed,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      ...breaches.map((b) => Card(
                            color: const Color(0xFFFFEBEE),
                            child: ListTile(
                              leading: const Icon(
                                Icons.warning,
                                color: AppTheme.debitRed,
                              ),
                              title: Text(
                                '${b.groceryName} (${b.distributorName})',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                '${b.ceilingWarningNote ?? ''}\nالمبلغ: ${fmt.format(b.amount)} • ${dateFmt.format(b.deviceTimestamp)}',
                              ),
                            ),
                          )),
                    ],
                  ],
                );
              },
            ),
            StreamBuilder<List<AuditLog>>(
              stream: ledgerRepo.watchAuditLogs(),
              builder: (context, snap) {
                final logs = snap.data ?? [];
                if (logs.isEmpty) {
                  return const Center(child: Text('لا توجد سجلات تدقيق بعد'));
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(8),
                  itemCount: logs.length,
                  itemBuilder: (ctx, i) {
                    final l = logs[i];
                    return Card(
                      child: ListTile(
                        leading: const Icon(
                          Icons.history,
                          color: AppTheme.primaryBlue,
                        ),
                        title: Text(
                          '${l.actorName} • ${l.action}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(
                          '${l.details}\n${dateFmt.format(l.deviceTimestamp)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String val, Color? color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            val,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
