import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../logic/calculator.dart';
import '../logic/currency.dart';
import '../widgets/page_frame.dart';

class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key, required this.query, required this.converter});

  /// Только параметры, прочитанные маршрутизатором из state.uri.
  final Map<String, String> query;
  final bool converter;
  @override
  Widget build(BuildContext context) {
    final result = converter
        ? convertCurrency(query['from'], query['to'], query['amount'])
        : calculate(query['a'], query['op'], query['b']);
    final success = result is CalcSuccess;
    final scheme = Theme.of(context).colorScheme;
    final expression = converter
        ? '${query['amount']} ${query['from']} в ${query['to']}'
        : '${query['a']} ${switch (query['op']) {
            '*' => '×',
            '/' => '÷',
            '-' => '−',
            _ => query['op'],
          }} ${query['b']}';
    return PageFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeading(
            converter ? 'Результат конвертации' : 'Результат вычисления',
            success ? 'Ваш расчёт готов.' : 'Проверьте исходные данные.',
          ),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: CircleAvatar(
                    radius: 28,
                    backgroundColor: success
                        ? scheme.primaryContainer
                        : scheme.errorContainer,
                    child: Icon(
                      success ? Icons.check_rounded : Icons.error_outline,
                      color: success
                          ? scheme.onPrimaryContainer
                          : scheme.onErrorContainer,
                      size: 30,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (result is CalcSuccess) ...[
                  SelectableText(
                    expression,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  SelectableText(
                    converter
                        ? '${formatMoney(result.value)} ${query['to']}'
                        : formatNumber(result.value),
                    style: Theme.of(
                      context,
                    ).textTheme.headlineLarge?.copyWith(color: scheme.primary),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    converter
                        ? 'Учебный курс. Сумма округлена до двух знаков.'
                        : 'Результат округлён до 6 знаков после запятой.',
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Скопируйте адрес из строки браузера, чтобы сохранить расчёт или открыть его в новой вкладке.',
                  ),
                ] else if (result is CalcFailure)
                  Text(
                    result.message,
                    style: Theme.of(
                      context,
                    ).textTheme.titleLarge?.copyWith(color: scheme.error),
                  ),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: () =>
                      context.go(converter ? '/converter' : '/calculator'),
                  child: Text(
                    converter ? 'К форме конвертера' : 'К форме калькулятора',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
