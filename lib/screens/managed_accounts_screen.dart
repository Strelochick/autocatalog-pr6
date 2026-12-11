import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../auth/role.dart';
import '../state/auth_notifier.dart';
import '../models/dealership_profile.dart';
import '../models/page_result.dart';
import '../repositories/sales_repository.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/pagination_controls.dart';
import '../widgets/sales_widgets.dart';

/// Used when a real repository is connected. PR6 role editing remains available
/// separately until then; there is no local user database or fake persistence.
class ManagedAccountsScreen extends StatefulWidget {
  const ManagedAccountsScreen({super.key, required this.uri});
  final Uri uri;
  @override
  State<ManagedAccountsScreen> createState() => _ManagedAccountsScreenState();
}

class _ManagedAccountsScreenState extends State<ManagedAccountsScreen> {
  late final _repo = context.read<SalesRepository>();
  late Future<PageResult<ManagedAccount>> _future;
  final _search = TextEditingController();
  Timer? _debounce;
  bool _busy = false;
  final Set<String> _selected = {};
  bool _self(ManagedAccount account) =>
      context.read<AuthNotifier?>()?.user?.recordId == account.id;
  int get _page => (int.tryParse(widget.uri.queryParameters['page'] ?? '') ?? 1)
      .clamp(1, 100000);
  bool get _deleted => widget.uri.queryParameters['includeDeleted'] == 'true';
  int get _pageSize {
    final value = int.tryParse(widget.uri.queryParameters['pageSize'] ?? '');
    return [10, 25, 50].contains(value) ? value! : 10;
  }

  AppRole? get _role => AppRole.values
      .where((r) => r.name == widget.uri.queryParameters['role'])
      .firstOrNull;
  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant ManagedAccountsScreen old) {
    super.didUpdateWidget(old);
    if (old.uri != widget.uri) _sync();
  }

  void _sync() {
    _selected.clear();
    _search.text = widget.uri.queryParameters['search'] ?? '';
    _future = _repo.findAccounts(
      search: _search.text,
      page: _page,
      includeDeleted: _deleted,
      role: _role,
      pageSize: _pageSize,
    );
  }

  void _go(Map<String, String> values) => context.go(
    Uri(
      path: '/admin/users',
      queryParameters: {...widget.uri.queryParameters, 'page': '1', ...values},
    ).toString(),
  );
  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _action(
    ManagedAccount account, {
    bool restore = false,
    bool permanent = false,
  }) async {
    if (_busy) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          restore
              ? 'Восстановить пользователя?'
              : permanent
              ? 'Удалить пользователя навсегда?'
              : 'Удалить пользователя?',
        ),
        content: Text(
          permanent
              ? 'Действие нельзя отменить. Зависимости проверяются хранилищем.'
              : 'Пользователь: ${account.name}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Подтвердить'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      if (restore) {
        await _repo.restore(SalesRecordKind.account, account.id);
      } else {
        await _repo.delete(
          SalesRecordKind.account,
          account.id,
          permanently: permanent,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Операция выполнена')));
        setState(_sync);
      }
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

  Future<void> _deleteSelected() async {
    if (_busy || _selected.isEmpty) return;
    final ids = _selected.toList();
    final approved = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Удалить выбранных пользователей (${ids.length})?'),
        content: const Text(
          'Учётные записи можно будет восстановить. Связи и права проверяются сервером.',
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
    if (approved != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _repo.deleteAccounts(ids);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Удалено: ${result.processed.length}. Не удалось: ${result.rejected.length}.${result.rejected.isEmpty ? '' : ' ${result.rejected.values.first}'}',
          ),
        ),
      );
      setState(_sync);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppSidebar(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SalesHeading(
          'Пользователи и роли',
          'Учётные записи автосалона и состояние доступа.',
          actions: [
            FilledButton.icon(
              onPressed: () => context.go('/admin/users/new'),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Новая учётная запись'),
            ),
          ],
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                TextField(
                  controller: _search,
                  maxLength: 100,
                  decoration: const InputDecoration(
                    labelText: 'Поиск по имени или почте',
                  ),
                  onChanged: (v) {
                    _debounce?.cancel();
                    _debounce = Timer(
                      const Duration(milliseconds: 350),
                      () => _go({'search': v.trim()}),
                    );
                  },
                ),
                DropdownButtonFormField<AppRole>(
                  key: ValueKey(_role),
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'Роль'),
                  items: AppRole.values
                      .map(
                        (r) => DropdownMenuItem(value: r, child: Text(r.label)),
                      )
                      .toList(),
                  onChanged: (v) => _go({'role': v?.name ?? ''}),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Показать удалённых'),
                  value: _deleted,
                  onChanged: (v) => _go({'includeDeleted': '$v'}),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => context.go('/admin/users'),
                    child: const Text('Сбросить фильтры'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FutureBuilder<PageResult<ManagedAccount>>(
          future: _future,
          builder: (_, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return SalesNotice(
                'Не удалось загрузить пользователей',
                '${snap.error}',
                action: TextButton(
                  onPressed: () => setState(_sync),
                  child: const Text('Повторить'),
                ),
              );
            }
            final page = snap.data!;
            if (page.items.isEmpty) {
              return const SalesNotice(
                'Пользователи не найдены',
                'Измените условия отбора или создайте новую учётную запись.',
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_selected.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _busy ? null : _deleteSelected,
                      icon: const Icon(Icons.delete_outline),
                      label: Text('Удалить выбранных (${_selected.length})'),
                    ),
                  ),
                for (final account in page.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (account.deletedAt == null && !_self(account))
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Выбрать пользователя'),
                                value: _selected.contains(account.id),
                                onChanged: _busy
                                    ? null
                                    : (value) => setState(() {
                                        if (value == true) {
                                          _selected.add(account.id);
                                        } else {
                                          _selected.remove(account.id);
                                        }
                                      }),
                              ),
                            Text(
                              account.name,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(account.email),
                            Text(account.role.label),
                            Text(
                              account.deletedAt != null
                                  ? 'Удалён'
                                  : account.active
                                  ? 'Активен'
                                  : 'Заблокирован',
                            ),
                            Wrap(
                              children: [
                                if (account.deletedAt == null)
                                  TextButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => context.go(
                                            '/admin/users/${account.id}/edit',
                                          ),
                                    icon: const Icon(Icons.edit_outlined),
                                    label: const Text('Изменить'),
                                  ),
                                if (account.deletedAt == null &&
                                    !_self(account))
                                  TextButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _action(account),
                                    icon: const Icon(Icons.delete_outline),
                                    label: const Text('Удалить'),
                                  ),
                                if (account.deletedAt != null)
                                  TextButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _action(account, restore: true),
                                    icon: const Icon(Icons.restore),
                                    label: const Text('Восстановить'),
                                  ),
                                if (account.deletedAt != null &&
                                    !_self(account))
                                  TextButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () =>
                                              _action(account, permanent: true),
                                    icon: const Icon(
                                      Icons.delete_forever_outlined,
                                    ),
                                    label: const Text('Навсегда'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                PaginationControls(
                  result: page,
                  onPage: (page) => _go({'page': '$page'}),
                  onSize: (size) => _go({'pageSize': '$size'}),
                ),
              ],
            );
          },
        ),
      ],
    ),
  );
}
