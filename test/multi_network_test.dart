import 'package:flutter_test/flutter_test.dart';
import 'package:kurotak/core/models/app_user.dart';
import 'package:kurotak/core/models/card_denomination.dart';
import 'package:kurotak/core/models/distributor_permissions.dart';
import 'package:kurotak/core/models/grocery.dart';
import 'package:kurotak/core/models/user_role.dart';
import 'package:kurotak/features/auth/auth_repository.dart';
import 'package:kurotak/features/ledger/ledger_repository.dart';
import 'package:kurotak/features/networks/network_branch.dart';

void main() {
  test('7. Owner networks isolate distributors, groceries, and inventory',
      () async {
    final authRepo = InMemoryAuthRepository();
    final ledgerRepo = InMemoryLedgerRepository();
    final netRepo = InMemoryNetworkRepository();

    final owner = AppUser(
      uid: 'owner_1',
      name: 'مالك متعدد الشبكات',
      phone: '777000111',
      email: 'multi@k.app',
      role: UserRole.owner,
      createdAt: DateTime(2026, 1, 1),
    );

    await netRepo.saveNetwork(NetworkBranch(
      id: 'net_a',
      ownerId: owner.uid,
      name: 'شبكة صنعاء',
      createdAt: DateTime(2026, 1, 1),
    ));
    await netRepo.saveNetwork(NetworkBranch(
      id: 'net_b',
      ownerId: owner.uid,
      name: 'شبكة تعز',
      createdAt: DateTime(2026, 1, 1),
    ));

    await authRepo.createDistributorAccount(
      name: 'موزع أ',
      phone: '777111001',
      username: 'd_a',
      password: 'password123',
      ownerId: owner.uid,
      networkId: 'net_a',
      debtCeiling: 10000,
      defaultGroceryCeiling: 2000,
      permissions: DistributorPermissions.allEnabled,
    );
    await authRepo.createDistributorAccount(
      name: 'موزع ب',
      phone: '777111002',
      username: 'd_b',
      password: 'password123',
      ownerId: owner.uid,
      networkId: 'net_b',
      debtCeiling: 10000,
      defaultGroceryCeiling: 2000,
      permissions: DistributorPermissions.allEnabled,
    );

    await ledgerRepo.saveGrocery(
      Grocery(
        id: 'g_a',
        networkId: 'net_a',
        name: 'بقالة أ',
        phone: '777000001',
        distributorId: 'dist_1',
        createdAt: DateTime(2026, 1, 1),
      ),
      owner,
    );
    await ledgerRepo.saveDenomination(
      const CardDenomination(
        id: 'd_b',
        networkId: 'net_b',
        name: 'كرت 200 تعز',
        faceValue: 200,
        distributorPrice: 180,
        groceryPrice: 190,
        ownerStock: 50,
      ),
      owner,
    );

    final distA = await authRepo
        .watchDistributors(ownerId: owner.uid, networkId: 'net_a')
        .first;
    final distB = await authRepo
        .watchDistributors(ownerId: owner.uid, networkId: 'net_b')
        .first;
    expect(distA.map((e) => e.name), ['موزع أ']);
    expect(distB.map((e) => e.name), ['موزع ب']);

    final grocA = await ledgerRepo.watchGroceries(networkId: 'net_a').first;
    final grocB = await ledgerRepo.watchGroceries(networkId: 'net_b').first;
    expect(grocA.length, 1);
    expect(grocB, isEmpty);

    final denomA =
        await ledgerRepo.watchDenominations(networkId: 'net_a').first;
    final denomB =
        await ledgerRepo.watchDenominations(networkId: 'net_b').first;
    expect(denomA, isEmpty);
    expect(denomB.length, 1);
  });
}
