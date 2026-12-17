import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/success_checkmark_dialog.dart';
import '../messaging/whatsapp_sender.dart';
import 'license_service.dart';

class ActivationScreen extends StatefulWidget {
  final String deviceId;
  final LicenseRepository licenseRepo;
  final VoidCallback onActivated;
  final VoidCallback? onAdminLoginTap;

  const ActivationScreen({
    super.key,
    required this.deviceId,
    required this.licenseRepo,
    required this.onActivated,
    this.onAdminLoginTap,
  });

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  static const String _adminWhatsAppPhone = '77212224044';
  final _codeCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'أدخل كود التفعيل');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.licenseRepo.activateDevice(
        deviceId: widget.deviceId,
        enteredCode: code,
      );
      if (mounted) {
        await SuccessCheckmarkDialog.show(context, 'تم تفعيل الجهاز بنجاح');
        widget.onActivated();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تفعيل تطبيق كروتك')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.verified_user_outlined,
                      size: 58,
                      color: AppTheme.primaryBlue,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'هذا الجهاز غير مفعّل بعد',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'أرسل معرف الجهاز إلى المسؤول للحصول على كود التفعيل الخاص بجهازك:',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: Colors.black54),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.bottomBarBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SelectableText(
                        widget.deviceId,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: widget.deviceId),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تم نسخ معرف الجهاز'),
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy),
                            label: const Text('نسخ'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.creditGreen,
                            ),
                            onPressed: () {
                              WhatsAppUrlLauncherSender().sendMessage(
                                phone: _adminWhatsAppPhone,
                                message:
                                    'السلام عليكم، أرجو تفعيل تطبيق كروتك.\nمعرف الجهاز:\n${widget.deviceId}',
                              );
                            },
                            icon: const Icon(Icons.chat),
                            label: const Text('واتساب لي'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _codeCtrl,
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(
                        labelText: 'أدخل كود التفعيل (XXXX-XXXX-XXXX-XXXX)',
                        prefixIcon: Icon(Icons.vpn_key),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppTheme.debitRed,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _loading ? null : _activate,
                      child: _loading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'تفعيل الجهاز',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                    if (widget.onAdminLoginTap != null) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: widget.onAdminLoginTap,
                        child: const Text('دخول الأدمن (Asus)'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
