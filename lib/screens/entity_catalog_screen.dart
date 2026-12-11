import '../widgets/adaptive_layout.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../models/entity_query.dart';
import '../repositories/catalog_repository.dart';
import '../state/catalog_store.dart';
import '../state/entity_list_notifier.dart';
import '../state/list_notifier.dart';
import '../widgets/app_sidebar.dart';
import '../state/auth_notifier.dart';
import '../auth/role.dart';
import '../widgets/entity_table.dart';
import '../widgets/pagination_controls.dart';
import 'entity_form_screen.dart';

class EntityCatalogScreen extends StatefulWidget {
  final String kind;
  final Uri uri;
  const EntityCatalogScreen({super.key, required this.kind, required this.uri});
  @override
  State<EntityCatalogScreen> createState() => _EntityCatalogScreenState();
}

class _EntityCatalogScreenState extends State<EntityCatalogScreen> {
  late final _list = EntityListNotifier(
    context.read<CatalogStore>(),
    widget.kind,
  );
  final _search = TextEditingController();
  Timer? _timer;
  bool _busy = false;
  EntityQuery get q => EntityQuery.fromUri(widget.kind, widget.uri);
  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant EntityCatalogScreen old) {
    super.didUpdateWidget(old);
    if (old.uri != widget.uri) _sync();
  }

  void _sync() {
    _timer?.cancel();
    _search.text = q.search;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final uri = widget.uri;
      await _list.applyQuery(q);
      if (mounted && widget.uri == uri && _list.result.page != q.page) {
        context.replace(q.copyWith(page: _list.result.page).toUri().toString());
      }
    });
  }

  void _go(EntityQuery next) {
    _timer?.cancel();
    context.go(next.toUri().toString());
  }

  void _filter(String key, String? value) => _go(
    q.copyWith(
      filters: {...q.filters}
        ..remove(key)
        ..addAll(value == null || value.isEmpty ? {} : {key: value}),
    ),
  );
  void _sort(String field) => _go(
    q.copyWith(
      sortField: field,
      ascending: q.sortField == field ? !q.ascending : true,
    ),
  );
  Widget _filterDropdown(
    String key,
    String label,
    Map<String, String> choices,
  ) => SizedBox(
    width: 240,
    child: DropdownButtonFormField<String>(
      key: ValueKey('$key:${q.filters[key]}'),
      initialValue: choices.containsKey(q.filters[key]) ? q.filters[key] : '',
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: {'': 'Все', ...choices}.entries
          .map(
            (e) => DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (v) => _filter(key, v),
    ),
  );
  Widget _year(String key, String label) => SizedBox(
    width: 170,
    child: TextFormField(
      key: ValueKey('$key:${q.filters[key]}'),
      initialValue: q.filters[key],
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label),
      onFieldSubmitted: (v) => _filter(key, v),
    ),
  );
  Future<void> _action({
    int? id,
    bool restore = false,
    bool permanent = false,
    bool many = false,
  }) async {
    if (_busy) return;
    if (!restore) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(
            permanent ? 'Удалить навсегда?' : 'Удалить выбранные записи?',
          ),
          content: Text(
            permanent
                ? 'Удаление без возможности восстановления.'
                : 'Записи можно будет восстановить.',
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
    }
    setState(() => _busy = true);
    final ok = await _list.perform(() async {
      if (many) {
        await _list.removeMany(_list.selected.toList());
      } else if (restore) {
        await _list.restore(id!);
      } else {
        await _list.remove(id!, permanently: permanent);
      }
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Операция не выполнена'),
          content: Text(_list.error ?? 'Ошибка'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Понятно'),
            ),
          ],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            restore ? 'Запись восстановлена' : 'Удаление выполнено',
          ),
        ),
      );
      if (_list.result.page != q.page) _go(q.copyWith(page: _list.result.page));
    }
  }

  String _name(Record r) => widget.kind == 'customers'
      ? '${r['lastName']} ${r['firstName']}'
      : '${r['name']}';
  List<Widget> _actions(Record r) {
    final auth = context.read<AuthNotifier?>();
    final canManage =
        auth == null ||
        auth.can(
          widget.kind == 'customers'
              ? AppPermission.manageCustomers
              : AppPermission.manageReferenceData,
        );
    final canAdmin = auth == null || auth.can(AppPermission.hardDelete);
    return [
      if (r['deletedAt'] == null)
        IconButton(
          tooltip: 'Просмотр',
          onPressed: () => context.push('/${widget.kind}/${r['id']}'),
          icon: const Icon(Icons.open_in_new, size: 19),
        ),
      if (canManage && r['deletedAt'] == null)
        IconButton(
          tooltip: 'Редактировать',
          onPressed: () => context.push('/${widget.kind}/${r['id']}/edit'),
          icon: const Icon(Icons.edit_outlined, size: 19),
        ),
      if (r['deletedAt'] != null && canAdmin)
        IconButton(
          tooltip: 'Восстановить',
          onPressed: _busy
              ? null
              : () => _action(id: r['id'] as int, restore: true),
          icon: const Icon(Icons.restore, size: 19),
        ),
      if (r['deletedAt'] == null && canManage ||
          r['deletedAt'] != null && canAdmin)
        IconButton(
          tooltip: r['deletedAt'] != null ? 'Удалить навсегда' : 'Удалить',
          onPressed: _busy
              ? null
              : () => _action(
                  id: r['id'] as int,
                  permanent: r['deletedAt'] != null,
                ),
          icon: const Icon(Icons.delete_outline, size: 19),
        ),
    ];
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<CatalogStore>();
    final auth = context.watch<AuthNotifier?>();
    final canManage =
        auth == null ||
        auth.can(
          widget.kind == 'customers'
              ? AppPermission.manageCustomers
              : AppPermission.manageReferenceData,
        );
    final canAdmin = auth == null || auth.can(AppPermission.hardDelete);
    return ListenableBuilder(
      listenable: _list,
      builder: (context, _) => AppSidebar(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              entityTitles[widget.kind]!,
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 16),
            if (canManage)
              FilledButton.icon(
                onPressed: () => context.push('/${widget.kind}/new'),
                icon: const Icon(Icons.add),
                label: const Text('Добавить запись'),
              ),
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    TextField(
                      controller: _search,
                      decoration: const InputDecoration(
                        labelText: 'Поиск',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (v) {
                        _timer?.cancel();
                        _timer = Timer(const Duration(milliseconds: 350), () {
                          if (mounted) _go(q.copyWith(search: v.trim()));
                        });
                      },
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (widget.kind == 'models') ...[
                          _filterDropdown('manufacturerId', 'Производитель', {
                            for (final m in store.manufacturers)
                              '${m.id}': m.name,
                          }),
                          _filterDropdown('categoryId', 'Категория', {
                            for (final c in store.categories) '${c.id}': c.name,
                          }),
                          _year('yearFrom', 'Год начала от ↵'),
                          _year('yearTo', 'Год начала до ↵'),
                        ],
                        if (widget.kind == 'categories')
                          _filterDropdown('hasModels', 'Связанные модели', {
                            'true': 'Есть модели',
                            'false': 'Нет моделей',
                          }),
                        if (widget.kind == 'customers') ...[
                          _filterDropdown('license', 'Удостоверение', {
                            'none': 'Отсутствует',
                            'any': 'Есть',
                            'valid': 'Действует',
                            'expired': 'Истекло',
                          }),
                          _filterDropdown('age', 'Возраст', {
                            '18-29': '18–29 лет',
                            '30-59': '30–59 лет',
                            '60+': '60 лет и старше',
                          }),
                        ],
                        SizedBox(
                          width: 210,
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            key: ValueKey(q.sortField),
                            initialValue: q.sortField,
                            decoration: const InputDecoration(
                              labelText: 'Сортировка',
                            ),
                            items:
                                {
                                      'name': 'Название / ФИО',
                                      if (widget.kind == 'models')
                                        'productionStartYear': 'Год начала',
                                      if (widget.kind == 'customers') ...{
                                        'email': 'Email',
                                        'birthDate': 'Дата рождения',
                                      },
                                    }.entries
                                    .map(
                                      (e) => DropdownMenuItem(
                                        value: e.key,
                                        child: Text(e.value),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (v) {
                              if (v != null) _sort(v);
                            },
                          ),
                        ),
                        IconButton(
                          tooltip: 'Направление сортировки',
                          onPressed: () => _sort(q.sortField),
                          icon: Icon(
                            q.ascending
                                ? Icons.arrow_upward
                                : Icons.arrow_downward,
                          ),
                        ),
                        if (canAdmin)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                value: q.includeDeleted,
                                onChanged: (v) =>
                                    _go(q.copyWith(includeDeleted: v)),
                              ),
                              const Flexible(child: Text('Показать удалённые')),
                            ],
                          ),
                        TextButton(
                          onPressed: () => _go(EntityQuery(kind: widget.kind)),
                          child: const Text('Сбросить фильтры'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            if (_list.selected.isNotEmpty && canManage)
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Выбрано: ${_list.selected.length}'),
                  FilledButton(
                    onPressed: _busy ? null : () => _action(many: true),
                    child: const Text('Удалить выбранные'),
                  ),
                ],
              ),
            if (_list.status == LoadStatus.loading ||
                _list.status == LoadStatus.idle)
              const Center(child: CircularProgressIndicator())
            else if (_list.status == LoadStatus.error)
              Column(
                children: [
                  Text(_list.error!),
                  TextButton(
                    onPressed: _list.load,
                    child: const Text('Повторить'),
                  ),
                ],
              )
            else if (_list.result.items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Text('Записи не найдены'),
              )
            else if (MediaQuery.sizeOf(context).width < AdaptiveLayout.mobile)
              ..._list.result.items.map(
                (r) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(_name(r)),
                            subtitle: Text(
                              r['deletedAt'] != null
                                  ? 'Удалено'
                                  : widget.kind == 'customers'
                                  ? '${r['email']}'
                                  : '${r['description']}',
                            ),
                            value: _list.selected.contains(r['id']),
                            onChanged: (_) =>
                                _list.toggleSelection(r['id'] as int),
                          ),
                          Wrap(children: _actions(r)),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else
              EntityTable<Record>(
                items: _list.result.items,
                idOf: (r) => r['id'] as int,
                selected: _list.selected,
                onToggleSelect: _list.toggleSelection,
                sortField: q.sortField,
                sortAscending: q.ascending,
                onSort: _sort,
                actions: _actions,
                columns: [
                  TableColumnSpec(
                    label: widget.kind == 'customers' ? 'ФИО' : 'Название',
                    sortField: 'name',
                    build: (r) => Text(
                      '${_name(r)}${r['deletedAt'] != null ? ' · удалено' : ''}',
                    ),
                  ),
                  if (widget.kind == 'models') ...[
                    TableColumnSpec(
                      label: 'Производитель',
                      build: (r) => Text(
                        '${store.byId('manufacturers', r['manufacturerId'] as int)?['name']}',
                      ),
                    ),
                    TableColumnSpec(
                      label: 'Начало производства',
                      sortField: 'productionStartYear',
                      build: (r) => Text('${r['productionStartYear']}'),
                    ),
                    TableColumnSpec(
                      label: 'Категории',
                      build: (r) => SizedBox(
                        width: 230,
                        child: Text(
                          store.categories
                              .where(
                                (c) =>
                                    (r['categoryIds'] as List).contains(c.id),
                              )
                              .map((c) => c.name)
                              .join(', '),
                        ),
                      ),
                    ),
                  ],
                  if (widget.kind == 'categories')
                    TableColumnSpec(
                      label: 'Моделей',
                      build: (r) => Text(
                        '${store.all('models').where((m) => (m['categoryIds'] as List).contains(r['id'])).length}',
                      ),
                    ),
                  if (widget.kind == 'customers') ...[
                    TableColumnSpec(
                      label: 'Email',
                      sortField: 'email',
                      build: (r) => Text('${r['email']}'),
                    ),
                    TableColumnSpec(
                      label: 'Телефон',
                      build: (r) => Text('${r['phone']}'),
                    ),
                    TableColumnSpec(
                      label: 'Удостоверение',
                      build: (r) => Text(licenseStatus(r)),
                    ),
                  ],
                ],
              ),
            if (_list.status == LoadStatus.success)
              PaginationControls(
                result: _list.result,
                onPage: (p) => _go(q.copyWith(page: p)),
                onSize: (s) => _go(q.copyWith(size: s)),
              ),
          ],
        ),
      ),
    );
  }
}

String licenseStatus(Record r) {
  final l = r['driverLicense'] as Map?;
  if (l == null) return 'Отсутствует';
  final expiry = DateTime.tryParse('${l['expiryDate']}');
  return expiry != null && expiry.isBefore(DateTime.now())
      ? 'Истекло'
      : 'Действует';
}
