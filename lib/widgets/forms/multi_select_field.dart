import 'package:flutter/material.dart';

class MultiSelectField<T> extends StatelessWidget {
  final String label;
  final List<T> value;
  final Map<T, String> options;
  final FormFieldValidator<List<T>>? validator;
  final ValueChanged<List<T>> onChanged;
  const MultiSelectField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.validator,
  });
  @override
  Widget build(BuildContext context) => FormField<List<T>>(
    initialValue: value,
    validator: validator,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    builder: (field) => InputDecorator(
      decoration: InputDecoration(labelText: label, errorText: field.errorText),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: options.entries
            .map(
              (e) => FilterChip(
                label: Text(e.value),
                selected: (field.value ?? []).contains(e.key),
                onSelected: (selected) {
                  final next = [...?field.value];
                  selected ? next.add(e.key) : next.remove(e.key);
                  field.didChange(next);
                  onChanged(next);
                },
              ),
            )
            .toList(),
      ),
    ),
  );
}
