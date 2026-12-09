import 'package:flutter/material.dart';

class TableColumnSpec<T> {
  final String label;
  final String? sortField;
  final bool numeric;
  final Widget Function(T) build;
  const TableColumnSpec({
    required this.label,
    required this.build,
    this.sortField,
    this.numeric = false,
  });
}

class EntityTable<T> extends StatelessWidget {
  final List<TableColumnSpec<T>> columns;
  final List<T> items;
  final int Function(T) idOf;
  final Set<int> selected;
  final ValueChanged<int> onToggleSelect;
  final String sortField;
  final bool sortAscending;
  final ValueChanged<String> onSort;
  final List<Widget> Function(T) actions;
  const EntityTable({
    super.key,
    required this.columns,
    required this.items,
    required this.idOf,
    required this.selected,
    required this.onToggleSelect,
    required this.sortField,
    required this.sortAscending,
    required this.onSort,
    required this.actions,
  });
  Widget _cell(Widget child) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 300),
    child: child is Text
        ? Tooltip(
            message: child.data ?? '',
            child: DefaultTextStyle.merge(
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              child: child,
            ),
          )
        : child,
  );
  @override
  Widget build(BuildContext context) {
    final index = columns.indexWhere((c) => c.sortField == sortField);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 610),
        child: SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              sortColumnIndex: index < 0 ? null : index,
              sortAscending: sortAscending,
              headingRowColor: WidgetStateProperty.all(const Color(0xffeef2f8)),
              dataRowMinHeight: 68,
              dataRowMaxHeight: 76,
              columnSpacing: 24,
              columns: [
                ...columns.map(
                  (c) => DataColumn(
                    label: Text(c.label),
                    numeric: c.numeric,
                    onSort: c.sortField == null
                        ? null
                        : (_, ascending) => onSort(c.sortField!),
                  ),
                ),
                const DataColumn(label: Text('Действия')),
              ],
              rows: items
                  .map(
                    (item) => DataRow(
                      selected: selected.contains(idOf(item)),
                      onSelectChanged: (_) => onToggleSelect(idOf(item)),
                      cells: [
                        ...columns.map((c) => DataCell(_cell(c.build(item)))),
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: actions(item),
                          ),
                        ),
                      ],
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
      ),
    );
  }
}
