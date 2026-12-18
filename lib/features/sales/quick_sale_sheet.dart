import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../core/models/app_user.dart';
import '../../core/models/card_denomination.dart';
import '../../core/models/grocery.dart';
import '../../core/models/ledger_transaction.dart';
import '../../core/services/ledger_calculator.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/success_checkmark_dialog.dart';
import '../ledger/ledger_repository.dart';

typedef OnTransactionSaved = Future<void> Function(
  LedgerTransaction tx,
  Grocery grocery,
  double previousBalance,
  double newBalance,
);

/// 3-tap Quick Sale Sheet:
/// Tap 1: Choose Grocery (or pre-selected)
/// Tap 2: Tap denomination +1 / +5 / +10
/// Tap 3: Choose Cash/Credit & Save
class QuickSaleSheet extends StatefulWidget {
  final AppUser currentUser;
  final LedgerRepository ledgerRepo;
  final Grocery? preselectedGrocery;
  final bool isOffline;
  final OnTransactionSaved? onSaved;

  const QuickSaleSheet({
    super.key,
    required this.currentUser,
    required this.ledgerRepo,
    this.preselectedGrocery,
    this.isOffline = false,
    this.onSaved,
  });

  static Future<void> show(
    BuildContext context, {
    required AppUser currentUser,
    required LedgerRepository ledgerRepo,
    Grocery? preselectedGrocery,
    bool isOffline = false,
    OnTransactionSaved? onSaved,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => QuickSaleSheet(
        currentUser: currentUser,
        ledgerRepo: ledgerRepo,
        preselectedGrocery: preselectedGrocery,
        isOffline: isOffline,
        onSaved: onSaved,
      ),
    );
  }

  @override
  State<QuickSaleSheet> createState() => _QuickSaleSheetState();
}

class _QuickSaleSheetState extends State<QuickSaleSheet> {
  Grocery? _selectedGrocery;
  final Map<String, int> _quantities = {};
  PaymentMethod _paymentMethod = PaymentMethod.credit;
  bool _saving = false;
  String? _error;
  late final Stream<List<Grocery>> _grocStream;
  late final Stream<List<CardDenomination>> _denomStream;
  late final Stream<List<LedgerTransaction>> _txStream;

  @override
  void initState() {
    super.initState();
    _selectedGrocery = widget.preselectedGrocery;
    final distId = widget.currentUser.isOwner ? null : widget.currentUser.uid;
    _grocStream = widget.ledgerRepo.watchGroceries(
      distributorId: distId,
      networkId: widget.currentUser.isOwner ? null : widget.currentUser.networkId,
    );
    _denomStream = widget.ledgerRepo.watchDenominations(
      networkId: widget.currentUser.isOwner ? null : widget.currentUser.networkId,
    );
    _txStream = widget.ledgerRepo.watchTransactions(distributorId: distId);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.##', 'en');

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 16,
        right: 16,
        top: 14,
      ),
      child: StreamBuilder<List<Grocery>>(
        stream: _grocStream,
        builder: (context, grocSnap) {
          final groceries = grocSnap.data ?? [];
          if (_selectedGrocery == null && groceries.isNotEmpty) {
            _selectedGrocery = groceries.first;
          }
          return StreamBuilder<List<CardDenomination>>(
            stream: _denomStream,
            builder: (context, denomSnap) {
              final denoms = (denomSnap.data ?? [])
                  .where((d) => d.isActive)
                  .toList();
              final total = denoms.fold<double>(
                0,
                (sum, d) => sum + ((_quantities[d.id] ?? 0) * d.groceryPrice),
              );

              return StreamBuilder<List<LedgerTransaction>>(
                stream: _txStream,
                builder: (context, txSnap) {
                  final allTxs = txSnap.data ?? [];
                  final prevBalance = _selectedGrocery == null
                      ? 0.0
                      : LedgerCalculator.computeGrocerySummary(
                          allTxs,
                          _selectedGrocery!.id,
                        ).balance;
                  final newBalance = _paymentMethod == PaymentMethod.credit
                      ? prevBalance + total
                      : prevBalance;

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryBlue,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'بيع كروت سريع',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<Grocery>(
                        initialValue: groceries.any(
                          (g) => g.id == _selectedGrocery?.id,
                        )
                            ? groceries.firstWhere(
                                (g) => g.id == _selectedGrocery!.id,
                              )
                            : null,
                        decoration: const InputDecoration(
                          labelText: '1. اختر البقالة',
                          prefixIcon: Icon(Icons.store, color: AppTheme.primaryBlue),
                        ),
                        items: groceries
                            .map((g) => DropdownMenuItem(
                                  value: g,
                                  child: Text(g.name),
                                ))
                            .toList(),
                        onChanged: (g) => setState(() => _selectedGrocery = g),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        '2. اختر الفئات والعدد',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 220),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: denoms.length,
                          itemBuilder: (ctx, i) {
                            final d = denoms[i];
                            final q = _quantities[d.id] ?? 0;
                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '${d.name} (${fmt.format(d.groceryPrice)})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                      color: AppTheme.debitRed,
                                    ),
                                    onPressed: q > 0
                                        ? () => setState(
                                            () => _quantities[d.id] = q - 1)
                                        : null,
                                  ),
                                  Text(
                                    '$q',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.add_circle_outline,
                                      color: AppTheme.creditGreen,
                                    ),
                                    onPressed: () => setState(
                                        () => _quantities[d.id] = q + 1),
                                  ),
                                  TextButton(
                                    onPressed: () => setState(
                                        () => _quantities[d.id] = q + 5),
                                    child: const Text('+5'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      const Divider(),
                      Row(
                        children: [
                          Expanded(
                            child: RadioListTile<PaymentMethod>(
                              dense: true,
                              title: const Text(
                                'آجل (عليه)',
                                style: TextStyle(
                                  color: AppTheme.debitRed,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              value: PaymentMethod.credit,
                              groupValue: _paymentMethod,
                              activeColor: AppTheme.debitRed,
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _paymentMethod = v);
                                }
                              },
                            ),
                          ),
                          Expanded(
                            child: RadioListTile<PaymentMethod>(
                              dense: true,
                              title: const Text(
                                'نقد',
                                style: TextStyle(
                                  color: AppTheme.creditGreen,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              value: PaymentMethod.cash,
                              groupValue: _paymentMethod,
                              activeColor: AppTheme.creditGreen,
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _paymentMethod = v);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.bottomBarBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'الإجمالي: ${fmt.format(total)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              'الرصيد الجديد: ${fmt.format(newBalance)}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: newBalance > 0
                                    ? AppTheme.debitRed
                                    : AppTheme.creditGreen,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _error!,
                          style: const TextStyle(
                            color: AppTheme.debitRed,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: (_saving ||
                                total <= 0 ||
                                _selectedGrocery == null)
                            ? null
                            : () => _saveSale(
                                  denoms,
                                  allTxs,
                                  total,
                                  prevBalance,
                                  newBalance,
                                ),
                        child: _saving
                            ? const CircularProgressIndicator(
                                color: Colors.white,
                              )
                            : const Text(
                                '3. حفظ وإرسال إشعار',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                      const SizedBox(height: 16),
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

  Future<void> _saveSale(
    List<CardDenomination> denoms,
    List<LedgerTransaction> allTxs,
    double total,
    double prevBalance,
    double newBalance,
  ) async {
    final grocery = _selectedGrocery!;
    if (!widget.currentUser.hasPermission((p) => p.canSell)) {
      setState(() => _error = 'ليس لديك صلاحية البيع');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final items = <SaleLineItem>[];
      for (final d in denoms) {
        final q = _quantities[d.id] ?? 0;
        if (q > 0) {
          items.add(SaleLineItem(
            denominationId: d.id,
            denominationName: d.name,
            quantity: q,
            unitPrice: d.groceryPrice,
          ));
        }
      }

      final tx = LedgerTransaction(
        id: const Uuid().v4(),
        type: TransactionType.sale,
        paymentMethod: _paymentMethod,
        distributorId: widget.currentUser.isOwner
            ? grocery.distributorId
            : widget.currentUser.uid,
        distributorName: widget.currentUser.name,
        groceryId: grocery.id,
        groceryName: grocery.name,
        items: items,
        amount: total,
        debit: total,
        credit: _paymentMethod == PaymentMethod.cash ? total : 0,
        note: _paymentMethod == PaymentMethod.cash ? 'بيع نقدي' : 'بيع آجل',
        deviceTimestamp: DateTime.now(),
      );

      final distDebt = LedgerCalculator.computeOverallSummary(
        allTxs,
        distributorId: tx.distributorId,
      ).balance;

      final savedTx = await widget.ledgerRepo.recordTransaction(
        tx,
        widget.currentUser,
        isOffline: widget.isOffline,
        groceryCeiling: grocery.creditCeiling,
        distributorDebtCeiling: widget.currentUser.debtCeiling,
        currentGroceryBalance: prevBalance,
        currentDistributorDebt: distDebt,
      );

      if (widget.onSaved != null) {
        await widget.onSaved!(savedTx, grocery, prevBalance, newBalance);
      }

      if (mounted) {
        Navigator.pop(context);
        await SuccessCheckmarkDialog.show(context, 'تم تسجيل البيع بنجاح');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }
}
