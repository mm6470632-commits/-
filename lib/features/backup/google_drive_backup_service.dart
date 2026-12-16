import 'dart:convert';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import '../../core/models/app_user.dart';
import '../../core/models/card_denomination.dart';
import '../../core/models/grocery.dart';
import '../../core/models/inventory_movement.dart';
import '../../core/models/ledger_transaction.dart';
import '../ledger/ledger_repository.dart';

class GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _inner.send(request..headers.addAll(_headers));
  }
}

class DriveBackupInfo {
  final String id;
  final String name;
  final DateTime? createdTime;

  const DriveBackupInfo({
    required this.id,
    required this.name,
    this.createdTime,
  });
}

class KurotakBackupPayload {
  final DateTime exportedAt;
  final List<CardDenomination> denominations;
  final List<InventoryMovement> movements;
  final List<Grocery> groceries;
  final List<LedgerTransaction> transactions;

  const KurotakBackupPayload({
    required this.exportedAt,
    required this.denominations,
    required this.movements,
    required this.groceries,
    required this.transactions,
  });

  String toJsonString() => jsonEncode({
        'version': 1,
        'exportedAt': exportedAt.toIso8601String(),
        'denominations': denominations.map((e) => e.toMap()).toList(),
        'movements': movements.map((e) => e.toMap()).toList(),
        'groceries': groceries.map((e) => e.toMap()).toList(),
        'transactions': transactions.map((e) => e.toMap()).toList(),
      });

  factory KurotakBackupPayload.fromJsonString(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return KurotakBackupPayload(
      exportedAt: DateTime.tryParse(map['exportedAt'] as String? ?? '') ??
          DateTime.now(),
      denominations: (map['denominations'] as List<dynamic>? ?? [])
          .map((e) => CardDenomination.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      movements: (map['movements'] as List<dynamic>? ?? [])
          .map((e) => InventoryMovement.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      groceries: (map['groceries'] as List<dynamic>? ?? [])
          .map((e) => Grocery.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      transactions: (map['transactions'] as List<dynamic>? ?? [])
          .map((e) => LedgerTransaction.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class GoogleDriveBackupService {
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [drive.DriveApi.driveAppdataScope],
  );

  GoogleSignInAccount? get currentAccount => _googleSignIn.currentUser;

  Future<GoogleSignInAccount?> signIn() async {
    return await _googleSignIn.signInSilently() ??
        await _googleSignIn.signIn();
  }

  Future<void> signOut() => _googleSignIn.signOut();

  Future<drive.DriveApi> _getDriveApi() async {
    final account = await signIn();
    if (account == null) {
      throw StateError('لم يتم تسجيل الدخول بحساب جوجل');
    }
    final headers = await account.authHeaders;
    return drive.DriveApi(GoogleAuthClient(headers));
  }

  Future<String> uploadBackup(KurotakBackupPayload payload) async {
    final api = await _getDriveApi();
    final bytes = utf8.encode(payload.toJsonString());
    final fileName =
        'kurotak_backup_${DateTime.now().toIso8601String().replaceAll(':', '-')}.json';
    final driveFile = drive.File()
      ..name = fileName
      ..parents = ['appDataFolder'];
    final media = drive.Media(Stream.value(bytes), bytes.length);
    final created = await api.files.create(driveFile, uploadMedia: media);
    return created.id ?? fileName;
  }

  Future<List<DriveBackupInfo>> listBackups() async {
    final api = await _getDriveApi();
    final res = await api.files.list(
      spaces: 'appDataFolder',
      orderBy: 'createdTime desc',
      pageSize: 15,
      $fields: 'files(id, name, createdTime)',
    );
    return (res.files ?? [])
        .map((f) => DriveBackupInfo(
              id: f.id ?? '',
              name: f.name ?? '',
              createdTime: f.createdTime,
            ))
        .toList();
  }

  Future<KurotakBackupPayload> downloadBackup(String fileId) async {
    final api = await _getDriveApi();
    final media = await api.files.get(
      fileId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;
    final chunks = <int>[];
    await for (final chunk in media.stream) {
      chunks.addAll(chunk);
    }
    return KurotakBackupPayload.fromJsonString(utf8.decode(chunks));
  }

  Future<void> restorePayload({
    required KurotakBackupPayload payload,
    required LedgerRepository repo,
    required AppUser actor,
  }) async {
    for (final d in payload.denominations) {
      await repo.saveDenomination(d, actor);
    }
    for (final g in payload.groceries) {
      await repo.saveGrocery(g, actor);
    }
    for (final m in payload.movements) {
      await repo.recordInventoryMovement(m, actor);
    }
    for (final t in payload.transactions) {
      await repo.recordTransaction(t, actor, isOffline: true);
    }
  }
}
