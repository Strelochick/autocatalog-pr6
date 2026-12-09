import 'package:flutter/material.dart';

class FormSection extends StatelessWidget {
  final String title;
  final List<Widget> fields;
  const FormSection({super.key, required this.title, required this.fields});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (c, size) {
                final width = size.maxWidth >= 650
                    ? (size.maxWidth - 18) / 2
                    : size.maxWidth;
                return Wrap(
                  spacing: 18,
                  runSpacing: 20,
                  children: fields
                      .map((w) => SizedBox(width: width, child: w))
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}
