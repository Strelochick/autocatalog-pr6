import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../logic/calculator.dart';
import '../widgets/page_frame.dart';

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});
  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _a = TextEditingController();
  final _b = TextEditingController();
  String _operation = '+';
  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    context.go(
      Uri(
        path: '/calculator/result',
        queryParameters: {
          'a': _a.text.trim().replaceAll(',', '.'),
          'op': _operation,
          'b': _b.text.trim().replaceAll(',', '.'),
        },
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) => PageFrame(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ScreenHeading(
          'Калькулятор',
          'Два числа, одна операция — и готовый результат.',
        ),
        SurfaceCard(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _a,
                  validator: numberValidator,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Первое число',
                    hintText: 'Например, 12,5',
                  ),
                ),
                const SizedBox(height: 24),
                DropdownButtonFormField<String>(
                  initialValue: _operation,
                  decoration: const InputDecoration(labelText: 'Операция'),
                  items: const [
                    DropdownMenuItem(value: '+', child: Text('+   Сложение')),
                    DropdownMenuItem(value: '-', child: Text('−   Вычитание')),
                    DropdownMenuItem(value: '*', child: Text('×   Умножение')),
                    DropdownMenuItem(value: '/', child: Text('÷   Деление')),
                  ],
                  onChanged: (value) =>
                      setState(() => _operation = value ?? '+'),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _b,
                  validator: numberValidator,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  onFieldSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(
                    labelText: 'Второе число',
                    hintText: 'Например, 4',
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Для дробных чисел используйте точку или запятую.'),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _submit,
                  child: const Text('Вычислить'),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
