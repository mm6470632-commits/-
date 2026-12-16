import 'package:flutter/material.dart';
import '../../core/models/app_user.dart';
import '../../core/theme/app_theme.dart';
import '../auth/auth_repository.dart';
import '../backup/google_drive_backup_screen.dart';
import '../backup/google_drive_backup_service.dart';
import '../ledger/ledger_repository.dart';
import '../messaging/messaging_service.dart';
import '../messaging/templates_and_failed_screen.dart';

class SettingsScreen extends StatelessWidget {
  final AppUser currentUser;
  final AuthRepository authRepo;
  final LedgerRepository ledgerRepo;
  final MessagingService messagingService;
  final GoogleDriveBackupService backupService;
  final bool biometricEnabled;
  final ValueChanged<bool> onBiometricChanged;
  final bool autoSmsEnabled;
  final ValueChanged<bool> onAutoSmsChanged;
  final bool useWhatsAppBusinessApi;
  final ValueChanged<bool> onWhatsAppModeChanged;

  const SettingsScreen({
    super.key,
    required this.currentUser,
    required this.authRepo,
    required this.ledgerRepo,
    required this.messagingService,
    required this.backupService,
    required this.biometricEnabled,
    required this.onBiometricChanged,
    required this.autoSmsEnabled,
    required this.onAutoSmsChanged,
    required this.useWhatsAppBusinessApi,
    required this.onWhatsAppModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text('الحماية بالبصمة'),
            secondary: const Icon(Icons.fingerprint, color: AppTheme.primaryBlue),
            value: biometricEnabled,
            onChanged: onBiometricChanged,
          ),
          SwitchListTile(
            title: const Text('إرسال SMS تلقائي من الشريحة'),
            secondary: const Icon(Icons.sms, color: AppTheme.primaryBlue),
            value: autoSmsEnabled,
            onChanged: onAutoSmsChanged,
          ),
          SwitchListTile(
            title: const Text('استخدام WhatsApp Business API للإرسال التلقائي'),
            subtitle: const Text('الافتراضي: زر واتساب برسالة جاهزة'),
            secondary: const Icon(Icons.chat, color: AppTheme.creditGreen),
            value: useWhatsAppBusinessApi,
            onChanged: onWhatsAppModeChanged,
          ),
          const Divider(),
          ListTile(
            leading:
                const Icon(Icons.mark_chat_unread, color: AppTheme.primaryBlue),
            title: const Text('الرسائل الفاشلة وقوالب الرسائل'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => TemplatesAndFailedScreen(
                  currentUser: currentUser,
                  messagingService: messagingService,
                ),
              ),
            ),
          ),
          if (currentUser.isOwner) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Card(
                color: const Color(0xFFE8F5E9),
                child: ListTile(
                  leading: const Icon(
                    Icons.add_to_drive,
                    color: AppTheme.creditGreen,
                    size: 30,
                  ),
                  title: const Text(
                    'النسخ الاحتياطي على جوجل درايف',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('حفظ واسترجاع قاعدة البيانات'),
                  trailing: const Icon(Icons.edit, color: AppTheme.primaryBlue),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => GoogleDriveBackupScreen(
                        currentUser: currentUser,
                        ledgerRepo: ledgerRepo,
                        backupService: backupService,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout, color: AppTheme.debitRed),
            title: const Text(
              'تسجيل الخروج',
              style: TextStyle(
                color: AppTheme.debitRed,
                fontWeight: FontWeight.bold,
              ),
            ),
            onTap: () => authRepo.signOut(),
          ),
        ],
      ),
    );
  }
}
