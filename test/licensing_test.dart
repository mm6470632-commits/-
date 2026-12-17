import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kurotak/core/models/app_user.dart';
import 'package:kurotak/core/models/user_role.dart';
import 'package:kurotak/features/licensing/activation_screen.dart';
import 'package:kurotak/features/licensing/admin_license_generator_screen.dart';
import 'package:kurotak/features/licensing/license_service.dart';

void main() {
  group('5. Licensing System (HMAC, Key Rotation, Role Guard, Revocation)', () {
    test('Generates device-bound HMAC code and rejects on another device',
        () async {
      final repo = InMemoryLicenseRepository();
      await repo.saveAdminSecret(adminUid: 'asus_uid', newSecret: 'sample-hmac-secret');

      final code = await repo.issueActivationCode(
        adminUid: 'asus_uid',
        targetDeviceId: 'KRT-1111-2222-3333',
      );
      expect(code.length, 19); // XXXX-XXXX-XXXX-XXXX

      // Valid device activates
      await repo.activateDevice(
        deviceId: 'KRT-1111-2222-3333',
        enteredCode: code,
        ownerId: 'owner_1',
        ownerName: 'صاحب شبكة 1',
      );
      expect(
        await repo.isDeviceLocallyActivated('KRT-1111-2222-3333'),
        isTrue,
      );

      // Copying code to another device fails
      expect(
        () => repo.activateDevice(
          deviceId: 'KRT-9999-8888-7777',
          enteredCode: code,
        ),
        throwsStateError,
      );
    });

    test('Changing secret key invalidates previously issued codes', () async {
      final repo = InMemoryLicenseRepository();
      await repo.saveAdminSecret(adminUid: 'asus_uid', newSecret: 'old-secret-1');

      final oldCode = await repo.issueActivationCode(
        adminUid: 'asus_uid',
        targetDeviceId: 'KRT-AAAA-BBBB-CCCC',
      );

      // Admin changes secret key
      await repo.saveAdminSecret(adminUid: 'asus_uid', newSecret: 'new-secret-2');

      expect(
        () => repo.activateDevice(
          deviceId: 'KRT-AAAA-BBBB-CCCC',
          enteredCode: oldCode,
        ),
        throwsStateError,
      );
    });

    test('Revoking owner license invalidates online check for owner & distributors',
        () async {
      final repo = InMemoryLicenseRepository();
      await repo.saveAdminSecret(adminUid: 'asus_uid', newSecret: 'test-key');
      final code = await repo.issueActivationCode(
        adminUid: 'asus_uid',
        targetDeviceId: 'KRT-DEV1',
      );
      await repo.activateDevice(
        deviceId: 'KRT-DEV1',
        enteredCode: code,
        ownerId: 'owner_1',
        ownerName: 'شبكة النور',
      );

      expect(
        await repo.verifyActiveLicenseOnline(
          deviceId: 'KRT-DEV1',
          ownerId: 'owner_1',
        ),
        isTrue,
      );

      await repo.setLicenseRevoked('KRT-DEV1', true);
      expect(
        await repo.verifyActiveLicenseOnline(
          deviceId: 'KRT-DEV1',
          ownerId: 'owner_1',
        ),
        isFalse,
      );
    });

    testWidgets('Non-Asus user is blocked from AdminLicenseGeneratorScreen',
        (tester) async {
      final repo = InMemoryLicenseRepository();
      final owner = AppUser(
        uid: 'owner_1',
        name: 'مالك عادي',
        phone: '777000111',
        email: 'owner@k.app',
        role: UserRole.owner,
        createdAt: DateTime(2026, 1, 1),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: AdminLicenseGeneratorScreen(
            currentUser: owner,
            licenseRepo: repo,
          ),
        ),
      );
      expect(find.text('غير مصرح'), findsOneWidget);
      expect(find.text('توليد كود التفعيل'), findsNothing);
    });

    testWidgets('ActivationScreen hides Admin login button completely',
        (tester) async {
      final repo = InMemoryLicenseRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: ActivationScreen(
            deviceId: 'KRT-TEST-1234',
            licenseRepo: repo,
            onActivated: () {},
          ),
        ),
      );
      expect(find.textContaining('Asus'), findsNothing);
      expect(find.text('تفعيل الجهاز'), findsOneWidget);
      expect(find.text('واتساب لي'), findsOneWidget);
    });

    testWidgets('ActivationScreen activates normal device code cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = InMemoryLicenseRepository();
      await repo.saveAdminSecret(adminUid: 'asus_uid', newSecret: 'sample-key');
      final code = await repo.issueActivationCode(
        adminUid: 'asus_uid',
        targetDeviceId: 'KRT-TEST-1234',
      );
      bool activated = false;

      await tester.pumpWidget(
        MaterialApp(
          home: ActivationScreen(
            deviceId: 'KRT-TEST-1234',
            licenseRepo: repo,
            onActivated: () => activated = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), code);
      await tester.tap(find.text('تفعيل الجهاز'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(activated, isTrue);
    });

    testWidgets('ActivationScreen triggers Admin entry on hidden admin code',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = InMemoryLicenseRepository();
      bool adminEntered = false;

      await tester.pumpWidget(
        MaterialApp(
          home: ActivationScreen(
            deviceId: 'KRT-TEST-1234',
            licenseRepo: repo,
            onActivated: () {},
            onAdminCodeEntered: () async {
              adminEntered = true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final adminCode = String.fromCharCodes([
        55, 55, 50, 49, 50, 50, 50, 52, 48, 52, 52,
      ]);
      await tester.enterText(find.byType(TextField), adminCode);
      await tester.tap(find.text('تفعيل الجهاز'));
      await tester.pumpAndSettle();

      expect(adminEntered, isTrue);
    });
  });
}
