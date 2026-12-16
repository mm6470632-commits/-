import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_user.dart';
import '../../core/models/card_denomination.dart';
import '../../core/models/inventory_movement.dart';
import '../../core/models/ledger_transaction.dart';
import '../../core/services/ledger_calculator.dart';
import '../../core/theme/app_theme.dart';
import '../ledger/ledger_repository.dart';

class CustodyScreen extends StatelessWidget {
  final AppUser distributor;
  final LedgerRepository ledgerRepo;

  const CustodyScreen({
    super.key,
    required this.distributor,
    required this.ledgerRepo,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.##', 'en');
    return Scaffold(
      appBar: AppBar(title: Text('عهدة: ${distributor.name}')),
      body: StreamBuilder<List<CardDenomination>>(
        stream: ledgerRepo.watchDenominations(),
        builder: (context, denomSnap) {
          final denoms = denomSnap.data ?? [];
          final denomMap = {for (final d in denoms) d.id: d};

          return StreamBuilder<List<InventoryMovement>>(
            stream: ledgerRepo.watchInventoryMovements(
              distributorId: distributor.uid,
            ),
            builder: (context, movSnap) {
              return StreamBuilder<List<LedgerTransaction>>(
                stream: ledgerRepo.watchTransactions(
                  distributorId: distributor.uid,
                ),
                builder: (context, txSnap) {
                  final custody = LedgerCalculator.computeDistributorCustody(
                    distributorId: distributor.uid,
                    movements: movSnap.data ?? [],
                    transactions: txSnap.data ?? [],
                  );

                  return ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              _row('إجمالي الكروت المستلمة',
                                  '${custody.totalReceivedCards} كرت'),
                              _row('إجمالي الكروت المباعة',
                                  '${custody.totalSoldCards} كرت'),
                              _row(
                                'المتبقي مع الموزع',
                                '${custody.totalRemainingCards} كرت',
                                valueColor: AppTheme.primaryBlue,
                              ),
                              const Divider(),
                              _row('إجمالي المبيعات',
                                  '${fmt.format(custody.totalSoldValue)} ريال'),
                              _row(
                                'حصّل (نقد + تحصيل)',
                                '${fmt.format(custody.totalCollected)} ريال',
                                valueColor: AppTheme.creditGreen,
                              ),
                              _row('ورّد للمالك',
                                  '${fmt.format(custody.totalRemittedToOwner)} ريال'),
                              _row(
                                'المتبقي نقداً في اليد',
                                '${fmt.format(custody.cashOnHand)} ريال',
                                valueColor: custody.cashOnHand > 0
                                    ? AppTheme.debitRed
                                    : AppTheme.creditGreen,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          'تفصيل الفئات في العهدة',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...custody.remainingByDenom.entries.map((entry) {
                        final denom = denomMap[entry.key];
                        final rec = custody.receivedByDenom[entry.key] ?? 0;
                        final sold = custody.soldByDenom[entry.key] ?? 0;
                        final rem = entry.value;
                        return Card(
                          child: ListTile(
                            title: Text(
                              denom?.name ?? entry.key,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              'استلم: $rec | باع: $sold | باقي معه: $rem',
                            ),
                            trailing: CircleAvatar(
                              backgroundColor: rem <= 5
                                  ? AppTheme.debitRed
                                  : AppTheme.primaryBlue,
                              child: Text(
                                '$rem',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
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

  Widget _row(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 14)),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}
