import 'distributor_permissions.dart';
import 'user_role.dart';

class AppUser {
  final String uid;
  final String name;
  final String phone;
  final String email;
  final UserRole role;
  final bool isFrozen;
  final double debtCeiling;
  final double defaultGroceryCeiling;
  final DistributorPermissions permissions;
  final DateTime createdAt;

  const AppUser({
    required this.uid,
    required this.name,
    required this.phone,
    required this.email,
    required this.role,
    this.isFrozen = false,
    this.debtCeiling = 0,
    this.defaultGroceryCeiling = 0,
    this.permissions = const DistributorPermissions(),
    required this.createdAt,
  });

  bool get isOwner => role == UserRole.owner;

  bool hasPermission(bool Function(DistributorPermissions p) selector) {
    if (isOwner) return true;
    if (isFrozen) return false;
    return selector(permissions);
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'name': name,
        'phone': phone,
        'email': email,
        'role': role.key,
        'isFrozen': isFrozen,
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
      role: UserRole.fromKey(map['role'] as String?),
      isFrozen: map['isFrozen'] as bool? ?? false,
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
    UserRole? role,
    bool? isFrozen,
    double? debtCeiling,
    double? defaultGroceryCeiling,
    DistributorPermissions? permissions,
  }) {
    return AppUser(
      uid: uid,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      role: role ?? this.role,
      isFrozen: isFrozen ?? this.isFrozen,
      debtCeiling: debtCeiling ?? this.debtCeiling,
      defaultGroceryCeiling:
          defaultGroceryCeiling ?? this.defaultGroceryCeiling,
      permissions: permissions ?? this.permissions,
      createdAt: createdAt,
    );
  }
}
