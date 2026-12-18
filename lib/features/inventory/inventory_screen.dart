import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../core/models/app_user.dart';
import '../../core/models/card_denomination.dart';
import '../../core/models/inventory_movement.dart';
import '../../core/theme/app_theme.dart';
import '../auth/auth_repository.dart';
import '../ledger/ledger_repository.dart';

class InventoryScreen extends StatefulWidget {
  final AppUser currentUser;
  final LedgerRepository ledgerRepo;
  final AuthRepository authRepo;
  final String networkId;

  const InventoryScreen({
    super.key,
    required this.currentUser,
    required this.ledgerRepo,
    required this.authRepo,
    this.networkId = 'default',
  });

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  late Stream<List<CardDenomination>> _denomStream;

  @override
  void initState() {
    super.initState();
    _denomStream = widget.ledgerRepo.watchDenominations(
      networkId: widget.networkId,
    );
  }

  @override
  void didUpdateWidget(covariant InventoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.networkId != widget.networkId ||
        oldWidget.ledgerRepo != widget.ledgerRepo) {
      _denomStream = widget.ledgerRepo.watchDenominations(
        networkId: widget.networkId,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المخزون وفئات الكروت'),
        actions: [
          IconButton(
            icon: const Icon(Icons.swap_horiz),
            tooltip: 'صرف / إرجاع / تالف',
            onPressed: () => _openMovementDialog(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.primaryBlue,
        foregroundColor: Colors.white,
        onPressed: () => _openDenominationDialog(context),
        icon: const Icon(Icons.add),
        label: const Text('فئة جديدة'),
      ),
      body: StreamBuilder<List<CardDenomination>>(
        stream: _denomStream,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'تعذر تحميل الفئات: ${snap.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.debitRed),
                ),
              ),
            );
          }
          if (snap.connectionState == ConnectionState.waiting &&
              !snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final denoms = snap.data ?? [];
          if (denoms.isEmpty) {
            return const Center(
              child: Text('لا توجد فئات كروت بعد. أضف فئة (100، 200، 500...)'),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(top: 8, bottom: 80),
            itemCount: denoms.length,
            itemBuilder: (context, index) {
              final d = denoms[index];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: d.isLowStock
                        ? AppTheme.warningAmber
                        : AppTheme.primaryBlue,
                    child: Text(
                      d.faceValue.toStringAsFixed(0),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Row(
                    children: [
                      Text(
                        d.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (d.isLowStock) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.debitRed,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'قارب على النفاد',
                            style: TextStyle(color: Colors.white, fontSize: 10),
                          ),
                        ),
                      ],
                    ],
                  ),
                  subtitle: Text(
                    'للموزع: ${d.distributorPrice} | للبقالة: ${d.groceryPrice} | بالمخزن: ${d.ownerStock}',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.edit, color: AppTheme.primaryBlue),
                    onPressed: () => _openDenominationDialog(context, existing: d),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _openDenominationDialog(
    BuildContext context, {
    CardDenomination? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final faceCtrl = TextEditingController(
      text: existing != null ? existing.faceValue.toStringAsFixed(0) : '',
    );
    final distPriceCtrl = TextEditingController(
      text: existing != null ? existing.distributorPrice.toStringAsFixed(0) : '',
    );
    final grocPriceCtrl = TextEditingController(
      text: existing != null ? existing.groceryPrice.toStringAsFixed(0) : '',
    );
    final stockCtrl = TextEditingController(
      text: existing != null ? existing.ownerStock.toString() : '0',
    );
    final thresholdCtrl = TextEditingController(
      text: existing != null ? existing.lowStockThreshold.toString() : '20',
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'إضافة فئة كرت' : 'تعديل ${existing.name}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'اسم الفئة (مثلاً: كرت 100)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: faceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'القيمة الاسمية'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: distPriceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'سعر للموزع'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: grocPriceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'سعر للبقالة'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: stockCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'الكمية بالمخزن'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: thresholdCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'حد التنبيه'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              final denom = CardDenomination(
                id: existing?.id ?? const Uuid().v4(),
                networkId: existing?.networkId ?? widget.networkId,
                name: nameCtrl.text.trim(),
                faceValue: double.tryParse(faceCtrl.text) ?? 0,
                distributorPrice: double.tryParse(distPriceCtrl.text) ?? 0,
                groceryPrice: double.tryParse(grocPriceCtrl.text) ?? 0,
                ownerStock: int.tryParse(stockCtrl.text) ?? 0,
                lowStockThreshold: int.tryParse(thresholdCtrl.text) ?? 20,
              );
              await widget.ledgerRepo.saveDenomination(denom, widget.currentUser);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  Future<void> _openMovementDialog(BuildContext context) async {
    final denoms = await widget.ledgerRepo
        .watchDenominations(networkId: widget.networkId)
        .first;
    final dists = await widget.authRepo
        .watchDistributors(
          ownerId: widget.currentUser.uid,
          networkId: widget.networkId,
        )
        .first;
    if (!context.mounted) return;
    if (denoms.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أضف فئة كرت أولاً')),
      );
      return;
    }

    var selectedDenom = denoms.first;
    AppUser? selectedDist = dists.isNotEmpty ? dists.first : null;
    var type = MovementType.issueToDistributor;
    final qtyCtrl = TextEditingController(text: '50');
    final noteCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('حركة مخزون (صرف / إرجاع / تالف)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<MovementType>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'نوع الحركة'),
                  items: MovementType.values
                      .map((t) => DropdownMenuItem(
                            value: t,
                            child: Text(t.labelAr),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => type = v);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<CardDenomination>(
                  initialValue: selectedDenom,
                  decoration: const InputDecoration(labelText: 'الفئة'),
                  items: denoms
                      .map((d) => DropdownMenuItem(
                            value: d,
                            child: Text('${d.name} (متوفر: ${d.ownerStock})'),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => selectedDenom = v);
                  },
                ),
                if (type != MovementType.ownerRestock && dists.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<AppUser>(
                    initialValue: selectedDist,
                    decoration: const InputDecoration(labelText: 'الموزع'),
                    items: dists
                        .map((d) => DropdownMenuItem(
                              value: d,
                              child: Text(d.name),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => selectedDist = v),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'الكمية'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظات'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                final qty = int.tryParse(qtyCtrl.text) ?? 0;
                if (qty <= 0) return;
                final mov = InventoryMovement(
                  id: const Uuid().v4(),
                  denominationId: selectedDenom.id,
                  denominationName: selectedDenom.name,
                  distributorId: type == MovementType.ownerRestock
                      ? ''
                      : (selectedDist?.uid ?? ''),
                  distributorName: type == MovementType.ownerRestock
                      ? 'المالك'
                      : (selectedDist?.name ?? ''),
                  type: type,
                  quantity: qty,
                  unitPrice: selectedDenom.distributorPrice,
                  note: noteCtrl.text.trim(),
                  actorId: widget.currentUser.uid,
                  deviceTimestamp: DateTime.now(),
                );
                await widget.ledgerRepo.recordInventoryMovement(
                  mov,
                  widget.currentUser,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('تنفيذ'),
            ),
          ],
        ),
      ),
    );
  }
}
