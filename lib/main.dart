import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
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
import 'features/licensing/activation_screen.dart';
import 'features/licensing/admin_license_generator_screen.dart';
import 'features/licensing/admin_owners_screen.dart';
import 'features/licensing/device_id_provider.dart';
import 'features/licensing/license_service.dart';
import 'features/messaging/messaging_service.dart';
import 'features/messaging/sms_sender.dart';
import 'features/messaging/templates_and_failed_screen.dart';
import 'features/messaging/whatsapp_sender.dart';
import 'features/networks/network_branch.dart';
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
  final deviceId = await DeviceIdProvider.getOrCreateDeviceId(prefs);
  runApp(
    KurotakApp(
      firebaseReady: firebaseReady,
      prefs: prefs,
      deviceId: deviceId,
    ),
  );
}

class KurotakApp extends StatefulWidget {
  final bool firebaseReady;
  final SharedPreferences prefs;
  final String deviceId;

  const KurotakApp({
    super.key,
    required this.firebaseReady,
    required this.prefs,
    required this.deviceId,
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
  late final LicenseRepository _licenseRepo;
  late final NetworkRepository _networkRepo;

  bool _biometricEnabled = false;
  bool _autoSmsEnabled = true;
  bool _useWhatsAppApi = false;
  bool _deviceActivated = false;
  String? _boundOwnerId;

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
      _licenseRepo = FirestoreLicenseRepository(prefs: widget.prefs);
      _networkRepo = FirestoreNetworkRepository();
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
      _licenseRepo = InMemoryLicenseRepository();
      _networkRepo = InMemoryNetworkRepository();
      _messagingService = MessagingService(
        smsSender: MethodChannelSmsSender(),
        whatsAppSender: WhatsAppUrlLauncherSender(),
        repo: InMemoryMessagingRepository(),
      );
      _syncService = SyncService()..startMonitoring();
    }

    _backupService = GoogleDriveBackupService();
    _pdfService = PdfStatementService();
    _checkActivation();
  }

  Future<void> _checkActivation() async {
    final localOk =
        await _licenseRepo.isDeviceLocallyActivated(widget.deviceId);
    if (!localOk) {
      if (mounted) setState(() => _deviceActivated = false);
      return;
    }
    final onlineOk = await _licenseRepo.verifyActiveLicenseOnline(
      deviceId: widget.deviceId,
    );
    if (mounted) setState(() => _deviceActivated = onlineOk);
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
      home: StreamBuilder<AppUser?>(
        stream: _authRepo.watchCurrentUser(),
        builder: (context, snap) {
          if (snap.hasError) {
            debugPrint('[SESSION_LOG] Auth stream error: ${snap.error}');
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline,
                          size: 56, color: AppTheme.debitRed),
                      const SizedBox(height: 12),
                      Text(
                        'تعذر قراءة بيانات الحساب:\n${snap.error}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppTheme.debitRed),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => _authRepo.signOut(),
                        child: const Text('العودة لتسجيل الدخول'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          final user = snap.data;

          // Admin (Asus) can always enter on any device to issue/manage licenses.
          if (user != null && user.isAdmin) {
            return _AdminShell(
              admin: user,
              authRepo: _authRepo,
              licenseRepo: _licenseRepo,
              ledgerRepo: _ledgerRepo,
              messagingService: _messagingService,
              backupService: _backupService,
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
          }

          // Require device activation before Owner/Distributor access.
          // Entering the hidden admin code inside ActivationScreen signs in as Asus directly.
          if (!_deviceActivated) {
            return ActivationScreen(
              deviceId: widget.deviceId,
              licenseRepo: _licenseRepo,
              onActivated: () => setState(() => _deviceActivated = true),
              onAdminCodeEntered: () async {
                await _authRepo.signInAsAdminDirect();
              },
            );
          }

          if (user == null) {
            return LoginScreen(
              authRepository: _authRepo,
              firebaseReady: widget.firebaseReady,
              deviceId: widget.deviceId,
            );
          }

          // Bind owner license once per session if newly registered on activated device
          if (user.isOwner && _boundOwnerId != user.uid) {
            _boundOwnerId = user.uid;
            _licenseRepo.bindLicenseToOwner(
              deviceId: widget.deviceId,
              ownerId: user.uid,
              ownerName: user.name,
            );
          }

          // BiometricGate wraps ONLY the authenticated MainShell so success enters home directly
          // and failure offers clean password fallback without looping.
          return BiometricGate(
            enabled: _biometricEnabled,
            onFallbackToPassword: () {
              debugPrint('[SESSION_LOG] Biometric fallback -> signing out to password login');
              _authRepo.signOut();
            },
            child: _MainShell(
              user: user,
              deviceId: widget.deviceId,
              authRepo: _authRepo,
              ledgerRepo: _ledgerRepo,
              closingRepo: _closingRepo,
              networkRepo: _networkRepo,
              licenseRepo: _licenseRepo,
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
            ),
          );
        },
      ),
    );
  }
}

class _AdminShell extends StatefulWidget {
  final AppUser admin;
  final AuthRepository authRepo;
  final LicenseRepository licenseRepo;
  final LedgerRepository ledgerRepo;
  final MessagingService messagingService;
  final GoogleDriveBackupService backupService;
  final bool biometricEnabled;
  final bool autoSmsEnabled;
  final bool useWhatsAppApi;
  final ValueChanged<bool> onBiometricChanged;
  final ValueChanged<bool> onAutoSmsChanged;
  final ValueChanged<bool> onWhatsAppModeChanged;

  const _AdminShell({
    required this.admin,
    required this.authRepo,
    required this.licenseRepo,
    required this.ledgerRepo,
    required this.messagingService,
    required this.backupService,
    required this.biometricEnabled,
    required this.autoSmsEnabled,
    required this.useWhatsAppApi,
    required this.onBiometricChanged,
    required this.onAutoSmsChanged,
    required this.onWhatsAppModeChanged,
  });

  @override
  State<_AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<_AdminShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      AdminOwnersScreen(
        currentUser: widget.admin,
        licenseRepo: widget.licenseRepo,
        authRepo: widget.authRepo,
      ),
      AdminLicenseGeneratorScreen(
        currentUser: widget.admin,
        licenseRepo: widget.licenseRepo,
      ),
      SettingsScreen(
        currentUser: widget.admin,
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
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.hub),
            label: 'صاحبات الشبكات',
          ),
          NavigationDestination(
            icon: Icon(Icons.vpn_key),
            label: 'مولّد الأكواد',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings),
            label: 'الإعدادات',
          ),
        ],
      ),
    );
  }
}

class _MainShell extends StatefulWidget {
  final AppUser user;
  final String deviceId;
  final AuthRepository authRepo;
  final LedgerRepository ledgerRepo;
  final DailyClosingRepository closingRepo;
  final NetworkRepository networkRepo;
  final LicenseRepository licenseRepo;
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
    required this.deviceId,
    required this.authRepo,
    required this.ledgerRepo,
    required this.closingRepo,
    required this.networkRepo,
    required this.licenseRepo,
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
  String _selectedNetworkId = 'default';
  bool _licenseRevoked = false;

  @override
  void initState() {
    super.initState();
    _verifyOwnerLicense();
  }

  Future<void> _verifyOwnerLicense() async {
    final ownerId =
        widget.user.isOwner ? widget.user.uid : widget.user.ownerId;
    if (ownerId.isEmpty) return;
    final ok = await widget.licenseRepo.verifyActiveLicenseOnline(
      deviceId: widget.deviceId,
      ownerId: ownerId,
    );
    if (!ok && mounted) {
      setState(() => _licenseRevoked = true);
    }
  }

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

  Future<void> _addNetworkDialog() async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة شبكة / فرع جديد'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'اسم الشبكة'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = ctrl.text.trim();
              if (name.isEmpty) return;
              final id = const Uuid().v4();
              await widget.networkRepo.saveNetwork(
                NetworkBranch(
                  id: id,
                  ownerId: widget.user.uid,
                  name: name,
                  createdAt: DateTime.now(),
                ),
              );
              setState(() => _selectedNetworkId = id);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    if (_licenseRevoked) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.block, size: 64, color: AppTheme.debitRed),
                const SizedBox(height: 12),
                const Text(
                  'تم سحب ترخيص صاحب الشبكة.\nيرجى التواصل مع المسؤول.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.debitRed,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => widget.authRepo.signOut(),
                  child: const Text('خروج'),
                ),
              ],
            ),
          ),
        ),
      );
    }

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
        DistributorsScreen(
          authRepository: widget.authRepo,
          ownerId: user.uid,
          networkId: _selectedNetworkId,
        ),
        GroceriesScreen(
          currentUser: user,
          ledgerRepo: widget.ledgerRepo,
          networkId: _selectedNetworkId,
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
          networkId: _selectedNetworkId,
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
            _NetworkSwitcherBar(
              ownerId: user.uid,
              networkRepo: widget.networkRepo,
              selectedNetworkId: _selectedNetworkId,
              onChanged: (id) => setState(() => _selectedNetworkId = id),
              onAddNetwork: _addNetworkDialog,
            ),
            Expanded(
              child: IndexedStack(
                index: _tab.clamp(0, pages.length - 1),
                children: pages,
              ),
            ),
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

    // Distributor navigation: بيع، تحصيل، بقالاتي، عهدتي (scoped to distributor's networkId)
    final distPages = [
      GroceriesScreen(
        currentUser: user,
        ledgerRepo: widget.ledgerRepo,
        networkId: user.networkId,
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
          Expanded(
            child: IndexedStack(
              index: _tab.clamp(0, distPages.length - 1),
              children: distPages,
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: (_tab + 2).clamp(2, 5),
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
                .watchGroceries(
                  distributorId: user.uid,
                  networkId: user.networkId,
                )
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

class _NetworkSwitcherBar extends StatelessWidget {
  final String ownerId;
  final NetworkRepository networkRepo;
  final String selectedNetworkId;
  final ValueChanged<String> onChanged;
  final VoidCallback onAddNetwork;

  const _NetworkSwitcherBar({
    required this.ownerId,
    required this.networkRepo,
    required this.selectedNetworkId,
    required this.onChanged,
    required this.onAddNetwork,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<NetworkBranch>>(
      stream: networkRepo.watchNetworks(ownerId),
      builder: (context, snap) {
        final networks = [
          NetworkBranch(
            id: 'default',
            ownerId: ownerId,
            name: 'الشبكة الرئيسية',
            createdAt: DateTime(2026),
          ),
          ...(snap.data ?? []),
        ];
        final activeId = networks.any((n) => n.id == selectedNetworkId)
            ? selectedNetworkId
            : 'default';

        return Material(
          color: AppTheme.darkBlue,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  const Icon(Icons.router, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: activeId,
                        dropdownColor: AppTheme.darkBlue,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                        iconEnabledColor: Colors.white,
                        items: networks
                            .map((n) => DropdownMenuItem<String>(
                                  value: n.id,
                                  child: Text(n.name),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) onChanged(v);
                        },
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onAddNetwork,
                    icon: const Icon(Icons.add, color: Colors.white, size: 18),
                    label: const Text(
                      'شبكة جديدة',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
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
