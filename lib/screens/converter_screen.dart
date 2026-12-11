import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../logic/currency.dart';
import '../settings.dart';
import '../widgets/page_frame.dart';

class ConverterScreen extends StatefulWidget {
  const ConverterScreen({super.key});
  @override
  State<ConverterScreen> createState() => _ConverterScreenState();
}

class _ConverterScreenState extends State<ConverterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final settings = SettingsScope.of(context);
    context.go(
      Uri(
        path: '/converter/result',
        queryParameters: {
          'from': settings.from,
          'to': settings.to,
          'amount': _amount.text.trim().replaceAll(',', '.'),
        },
      ).toString(),
    );
  }

  Widget _currencyField(
    String label,
    String value,
    ValueChanged<String?> onChanged,
  ) => DropdownButtonFormField<String>(
    key: ValueKey('$label$value'),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: currencyNames.entries
        .map(
          (e) => DropdownMenuItem(
            value: e.key,
            child: Text(
              '${e.key} — ${e.value}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        )
        .toList(),
    onChanged: onChanged,
  );
  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    return PageFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ScreenHeading(
            'Конвертер валют',
            'Пять валют. Понятный расчёт через рублёвый курс.',
          ),
          SurfaceCard(
            child: Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _currencyField('Из валюты', settings.from, (v) {
                    if (v != null) settings.setPair(v, settings.to);
                  }),
                  const SizedBox(height: 24),
                  _currencyField('В валюту', settings.to, (v) {
                    if (v != null) settings.setPair(settings.from, v);
                  }),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _amount,
                    validator: amountValidator,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onFieldSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'Сумма',
                      hintText: 'Например, 100',
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _submit,
                    child: const Text('Конвертировать'),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Курсы учебные, фиксированные и не являются актуальными банковскими курсами.',
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '1 USD = 90 RUB • 1 EUR = 100 RUB\n1 GBP = 120 RUB • 1 CNY = 12,50 RUB',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
