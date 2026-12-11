import '../auth/role.dart';

/// Administrative projection of an account, separate from an auth session.
/// Passwords never appear in this read model.
class ManagedAccount {
  const ManagedAccount({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.active = true,
    this.deletedAt,
  });
  final String id, name, email;
  final AppRole role;
  final bool active;
  final DateTime? deletedAt;
}

class AccountEdit {
  const AccountEdit({required this.account, this.initialPassword});
  final ManagedAccount account;

  /// Write-only input for creating an account, never cached or logged.
  final String? initialPassword;
}

class CustomerContact {
  const CustomerContact({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    this.patronymic = '',
    this.address = '',
  });
  final String id, firstName, lastName, patronymic, email, phone, address;
}
