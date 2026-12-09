import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../widgets/page_frame.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) => PageFrame(
    wide: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text(
          'ПРОСТО. ТОЧНО. ПОД РУКОЙ.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Меньше рутины.\nБольше ясности.',
          style: Theme.of(context).textTheme.headlineLarge,
        ),
        const SizedBox(height: 16),
        const Text(
          'Вычисляйте, переводите валюты и сохраняйте результат\nв обычной ссылке. Всё необходимое — в одном месте.',
          style: TextStyle(fontSize: 18, height: 1.6),
        ),
        const SizedBox(height: 36),
        LayoutBuilder(
          builder: (context, constraints) {
            final cards = [
              const _ToolCard(
                title: 'Калькулятор',
                description:
                    'Четыре операции для повседневных расчётов. Целые, дробные и отрицательные числа.',
                icon: Icons.calculate_outlined,
                example: '12,5 × 4 = 50',
                path: '/calculator',
              ),
              const _ToolCard(
                title: 'Конвертер валют',
                description:
                    'Перевод между пятью валютами по фиксированным учебным курсам.',
                icon: Icons.currency_exchange_rounded,
                example: 'USD · EUR · RUB · GBP · CNY',
                path: '/converter',
              ),
            ];
            return constraints.maxWidth >= 700
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cards[0]),
                      const SizedBox(width: 24),
                      Expanded(child: cards[1]),
                    ],
                  )
                : Column(
                    children: [cards[0], const SizedBox(height: 20), cards[1]],
                  );
          },
        ),
        const SizedBox(height: 28),
        const Text(
          'Без регистрации • Без внешних API • Настройки сохраняются в браузере',
        ),
      ],
    ),
  );
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.example,
    required this.path,
  });
  final String title;
  final String description;
  final IconData icon;
  final String example;
  final String path;
  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: CircleAvatar(radius: 26, child: Icon(icon, size: 28)),
        ),
        const SizedBox(height: 24),
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Text(description, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 24),
        Text(
          example,
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: () => context.go(path), child: Text(title)),
      ],
    ),
  );
}
