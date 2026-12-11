import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calc_web/auth/role.dart';
import 'package:calc_web/router.dart';
import 'package:calc_web/state/auth_notifier.dart';
import '../auth/auth_redirect_test.dart' show RedirectAuthApi;

void main() {
  for (final role in AppRole.values) {
    test('new dealership paths enforce explicit role $role', () async {
      SharedPreferences.setMockInitialValues({});
      final api = RedirectAuthApi()..role = role;
      final auth = AuthNotifier(await SharedPreferences.getInstance(), api);
      addTearDown(auth.dispose);
      await auth.login('fixture@example.test', 'TestPassword123!');
      final cases = {
        '/my-orders': role == AppRole.customer,
        '/my-orders/order123': role == AppRole.customer,
        '/cabinet/contacts': role == AppRole.customer,
        '/manager/quote': role == AppRole.manager,
        '/orders': role != AppRole.customer,
        '/orders/new': role == AppRole.manager,
        '/orders/order123/edit': role == AppRole.manager,
        '/orders/order123/items/new': role == AppRole.manager,
        '/orders/order123/payments/pay123/edit': role == AppRole.manager,
        '/admin': role == AppRole.administrator,
        '/admin/users/new': role == AppRole.administrator,
        '/admin/users/u123/edit': role == AppRole.administrator,
      };
      for (final entry in cases.entries) {
        expect(
          redirectForAuth(auth, Uri.parse(entry.key)),
          entry.value ? isNull : '/forbidden',
          reason: '$role ${entry.key}',
        );
      }
    });
  }
  test(
    'financial edits and quotes belong to managers, ownership views to clients',
    () {
      expect(AppRole.manager.allows(AppPermission.manageOrders), true);
      expect(AppRole.manager.allows(AppPermission.managePayments), true);
      expect(AppRole.customer.allows(AppPermission.managePayments), false);
      expect(AppRole.administrator.allows(AppPermission.prepareQuotes), false);
      expect(AppRole.customer.allows(AppPermission.viewOwnOrders), true);
      expect(AppRole.administrator.allows(AppPermission.viewOwnOrders), false);
    },
  );
}
