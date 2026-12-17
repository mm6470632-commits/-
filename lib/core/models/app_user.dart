import 'distributor_permissions.dart';
import 'user_role.dart';

class AppUser {
  final String uid;
  final String name;
  final String phone;
  final String email;
  final String username;
  final String passwordHash;
  final UserRole role;
  final String ownerId;
  final String networkId;
  final bool isFrozen;
  final bool isLocked;
  final int failedLoginAttempts;
  final DateTime? lastFailedAttemptAt;
  final String deviceId;
  final double debtCeiling;
  final double defaultGroceryCeiling;
  final DistributorPermissions permissions;
  final DateTime createdAt;

  const AppUser({
    required this.uid,
    required this.name,
    required this.phone,
    this.email = '',
    this.username = '',
    this.passwordHash = '',
    required this.role,
    this.ownerId = '',
    this.networkId = 'default',
    this.isFrozen = false,
    this.isLocked = false,
    this.failedLoginAttempts = 0,
    this.lastFailedAttemptAt,
    this.deviceId = '',
    this.debtCeiling = 0,
    this.defaultGroceryCeiling = 0,
    this.permissions = const DistributorPermissions(),
    required this.createdAt,
  });

  bool get isAdmin => role == UserRole.admin;
  bool get isOwner => role == UserRole.owner;
  bool get isDistributor => role == UserRole.distributor;

  bool hasPermission(bool Function(DistributorPermissions p) selector) {
    if (isAdmin || isOwner) return true;
    if (isFrozen || isLocked) return false;
    return selector(permissions);
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'name': name,
        'phone': phone,
        'email': email,
        'username': username,
        'passwordHash': passwordHash,
        'role': role.key,
        'ownerId': ownerId,
        'networkId': networkId,
        'isFrozen': isFrozen,
        'isLocked': isLocked,
        'failedLoginAttempts': failedLoginAttempts,
        if (lastFailedAttemptAt != null)
          'lastFailedAttemptAt': lastFailedAttemptAt!.toIso8601String(),
        'deviceId': deviceId,
        'debtCeiling': debtCeiling,
        'defaultGroceryCeiling': defaultGroceryCeiling,
        'permissions': permissions.toMap(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory AppUser.fromMap(Map<String, dynamic> map) {
    return AppUser(
      uid: map['uid'] as String? ?? '',
      name: map['name'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      email: map['email'] as String? ?? '',
      username: map['username'] as String? ?? '',
      passwordHash: map['passwordHash'] as String? ?? '',
      role: UserRole.fromKey(map['role'] as String?),
      ownerId: map['ownerId'] as String? ?? '',
      networkId: map['networkId'] as String? ?? 'default',
      isFrozen: map['isFrozen'] as bool? ?? false,
      isLocked: map['isLocked'] as bool? ?? false,
      failedLoginAttempts: (map['failedLoginAttempts'] as num?)?.toInt() ?? 0,
      lastFailedAttemptAt: map['lastFailedAttemptAt'] != null
          ? DateTime.tryParse(map['lastFailedAttemptAt'].toString())
          : null,
      deviceId: map['deviceId'] as String? ?? '',
      debtCeiling: (map['debtCeiling'] as num?)?.toDouble() ?? 0,
      defaultGroceryCeiling:
          (map['defaultGroceryCeiling'] as num?)?.toDouble() ?? 0,
      permissions: DistributorPermissions.fromMap(
        map['permissions'] is Map
            ? Map<String, dynamic>.from(map['permissions'] as Map)
            : null,
      ),
      createdAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  AppUser copyWith({
    String? name,
    String? phone,
    String? email,
    String? username,
    String? passwordHash,
    UserRole? role,
    String? ownerId,
    String? networkId,
    bool? isFrozen,
    bool? isLocked,
    int? failedLoginAttempts,
    DateTime? lastFailedAttemptAt,
    bool clearLastFailed = false,
    String? deviceId,
    double? debtCeiling,
    double? defaultGroceryCeiling,
    DistributorPermissions? permissions,
  }) {
    return AppUser(
      uid: uid,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      username: username ?? this.username,
      passwordHash: passwordHash ?? this.passwordHash,
      role: role ?? this.role,
      ownerId: ownerId ?? this.ownerId,
      networkId: networkId ?? this.networkId,
      isFrozen: isFrozen ?? this.isFrozen,
      isLocked: isLocked ?? this.isLocked,
      failedLoginAttempts: failedLoginAttempts ?? this.failedLoginAttempts,
      lastFailedAttemptAt: clearLastFailed
          ? null
          : (lastFailedAttemptAt ?? this.lastFailedAttemptAt),
      deviceId: deviceId ?? this.deviceId,
      debtCeiling: debtCeiling ?? this.debtCeiling,
      defaultGroceryCeiling:
          defaultGroceryCeiling ?? this.defaultGroceryCeiling,
      permissions: permissions ?? this.permissions,
      createdAt: createdAt,
    );
  }
}
