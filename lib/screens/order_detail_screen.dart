import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../auth/role.dart';
import '../models/sales_order.dart';
import '../repositories/sales_repository.dart';
import '../services/order_pricing.dart';
import '../state/auth_notifier.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/sales_widgets.dart';

class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key, required this.id, this.mine = false});
  final String id;
  final bool mine;
  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late final _repo = context.read<SalesRepository>();
  late Future<OrderBundle?> _future;
  bool _busy = false;
  String get _base => widget.mine ? '/my-orders' : '/orders';
  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _future = _repo.loadOrder(widget.id, mine: widget.mine);
  }

  Future<void> _action(
    String title,
    Future<void> Function() action, {
    String? confirm,
    bool leave = false,
  }) async {
    if (_busy) return;
    if (confirm != null) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(confirm),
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
    }
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(title)));
      if (leave) {
        context.go(_base);
      } else {
        setState(_reload);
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

  List<Widget> _recordActions(
    SalesRecordKind kind,
    String id,
    bool deleted,
    bool manager,
    bool admin,
    String editPath,
  ) => [
    if (manager && !deleted)
      IconButton(
        tooltip: 'Редактировать запись',
        onPressed: _busy ? null : () => context.go(editPath),
        icon: const Icon(Icons.edit_outlined),
      ),
    if (manager && !deleted)
      IconButton(
        tooltip: 'Удалить запись',
        onPressed: _busy
            ? null
            : () => _action(
                'Запись удалена',
                () => _repo.delete(kind, id),
                confirm: 'Переместить запись в удалённые?',
              ),
        icon: const Icon(Icons.delete_outline),
      ),
    if (admin && deleted)
      IconButton(
        tooltip: 'Восстановить запись',
        onPressed: _busy
            ? null
            : () => _action(
                'Запись восстановлена',
                () => _repo.restore(kind, id),
              ),
        icon: const Icon(Icons.restore),
      ),
    if (admin)
      IconButton(
        tooltip: 'Удалить запись навсегда',
        onPressed: _busy
            ? null
            : () => _action(
                'Запись удалена навсегда',
                () => _repo.delete(kind, id, permanently: true),
                confirm: 'Удалить навсегда? Действие нельзя отменить.',
              ),
        icon: const Icon(Icons.delete_forever_outlined),
      ),
  ];
  @override
  Widget build(BuildContext context) => AppSidebar(
    child: FutureBuilder<OrderBundle?>(
      future: _future,
      builder: (context, snapshot) {
        if (!_repo.isConnected) {
          return const SalesNotice(
            'Карточки заказов готовятся к подключению',
            'После подключения хранилища здесь появятся позиции, оплаты и расчёт вашего заказа.',
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return SalesNotice(
            'Не удалось загрузить заказ',
            '${snapshot.error}',
            action: TextButton(
              onPressed: () => setState(_reload),
              child: const Text('Повторить'),
            ),
          );
        }
        final bundle = snapshot.data;
        if (bundle == null) {
          return SalesNotice(
            'Заказ не найден',
            'Проверьте ссылку и доступ к записи.',
            action: TextButton(
              onPressed: () => context.go(_base),
              child: const Text('К списку заказов'),
            ),
          );
        }
        final order = bundle.order;
        final role = context.watch<AuthNotifier?>()?.user?.role;
        final manager =
            role == AppRole.manager && !widget.mine && !order.isDeleted;
        final admin = role == AppRole.administrator && !widget.mine;
        final editItems = manager && order.canEdit;
        final editPayments = manager && order.status == OrderStatus.agreed;
        late final OrderTotals totals;
        try {
          for (final item in bundle.items) {
            OrderPricing.line(
              PricingLine(item.priceMinor, item.discountBasisPoints),
            );
          }
          if (bundle.payments.any(
            (p) => p.amountMinor <= 0 || p.amountMinor > MoneyInput.maxMinor,
          )) {
            throw const FormatException('Недопустимая сумма оплаты.');
          }
          totals = OrderPricing.bundle(bundle);
        } catch (_) {
          return SalesNotice(
            'Данные заказа некорректны',
            'Проверьте цены, скидки и суммы оплат. Расчёт временно недоступен.',
            action: TextButton(
              onPressed: () => setState(_reload),
              child: const Text('Повторить'),
            ),
          );
        }
        final items = bundle.items
            .where((i) => admin || i.deletedAt == null)
            .toList();
        final payments = bundle.payments
            .where((p) => admin || p.deletedAt == null)
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => context.go(_base),
                icon: const Icon(Icons.chevron_left),
                label: const Text('К заказам'),
              ),
            ),
            SalesHeading(
              'Заказ ${order.number}',
              'От ${order.date.toIso8601String().split('T').first}',
              actions: [
                if (editItems)
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => context.go('/orders/${order.id}/edit'),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Редактировать заказ'),
                  ),
                if (manager && order.status.next.isNotEmpty)
                  PopupMenuButton<OrderStatus>(
                    enabled: !_busy,
                    tooltip: 'Изменить статус заказа',
                    itemBuilder: (_) => [
                      for (final s in order.status.next)
                        PopupMenuItem(value: s, child: Text(s.label)),
                    ],
                    onSelected: (status) {
                      final error = OrderPricing.transitionError(
                        order.status,
                        status,
                        totals,
                      );
                      if (error != null) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(error)));
                        return;
                      }
                      _action(
                        'Статус изменён',
                        () => _repo.changeStatus(order.id, status),
                        confirm: 'Перевести заказ в статус «${status.label}»?',
                      );
                    },
                    child: const Chip(
                      avatar: Icon(Icons.swap_horiz, size: 18),
                      label: Text('Изменить статус'),
                    ),
                  ),
                if (manager)
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _action(
                            'Заказ удалён',
                            () => _repo.delete(SalesRecordKind.order, order.id),
                            confirm: 'Переместить заказ в удалённые?',
                            leave: true,
                          ),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Удалить'),
                  ),
                if (admin && order.isDeleted)
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _action(
                            'Заказ восстановлен',
                            () =>
                                _repo.restore(SalesRecordKind.order, order.id),
                          ),
                    icon: const Icon(Icons.restore),
                    label: const Text('Восстановить'),
                  ),
                if (admin)
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _action(
                            'Заказ удалён навсегда',
                            () => _repo.delete(
                              SalesRecordKind.order,
                              order.id,
                              permanently: true,
                            ),
                            confirm:
                                'Удалить навсегда? Связанные позиции и оплаты должны '
                                'быть обработаны по правилам целостности.',
                            leave: true,
                          ),
                    icon: const Icon(Icons.delete_forever_outlined),
                    label: const Text('Удалить навсегда'),
                  ),
              ],
            ),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OrderStatusBadge(order.status),
                if (!widget.mine) Text('Клиент: ${order.customerName}'),
                Text('Менеджер: ${order.managerName}'),
                if (order.isDeleted) const Text('Заказ удалён'),
              ],
            ),
            if (order.comment.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(order.comment),
              ),
            const SizedBox(height: 20),
            OrderSummary(totals),
            const SizedBox(height: 24),
            _sectionTitle(
              'Автомобили в заказе',
              editItems
                  ? FilledButton.tonalIcon(
                      onPressed: _busy
                          ? null
                          : () => context.go('/orders/${order.id}/items/new'),
                      icon: const Icon(Icons.add),
                      label: const Text('Добавить автомобиль'),
                    )
                  : null,
            ),
            if (items.isEmpty)
              const SalesNotice(
                'Позиции не добавлены',
                'В заказ включаются конкретные автомобили с VIN и зафиксированной ценой.',
              ),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.carLabel,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text('VIN: ${item.vin}'),
                        if (item.deletedAt != null)
                          const Text(
                            'Позиция удалена — не участвует в расчёте',
                          ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 24,
                          runSpacing: 8,
                          children: [
                            Text('Цена: ${MoneyInput.format(item.priceMinor)}'),
                            Text(
                              'Скидка: ${MoneyInput.editable(item.discountBasisPoints)}%',
                            ),
                            Text(
                              'Итого: ${MoneyInput.format(OrderPricing.line(PricingLine(item.priceMinor, item.discountBasisPoints)).totalMinor)}',
                            ),
                          ],
                        ),
                        if (editItems || admin)
                          Wrap(
                            children: _recordActions(
                              SalesRecordKind.item,
                              item.id,
                              item.deletedAt != null,
                              editItems,
                              admin,
                              '/orders/${order.id}/items/${item.id}/edit',
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 24),
            _sectionTitle(
              'Оплаты',
              editPayments
                  ? FilledButton.tonalIcon(
                      onPressed: _busy
                          ? null
                          : () =>
                                context.go('/orders/${order.id}/payments/new'),
                      icon: const Icon(Icons.add),
                      label: const Text('Добавить оплату'),
                    )
                  : null,
            ),
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text(
                'В расчёт входят только подтверждённые и действующие оплаты.',
              ),
            ),
            if (payments.isEmpty)
              const SalesNotice(
                'Оплаты не добавлены',
                'Здесь будет история оплат заказа и их подтверждения.',
              ),
            for (final p in payments)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          MoneyInput.format(p.amountMinor),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          '${p.date.toIso8601String().split('T').first} · ${p.method.label}',
                        ),
                        Text(p.status.label),
                        if (p.deletedAt != null)
                          const Text('Оплата удалена — не участвует в расчёте'),
                        if (p.comment.isNotEmpty) Text(p.comment),
                        if (editPayments || admin)
                          Wrap(
                            children: _recordActions(
                              SalesRecordKind.payment,
                              p.id,
                              p.deletedAt != null,
                              editPayments,
                              admin,
                              '/orders/${order.id}/payments/${p.id}/edit',
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
  Widget _sectionTitle(String title, Widget? action) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Wrap(
      spacing: 16,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        ?action,
      ],
    ),
  );
}
