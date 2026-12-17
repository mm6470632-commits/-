import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kurotak/core/models/app_user.dart';
import 'package:kurotak/core/models/distributor_permissions.dart';
import 'package:kurotak/core/models/user_role.dart';
import 'package:kurotak/features/auth/auth_repository.dart';
import 'package:kurotak/features/distributors/distributors_screen.dart';

void main() {
  testWidgets('2. Owner navigates to DistributorsScreen without exceptions',
      (tester) async {
    final authRepo = InMemoryAuthRepository();
    await authRepo.createDistributorAccount(
      name: 'موزع تجريبي',
      phone: '777111222',
      username: 'd1',
      password: 'password123',
      ownerId: 'owner_1',
      debtCeiling: 50000,
      defaultGroceryCeiling: 10000,
      permissions: const DistributorPermissions(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            DistributorsScreen(authRepository: authRepo),
                      ),
                    );
                  },
                  child: const Text('الموزعون'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('الموزعون'));
    await tester.pumpAndSettle();

    expect(find.text('الموزعون والصلاحيات'), findsOneWidget);
    expect(find.textContaining('موزع تجريبي'), findsOneWidget);
    expect(find.text('إضافة موزع'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('2b. AppUser.fromMap handles dynamic permissions map safely', () {
    final user = AppUser.fromMap({
      'uid': 'u1',
      'name': 'مالك',
      'phone': '777000000',
      'email': 'o@k.app',
      'role': UserRole.owner.key,
      'permissions': <dynamic, dynamic>{'canSell': true},
    });
    expect(user.isOwner, isTrue);
    expect(user.permissions.canSell, isTrue);
  });
}
