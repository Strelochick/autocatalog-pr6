import 'package:flutter/material.dart';
import '../models/sales_order.dart';
import '../services/order_pricing.dart';

class SalesHeading extends StatelessWidget {
  const SalesHeading(
    this.title,
    this.subtitle, {
    super.key,
    this.actions = const [],
  });
  final String title, subtitle;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'АВТОСАЛОН / AUTOCATALOG',
        style: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(letterSpacing: 1.1),
      ),
      const SizedBox(height: 10),
      Text(title, style: Theme.of(context).textTheme.headlineLarge),
      const SizedBox(height: 8),
      Text(subtitle),
      if (actions.isNotEmpty) ...[
        const SizedBox(height: 20),
        Wrap(spacing: 12, runSpacing: 12, children: actions),
      ],
      const SizedBox(height: 24),
    ],
  );
}

class SalesNotice extends StatelessWidget {
  const SalesNotice(
    this.title,
    this.message, {
    super.key,
    this.action,
    this.icon = Icons.info_outline,
  });
  final String title, message;
  final Widget? action;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(message),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}

class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge(this.status, {super.key});
  final OrderStatus status;
  @override
  Widget build(BuildContext context) => Chip(
    avatar: Icon(switch (status) {
      OrderStatus.draft => Icons.edit_note,
      OrderStatus.agreed => Icons.handshake_outlined,
      OrderStatus.completed => Icons.check_circle_outline,
      OrderStatus.cancelled => Icons.block,
    }, size: 18),
    label: Text(status.label),
    backgroundColor: const Color(0xffedf2f6),
    side: BorderSide.none,
    visualDensity: VisualDensity.compact,
  );
}

class OrderSummary extends StatelessWidget {
  const OrderSummary(this.totals, {super.key, this.preview = false});
  final OrderTotals totals;
  final bool preview;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            preview ? 'Предварительный расчёт' : 'Расчёт заказа',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          _row('До скидок', totals.originalMinor),
          _row('Скидка', totals.discountMinor),
          const Divider(height: 24),
          _row('Итого', totals.totalMinor, strong: true),
          _row(
            preview ? 'Оплата в сценарии' : 'Подтверждено оплат',
            totals.paidMinor,
          ),
          const Divider(height: 24),
          _row('Остаток к оплате', totals.balanceMinor, strong: true),
          if (totals.overpaidMinor > 0)
            Text(
              'Переплата: ${MoneyInput.format(totals.overpaidMinor)}',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 12),
          Text(
            'Скидка 0–10%. Округление каждой позиции до копейки.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
  );
  Widget _row(String label, int amount, {bool strong = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 16,
      runSpacing: 4,
      children: [
        Text(label),
        Text(
          MoneyInput.format(amount),
          style: TextStyle(
            fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}
