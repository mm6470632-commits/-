enum UserRole {
  admin('admin', 'الأدمن'),
  owner('owner', 'المالك'),
  distributor('distributor', 'الموزع');

  final String key;
  final String labelAr;
  const UserRole(this.key, this.labelAr);

  static UserRole fromKey(String? key) {
    return UserRole.values.firstWhere(
      (r) => r.key == key,
      orElse: () => UserRole.distributor,
    );
  }
}
