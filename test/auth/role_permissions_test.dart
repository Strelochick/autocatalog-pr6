import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/auth/role.dart';

void main() {
  test('customer may read catalog and open only the customer cabinet', () {
    expect(AppRole.customer.allows(AppPermission.viewCatalog), isTrue);
    expect(AppRole.customer.allows(AppPermission.openCustomerCabinet), isTrue);
    expect(AppRole.customer.allows(AppPermission.manageCars), isFalse);
    expect(
      AppRole.customer.allows(AppPermission.openManagerWorkspace),
      isFalse,
    );
    expect(AppRole.customer.allows(AppPermission.openAdminPanel), isFalse);
  });

  test('manager manages catalog and customers but cannot administer users', () {
    expect(AppRole.manager.allows(AppPermission.manageCars), isTrue);
    expect(AppRole.manager.allows(AppPermission.manageReferenceData), isTrue);
    expect(AppRole.manager.allows(AppPermission.manageCustomers), isTrue);
    expect(AppRole.manager.allows(AppPermission.openManagerWorkspace), isTrue);
    expect(AppRole.manager.allows(AppPermission.manageUsers), isFalse);
    expect(AppRole.manager.allows(AppPermission.hardDelete), isFalse);
    expect(AppRole.manager.allows(AppPermission.openAdminPanel), isFalse);
  });

  test(
    'administrator has elevated operations and an exclusive admin screen',
    () {
      expect(AppRole.administrator.allows(AppPermission.manageUsers), isTrue);
      expect(AppRole.administrator.allows(AppPermission.changeRoles), isTrue);
      expect(AppRole.administrator.allows(AppPermission.hardDelete), isTrue);
      expect(
        AppRole.administrator.allows(AppPermission.restoreRecords),
        isTrue,
      );
      expect(
        AppRole.administrator.allows(AppPermission.viewStatistics),
        isTrue,
      );
      expect(
        AppRole.administrator.allows(AppPermission.openAdminPanel),
        isTrue,
      );
    },
  );

  test('every role has a different exclusive screen', () {
    expect(AppRole.customer.canOpenExclusiveScreen, isTrue);
    expect(AppRole.manager.canOpenExclusiveScreen, isTrue);
    expect(AppRole.administrator.canOpenExclusiveScreen, isTrue);
    expect(
      AppRole.customer.allows(AppPermission.openManagerWorkspace),
      isFalse,
    );
    expect(AppRole.manager.allows(AppPermission.openCustomerCabinet), isFalse);
    expect(
      AppRole.administrator.allows(AppPermission.openCustomerCabinet),
      isFalse,
    );
    expect(
      AppRole.administrator.allows(AppPermission.openManagerWorkspace),
      isFalse,
    );
  });

  test('roles are explicit and do not inherit permissions by numeric rank', () {
    expect(AppRole.customer.allows(AppPermission.manageCustomers), isFalse);
    expect(AppRole.manager.allows(AppPermission.changeRoles), isFalse);
    expect(AppRole.manager.allows(AppPermission.restoreRecords), isFalse);
    expect(AppRole.customer.allows(AppPermission.viewStatistics), isFalse);
  });

  test('server role values map explicitly and unknown values fail closed', () {
    expect(AppRolePermissions.parseServerValue('customer'), AppRole.customer);
    expect(AppRolePermissions.parseServerValue('manager'), AppRole.manager);
    expect(
      AppRolePermissions.parseServerValue('administrator'),
      AppRole.administrator,
    );
    expect(
      () => AppRolePermissions.parseServerValue('admin'),
      throwsFormatException,
    );
    expect(
      () => AppRolePermissions.parseServerValue(null),
      throwsFormatException,
    );
  });
}
