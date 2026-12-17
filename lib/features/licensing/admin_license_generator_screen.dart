import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/app_user.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/success_checkmark_dialog.dart';
import 'license_service.dart';

class AdminLicenseGeneratorScreen extends StatefulWidget {
  final AppUser currentUser;
  final LicenseRepository licenseRepo;

  const AdminLicenseGeneratorScreen({
    super.key,
    required this.currentUser,
    required this.licenseRepo,
  });

  @override
  State<AdminLicenseGeneratorScreen> createState() =>
      _AdminLicenseGeneratorScreenState();
}

class _AdminLicenseGeneratorScreenState
    extends State<AdminLicenseGeneratorScreen> {
  final _deviceIdCtrl = TextEditingController();
  final _newSecretCtrl = TextEditingController();
  String? _generatedCode;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _deviceIdCtrl.dispose();
    _newSecretCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final targetId = _deviceIdCtrl.text.trim();
    if (targetId.isEmpty) {
      setState(() => _error = 'أدخل معرف الجهاز');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final code = await widget.licenseRepo.issueActivationCode(
        adminUid: widget.currentUser.uid,
        targetDeviceId: targetId,
      );
      if (mounted) {
        setState(() {
          _generatedCode = code;
          _busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  Future<void> _changeSecret() async {
    final secret = _newSecretCtrl.text.trim();
    if (secret.length < 6) {
      setState(() => _error = 'المفتاح السري يجب أن يكون 6 أحرف/أرقام على الأقل');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.licenseRepo.saveAdminSecret(
        adminUid: widget.currentUser.uid,
        newSecret: secret,
      );
      _newSecretCtrl.clear();
      if (mounted) {
        setState(() {
          _busy = false;
          _generatedCode = null;
        });
        await SuccessCheckmarkDialog.show(
          context,
          'تم تحديث المفتاح السري وإبطال الأكواد القديمة',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.currentUser.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('غير مصرح')),
        body: const Center(
          child: Text(
            'هذه الشاشة مخصصة لحساب الأدمن (Asus) فقط.',
            style: TextStyle(
              color: AppTheme.debitRed,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('مولّد أكواد التفعيل (Asus)')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'توليد كود تفعيل لجهاز جديد',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _deviceIdCtrl,
                    decoration: const InputDecoration(
                      labelText: 'معرف الجهاز (Device ID)',
                      prefixIcon: Icon(Icons.phonelink_lock),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _busy ? null : _generate,
                    icon: const Icon(Icons.vpn_key),
                    label: const Text('توليد كود التفعيل'),
                  ),
                  if (_generatedCode != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.creditGreen),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              _generatedCode!,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: AppTheme.creditGreen,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.copy),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: _generatedCode!),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('تم نسخ الكود')),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'تغيير المفتاح السري',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppTheme.debitRed,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'عند تغيير المفتاح السري، يُخزَّن مشفراً في Firestore ويتم إبطال جميع الأكواد المولّدة بالمفتاح القديم تلقائياً.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _newSecretCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'المفتاح السري الجديد',
                      prefixIcon: Icon(Icons.security),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.debitRed,
                    ),
                    onPressed: _busy ? null : _changeSecret,
                    icon: const Icon(Icons.sync_lock),
                    label: const Text('حفظ المفتاح السري الجديد'),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.debitRed,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
