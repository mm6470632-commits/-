import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_user.dart';
import '../../core/models/distributor_permissions.dart';
import '../../core/theme/app_theme.dart';
import '../auth/auth_repository.dart';

class DistributorsScreen extends StatefulWidget {
  final AuthRepository authRepository;
  final String ownerId;
  final String networkId;

  const DistributorsScreen({
    super.key,
    required this.authRepository,
    this.ownerId = '',
    this.networkId = '',
  });

  @override
  State<DistributorsScreen> createState() => _DistributorsScreenState();
}

class _DistributorsScreenState extends State<DistributorsScreen> {
  late Stream<List<AppUser>> _distStream;

  @override
  void initState() {
    super.initState();
    _initStream();
  }

  @override
  void didUpdateWidget(covariant DistributorsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ownerId != widget.ownerId ||
        oldWidget.networkId != widget.networkId ||
        oldWidget.authRepository != widget.authRepository) {
      _initStream();
    }
  }

  void _initStream() {
    _distStream = widget.authRepository.watchDistributors(
      ownerId: widget.ownerId.isEmpty ? null : widget.ownerId,
      networkId: widget.networkId.isEmpty ? null : widget.networkId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('yyyy-MM-dd HH:mm');
    return Scaffold(
      appBar: AppBar(title: const Text('الموزعون والصلاحيات')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.primaryBlue,
        foregroundColor: Colors.white,
        onPressed: () => _openCreateDistributorDialog(context),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('إضافة موزع'),
      ),
      body: StreamBuilder<List<AppUser>>(
        stream: _distStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'تعذر تحميل الموزعين: ${snapshot.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.debitRed),
                ),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final distributors = snapshot.data ?? [];
          if (distributors.isEmpty) {
            return const Center(
              child: Text(
                'لا يوجد موزعون بعد.\nاضغط "إضافة موزع" لإنشاء حساب فرعي.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: Colors.black54),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(top: 8, bottom: 80),
            itemCount: distributors.length,
            itemBuilder: (context, index) {
              final d = distributors[index];
              return Card(
                color: d.isLocked ? const Color(0xFFFFEBEE) : null,
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: d.isLocked || d.isFrozen
                        ? AppTheme.debitRed
                        : AppTheme.primaryBlue,
                    child: Icon(
                      d.isLocked
                          ? Icons.lock
                          : (d.isFrozen ? Icons.ac_unit : Icons.person),
                      color: Colors.white,
                    ),
                  ),
                  title: Text(
                    '${d.name} (${d.username})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الهاتف: ${d.phone} | سقف الدين: ${d.debtCeiling.toStringAsFixed(0)}',
                      ),
                      if (d.isLocked)
                        Text(
                          'مقفل بعد ${d.failedLoginAttempts} محاولات فاشلة'
                          '${d.lastFailedAttemptAt != null ? ' • ${dateFmt.format(d.lastFailedAttemptAt!)}' : ''}',
                          style: const TextStyle(
                            color: AppTheme.debitRed,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (d.isLocked)
                        IconButton(
                          icon: const Icon(
                            Icons.lock_open,
                            color: AppTheme.creditGreen,
                          ),
                          tooltip: 'إلغاء القفل',
                          onPressed: () =>
                              widget.authRepository.unlockUser(d.uid),
                        ),
                      Switch(
                        value: !d.isFrozen,
                        activeThumbColor: AppTheme.creditGreen,
                        inactiveThumbColor: AppTheme.debitRed,
                        onChanged: (active) async {
                          await widget.authRepository.updateDistributor(
                            d.copyWith(isFrozen: !active),
                          );
                        },
                      ),
                      IconButton(
                        icon:
                            const Icon(Icons.tune, color: AppTheme.primaryBlue),
                        tooltip: 'تعديل الصلاحيات والسقف',
                        onPressed: () => _openPermissionsDialog(context, d),
                      ),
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

  Future<void> _openCreateDistributorDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final usernameCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final ceilingCtrl = TextEditingController(text: '50000');
    final groceryCeilingCtrl = TextEditingController(text: '10000');
    var perms = const DistributorPermissions();
    final formKey = GlobalKey<FormState>();
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('إضافة موزع جديد (بدون بريد)'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'الاسم'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'رقم الهاتف'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: usernameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'معرف الدخول (مثل: ahmed1)',
                    ),
                    validator: (v) {
                      if (v == null || v.trim().length < 3) {
                        return '3 أحرف على الأقل';
                      }
                      if (v.contains('@') || v.contains(' ')) {
                        return 'بدون مسافات أو @';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'كلمة السر'),
                    validator: (v) =>
                        (v == null || v.length < 6) ? '6 أحرف على الأقل' : null,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: ceilingCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'سقف دين الموزع'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: groceryCeilingCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'سقف افتراضي للبقالة'),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: const TextStyle(color: AppTheme.debitRed),
                    ),
                  ],
                  const Divider(),
                  const Text(
                    'الصلاحيات',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  ..._permissionSwitches(perms, (updated) {
                    setState(() => perms = updated);
                  }),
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
                try {
                  await widget.authRepository.createDistributorAccount(
                    name: nameCtrl.text,
                    phone: phoneCtrl.text,
                    username: usernameCtrl.text,
                    password: passCtrl.text,
                    ownerId: widget.ownerId,
                    networkId:
                        widget.networkId.isEmpty ? 'default' : widget.networkId,
                    debtCeiling: double.tryParse(ceilingCtrl.text) ?? 0,
                    defaultGroceryCeiling:
                        double.tryParse(groceryCeilingCtrl.text) ?? 0,
                    permissions: perms,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  setState(() => errorMsg = e.toString());
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openPermissionsDialog(
      BuildContext context, AppUser distributor) async {
    var perms = distributor.permissions;
    var isFrozen = distributor.isFrozen;
    final ceilingCtrl =
        TextEditingController(text: distributor.debtCeiling.toStringAsFixed(0));
    final groceryCeilingCtrl = TextEditingController(
      text: distributor.defaultGroceryCeiling.toStringAsFixed(0),
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('صلاحيات: ${distributor.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text(
                    'تجميد فوري للحساب',
                    style: TextStyle(
                      color: AppTheme.debitRed,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  value: isFrozen,
                  activeThumbColor: AppTheme.debitRed,
                  onChanged: (v) => setState(() => isFrozen = v),
                ),
                TextField(
                  controller: ceilingCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'سقف دين الموزع'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: groceryCeilingCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'سقف لكل بقالة'),
                ),
                const Divider(),
                ..._permissionSwitches(perms, (updated) {
                  setState(() => perms = updated);
                }),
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
                await widget.authRepository.updateDistributor(
                  distributor.copyWith(
                    isFrozen: isFrozen,
                    debtCeiling: double.tryParse(ceilingCtrl.text) ??
                        distributor.debtCeiling,
                    defaultGroceryCeiling:
                        double.tryParse(groceryCeilingCtrl.text) ??
                            distributor.defaultGroceryCeiling,
                    permissions: perms,
                  ),
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('حفظ التعديلات'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _permissionSwitches(
    DistributorPermissions perms,
    ValueChanged<DistributorPermissions> onChanged,
  ) {
    return [
      SwitchListTile(
        dense: true,
        title: const Text('إضافة بقالة'),
        value: perms.canAddGrocery,
        onChanged: (v) => onChanged(perms.copyWith(canAddGrocery: v)),
      ),
      SwitchListTile(
        dense: true,
        title: const Text('بيع'),
        value: perms.canSell,
        onChanged: (v) => onChanged(perms.copyWith(canSell: v)),
      ),
      SwitchListTile(
        dense: true,
        title: const Text('تحصيل'),
        value: perms.canCollect,
        onChanged: (v) => onChanged(perms.copyWith(canCollect: v)),
      ),
      SwitchListTile(
        dense: true,
        title: const Text('سحب'),
        value: perms.canWithdraw,
        onChanged: (v) => onChanged(perms.copyWith(canWithdraw: v)),
      ),
      SwitchListTile(
        dense: true,
        title: const Text('تعديل'),
        value: perms.canEdit,
        onChanged: (v) => onChanged(perms.copyWith(canEdit: v)),
      ),
      SwitchListTile(
        dense: true,
        title: const Text('إلغاء فاتورة (قيد عكسي)'),
        value: perms.canCancelInvoice,
        onChanged: (v) => onChanged(perms.copyWith(canCancelInvoice: v)),
      ),
      SwitchListTile(
        dense: true,
        title: const Text('خصم'),
        value: perms.canDiscount,
        onChanged: (v) => onChanged(perms.copyWith(canDiscount: v)),
      ),
      SwitchListTile(
        dense: true,
        title: const Text('رؤية التقارير'),
        value: perms.canViewReports,
        onChanged: (v) => onChanged(perms.copyWith(canViewReports: v)),
      ),
      SwitchListTile(
        dense: true,
        title: const Text('تصدير'),
        value: perms.canExport,
        onChanged: (v) => onChanged(perms.copyWith(canExport: v)),
      ),
    ];
  }
}
