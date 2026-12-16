import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/models/app_user.dart';
import 'core/models/grocery.dart';
import 'core/models/ledger_transaction.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/auth_repository.dart';
import 'features/auth/biometric_gate.dart';
import 'features/auth/login_screen.dart';
import 'features/backup/google_drive_backup_service.dart';
import 'features/closing/daily_closing_repository.dart';
import 'features/closing/daily_closing_screen.dart';
import 'features/custody/custody_screen.dart';
import 'features/dashboard/owner_dashboard_screen.dart';
import 'features/distributors/distributors_screen.dart';
import 'features/groceries/groceries_screen.dart';
import 'features/inventory/inventory_screen.dart';
import 'features/ledger/ledger_repository.dart';
import 'features/messaging/messaging_service.dart';
import 'features/messaging/sms_sender.dart';
import 'features/messaging/templates_and_failed_screen.dart';
import 'features/messaging/whatsapp_sender.dart';
import 'features/reports/pdf_statement_service.dart';
import 'features/reports/reports_screen.dart';
import 'features/sales/collection_dialog.dart';
import 'features/sales/quick_sale_sheet.dart';
import 'features/settings/settings_screen.dart';
import 'features/sync/sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  bool firebaseReady = false;
  try {
    await Firebase.initializeApp();
    SyncService.enableFirestoreOfflinePersistence(FirebaseFirestore.instance);
    firebaseReady = true;
  } catch (_) {
    firebaseReady = false;
  }

  final prefs = await SharedPreferences.getInstance();
  runApp(KurotakApp(firebaseReady: firebaseReady, prefs: prefs));
}

class KurotakApp extends StatefulWidget {
  final bool firebaseReady;
  final SharedPreferences prefs;

  const KurotakApp({
    super.key,
    required this.firebaseReady,
    required this.prefs,
  });

  @override
  State<KurotakApp> createState() => _KurotakAppState();
}

class _KurotakAppState extends State<KurotakApp> {
  late final AuthRepository _authRepo;
  late final LedgerRepository _ledgerRepo;
  late final DailyClosingRepository _closingRepo;
  late final MessagingService _messagingService;
  late final GoogleDriveBackupService _backupService;
  late final PdfStatementService _pdfService;
  late final SyncService _syncService;

  bool _biometricEnabled = false;
  bool _autoSmsEnabled = true;
  bool _useWhatsAppApi = false;

  @override
  void initState() {
    super.initState();
    _biometricEnabled = widget.prefs.getBool('biometric_lock') ?? false;
    _autoSmsEnabled = widget.prefs.getBool('auto_sms') ?? true;
    _useWhatsAppApi = widget.prefs.getBool('whatsapp_api') ?? false;

    if (widget.firebaseReady) {
      _authRepo = FirebaseAuthRepository();
      _ledgerRepo = FirestoreLedgerRepository();
      _closingRepo = FirestoreDailyClosingRepository();
      _messagingService = MessagingService(
        smsSender: MethodChannelSmsSender(),
        whatsAppSender: WhatsAppUrlLauncherSender(),
        repo: FirestoreMessagingRepository(),
      );
      _syncService = SyncService()
        ..startMonitoring(db: FirebaseFirestore.instance);
    } else {
      _authRepo = InMemoryAuthRepository();
      _ledgerRepo = InMemoryLedgerRepository();
      _closingRepo = InMemoryDailyClosingRepository();
      _messagingService = MessagingService(
        smsSender: MethodChannelSmsSender(),
        whatsAppSender: WhatsAppUrlLauncherSender(),
        repo: InMemoryMessagingRepository(),
      );
      _syncService = SyncService()..startMonitoring();
    }

    _backupService = GoogleDriveBackupService();
    _pdfService = PdfStatementService();
  }

  @override
  void dispose() {
    _syncService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'كروتك',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: BiometricGate(
        enabled: _biometricEnabled,
        child: StreamBuilder<AppUser?>(
          stream: _authRepo.watchCurrentUser(),
          builder: (context, snap) {
            final user = snap.data;
            if (user == null) {
              return LoginScreen(
                authRepository: _authRepo,
                firebaseReady: widget.firebaseReady,
              );
            }
            return _MainShell(
              user: user,
              authRepo: _authRepo,
              ledgerRepo: _ledgerRepo,
              closingRepo: _closingRepo,
              messagingService: _messagingService,
              backupService: _backupService,
              pdfService: _pdfService,
              syncService: _syncService,
              biometricEnabled: _biometricEnabled,
              autoSmsEnabled: _autoSmsEnabled,
              useWhatsAppApi: _useWhatsAppApi,
              onBiometricChanged: (v) {
                widget.prefs.setBool('biometric_lock', v);
                setState(() => _biometricEnabled = v);
              },
              onAutoSmsChanged: (v) {
                widget.prefs.setBool('auto_sms', v);
                setState(() => _autoSmsEnabled = v);
              },
              onWhatsAppModeChanged: (v) {
                widget.prefs.setBool('whatsapp_api', v);
                setState(() => _useWhatsAppApi = v);
              },
            );
          },
        ),
      ),
    );
  }
}

class _MainShell extends StatefulWidget {
  final AppUser user;
  final AuthRepository authRepo;
  final LedgerRepository ledgerRepo;
  final DailyClosingRepository closingRepo;
  final MessagingService messagingService;
  final GoogleDriveBackupService backupService;
  final PdfStatementService pdfService;
  final SyncService syncService;
  final bool biometricEnabled;
  final bool autoSmsEnabled;
  final bool useWhatsAppApi;
  final ValueChanged<bool> onBiometricChanged;
  final ValueChanged<bool> onAutoSmsChanged;
  final ValueChanged<bool> onWhatsAppModeChanged;

  const _MainShell({
    required this.user,
    required this.authRepo,
    required this.ledgerRepo,
    required this.closingRepo,
    required this.messagingService,
    required this.backupService,
    required this.pdfService,
    required this.syncService,
    required this.biometricEnabled,
    required this.autoSmsEnabled,
    required this.useWhatsAppApi,
    required this.onBiometricChanged,
    required this.onAutoSmsChanged,
    required this.onWhatsAppModeChanged,
  });

  @override
  State<_MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<_MainShell> {
  int _tab = 0;

  Future<void> _handleTxSaved(
    LedgerTransaction tx,
    Grocery grocery,
    double prevBal,
    double newBal,
  ) async {
    final msg = await widget.messagingService.sendTransactionNotifications(
      tx: tx,
      grocery: grocery,
      ownerPhone: '',
      previousBalance: prevBal,
      currentBalance: newBal,
      autoSmsEnabled: widget.autoSmsEnabled,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('تم الحفظ وإرسال الإشعار'),
        action: SnackBarAction(
          label: 'إرسال واتساب',
          onPressed: () {
            widget.messagingService.whatsAppSender.sendMessage(
              phone: grocery.whatsappPhone,
              message: msg,
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    if (user.isOwner) {
      final pages = [
        OwnerDashboardScreen(
          owner: user,
          ledgerRepo: widget.ledgerRepo,
          closingRepo: widget.closingRepo,
          onOpenClosings: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DailyClosingScreen(
                currentUser: user,
                closingRepo: widget.closingRepo,
                ledgerRepo: widget.ledgerRepo,
              ),
            ),
          ),
          onOpenMessages: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TemplatesAndFailedScreen(
                currentUser: user,
                messagingService: widget.messagingService,
              ),
            ),
          ),
          onOpenReports: () => setState(() => _tab = 4),
        ),
        DistributorsScreen(authRepository: widget.authRepo),
        GroceriesScreen(
          currentUser: user,
          ledgerRepo: widget.ledgerRepo,
          isOffline: widget.syncService.isOffline,
          onTxSaved: _handleTxSaved,
          onExportPdfWhatsApp: (g, txs) => widget.pdfService.shareStatementPdf(
            grocery: g,
            transactions: txs,
          ),
        ),
        InventoryScreen(
          currentUser: user,
          ledgerRepo: widget.ledgerRepo,
          authRepo: widget.authRepo,
        ),
        ReportsScreen(ledgerRepo: widget.ledgerRepo),
        SettingsScreen(
          currentUser: user,
          authRepo: widget.authRepo,
          ledgerRepo: widget.ledgerRepo,
          messagingService: widget.messagingService,
          backupService: widget.backupService,
          biometricEnabled: widget.biometricEnabled,
          onBiometricChanged: widget.onBiometricChanged,
          autoSmsEnabled: widget.autoSmsEnabled,
          onAutoSmsChanged: widget.onAutoSmsChanged,
          useWhatsAppBusinessApi: widget.useWhatsAppApi,
          onWhatsAppModeChanged: widget.onWhatsAppModeChanged,
        ),
      ];

      return Scaffold(
        body: Column(
          children: [
            _OfflineBanner(syncService: widget.syncService),
            Expanded(child: pages[_tab.clamp(0, pages.length - 1)]),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab.clamp(0, pages.length - 1),
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.today), label: 'اليوم'),
            NavigationDestination(icon: Icon(Icons.people), label: 'الموزعون'),
            NavigationDestination(icon: Icon(Icons.store), label: 'البقالات'),
            NavigationDestination(icon: Icon(Icons.inventory), label: 'المخزون'),
            NavigationDestination(icon: Icon(Icons.bar_chart), label: 'التقارير'),
            NavigationDestination(icon: Icon(Icons.settings), label: 'الإعدادات'),
          ],
        ),
      );
    }

    // Distributor navigation: بيع، تحصيل، بقالاتي، عهدتي
    final distPages = [
      GroceriesScreen(
        currentUser: user,
        ledgerRepo: widget.ledgerRepo,
        isOffline: widget.syncService.isOffline,
        onTxSaved: _handleTxSaved,
        onExportPdfWhatsApp: (g, txs) => widget.pdfService.shareStatementPdf(
          grocery: g,
          transactions: txs,
        ),
      ),
      CustodyScreen(distributor: user, ledgerRepo: widget.ledgerRepo),
      DailyClosingScreen(
        currentUser: user,
        closingRepo: widget.closingRepo,
        ledgerRepo: widget.ledgerRepo,
      ),
      SettingsScreen(
        currentUser: user,
        authRepo: widget.authRepo,
        ledgerRepo: widget.ledgerRepo,
        messagingService: widget.messagingService,
        backupService: widget.backupService,
        biometricEnabled: widget.biometricEnabled,
        onBiometricChanged: widget.onBiometricChanged,
        autoSmsEnabled: widget.autoSmsEnabled,
        onAutoSmsChanged: widget.onAutoSmsChanged,
        useWhatsAppBusinessApi: widget.useWhatsAppApi,
        onWhatsAppModeChanged: widget.onWhatsAppModeChanged,
      ),
    ];

    return Scaffold(
      body: Column(
        children: [
          _OfflineBanner(syncService: widget.syncService),
          Expanded(child: distPages[_tab.clamp(0, distPages.length - 1)]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab.clamp(0, distPages.length - 1),
        onDestinationSelected: (i) async {
          if (i == 0) {
            await QuickSaleSheet.show(
              context,
              currentUser: user,
              ledgerRepo: widget.ledgerRepo,
              isOffline: widget.syncService.isOffline,
              onSaved: _handleTxSaved,
            );
            return;
          }
          if (i == 1) {
            final grocs = await widget.ledgerRepo
                .watchGroceries(distributorId: user.uid)
                .first;
            if (!context.mounted) return;
            if (grocs.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('أضف بقالة أولاً للتحصيل')),
              );
              return;
            }
            await CollectionDialog.show(
              context,
              currentUser: user,
              ledgerRepo: widget.ledgerRepo,
              grocery: grocs.first,
              onSaved: _handleTxSaved,
            );
            return;
          }
          setState(() => _tab = i - 2);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.point_of_sale), label: 'بيع'),
          NavigationDestination(icon: Icon(Icons.payments), label: 'تحصيل'),
          NavigationDestination(icon: Icon(Icons.store), label: 'بقالاتي'),
          NavigationDestination(icon: Icon(Icons.inventory_2), label: 'عهدتي'),
          NavigationDestination(icon: Icon(Icons.fact_check), label: 'الإقفال'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'الإعدادات'),
        ],
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  final SyncService syncService;

  const _OfflineBanner({required this.syncService});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: syncService,
      builder: (context, _) {
        if (!syncService.isOffline && syncService.pendingWritesCount == 0) {
          return const SizedBox.shrink();
        }
        return Material(
          color: syncService.isOffline
              ? AppTheme.warningAmber
              : AppTheme.darkBlue,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    syncService.isOffline ? Icons.cloud_off : Icons.sync,
                    color: Colors.white,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    syncService.isOffline
                        ? 'وضع عدم الاتصال: العمليات محفوظة محلياً وستُزامن تلقائياً'
                        : 'جاري مزامنة ${syncService.pendingWritesCount} عملية...',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
