import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kurotak/core/models/app_user.dart';
import 'package:kurotak/core/models/user_role.dart';
import 'package:kurotak/features/auth/auth_repository.dart';
import 'package:kurotak/features/auth/biometric_gate.dart';
import 'package:kurotak/features/auth/login_screen.dart';
import 'package:kurotak/features/closing/daily_closing_repository.dart';
import 'package:kurotak/features/dashboard/owner_dashboard_screen.dart';
import 'package:kurotak/features/ledger/ledger_repository.dart';
import 'package:kurotak/features/licensing/license_service.dart';

void main() {
  testWidgets(
      'Activated Owner signs in and stays on OwnerDashboard without bouncing back to login',
      (tester) async {
    final authRepo = InMemoryAuthRepository();
    final licenseRepo = InMemoryLicenseRepository();
    final ledgerRepo = InMemoryLedgerRepository();
    final closingRepo = InMemoryDailyClosingRepository();

    const deviceId = 'KRT-OWNER-STAY';
    await licenseRepo.saveAdminSecret(
      adminUid: 'asus_uid',
      newSecret: 'sample-secret',
    );
    final code = await licenseRepo.issueActivationCode(
      adminUid: 'asus_uid',
      targetDeviceId: deviceId,
    );
    await licenseRepo.activateDevice(deviceId: deviceId, enteredCode: code);

    final owner = AppUser(
      uid: 'owner_stay_1',
      name: 'مالك الشبكة',
      phone: '777000111',
      email: 'owner@kurotak.app',
      role: UserRole.owner,
      deviceId: deviceId,
      createdAt: DateTime(2026, 12, 17),
    );
    authRepo.seedUser(owner, password: 'password123');

    await tester.pumpWidget(
      MaterialApp(
        home: StreamBuilder<AppUser?>(
          stream: authRepo.watchCurrentUser(),
          builder: (context, snap) {
            final user = snap.data;
            if (user == null) {
              return LoginScreen(
                authRepository: authRepo,
                firebaseReady: true,
                deviceId: deviceId,
              );
            }
            return BiometricGate(
              enabled: false,
              child: OwnerDashboardScreen(
                owner: user,
                ledgerRepo: ledgerRepo,
                closingRepo: closingRepo,
                onOpenClosings: () {},
                onOpenMessages: () {},
                onOpenReports: () {},
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Enter owner credentials and tap login
    await tester.enterText(find.byType(TextFormField).at(0), 'owner@kurotak.app');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.tap(find.text('دخول'));
    await tester.pumpAndSettle();

    // Verify license check does not kick owner back even before bindLicenseToOwner
    final licOk = await licenseRepo.verifyActiveLicenseOnline(
      deviceId: deviceId,
      ownerId: owner.uid,
    );
    expect(licOk, isTrue);

    // Pump additional frames to verify Owner remains on Dashboard
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(find.text('كروتك - لوحة اليوم'), findsOneWidget);
    expect(find.text('كروتك - تسجيل الدخول'), findsNothing);
  });
}
