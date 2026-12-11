import '../widgets/adaptive_layout.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../state/catalog_reference_notifier.dart';
import '../state/catalog_store.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/car_card.dart';
import '../state/auth_notifier.dart';
import '../auth/role.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final refs = context.watch<CatalogReferenceNotifier>();
    final auth = context.watch<AuthNotifier?>();
    final canSeeCustomerTotals =
        auth == null || auth.can(AppPermission.viewStatistics);
    final cars = refs.cars.where((c) => !c.isDeleted).toList();
    return AppSidebar(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 700;
              final intro = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'АВТОСАЛОН / AUTOCATALOG',
                    style: TextStyle(
                      color: Color(0xff607d9b),
                      letterSpacing: 1.1,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Ваш автомобиль.\nВсё под контролем.',
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontSize: compact ? 28 : 34,
                      height: 1.16,
                      color: const Color(0xff2b4056),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Автомобили, клиенты и заказы в понятном рабочем пространстве.',
                    style: TextStyle(
                      color: Color(0xff627184),
                      fontSize: 15,
                      height: 1.55,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: () => context.go('/cars'),
                        icon: const Icon(Icons.directions_car_outlined),
                        label: const Text('Перейти к автомобилям'),
                      ),
                      OutlinedButton(
                        onPressed: () => context.go('/manufacturers'),
                        child: const Text('Производители'),
                      ),
                    ],
                  ),
                ],
              );

              return Container(
                width: double.infinity,
                padding: EdgeInsets.all(compact ? 22 : 30),
                decoration: BoxDecoration(
                  color: const Color(0xffeaf0f5),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xffe0e8ef)),
                ),
                child: compact
                    ? intro
                    : Row(
                        children: [
                          Expanded(child: intro),
                          const SizedBox(width: 28),
                          Container(
                            width: 172,
                            height: 152,
                            decoration: BoxDecoration(
                              color: const Color(0xfff7f9fb),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: const Icon(
                              Icons.directions_car_filled_outlined,
                              color: Color(0xff7790a9),
                              size: 78,
                            ),
                          ),
                        ],
                      ),
              );
            },
          ),
          const SizedBox(height: 28),
          if (auth?.user?.role case final role?) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(switch (role) {
                      AppRole.customer => 'Ваш личный кабинет',
                      AppRole.manager => 'Работа с клиентами и заказами',
                      AppRole.administrator => 'Управление автосалоном',
                    }, style: Theme.of(context).textTheme.titleLarge),
                    FilledButton.tonalIcon(
                      onPressed: () => context.go(switch (role) {
                        AppRole.customer => '/cabinet',
                        AppRole.manager => '/manager',
                        AppRole.administrator => '/admin',
                      }),
                      icon: const Icon(Icons.arrow_forward),
                      label: const Text('Открыть раздел'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
          if (refs.loading) const LinearProgressIndicator(),
          if (refs.error != null)
            Card(
              child: ListTile(
                title: Text(refs.error!),
                trailing: IconButton(
                  tooltip: 'Повторить',
                  onPressed: refs.load,
                  icon: const Icon(Icons.refresh),
                ),
              ),
            ),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              _stat(
                context,
                Icons.directions_car_outlined,
                '${refs.carTotal}',
                'Автомобилей',
              ),
              _stat(
                context,
                Icons.factory_outlined,
                '${refs.manufacturerTotal}',
                'Производителей',
              ),
              _stat(
                context,
                Icons.auto_awesome_outlined,
                '${context.watch<CatalogStore>().count('models')}',
                'Доступных моделей',
              ),
              _stat(
                context,
                Icons.category_outlined,
                '${context.watch<CatalogStore>().count('categories')}',
                'Категорий',
              ),
              if (canSeeCustomerTotals)
                _stat(
                  context,
                  Icons.people_outline,
                  '${context.watch<CatalogStore>().count('customers')}',
                  'Клиентов',
                ),
            ],
          ),
          const SizedBox(height: 30),
          Text(
            'Популярные автомобили',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text('Несколько моделей из нашей коллекции'),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = AdaptiveLayout.columns(constraints.maxWidth);
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children:
                    [
                          ...cars.where((c) => c.imageUrl.isNotEmpty),
                          ...cars.where((c) => c.imageUrl.isEmpty),
                        ]
                        .take(3)
                        .map(
                          (c) => SizedBox(
                            width:
                                (constraints.maxWidth - 16 * (columns - 1)) /
                                columns,
                            child: CarCard(
                              car: c,
                              manufacturer: refs.manufacturerName(
                                c.manufacturerId,
                              ),
                            ),
                          ),
                        )
                        .toList(),
              );
            },
          ),
          const SizedBox(height: 24),
          Text(
            context.read<CatalogStore>().remote != null
                ? 'Учебный каталог · Изменения сохраняются на сервере. Цены и персональные данные демонстрационные.'
                : 'Учебный каталог · Изменения сохраняются в этом браузере. Цены и персональные данные демонстрационные.',
            style: TextStyle(color: Color(0xff63758f)),
          ),
        ],
      ),
    );
  }

  Widget _stat(
    BuildContext context,
    IconData icon,
    String value,
    String label,
  ) => SizedBox(
    width: MediaQuery.sizeOf(context).width < AdaptiveLayout.mobile
        ? MediaQuery.sizeOf(context).width - 32
        : 218,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xffedf2f7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: const Color(0xff58799c), size: 23),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontSize: 23,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    label,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
