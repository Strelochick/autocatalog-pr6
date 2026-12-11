/// Client-side role names are translated explicitly from the server contract.
/// These checks only shape the interface; the REST API remains authoritative.
enum AppRole { customer, manager, administrator }

enum AppPermission {
  viewCatalog,
  manageCars,
  manageReferenceData,
  manageCustomers,
  manageUsers,
  changeRoles,
  hardDelete,
  restoreRecords,
  viewStatistics,
  openCustomerCabinet,
  openManagerWorkspace,
  openAdminPanel,
  viewOwnOrders,
  viewOrders,
  manageOrders,
  managePayments,
  prepareQuotes,
  editOwnContacts,
}

extension AppRolePermissions on AppRole {
  bool allows(AppPermission permission) => switch (this) {
    AppRole.customer => const {
      AppPermission.viewCatalog,
      AppPermission.openCustomerCabinet,
      AppPermission.viewOwnOrders,
      AppPermission.editOwnContacts,
    }.contains(permission),
    AppRole.manager => const {
      AppPermission.viewCatalog,
      AppPermission.manageCars,
      AppPermission.manageReferenceData,
      AppPermission.manageCustomers,
      AppPermission.openManagerWorkspace,
      AppPermission.viewOrders,
      AppPermission.manageOrders,
      AppPermission.managePayments,
      AppPermission.prepareQuotes,
    }.contains(permission),
    AppRole.administrator => const {
      AppPermission.viewCatalog,
      AppPermission.manageCars,
      AppPermission.manageReferenceData,
      AppPermission.manageCustomers,
      AppPermission.manageUsers,
      AppPermission.changeRoles,
      AppPermission.hardDelete,
      AppPermission.restoreRecords,
      AppPermission.viewStatistics,
      AppPermission.openAdminPanel,
      AppPermission.viewOrders,
    }.contains(permission),
  };

  bool get canOpenExclusiveScreen => switch (this) {
    AppRole.customer => allows(AppPermission.openCustomerCabinet),
    AppRole.manager => allows(AppPermission.openManagerWorkspace),
    AppRole.administrator => allows(AppPermission.openAdminPanel),
  };

  static AppRole parseServerValue(Object? value) => switch (value) {
    'customer' => AppRole.customer,
    'manager' => AppRole.manager,
    'administrator' => AppRole.administrator,
    _ => throw FormatException('Неизвестная роль сервера: $value'),
  };

  String get serverValue => switch (this) {
    AppRole.customer => 'customer',
    AppRole.manager => 'manager',
    AppRole.administrator => 'administrator',
  };

  String get label => switch (this) {
    AppRole.customer => 'Клиент',
    AppRole.manager => 'Менеджер',
    AppRole.administrator => 'Администратор',
  };
}
