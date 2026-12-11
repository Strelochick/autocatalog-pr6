import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../state/catalog_store.dart';
import '../state/auth_notifier.dart';
import '../auth/role.dart';
import 'adaptive_layout.dart';

class AppSidebar extends StatelessWidget {
  final Widget child;
  const AppSidebar({super.key, required this.child});
  static const destinations = [
    ('/', Icons.dashboard_outlined, 'Обзор'),
    ('/cars', Icons.directions_car_outlined, 'Автомобили'),
    ('/manufacturers', Icons.factory_outlined, 'Производители'),
    ('/models', Icons.car_repair_outlined, 'Модели'),
    ('/categories', Icons.category_outlined, 'Категории'),
    ('/customers', Icons.people_outline, 'Клиенты'),
    ('/compare', Icons.compare_arrows, 'Сравнение'),
    ('/car-loan', Icons.calculate_outlined, 'Автокредит'),
  ];
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthNotifier?>();
    final role = auth?.user?.role;
    final links = <(String, IconData, String)>[
      ...destinations.where(
        (d) => d.$1 != '/customers' || role != AppRole.customer,
      ),
      if (role == AppRole.customer)
        ('/cabinet', Icons.account_circle_outlined, 'Личный кабинет'),
      if (role == AppRole.customer)
        ('/my-orders', Icons.receipt_long_outlined, 'Мои заказы'),
      if (role == AppRole.manager || role == AppRole.administrator)
        ('/orders', Icons.receipt_long_outlined, 'Заказы'),
      if (role == AppRole.manager)
        ('/manager/quote', Icons.calculate_outlined, 'Расчёт заказа'),
      if (role == AppRole.manager)
        ('/manager', Icons.work_outline, 'Рабочее место'),
      if (role == AppRole.administrator)
        ('/admin', Icons.space_dashboard_outlined, 'Администрирование'),
      if (role == AppRole.administrator)
        ('/admin/users', Icons.admin_panel_settings_outlined, 'Пользователи'),
    ];
    final location = GoRouter.of(
      context,
    ).routeInformationProvider.value.uri.path;
    var index = -1, longest = -1;
    for (var i = 0; i < links.length; i++) {
      final path = links[i].$1;
      if ((location == path || path != '/' && location.startsWith('$path/')) &&
          path.length > longest) {
        index = i;
        longest = path.length;
      }
    }
    final selected = index < 0 ? 0 : index;
    void go(int i) => context.go(links[i].$1);
    void more() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .85,
        maxWidth: 560,
      ),
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 3; i < links.length; i++)
                ListTile(
                  leading: Icon(links[i].$2),
                  title: Text(links[i].$3),
                  selected: selected == i,
                  onTap: () {
                    Navigator.pop(sheet);
                    go(i);
                  },
                ),
              if (auth?.isAuthenticated == true)
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Выйти'),
                  onTap: () {
                    Navigator.pop(sheet);
                    auth!.logout();
                  },
                ),
            ],
          ),
        ),
      ),
    );
    final width = MediaQuery.sizeOf(context).width;
    final mobile = width < AdaptiveLayout.mobile;
    final extended = width >= AdaptiveLayout.desktop;
    return Scaffold(
      appBar: mobile
          ? AppBar(
              title: const Text('AutoCatalog'),
              actions: [
                IconButton(
                  onPressed: more,
                  tooltip: 'Все разделы и выход',
                  icon: const Icon(Icons.more_horiz),
                ),
              ],
            )
          : null,
      bottomNavigationBar: mobile
          ? NavigationBar(
              selectedIndex: selected < 3 ? selected : 3,
              onDestinationSelected: (i) => i == 3 ? more() : go(i),
              destinations: [
                for (final d in links.take(3))
                  NavigationDestination(
                    icon: Icon(d.$2),
                    label: d.$1 == '/manufacturers' ? 'Бренды' : d.$3,
                    tooltip: d.$3,
                  ),
                const NavigationDestination(
                  icon: Icon(Icons.more_horiz),
                  label: 'Ещё',
                  tooltip: 'Остальные разделы и выход',
                ),
              ],
            )
          : null,
      body: FocusTraversalGroup(
        child: Row(
          children: [
            if (!mobile)
              Container(
                width: extended ? 252 : 88,
                decoration: const BoxDecoration(
                  color: Color(0xfffcfdfe),
                  border: Border(right: BorderSide(color: Color(0xffe6eaf0))),
                ),
                child: SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: extended
                            ? const Text(
                                'AutoCatalog',
                                style: TextStyle(
                                  fontSize: 23,
                                  fontWeight: FontWeight.bold,
                                ),
                              )
                            : const Tooltip(
                                message: 'AutoCatalog',
                                child: Icon(Icons.directions_car),
                              ),
                      ),
                      if (extended && auth?.user != null)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            '${auth!.user!.name}\n${auth.user!.role.label}',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      Expanded(
                        child: ListView(
                          children: [
                            for (var i = 0; i < links.length; i++)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                child: extended
                                    ? ListTile(
                                        selected: selected == i,
                                        leading: Icon(links[i].$2),
                                        title: Text(links[i].$3),
                                        onTap: () => go(i),
                                      )
                                    : IconButton.filledTonal(
                                        isSelected: selected == i,
                                        tooltip: links[i].$3,
                                        onPressed: () => go(i),
                                        icon: Icon(links[i].$2),
                                      ),
                              ),
                          ],
                        ),
                      ),
                      if (auth?.isAuthenticated == true)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: extended
                              ? TextButton.icon(
                                  onPressed: auth!.logout,
                                  icon: const Icon(Icons.logout),
                                  label: const Text('Выйти'),
                                )
                              : IconButton(
                                  onPressed: auth!.logout,
                                  tooltip: 'Выйти',
                                  icon: const Icon(Icons.logout),
                                ),
                        ),
                    ],
                  ),
                ),
              ),
            Expanded(
              key: const ValueKey('catalog-content'),
              child: SafeArea(
                child: SingleChildScrollView(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AdaptiveLayout.maxContent,
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(mobile ? 16 : 28),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (context.watch<CatalogStore>().notice != null &&
                                !context.watch<CatalogStore>().noticeDismissed)
                              MaterialBanner(
                                content: Text(
                                  context.watch<CatalogStore>().notice!,
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: context
                                        .read<CatalogStore>()
                                        .dismissNotice,
                                    child: const Text('Понятно'),
                                  ),
                                ],
                              ),
                            child,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
