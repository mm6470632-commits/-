import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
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
  final Future<void> Function()? onAdminCodeEntered;

  const ActivationScreen({
    super.key,
    required this.deviceId,
    required this.licenseRepo,
    required this.onActivated,
    this.onAdminCodeEntered,
  });

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  // Yemen (+967) + 781108737
  static const String _adminWhatsAppPhone = '967781108737';
  // SHA-256 of hidden admin access code (never stored in plaintext)
  static const String _adminCodeSha256 =
      '4d24279abecdbd0385f9225373c04eb0829a3b40024be61bcbb0ad6daf415f2e';

  final _codeCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ensureAnonymousAuth();
  }

  Future<void> _ensureAnonymousAuth() async {
    try {
      if (Firebase.apps.isEmpty) return;
      final auth = FirebaseAuth.instance;
      if (auth.currentUser == null) {
        await auth.signInAnonymously();
      }
    } catch (_) {
      // Ignored when offline or in unit tests without Firebase
    }
  }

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
      await _ensureAnonymousAuth();
      final enteredDigest = sha256.convert(utf8.encode(code)).toString();
      if (enteredDigest == _adminCodeSha256 &&
          widget.onAdminCodeEntered != null) {
        await widget.onAdminCodeEntered!();
        if (mounted) setState(() => _loading = false);
        return;
      }

      await widget.licenseRepo.activateDevice(
        deviceId: widget.deviceId,
        enteredCode: code,
      );
      if (mounted) {
        setState(() => _loading = false);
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
                        labelText: 'أدخل كود التفعيل',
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
