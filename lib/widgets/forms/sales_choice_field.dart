import 'package:flutter/material.dart';
import '../../models/sales_order.dart';
import '../../services/order_pricing.dart';

Future<SalesChoice?> showSalesChoice(
  BuildContext context,
  String title,
  List<SalesChoice> choices, {
  Set<String> disabled = const {},
}) => showDialog<SalesChoice>(
  context: context,
  builder: (_) =>
      _ChoiceDialog(title: title, choices: choices, disabled: disabled),
);

class SalesChoiceField extends StatelessWidget {
  const SalesChoiceField({
    super.key,
    required this.label,
    required this.choices,
    required this.value,
    required this.onChanged,
    this.error,
  });
  final String label;
  final List<SalesChoice> choices;
  final String? value, error;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => FormField<String>(
    initialValue: choices.any((c) => c.id == value) ? value : null,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    validator: (v) =>
        error ??
        (v == null || !choices.any((c) => c.id == v)
            ? 'Выберите существующую запись'
            : null),
    builder: (field) {
      final selected = choices.where((c) => c.id == field.value).firstOrNull;
      return Semantics(
        button: true,
        enabled: choices.isNotEmpty,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: choices.isEmpty
              ? null
              : () async {
                  final picked = await showSalesChoice(
                    context,
                    label.replaceAll(' *', ''),
                    choices,
                  );
                  if (picked != null && context.mounted) {
                    field.didChange(picked.id);
                    onChanged(picked.id);
                  }
                },
          child: InputDecorator(
            isEmpty: selected == null,
            decoration: InputDecoration(
              labelText: label,
              errorText: field.errorText,
              errorMaxLines: 3,
              suffixIcon: const Icon(Icons.search),
              helperText: choices.isEmpty
                  ? 'Нет доступных записей. Добавьте их в соответствующем разделе.'
                  : selected?.detail,
              helperMaxLines: 3,
            ),
            child: Text(
              selected?.label ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
    },
  );
}

class _ChoiceDialog extends StatefulWidget {
  const _ChoiceDialog({
    required this.title,
    required this.choices,
    required this.disabled,
  });
  final String title;
  final List<SalesChoice> choices;
  final Set<String> disabled;
  @override
  State<_ChoiceDialog> createState() => _ChoiceDialogState();
}

class _ChoiceDialogState extends State<_ChoiceDialog> {
  String _search = '';
  @override
  Widget build(BuildContext context) {
    final rows = widget.choices
        .where((c) => '${c.label} ${c.detail}'.toLowerCase().contains(_search))
        .toList();
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 560,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Поиск по имени, почте или VIN',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) =>
                  setState(() => _search = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('Ничего не найдено'))
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (_, i) {
                        final c = rows[i],
                            disabled = widget.disabled.contains(c.id);
                        return ListTile(
                          enabled: !disabled,
                          title: Text(c.label),
                          subtitle: Text(
                            [
                              if (c.detail.isNotEmpty) c.detail,
                              if (c.priceMinor != null)
                                MoneyInput.format(c.priceMinor!),
                              if (disabled) 'Уже добавлен',
                            ].join('\n'),
                          ),
                          trailing: disabled
                              ? const Icon(Icons.check)
                              : const Icon(Icons.chevron_right),
                          onTap: disabled
                              ? null
                              : () => Navigator.pop(context, c),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Закрыть'),
        ),
      ],
    );
  }
}
