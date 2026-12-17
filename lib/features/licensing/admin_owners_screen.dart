import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_user.dart';
import '../../core/theme/app_theme.dart';
import '../auth/auth_repository.dart';
import 'license_models.dart';
import 'license_service.dart';

class AdminOwnersScreen extends StatelessWidget {
  final AppUser currentUser;
  final LicenseRepository licenseRepo;
  final AuthRepository authRepo;

  const AdminOwnersScreen({
    super.key,
    required this.currentUser,
    required this.licenseRepo,
    required this.authRepo,
  });

  @override
  Widget build(BuildContext context) {
    if (!currentUser.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('غير مصرح')),
        body: const Center(child: Text('مخصص للأدمن (Asus) فقط')),
      );
    }
    final dateFmt = DateFormat('yyyy-MM-dd HH:mm');

    return Scaffold(
      appBar: AppBar(title: const Text('صاحبات الشبكات والتراخيص')),
      body: StreamBuilder<List<LicenseRecord>>(
        stream: licenseRepo.watchAllLicenses(),
        builder: (context, licSnap) {
          final licenses = licSnap.data ?? [];
          return StreamBuilder<List<AppUser>>(
            stream: authRepo.watchOwners(),
            builder: (context, ownerSnap) {
              final owners = ownerSnap.data ?? [];
              final ownerById = {for (final o in owners) o.uid: o};

              return ListView(
                padding: const EdgeInsets.all(10),
                children: [
                  Card(
                    color: AppTheme.bottomBarBg,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Text(
                            'الأجهزة المفعلة: ${licenses.length}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'الحسابات المقفلة: ${owners.where((o) => o.isLocked).length}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppTheme.debitRed,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (licenses.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text('لا توجد تراخيص مصدرة بعد'),
                      ),
                    )
                  else
                    ...licenses.map((lic) {
                      final owner = ownerById[lic.ownerId];
                      final isLocked = owner?.isLocked ?? false;
                      return Card(
                        color: lic.isRevoked || isLocked
                            ? const Color(0xFFFFEBEE)
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    owner?.name ??
                                        (lic.ownerName.isNotEmpty
                                            ? lic.ownerName
                                            : 'جهاز مفعل'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: lic.isRevoked || isLocked
                                          ? AppTheme.debitRed
                                          : AppTheme.creditGreen,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      lic.isRevoked
                                          ? 'مسحوب التفعيل'
                                          : (isLocked ? 'مقفل' : 'نشط'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text('معرف الجهاز: ${lic.deviceId}'),
                              Text(
                                'تاريخ التفعيل: ${dateFmt.format(lic.activatedAt)}',
                              ),
                              if (owner?.lastFailedAttemptAt != null)
                                Text(
                                  'آخر محاولة فاشلة: ${dateFmt.format(owner!.lastFailedAttemptAt!)} (${owner.failedLoginAttempts} محاولات)',
                                  style: const TextStyle(
                                    color: AppTheme.debitRed,
                                    fontSize: 12,
                                  ),
                                ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  if (isLocked && owner != null)
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppTheme.creditGreen,
                                      ),
                                      onPressed: () =>
                                          authRepo.unlockUser(owner.uid),
                                      icon: const Icon(Icons.lock_open, size: 18),
                                      label: const Text('إلغاء القفل'),
                                    ),
                                  const Spacer(),
                                  TextButton(
                                    onPressed: () =>
                                        licenseRepo.setLicenseRevoked(
                                      lic.deviceId,
                                      !lic.isRevoked,
                                    ),
                                    child: Text(
                                      lic.isRevoked
                                          ? 'إعادة التفعيل'
                                          : 'سحب التفعيل',
                                      style: TextStyle(
                                        color: lic.isRevoked
                                            ? AppTheme.creditGreen
                                            : AppTheme.debitRed,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 12),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      'تنبيهات قفل حسابات الملاك',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  _AdminAlertsList(),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _AdminAlertsList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    try {
      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('admin_alerts')
            .orderBy('timestamp', descending: true)
            .limit(30)
            .snapshots(),
        builder: (context, snap) {
          final docs = snap.data?.docs ?? [];
          if (docs.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(12),
              child: Text('لا توجد تنبيهات قفل حالياً'),
            );
          }
          return Column(
            children: docs.map((d) {
              final m = d.data();
              return Card(
                color: const Color(0xFFFFF3E0),
                child: ListTile(
                  leading: const Icon(Icons.security, color: AppTheme.debitRed),
                  title: Text(
                    'قفل حساب: ${m['accountName'] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    'الجهاز: ${m['deviceId'] ?? ''} • محاولات: ${m['attempts'] ?? 2}\nالوقت: ${m['timestamp'] ?? ''}',
                  ),
                ),
              );
            }).toList(),
          );
        },
      );
    } catch (_) {
      return const SizedBox.shrink();
    }
  }
}
