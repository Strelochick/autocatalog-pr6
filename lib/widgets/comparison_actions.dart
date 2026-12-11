import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../state/comparison_notifier.dart';

class CompareButton extends StatelessWidget {
  const CompareButton({super.key, required this.carId, this.compact = false});
  final int carId;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final state = context.watch<ComparisonNotifier?>();
    if (state == null) return const SizedBox.shrink();
    final selected = state.contains(carId);
    void toggle() {
      final result = state.toggle(carId);
      final text = switch (result) {
        ComparisonToggle.added =>
          'Добавлено в сравнение (${state.ids.length}/3)',
        ComparisonToggle.removed => 'Автомобиль убран из сравнения',
        ComparisonToggle.limitReached =>
          'Можно сравнить до трёх автомобилей. Уберите один из выбранных.',
      };
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(text),
          action: state.ids.length >= 2
              ? SnackBarAction(
                  label: 'Сравнить',
                  onPressed: () => context.go(state.uri.toString()),
                )
              : null,
        ),
      );
    }

    final icon = Icon(
      selected ? Icons.check_circle_outline : Icons.compare_arrows,
      size: compact ? 19 : 20,
    );
    return compact
        ? IconButton(
            key: ValueKey('compare-car-$carId'),
            tooltip: selected ? 'Убрать из сравнения' : 'Добавить в сравнение',
            onPressed: toggle,
            icon: icon,
          )
        : OutlinedButton.icon(
            key: ValueKey('compare-car-$carId'),
            onPressed: toggle,
            icon: icon,
            label: Text(selected ? 'В сравнении' : 'Сравнить'),
          );
  }
}

class ComparisonLink extends StatelessWidget {
  const ComparisonLink({super.key});
  @override
  Widget build(BuildContext context) {
    final state = context.watch<ComparisonNotifier?>();
    if (state == null) return const SizedBox.shrink();
    return OutlinedButton.icon(
      onPressed: () => context.go(state.uri.toString()),
      icon: const Icon(Icons.compare_arrows),
      label: Text('Сравнение (${state.ids.length}/3)'),
    );
  }
}
