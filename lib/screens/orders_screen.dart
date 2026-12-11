import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../auth/role.dart';
import '../models/order_query.dart';
import '../models/sales_order.dart';
import '../repositories/sales_repository.dart';
import '../state/auth_notifier.dart';
import '../state/list_notifier.dart';
import '../state/orders_notifier.dart';
import '../utils/validators.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/pagination_controls.dart';
import '../widgets/sales_widgets.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, required this.uri, this.mine = false});
  final Uri uri;
  final bool mine;
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  late final _repo = context.read<SalesRepository>();
  late final _state = OrdersNotifier(_repo);
  final _search = TextEditingController();
  SalesOptions _options = const SalesOptions();
  String? _optionsError;
  Timer? _debounce;
  bool _busy = false;
  OrderQuery get q => OrderQuery.fromUri(widget.uri, mine: widget.mine);
  @override
  void initState() {
    super.initState();
    _sync();
    if (_repo.isConnected && !widget.mine) _loadOptions();
  }

  Future<void> _loadOptions() async {
    try {
      final options = await _repo.loadOptions();
      if (mounted) {
        setState(() {
          _options = options;
          _optionsError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _optionsError = '$e');
    }
  }

  @override
  void didUpdateWidget(covariant OrdersScreen old) {
    super.didUpdateWidget(old);
    if (old.uri != widget.uri || old.mine != widget.mine) _sync();
  }

  void _sync() {
    _debounce?.cancel();
    _search.text = q.search;
    if (_repo.isConnected) {
      final query = q, uri = widget.uri;
      _state.load(query).then((_) {
        if (mounted &&
            widget.uri == uri &&
            _state.status == LoadStatus.success &&
            _state.result.page != query.page) {
          context.replace(
            query
                .withValues({'page': '${_state.result.page}'})
                .toUri()
                .toString(),
          );
        }
      });
    }
  }

  void _filter(String key, String value, {bool keepPage = false}) {
    _debounce?.cancel();
    context.go(
      q.withValues({key: value, if (!keepPage) 'page': '1'}).toUri().toString(),
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _state.dispose();
    super.dispose();
  }

  Widget _choice(
    String key,
    String label,
    Map<String, String> values,
    String selected,
  ) => DropdownButtonFormField<String>(
    key: ValueKey('filter-$key:$selected:${values.keys.join(',')}'),
    initialValue: values.containsKey(selected) ? selected : '',
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: {'': 'Все', ...values}.entries
        .map(
          (e) => DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
        )
        .toList(),
    onChanged: (v) => _filter(key, v ?? ''),
  );
  Future<void> _deleteSelected() async {
    if (_busy || _state.selected.isEmpty) return;
    final ids = _state.selected.toList();
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Удалить выбранные заказы?'),
        content: Text(
          'Выбрано: ${ids.length}. Записи будут перемещены в удалённые.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _repo.deleteOrders(ids);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Результат удаления'),
          content: SingleChildScrollView(
            child: Text(
              [
                'Обработано: ${result.processed.length} из ${ids.length}.',
                if (result.processed.isNotEmpty)
                  'Удалены: ${result.processed.join(', ')}',
                for (final entry in result.rejected.entries)
                  '${entry.key}: ${entry.value}',
              ].join('\n'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Понятно'),
            ),
          ],
        ),
      );
      if (mounted) await _state.load(q);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = context.watch<AuthNotifier?>()?.user?.role;
    final manager = !widget.mine && role == AppRole.manager;
    final admin = role == AppRole.administrator;
    return AppSidebar(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SalesHeading(
            widget.mine ? 'Мои заказы' : 'Заказы автосалона',
            widget.mine
                ? 'Автомобили, согласованная стоимость, оплаты и остаток по вашим заказам.'
                : 'Клиенты, автомобили и история оплат — в одной карточке.',
            actions: [
              if (manager)
                FilledButton.icon(
                  onPressed: () => context.go('/orders/new'),
                  icon: const Icon(Icons.add),
                  label: const Text('Новый заказ'),
                ),
              if (manager)
                OutlinedButton.icon(
                  onPressed: () => context.go('/manager/quote'),
                  icon: const Icon(Icons.calculate_outlined),
                  label: const Text('Рассчитать стоимость'),
                ),
            ],
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: LayoutBuilder(
                builder: (_, box) {
                  final width = box.maxWidth < 540
                      ? box.maxWidth
                      : (box.maxWidth - 16) / 2;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      SizedBox(
                        width: box.maxWidth,
                        child: TextField(
                          controller: _search,
                          maxLength: 100,
                          decoration: const InputDecoration(
                            labelText: 'Поиск по номеру заказа',
                            prefixIcon: Icon(Icons.search),
                            counterText: '',
                          ),
                          onChanged: (v) {
                            _debounce?.cancel();
                            _debounce = Timer(
                              const Duration(milliseconds: 350),
                              () => _filter('search', v.trim()),
                            );
                          },
                        ),
                      ),
                      SizedBox(
                        width: width,
                        child: _choice('status', 'Статус', {
                          for (final s in OrderStatus.values) s.name: s.label,
                        }, q.status?.name ?? ''),
                      ),
                      if (!widget.mine)
                        SizedBox(
                          width: width,
                          child: _choice('customer', 'Клиент', {
                            for (final c in _options.customers) c.id: c.label,
                          }, q.customerId),
                        ),
                      if (!widget.mine)
                        SizedBox(
                          width: width,
                          child: _choice('manager', 'Менеджер', {
                            for (final c in _options.managers) c.id: c.label,
                          }, q.managerId),
                        ),
                      for (final pair in [
                        ('dateFrom', 'Дата от', q.dateFrom),
                        ('dateTo', 'Дата до', q.dateTo),
                      ])
                        SizedBox(
                          width: width,
                          child: TextFormField(
                            key: ValueKey('${pair.$1}:${pair.$3}'),
                            initialValue: pair.$3,
                            decoration: InputDecoration(
                              labelText: pair.$2,
                              hintText: 'ГГГГ-ММ-ДД',
                            ),
                            maxLength: 10,
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            validator: (v) =>
                                v == null ||
                                    v.isEmpty ||
                                    Validators.parseDate(v) != null
                                ? null
                                : 'Формат ГГГГ-ММ-ДД',
                            onFieldSubmitted: (v) {
                              if (v.isEmpty ||
                                  Validators.parseDate(v) != null) {
                                _filter(pair.$1, v);
                              }
                            },
                          ),
                        ),
                      SizedBox(
                        width: width,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey(q.sort),
                          initialValue: q.sort,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Сортировка',
                          ),
                          items: OrderQuery.sortOptions.entries
                              .map(
                                (e) => DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => _filter('sort', v ?? '-date'),
                        ),
                      ),
                      if (admin)
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Показать удалённые'),
                          value: q.includeDeleted,
                          onChanged: (v) => _filter('includeDeleted', '$v'),
                        ),
                      TextButton.icon(
                        onPressed: () => context.go(q.path),
                        icon: const Icon(Icons.filter_alt_off_outlined),
                        label: const Text('Сбросить фильтры'),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          if (_optionsError != null)
            SalesNotice(
              'Не удалось загрузить фильтры',
              _optionsError!,
              action: TextButton(
                onPressed: _loadOptions,
                child: const Text('Повторить'),
              ),
            ),
          const SizedBox(height: 20),
          if (!_repo.isConnected)
            SalesNotice(
              'Заказы готовятся к подключению',
              widget.mine
                  ? 'Здесь появятся ваши заказы, позиции и оплаты после подключения хранилища.'
                  : 'Формы и структура раздела подготовлены. Сохранение и загрузка заказов '
                        'станут доступны после подключения хранилища. Предварительный расчёт уже работает.',
              icon: Icons.receipt_long_outlined,
            ),
          if (_repo.isConnected)
            AnimatedBuilder(
              animation: _state,
              builder: (context, _) {
                if (_state.status == LoadStatus.loading ||
                    _state.status == LoadStatus.idle) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (_state.status == LoadStatus.error) {
                  return SalesNotice(
                    'Не удалось загрузить заказы',
                    _state.error ?? 'Повторите запрос.',
                    action: TextButton(
                      onPressed: () => _state.load(q),
                      child: const Text('Повторить'),
                    ),
                  );
                }
                if (_state.result.items.isEmpty) {
                  return SalesNotice(
                    'Заказы не найдены',
                    q.search.isNotEmpty ||
                            q.status != null ||
                            q.customerId.isNotEmpty ||
                            q.managerId.isNotEmpty ||
                            q.dateFrom.isNotEmpty ||
                            q.dateTo.isNotEmpty
                        ? 'Измените условия отбора или сбросьте фильтры.'
                        : widget.mine
                        ? 'Когда автосалон оформит ваш заказ, он появится здесь.'
                        : 'Создайте первый заказ для клиента.',
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (manager && _state.selected.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Wrap(
                          spacing: 12,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('Выбрано: ${_state.selected.length}'),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _deleteSelected,
                              icon: const Icon(Icons.delete_outline),
                              label: const Text('Удалить выбранные'),
                            ),
                          ],
                        ),
                      ),
                    LayoutBuilder(
                      builder: (_, box) => box.maxWidth < 720
                          ? Column(
                              children: [
                                for (final o in _state.result.items)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Card(
                                      child: Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                if (manager && !o.isDeleted)
                                                  Checkbox(
                                                    value: _state.selected
                                                        .contains(o.id),
                                                    onChanged: (v) =>
                                                        _state.toggle(
                                                          o.id,
                                                          v ?? false,
                                                        ),
                                                  ),
                                                Expanded(
                                                  child: Text(
                                                    o.number,
                                                    style: Theme.of(
                                                      context,
                                                    ).textTheme.titleLarge,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            OrderStatusBadge(o.status),
                                            Text(
                                              'Дата: ${o.date.toIso8601String().split('T').first}',
                                            ),
                                            if (!widget.mine)
                                              Text('Клиент: ${o.customerName}'),
                                            Text('Менеджер: ${o.managerName}'),
                                            if (o.isDeleted)
                                              const Text('Удалённая запись'),
                                            const SizedBox(height: 8),
                                            TextButton(
                                              onPressed: () => context.go(
                                                '${q.path}/${o.id}',
                                              ),
                                              child: const Text(
                                                'Открыть заказ',
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            )
                          : Card(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: DataTable(
                                  columns: [
                                    const DataColumn(label: Text('Номер')),
                                    const DataColumn(label: Text('Дата')),
                                    if (!widget.mine)
                                      const DataColumn(label: Text('Клиент')),
                                    const DataColumn(label: Text('Менеджер')),
                                    const DataColumn(label: Text('Статус')),
                                    const DataColumn(label: Text('Действия')),
                                  ],
                                  rows: [
                                    for (final o in _state.result.items)
                                      DataRow(
                                        selected: _state.selected.contains(
                                          o.id,
                                        ),
                                        onSelectChanged: manager && !o.isDeleted
                                            ? (v) => _state.toggle(
                                                o.id,
                                                v ?? false,
                                              )
                                            : null,
                                        cells: [
                                          DataCell(Text(o.number)),
                                          DataCell(
                                            Text(
                                              o.date
                                                  .toIso8601String()
                                                  .split('T')
                                                  .first,
                                            ),
                                          ),
                                          if (!widget.mine)
                                            DataCell(Text(o.customerName)),
                                          DataCell(Text(o.managerName)),
                                          DataCell(OrderStatusBadge(o.status)),
                                          DataCell(
                                            TextButton(
                                              onPressed: () => context.go(
                                                '${q.path}/${o.id}',
                                              ),
                                              child: const Text('Открыть'),
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                    PaginationControls(
                      result: _state.result,
                      onPage: (page) =>
                          _filter('page', '$page', keepPage: true),
                      onSize: (size) => _filter('pageSize', '$size'),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
