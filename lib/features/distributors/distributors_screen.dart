import 'package:flutter/material.dart';
import '../../core/models/app_user.dart';
import '../../core/models/distributor_permissions.dart';
import '../../core/theme/app_theme.dart';
import '../auth/auth_repository.dart';

class DistributorsScreen extends StatelessWidget {
  final AuthRepository authRepository;

  const DistributorsScreen({super.key, required this.authRepository});

  @override
  Widget build(BuildContext context) {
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
        stream: authRepository.watchDistributors(),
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
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: d.isFrozen
                        ? AppTheme.debitRed
                        : AppTheme.primaryBlue,
                    child: Icon(
                      d.isFrozen ? Icons.ac_unit : Icons.person,
                      color: Colors.white,
                    ),
                  ),
                  title: Text(
                    d.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    'الهاتف: ${d.phone} | سقف الدين: ${d.debtCeiling.toStringAsFixed(0)}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        value: !d.isFrozen,
                        activeThumbColor: AppTheme.creditGreen,
                        inactiveThumbColor: AppTheme.debitRed,
                        onChanged: (active) async {
                          await authRepository.updateDistributor(
                            d.copyWith(isFrozen: !active),
                          );
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.tune, color: AppTheme.primaryBlue),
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
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final ceilingCtrl = TextEditingController(text: '50000');
    final groceryCeilingCtrl = TextEditingController(text: '10000');
    var perms = const DistributorPermissions();
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('إضافة موزع جديد'),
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
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration:
                        const InputDecoration(labelText: 'البريد الإلكتروني'),
                    validator: (v) => (v == null || !v.contains('@'))
                        ? 'بريد غير صحيح'
                        : null,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'كلمة المرور'),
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
                await authRepository.createDistributorAccount(
                  name: nameCtrl.text,
                  phone: phoneCtrl.text,
                  email: emailCtrl.text,
                  password: passCtrl.text,
                  debtCeiling: double.tryParse(ceilingCtrl.text) ?? 0,
                  defaultGroceryCeiling:
                      double.tryParse(groceryCeilingCtrl.text) ?? 0,
                  permissions: perms,
                );
                if (ctx.mounted) Navigator.pop(ctx);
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
                await authRepository.updateDistributor(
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
