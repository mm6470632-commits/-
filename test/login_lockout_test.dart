import 'package:flutter_test/flutter_test.dart';
import 'package:kurotak/core/models/app_user.dart';
import 'package:kurotak/core/models/distributor_permissions.dart';
import 'package:kurotak/core/models/user_role.dart';
import 'package:kurotak/features/auth/auth_repository.dart';

void main() {
  group('6. Login Lockout Protection (2 attempts, Alerts & Unlock)', () {
    test('Owner locks after 2 failed attempts, notifies Admin, and Admin unlocks',
        () async {
      final repo = InMemoryAuthRepository();
      final owner = AppUser(
        uid: 'owner_1',
        name: 'شبكة السعادة',
        phone: '777000111',
        email: 'owner@k.app',
        role: UserRole.owner,
        createdAt: DateTime(2026, 1, 1),
      );
      repo.seedUser(owner, password: 'correct_pass');

      // 1st failed attempt
      await expectLater(
        () => repo.signIn('owner@k.app', 'wrong1', deviceId: 'KRT-DEV-1'),
        throwsStateError,
      );
      expect(repo.adminAlerts, isEmpty);

      // 2nd failed attempt -> locks & notifies Admin
      await expectLater(
        () => repo.signIn('owner@k.app', 'wrong2', deviceId: 'KRT-DEV-1'),
        throwsA(isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('تم قفل حسابك، تواصل مع المسؤول'),
        )),
      );
      expect(repo.adminAlerts.length, 1);
      expect(repo.adminAlerts.first.accountName, 'شبكة السعادة');
      expect(repo.adminAlerts.first.deviceId, 'KRT-DEV-1');
      expect(repo.adminAlerts.first.attempts, 2);

      // Even with correct password, still locked (no auto-unlock)
      await expectLater(
        () => repo.signIn('owner@k.app', 'correct_pass', deviceId: 'KRT-DEV-1'),
        throwsA(isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('تم قفل حسابك، تواصل مع المسؤول'),
        )),
      );

      // Admin unlocks -> can sign in
      await repo.unlockUser('owner_1');
      final signedIn = await repo.signIn(
        'owner@k.app',
        'correct_pass',
        deviceId: 'KRT-DEV-1',
      );
      expect(signedIn?.uid, 'owner_1');
    });

    test(
        'Distributor locks after 2 failed attempts (no Admin alert), Owner unlocks',
        () async {
      final repo = InMemoryAuthRepository();
      final dist = await repo.createDistributorAccount(
        name: 'سالم الموزع',
        phone: '777333444',
        username: 'salem1',
        password: 'dist_password',
        ownerId: 'owner_1',
        debtCeiling: 10000,
        defaultGroceryCeiling: 2000,
        permissions: DistributorPermissions.allEnabled,
      );

      await expectLater(
        () => repo.signIn('salem1', 'bad1', deviceId: 'KRT-DIST-1'),
        throwsStateError,
      );
      await expectLater(
        () => repo.signIn('salem1', 'bad2', deviceId: 'KRT-DIST-1'),
        throwsA(isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('تم قفل حسابك، تواصل مع المسؤول'),
        )),
      );

      // Distributor lock does NOT notify Admin (Owner handles it)
      expect(repo.adminAlerts, isEmpty);

      final lockedList = await repo.watchDistributors(ownerId: 'owner_1').first;
      expect(lockedList.first.isLocked, isTrue);

      // Owner unlocks distributor
      await repo.unlockUser(dist.uid);
      final signedIn = await repo.signIn('salem1', 'dist_password');
      expect(signedIn?.uid, dist.uid);
    });
  });
}
