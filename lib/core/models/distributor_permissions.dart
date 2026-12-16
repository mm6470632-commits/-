class DistributorPermissions {
  final bool canAddGrocery;
  final bool canSell;
  final bool canCollect;
  final bool canWithdraw;
  final bool canEdit;
  final bool canCancelInvoice;
  final bool canDiscount;
  final bool canViewReports;
  final bool canExport;

  const DistributorPermissions({
    this.canAddGrocery = true,
    this.canSell = true,
    this.canCollect = true,
    this.canWithdraw = false,
    this.canEdit = false,
    this.canCancelInvoice = false,
    this.canDiscount = false,
    this.canViewReports = true,
    this.canExport = false,
  });

  static const DistributorPermissions allEnabled = DistributorPermissions(
    canAddGrocery: true,
    canSell: true,
    canCollect: true,
    canWithdraw: true,
    canEdit: true,
    canCancelInvoice: true,
    canDiscount: true,
    canViewReports: true,
    canExport: true,
  );

  Map<String, bool> toMap() => {
        'canAddGrocery': canAddGrocery,
        'canSell': canSell,
        'canCollect': canCollect,
        'canWithdraw': canWithdraw,
        'canEdit': canEdit,
        'canCancelInvoice': canCancelInvoice,
        'canDiscount': canDiscount,
        'canViewReports': canViewReports,
        'canExport': canExport,
      };

  factory DistributorPermissions.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const DistributorPermissions();
    return DistributorPermissions(
      canAddGrocery: map['canAddGrocery'] as bool? ?? true,
      canSell: map['canSell'] as bool? ?? true,
      canCollect: map['canCollect'] as bool? ?? true,
      canWithdraw: map['canWithdraw'] as bool? ?? false,
      canEdit: map['canEdit'] as bool? ?? false,
      canCancelInvoice: map['canCancelInvoice'] as bool? ?? false,
      canDiscount: map['canDiscount'] as bool? ?? false,
      canViewReports: map['canViewReports'] as bool? ?? true,
      canExport: map['canExport'] as bool? ?? false,
    );
  }

  DistributorPermissions copyWith({
    bool? canAddGrocery,
    bool? canSell,
    bool? canCollect,
    bool? canWithdraw,
    bool? canEdit,
    bool? canCancelInvoice,
    bool? canDiscount,
    bool? canViewReports,
    bool? canExport,
  }) {
    return DistributorPermissions(
      canAddGrocery: canAddGrocery ?? this.canAddGrocery,
      canSell: canSell ?? this.canSell,
      canCollect: canCollect ?? this.canCollect,
      canWithdraw: canWithdraw ?? this.canWithdraw,
      canEdit: canEdit ?? this.canEdit,
      canCancelInvoice: canCancelInvoice ?? this.canCancelInvoice,
      canDiscount: canDiscount ?? this.canDiscount,
      canViewReports: canViewReports ?? this.canViewReports,
      canExport: canExport ?? this.canExport,
    );
  }
}
