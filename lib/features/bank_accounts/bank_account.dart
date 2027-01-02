class BankAccount {
  final int? id;
  final String bankName;
  final String accountName;
  final String accountNumber;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const BankAccount({
    this.id,
    required this.bankName,
    required this.accountName,
    required this.accountNumber,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  factory BankAccount.fromMap(Map<String, dynamic> map) {
    return BankAccount(
      id: map['id'] as int?,
      bankName: map['bank_name'] as String,
      accountName: map['account_name'] as String,
      accountNumber: map['account_number'] as String,
      isActive: (map['is_active'] as int) == 1,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString())
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'bank_name': bankName,
      'account_name': accountName,
      'account_number': accountNumber,
      'is_active': isActive ? 1 : 0,
    };
  }

  BankAccount copyWith({
    int? id,
    String? bankName,
    String? accountName,
    String? accountNumber,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return BankAccount(
      id: id ?? this.id,
      bankName: bankName ?? this.bankName,
      accountName: accountName ?? this.accountName,
      accountNumber: accountNumber ?? this.accountNumber,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
