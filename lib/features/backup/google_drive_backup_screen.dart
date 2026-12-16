import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_user.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/success_checkmark_dialog.dart';
import '../ledger/ledger_repository.dart';
import 'google_drive_backup_service.dart';

class GoogleDriveBackupScreen extends StatefulWidget {
  final AppUser currentUser;
  final LedgerRepository ledgerRepo;
  final GoogleDriveBackupService backupService;

  const GoogleDriveBackupScreen({
    super.key,
    required this.currentUser,
    required this.ledgerRepo,
    required this.backupService,
  });

  @override
  State<GoogleDriveBackupScreen> createState() =>
      _GoogleDriveBackupScreenState();
}

class _GoogleDriveBackupScreenState extends State<GoogleDriveBackupScreen> {
  bool _busy = false;
  List<DriveBackupInfo> _backups = [];
  String? _statusMsg;

  Future<void> _backupNow() async {
    setState(() {
      _busy = true;
      _statusMsg = null;
    });
    try {
      final denoms = await widget.ledgerRepo.watchDenominations().first;
      final movs = await widget.ledgerRepo.watchInventoryMovements().first;
      final grocs = await widget.ledgerRepo.watchGroceries().first;
      final txs = await widget.ledgerRepo.watchTransactions().first;

      final payload = KurotakBackupPayload(
        exportedAt: DateTime.now(),
        denominations: denoms,
        movements: movs,
        groceries: grocs,
        transactions: txs,
      );
      await widget.backupService.uploadBackup(payload);
      if (mounted) {
        await SuccessCheckmarkDialog.show(
          context,
          'تم حفظ النسخة الاحتياطية على جوجل درايف',
        );
      }
    } catch (e) {
      setState(() => _statusMsg = 'خطأ: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadBackups() async {
    setState(() {
      _busy = true;
      _statusMsg = null;
    });
    try {
      final list = await widget.backupService.listBackups();
      setState(() => _backups = list);
    } catch (e) {
      setState(() => _statusMsg = 'خطأ في جلب النسخ: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup(DriveBackupInfo info) async {
    setState(() {
      _busy = true;
      _statusMsg = null;
    });
    try {
      final payload = await widget.backupService.downloadBackup(info.id);
      await widget.backupService.restorePayload(
        payload: payload,
        repo: widget.ledgerRepo,
        actor: widget.currentUser,
      );
      if (mounted) {
        await SuccessCheckmarkDialog.show(
          context,
          'تم استرجاع العمليات بنجاح',
        );
      }
    } catch (e) {
      setState(() => _statusMsg = 'خطأ في الاسترجاع: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('yyyy-MM-dd HH:mm');
    return Scaffold(
      appBar: AppBar(title: const Text('جوجل درايف - النسخ الاحتياطي')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.add_to_drive,
                          color: AppTheme.creditGreen, size: 28),
                      SizedBox(width: 10),
                      Text(
                        'عمل نسخة احتياطية من قاعدة البيانات',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _busy ? null : _backupNow,
                    child: const Text('حفظ قاعدة البيانات على جوجل درايف'),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'استرجاع قاعدة البيانات',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _busy ? null : _loadBackups,
                    child: const Text('عرض النسخ المحفوظة على جوجل درايف'),
                  ),
                  if (_backups.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ..._backups.map((b) => ListTile(
                          title: Text(b.name, style: const TextStyle(fontSize: 13)),
                          subtitle: b.createdTime != null
                              ? Text(fmt.format(b.createdTime!.toLocal()))
                              : null,
                          trailing: TextButton(
                            onPressed: _busy ? null : () => _restoreBackup(b),
                            child: const Text('استرجاع'),
                          ),
                        )),
                  ],
                ],
              ),
            ),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_statusMsg != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _statusMsg!,
                style: const TextStyle(color: AppTheme.debitRed),
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}
