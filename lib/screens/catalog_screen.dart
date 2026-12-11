import '../widgets/adaptive_layout.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../models/car.dart';
import '../models/manufacturer.dart';
import '../models/car_query.dart';
import '../models/manufacturer_query.dart';
import '../state/car_list_notifier.dart';
import '../state/manufacturer_list_notifier.dart';
import '../state/catalog_reference_notifier.dart';
import '../state/list_notifier.dart';
import '../widgets/app_sidebar.dart';
import '../state/auth_notifier.dart';
import '../auth/role.dart';
import '../widgets/car_card.dart';
import '../widgets/manufacturer_card.dart';
import '../widgets/car_filters.dart';
import '../widgets/catalog_extra_filters.dart';
import '../widgets/entity_table.dart';
import '../widgets/pagination_controls.dart';
import '../data/seed_data.dart';
import '../widgets/comparison_actions.dart';

class CatalogScreen extends StatefulWidget {
  final Uri uri;
  final bool manufacturers;
  const CatalogScreen({
    super.key,
    required this.uri,
    this.manufacturers = false,
  });
  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  bool _mutating = false;
  late ListNotifier _activeList;
  CarQuery get cq => CarQuery.fromUri(widget.uri);
  ManufacturerQuery get mq => ManufacturerQuery.fromUri(widget.uri);
  @override
  void initState() {
    super.initState();
    _activeList = widget.manufacturers
        ? context.read<ManufacturerListNotifier>()
        : context.read<CarListNotifier>();
    _sync();
  }

  @override
  void didUpdateWidget(covariant CatalogScreen old) {
    super.didUpdateWidget(old);
    if (old.uri != widget.uri || old.manufacturers != widget.manufacturers) {
      _sync();
    }
  }

  void _sync() {
    _debounce?.cancel();
    final search = widget.manufacturers ? mq.search : cq.search;
    if (_search.text != search) {
      _search.value = TextEditingValue(
        text: search,
        selection: TextSelection.collapsed(offset: search.length),
      );
    }
    final uri = widget.uri;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || widget.uri != uri) return;
      if (widget.manufacturers) {
        final n = context.read<ManufacturerListNotifier>();
        await n.applyQuery(ManufacturerQuery.fromUri(uri));
        if (mounted &&
            widget.uri == uri &&
            n.status == LoadStatus.success &&
            n.result.page != mq.page) {
          _go(mq.copyWith(page: n.result.page).toUri(), replace: true);
        }
      } else {
        final n = context.read<CarListNotifier>();
        await n.applyQuery(CarQuery.fromUri(uri));
        if (mounted &&
            widget.uri == uri &&
            n.status == LoadStatus.success &&
            n.result.page != cq.page) {
          _go(cq.copyWith(page: n.result.page).toUri(), replace: true);
        }
      }
    });
  }

  void _go(Uri uri, {bool replace = false}) {
    _debounce?.cancel();
    if (replace) {
      context.replace(uri.toString());
    } else {
      context.go(uri.toString());
    }
  }

  void _reset() => _go(
    widget.manufacturers
        ? const ManufacturerQuery().toUri()
        : const CarQuery().toUri(),
  );
  void _sort(String field) => widget.manufacturers
      ? _go(
          mq
              .copyWith(
                sortField: field,
                sortAscending: mq.sortField == field ? !mq.sortAscending : true,
              )
              .toUri(),
        )
      : _go(
          cq
              .copyWith(
                sortField: field,
                sortAscending: cq.sortField == field ? !cq.sortAscending : true,
              )
              .toUri(),
        );
  @override
  void dispose() {
    _activeList.cancelLoad();
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _action({
    int? id,
    bool permanently = false,
    bool restore = false,
    bool many = false,
  }) async {
    if (_mutating) return;
    if (!restore) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            permanently
                ? 'Удалить навсегда?'
                : many
                ? 'Удалить выбранные записи?'
                : 'Удалить запись?',
          ),
          content: Text(
            permanently
                ? 'Запись будет полностью удалена из хранилища. Отменить это действие нельзя. Удаление связанных записей запрещено.'
                : 'Записи будут скрыты из каталога. Их можно восстановить, включив «Показать удалённые».',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Удалить'),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
    }
    setState(() => _mutating = true);
    final refs = context.read<CatalogReferenceNotifier>();
    final ListNotifier n = widget.manufacturers
        ? context.read<ManufacturerListNotifier>()
        : context.read<CarListNotifier>();
    var count = 0;
    final ok = many
        ? ((count = await n.deleteSelected()) > 0)
        : await n.perform(
            () => restore
                ? n.restore(id!)
                : n.remove(id!, permanently: permanently),
          );
    await refs.load();
    if (!mounted) return;
    setState(() => _mutating = false);
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            restore
                ? 'Запись восстановлена'
                : many
                ? 'Удалено записей: $count'
                : permanently
                ? 'Запись удалена навсегда'
                : 'Запись перемещена в удалённые',
          ),
        ),
      );
      final page = n.result.page;
      if (page != (widget.manufacturers ? mq.page : cq.page)) {
        _go(
          widget.manufacturers
              ? mq.copyWith(page: page).toUri()
              : cq.copyWith(page: page).toUri(),
          replace: true,
        );
      }
    } else if (n.error != null) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Операция не выполнена'),
          content: Text(n.error!),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Понятно'),
            ),
          ],
        ),
      );
    }
  }

  List<Widget> _actions(int id, bool deleted, {bool comparison = true}) {
    final auth = context.read<AuthNotifier?>();
    final canManage =
        auth == null ||
        auth.can(
          widget.manufacturers
              ? AppPermission.manageReferenceData
              : AppPermission.manageCars,
        );
    final canAdmin = auth == null || auth.can(AppPermission.hardDelete);
    return [
      if (!widget.manufacturers && !deleted && comparison)
        CompareButton(carId: id, compact: true),
      if (canManage && !deleted)
        IconButton(
          tooltip: 'Редактировать',
          onPressed: () => context.push(
            '/${widget.manufacturers ? 'manufacturers' : 'cars'}/$id/edit',
          ),
          icon: const Icon(Icons.edit_outlined, size: 19),
        ),
      IconButton(
        tooltip: 'Просмотр',
        onPressed: () => context.push(
          '/${widget.manufacturers ? 'manufacturers' : 'cars'}/$id',
        ),
        icon: const Icon(Icons.open_in_new, size: 19),
      ),
      if (deleted && canAdmin)
        IconButton(
          tooltip: 'Восстановить',
          onPressed: _mutating ? null : () => _action(id: id, restore: true),
          icon: const Icon(Icons.restore, size: 20),
        ),
      if (!deleted && canManage || deleted && canAdmin)
        IconButton(
          tooltip: deleted ? 'Удалить навсегда' : 'Удалить',
          onPressed: _mutating
              ? null
              : () => _action(id: id, permanently: deleted),
          icon: Icon(
            deleted ? Icons.delete_forever_outlined : Icons.delete_outline,
            size: 20,
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cars = context.watch<CarListNotifier>();
    final makers = context.watch<ManufacturerListNotifier>();
    final refs = context.watch<CatalogReferenceNotifier>();
    final isMaker = widget.manufacturers;
    final auth = context.watch<AuthNotifier?>();
    final canManage =
        auth == null ||
        auth.can(
          isMaker
              ? AppPermission.manageReferenceData
              : AppPermission.manageCars,
        );
    final canAdmin = auth == null || auth.can(AppPermission.hardDelete);
    final ListNotifier n = isMaker ? makers : cars;
    final isMobile = MediaQuery.sizeOf(context).width < AdaptiveLayout.mobile;
    final sort = isMaker ? mq.sortField : cq.sortField;
    final ascending = isMaker ? mq.sortAscending : cq.sortAscending;
    final sortOptions = isMaker
        ? {
            'name': 'Название',
            'country': 'Страна',
            'foundationYear': 'Год основания',
          }
        : {
            'brand': 'Марка и модель',
            'model': 'Модель',
            'year': 'Год выпуска',
            'price': 'Цена',
            'horsepower': 'Мощность',
          };
    return AppSidebar(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'КАТАЛОГ / ${isMaker ? 'БРЕНДЫ' : 'АВТОМОБИЛИ'}',
            style: const TextStyle(
              color: Color(0xff63758f),
              fontSize: 12,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isMaker ? 'Производители' : 'Автомобили',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 8),
          Text(
            isMaker
                ? 'История и автомобили ведущих мировых брендов'
                : 'Найдите свой автомобиль. Сравнивайте характеристики и выбирайте.',
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (!isMaker) const ComparisonLink(),
              if (canManage)
                FilledButton.icon(
                  onPressed: () => context.push(
                    '/${isMaker ? 'manufacturers' : 'cars'}/new',
                  ),
                  icon: const Icon(Icons.add),
                  label: Text(
                    isMaker ? 'Добавить производителя' : 'Добавить автомобиль',
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      labelText: isMaker
                          ? 'Поиск по названию или стране'
                          : 'Поиск по марке, модели или VIN',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Очистить поиск',
                              onPressed: () => _go(
                                isMaker
                                    ? mq.copyWith(search: '').toUri()
                                    : cq.copyWith(search: '').toUri(),
                              ),
                              icon: const Icon(Icons.close),
                            ),
                    ),
                    onChanged: (text) {
                      setState(() {});
                      _debounce?.cancel();
                      _debounce = Timer(const Duration(milliseconds: 350), () {
                        if (mounted) {
                          _go(
                            isMaker
                                ? mq.copyWith(search: text.trim()).toUri()
                                : cq.copyWith(search: text.trim()).toUri(),
                          );
                        }
                      });
                    },
                  ),
                  if (!isMaker) ...[
                    const SizedBox(height: 18),
                    CarFilters(
                      query: cq,
                      manufacturers: refs.manufacturers,
                      onChanged: (q) => _go(q.toUri()),
                    ),
                  ],
                  const SizedBox(height: 16),
                  CatalogExtraFilters(
                    car: cq,
                    maker: mq,
                    manufacturers: isMaker,
                    onCar: (q) => _go(q.toUri()),
                    onMaker: (q) => _go(q.toUri()),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 220,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey(sort),
                          initialValue: sort,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Сортировка',
                          ),
                          items: sortOptions.entries
                              .map(
                                (s) => DropdownMenuItem(
                                  value: s.key,
                                  child: Text(s.value),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) _sort(v);
                          },
                        ),
                      ),
                      IconButton(
                        tooltip: ascending ? 'По возрастанию' : 'По убыванию',
                        onPressed: () => _sort(sort),
                        icon: Icon(
                          ascending ? Icons.arrow_upward : Icons.arrow_downward,
                        ),
                      ),
                      if (canAdmin)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch(
                              value: isMaker
                                  ? mq.includeDeleted
                                  : cq.includeDeleted,
                              onChanged: (v) => _go(
                                isMaker
                                    ? mq.copyWith(includeDeleted: v).toUri()
                                    : cq.copyWith(includeDeleted: v).toUri(),
                              ),
                            ),
                            const Flexible(child: Text('Показать удалённые')),
                          ],
                        ),
                      TextButton.icon(
                        onPressed: _reset,
                        icon: const Icon(Icons.filter_alt_off_outlined),
                        label: const Text('Сбросить фильтры'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (n.selected.isNotEmpty && canManage)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Wrap(
                spacing: 16,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Выбрано: ${n.selected.length}'),
                  FilledButton.icon(
                    onPressed: _mutating ? null : () => _action(many: true),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Удалить выбранные'),
                  ),
                ],
              ),
            ),
          if (n.status == LoadStatus.loading || n.status == LoadStatus.idle)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (n.status == LoadStatus.error)
            _message(
              Icons.error_outline,
              n.error ?? 'Ошибка загрузки',
              'Повторить',
              () async {
                await refs.load();
                await n.load();
              },
            )
          else if (n.result.items.isEmpty)
            _message(
              Icons.search_off,
              isMaker ? 'Производители не найдены' : 'Автомобили не найдены',
              'Сбросить фильтры',
              _reset,
            )
          else if (isMaker)
            if (isMobile)
              ...makers.result.items.map(
                (m) => ManufacturerCard(
                  manufacturer: m,
                  count: refs.countFor(m.id),
                  selected: makers.selected.contains(m.id),
                  onSelect: () => makers.toggleSelection(m.id),
                  actions: _actions(m.id, m.isDeleted),
                ),
              )
            else
              EntityTable<Manufacturer>(
                items: makers.result.items,
                idOf: (m) => m.id,
                selected: makers.selected,
                onToggleSelect: makers.toggleSelection,
                sortField: sort,
                sortAscending: ascending,
                onSort: _sort,
                actions: (m) => _actions(m.id, m.isDeleted),
                columns: [
                  TableColumnSpec(
                    label: 'Название',
                    sortField: 'name',
                    build: (m) => Text(
                      '${m.name}${m.isDeleted ? ' · удалён' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  TableColumnSpec(
                    label: 'Страна',
                    sortField: 'country',
                    build: (m) => Text(m.country),
                  ),
                  TableColumnSpec(
                    label: 'Год основания',
                    sortField: 'foundationYear',
                    numeric: true,
                    build: (m) => Text('${m.foundationYear}'),
                  ),
                  TableColumnSpec(
                    label: 'Автомобилей',
                    numeric: true,
                    build: (m) => Text('${refs.countFor(m.id)}'),
                  ),
                ],
              )
          else if (isMobile)
            ...cars.result.items.map(
              (c) => CarCard(
                car: c,
                manufacturer: refs.manufacturerName(c.manufacturerId),
                selected: cars.selected.contains(c.id),
                onSelect: () => cars.toggleSelection(c.id),
                actions: _actions(c.id, c.isDeleted, comparison: false),
              ),
            )
          else
            EntityTable<Car>(
              items: cars.result.items,
              idOf: (c) => c.id,
              selected: cars.selected,
              onToggleSelect: cars.toggleSelection,
              sortField: sort,
              sortAscending: ascending,
              onSort: _sort,
              actions: (c) => _actions(c.id, c.isDeleted),
              columns: [
                TableColumnSpec(
                  label: 'Марка',
                  sortField: 'brand',
                  build: (c) => Text(
                    c.brand,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                TableColumnSpec(
                  label: 'Модель',
                  sortField: 'model',
                  build: (c) =>
                      Text('${c.model}${c.isDeleted ? ' · удалён' : ''}'),
                ),
                TableColumnSpec(
                  label: 'Год',
                  sortField: 'year',
                  numeric: true,
                  build: (c) => Text('${c.year}'),
                ),
                TableColumnSpec(
                  label: 'Производитель',
                  build: (c) => Text(refs.manufacturerName(c.manufacturerId)),
                ),
                TableColumnSpec(
                  label: 'Тип кузова',
                  build: (c) => Text(bodyTypes[c.bodyTypeId] ?? '—'),
                ),
                TableColumnSpec(
                  label: 'Мощность',
                  sortField: 'horsepower',
                  numeric: true,
                  build: (c) => Text('${c.horsepower} л.с.'),
                ),
                TableColumnSpec(
                  label: 'Цена',
                  sortField: 'price',
                  numeric: true,
                  build: (c) => Text(priceText(c.price)),
                ),
              ],
            ),
          if (n.status == LoadStatus.success)
            isMaker
                ? PaginationControls(
                    result: makers.result,
                    onPage: (p) => _go(mq.copyWith(page: p).toUri()),
                    onSize: (s) => _go(mq.copyWith(size: s).toUri()),
                  )
                : PaginationControls(
                    result: cars.result,
                    onPage: (p) => _go(cq.copyWith(page: p).toUri()),
                    onSize: (s) => _go(cq.copyWith(size: s).toUri()),
                  ),
        ],
      ),
    );
  }

  Widget _message(
    IconData icon,
    String message,
    String label,
    VoidCallback callback,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          children: [
            Icon(icon, size: 42, color: const Color(0xff63758f)),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: callback, child: Text(label)),
          ],
        ),
      ),
    ),
  );
}
