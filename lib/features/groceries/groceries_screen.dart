import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../core/models/app_user.dart';
import '../../core/models/grocery.dart';
import '../../core/models/ledger_transaction.dart';
import '../../core/services/ledger_calculator.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/debt_summary_bar.dart';
import '../ledger/ledger_repository.dart';
import '../sales/quick_sale_sheet.dart';
import 'grocery_ledger_screen.dart';

class GroceriesScreen extends StatefulWidget {
  final AppUser currentUser;
  final LedgerRepository ledgerRepo;
  final String networkId;
  final bool isOffline;
  final OnTransactionSaved? onTxSaved;
  final Future<void> Function(Grocery grocery, List<LedgerTransaction> txs)?
      onExportPdfWhatsApp;

  const GroceriesScreen({
    super.key,
    required this.currentUser,
    required this.ledgerRepo,
    this.networkId = 'default',
    this.isOffline = false,
    this.onTxSaved,
    this.onExportPdfWhatsApp,
  });

  @override
  State<GroceriesScreen> createState() => _GroceriesScreenState();
}

class _GroceriesScreenState extends State<GroceriesScreen> {
  String _search = '';
  bool _showSearch = false;
  late Stream<List<Grocery>> _grocStream;
  late Stream<List<LedgerTransaction>> _txStream;

  @override
  void initState() {
    super.initState();
    _initStreams();
  }

  @override
  void didUpdateWidget(covariant GroceriesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.networkId != widget.networkId ||
        oldWidget.currentUser.uid != widget.currentUser.uid ||
        oldWidget.ledgerRepo != widget.ledgerRepo) {
      _initStreams();
    }
  }

  void _initStreams() {
    final distFilter = widget.currentUser.isOwner ? null : widget.currentUser.uid;
    _grocStream = widget.ledgerRepo.watchGroceries(
      distributorId: distFilter,
      networkId: widget.networkId,
    );
    _txStream = widget.ledgerRepo.watchTransactions(distributorId: distFilter);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.##', 'en');
    final distFilter = widget.currentUser.isOwner ? null : widget.currentUser.uid;

    return Scaffold(
      appBar: AppBar(
        title: _showSearch
            ? TextField(
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  hintText: 'ابحث عن بقالة...',
                  hintStyle: TextStyle(color: Colors.white70),
                  border: InputBorder.none,
                  filled: false,
                ),
                onChanged: (v) => setState(() => _search = v.trim()),
              )
            : Text(widget.currentUser.isOwner ? 'البقالات' : 'بقالاتي'),
        actions: [
          IconButton(
            icon: Icon(_showSearch ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _showSearch = !_showSearch;
              if (!_showSearch) _search = '';
            }),
          ),
          if (widget.currentUser.hasPermission((p) => p.canAddGrocery))
            IconButton(
              icon: const Icon(Icons.store_mall_directory_outlined),
              tooltip: 'إضافة بقالة',
              onPressed: () => _openAddGroceryDialog(context),
            ),
        ],
      ),
      body: StreamBuilder<List<Grocery>>(
        stream: _grocStream,
        builder: (context, grocSnap) {
          if (grocSnap.hasError) {
            return Center(
              child: Text(
                'تعذر تحميل البقالات: ${grocSnap.error}',
                style: const TextStyle(color: AppTheme.debitRed),
              ),
            );
          }
          final groceries = (grocSnap.data ?? [])
              .where((g) =>
                  _search.isEmpty ||
                  g.name.contains(_search) ||
                  g.phone.contains(_search))
              .toList();

          return StreamBuilder<List<LedgerTransaction>>(
            stream: _txStream,
            builder: (context, txSnap) {
              final allTxs = txSnap.data ?? [];
              final overall = LedgerCalculator.computeOverallSummary(
                allTxs,
                distributorId: distFilter,
              );

              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.group,
                          color: AppTheme.primaryBlue,
                          size: 20,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '(${groceries.length})',
                          style: const TextStyle(
                            color: AppTheme.primaryBlue,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: groceries.isEmpty
                        ? const Center(
                            child: Text('لا توجد بقالات مطابقة'),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 12),
                            itemCount: groceries.length,
                            itemBuilder: (ctx, i) {
                              final g = groceries[i];
                              final sum = LedgerCalculator.computeGrocerySummary(
                                allTxs,
                                g.id,
                              );
                              final nearCeiling = g.creditCeiling > 0 &&
                                  sum.balance >= g.creditCeiling * 0.85;
                              final isDebit = sum.balance >= 0;

                              return Card(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => GroceryLedgerScreen(
                                          currentUser: widget.currentUser,
                                          grocery: g,
                                          ledgerRepo: widget.ledgerRepo,
                                          isOffline: widget.isOffline,
                                          onTxSaved: widget.onTxSaved,
                                          onExportPdfWhatsApp:
                                              widget.onExportPdfWhatsApp,
                                        ),
                                      ),
                                    );
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 32,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            color: isDebit
                                                ? const Color(0xFFFFEBEE)
                                                : const Color(0xFFE8F5E9),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Icon(
                                            isDebit
                                                ? Icons.keyboard_arrow_down
                                                : Icons.keyboard_arrow_up,
                                            color: isDebit
                                                ? AppTheme.debitRed
                                                : AppTheme.creditGreen,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      g.name,
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                  ),
                                                  if (nearCeiling) ...[
                                                    const SizedBox(width: 6),
                                                    const Icon(
                                                      Icons.warning_amber_rounded,
                                                      color: AppTheme
                                                          .warningAmber,
                                                      size: 18,
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                fmt.format(sum.balance.abs()),
                                                style: TextStyle(
                                                  color: isDebit
                                                      ? AppTheme.debitRed
                                                      : AppTheme.creditGreen,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            onTap: () => QuickSaleSheet.show(
                                              context,
                                              currentUser: widget.currentUser,
                                              ledgerRepo: widget.ledgerRepo,
                                              preselectedGrocery: g,
                                              isOffline: widget.isOffline,
                                              onSaved: widget.onTxSaved,
                                            ),
                                            child: Container(
                                              constraints: const BoxConstraints(
                                                minWidth: 48,
                                                minHeight: 48,
                                              ),
                                              padding: const EdgeInsets.all(6),
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  const Icon(
                                                    Icons.note_add,
                                                    color: AppTheme.primaryBlue,
                                                    size: 26,
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 6,
                                                      vertical: 1,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color:
                                                          AppTheme.primaryBlue,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              4),
                                                    ),
                                                    child: Text(
                                                      '${sum.txCount}',
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  DebtSummaryBar(
                    totalDebit: overall.totalDebit,
                    totalCredit: overall.totalCredit,
                    onAddTap: widget.currentUser.hasPermission((p) => p.canSell)
                        ? () => QuickSaleSheet.show(
                              context,
                              currentUser: widget.currentUser,
                              ledgerRepo: widget.ledgerRepo,
                              isOffline: widget.isOffline,
                              onSaved: widget.onTxSaved,
                            )
                        : null,
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _openAddGroceryDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final ceilingCtrl = TextEditingController(
      text: widget.currentUser.defaultGroceryCeiling > 0
          ? widget.currentUser.defaultGroceryCeiling.toStringAsFixed(0)
          : '10000',
    );
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة بقالة جديدة'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'اسم البقالة'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration:
                      const InputDecoration(labelText: 'رقم الهاتف / واتساب'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(labelText: 'العنوان'),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: ceilingCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'سقف البقالة'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final grocery = Grocery(
                id: const Uuid().v4(),
                networkId: widget.networkId,
                name: nameCtrl.text.trim(),
                phone: phoneCtrl.text.trim(),
                address: addressCtrl.text.trim(),
                distributorId: widget.currentUser.uid,
                creditCeiling: double.tryParse(ceilingCtrl.text) ?? 0,
                createdAt: DateTime.now(),
              );
              await widget.ledgerRepo.saveGrocery(grocery, widget.currentUser);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }
}
