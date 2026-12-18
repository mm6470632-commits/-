import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kurotak/core/models/app_user.dart';
import 'package:kurotak/core/models/distributor_permissions.dart';
import 'package:kurotak/core/models/grocery.dart';
import 'package:kurotak/core/models/user_role.dart';
import 'package:kurotak/features/auth/auth_repository.dart';
import 'package:kurotak/features/closing/daily_closing_repository.dart';
import 'package:kurotak/features/dashboard/owner_dashboard_screen.dart';
import 'package:kurotak/features/distributors/distributors_screen.dart';
import 'package:kurotak/features/groceries/groceries_screen.dart';
import 'package:kurotak/features/inventory/inventory_screen.dart';
import 'package:kurotak/features/ledger/ledger_repository.dart';
import 'package:kurotak/features/reports/reports_screen.dart';

void main() {
  testWidgets(
      'Scenario 1: Adding denomination and grocery stays visible immediately without disappearing',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final authRepo = InMemoryAuthRepository();
    final ledgerRepo = InMemoryLedgerRepository();
    final owner = AppUser(
      uid: 'owner_1',
      name: 'المالك',
      phone: '777000111',
      email: 'o@k.app',
      role: UserRole.owner,
      createdAt: DateTime(2026, 1, 1),
    );

    // 1a. InventoryScreen add denomination
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: InventoryScreen(
            currentUser: owner,
            ledgerRepo: ledgerRepo,
            authRepo: authRepo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('فئة جديدة'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'كرت 500');
    await tester.enterText(fields.at(1), '500');
    await tester.enterText(fields.at(2), '450');
    await tester.enterText(fields.at(3), '480');
    await tester.enterText(fields.at(4), '100');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(find.text('كرت 500'), findsOneWidget);

    // Pump extra frames to ensure it does not flicker or disappear
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('كرت 500'), findsOneWidget);

    // 1b. GroceriesScreen add grocery
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: GroceriesScreen(
            currentUser: owner,
            ledgerRepo: ledgerRepo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.store_mall_directory_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'بقالة البركة');
    await tester.enterText(find.byType(TextFormField).at(1), '777555444');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(find.text('بقالة البركة'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('بقالة البركة'), findsOneWidget);
  });

  testWidgets(
      'Scenario 2: Distributor card sale icon is clickable and opens QuickSaleSheet',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final ledgerRepo = InMemoryLedgerRepository();
    final dist = AppUser(
      uid: 'dist_1',
      name: 'أحمد الموزع',
      phone: '777222333',
      username: 'ahmed1',
      role: UserRole.distributor,
      ownerId: 'owner_1',
      permissions: DistributorPermissions.allEnabled,
      createdAt: DateTime(2026, 1, 1),
    );
    await ledgerRepo.saveGrocery(
      Grocery(
        id: 'g_1',
        name: 'بقالة النجم',
        phone: '777888999',
        distributorId: dist.uid,
        createdAt: DateTime(2026, 1, 1),
      ),
      dist,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: GroceriesScreen(
            currentUser: dist,
            ledgerRepo: ledgerRepo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('بقالة النجم'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.note_add));
    await tester.pumpAndSettle();

    expect(find.text('بيع كروت سريع'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Scenario 3: Switching across 5 consecutive screens back and forth stays stable',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final authRepo = InMemoryAuthRepository();
    final ledgerRepo = InMemoryLedgerRepository();
    final closingRepo = InMemoryDailyClosingRepository();
    final owner = AppUser(
      uid: 'owner_1',
      name: 'المالك',
      phone: '777000111',
      email: 'o@k.app',
      role: UserRole.owner,
      createdAt: DateTime(2026, 1, 1),
    );
    await ledgerRepo.saveGrocery(
      Grocery(
        id: 'g_persist',
        name: 'بقالة الثبات',
        phone: '777000999',
        distributorId: 'dist_1',
        createdAt: DateTime(2026, 1, 1),
      ),
      owner,
    );

    int tab = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: StatefulBuilder(
            builder: (context, setState) {
              final pages = [
                OwnerDashboardScreen(
                  owner: owner,
                  ledgerRepo: ledgerRepo,
                  closingRepo: closingRepo,
                  onOpenClosings: () {},
                  onOpenMessages: () {},
                  onOpenReports: () {},
                ),
                DistributorsScreen(
                  authRepository: authRepo,
                  ownerId: owner.uid,
                ),
                GroceriesScreen(
                  currentUser: owner,
                  ledgerRepo: ledgerRepo,
                ),
                InventoryScreen(
                  currentUser: owner,
                  ledgerRepo: ledgerRepo,
                  authRepo: authRepo,
                ),
                ReportsScreen(ledgerRepo: ledgerRepo),
              ];
              return Scaffold(
                body: IndexedStack(index: tab, children: pages),
                bottomNavigationBar: NavigationBar(
                  selectedIndex: tab,
                  onDestinationSelected: (i) => setState(() => tab = i),
                  destinations: const [
                    NavigationDestination(icon: Icon(Icons.today), label: 'اليوم'),
                    NavigationDestination(icon: Icon(Icons.people), label: 'الموزعون'),
                    NavigationDestination(icon: Icon(Icons.store), label: 'البقالات'),
                    NavigationDestination(icon: Icon(Icons.inventory), label: 'المخزون'),
                    NavigationDestination(icon: Icon(Icons.bar_chart), label: 'التقارير'),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in ['الموزعون', 'البقالات', 'المخزون', 'التقارير', 'البقالات', 'اليوم']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    // Return to Groceries and verify data is still intact
    await tester.tap(find.text('البقالات'));
    await tester.pumpAndSettle();
    expect(find.text('بقالة الثبات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
