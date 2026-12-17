import 'package:flutter_test/flutter_test.dart';
import 'package:kurotak/core/models/app_user.dart';
import 'package:kurotak/core/models/distributor_permissions.dart';
import 'package:kurotak/core/models/user_role.dart';
import 'package:kurotak/features/auth/auth_repository.dart';

void main() {
  group('Stage 1: Auth, Roles & Permissions', () {
    test('Owner always has all permissions even if map has false', () {
      final owner = AppUser(
        uid: 'owner_1',
        name: 'المالك',
        phone: '777000001',
        email: 'owner@kurotak.app',
        role: UserRole.owner,
        permissions: const DistributorPermissions(canSell: false),
        createdAt: DateTime(2026, 1, 1),
      );
      expect(owner.isOwner, isTrue);
      expect(owner.hasPermission((p) => p.canSell), isTrue);
      expect(owner.hasPermission((p) => p.canCancelInvoice), isTrue);
      expect(owner.hasPermission((p) => p.canExport), isTrue);
    });

    test('Frozen distributor loses all permissions and cannot sign in', () async {
      final repo = InMemoryAuthRepository();
      final dist = await repo.createDistributorAccount(
        name: 'أحمد الموزع',
        phone: '777111222',
        username: 'ahmed1',
        password: 'secret123',
        ownerId: 'owner_1',
        debtCeiling: 50000,
        defaultGroceryCeiling: 10000,
        permissions: DistributorPermissions.allEnabled,
      );
      expect(dist.hasPermission((p) => p.canSell), isTrue);

      final signedIn = await repo.signIn('ahmed1', 'secret123');
      expect(signedIn?.uid, dist.uid);

      final frozen = dist.copyWith(isFrozen: true);
      await repo.updateDistributor(frozen);

      expect(frozen.hasPermission((p) => p.canSell), isFalse);
      expect(frozen.hasPermission((p) => p.canCollect), isFalse);
      expect(frozen.hasPermission((p) => p.canViewReports), isFalse);

      expect(
        () => repo.signIn('ahmed1', 'secret123'),
        throwsStateError,
      );
    });

    test('All 9 distributor permission flags serialize and deserialize', () {
      const perms = DistributorPermissions(
        canAddGrocery: false,
        canSell: true,
        canCollect: false,
        canWithdraw: true,
        canEdit: false,
        canCancelInvoice: true,
        canDiscount: false,
        canViewReports: true,
        canExport: true,
      );
      final restored = DistributorPermissions.fromMap(perms.toMap());
      expect(restored.canAddGrocery, isFalse);
      expect(restored.canSell, isTrue);
      expect(restored.canCollect, isFalse);
      expect(restored.canWithdraw, isTrue);
      expect(restored.canEdit, isFalse);
      expect(restored.canCancelInvoice, isTrue);
      expect(restored.canDiscount, isFalse);
      expect(restored.canViewReports, isTrue);
      expect(restored.canExport, isTrue);
    });
  });
}
