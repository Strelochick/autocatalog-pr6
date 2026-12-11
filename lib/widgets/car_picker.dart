import 'dart:async';
import 'package:flutter/material.dart';
import '../models/car.dart';
import '../models/car_query.dart';
import '../models/page_result.dart';
import '../repositories/car_repository.dart';
import '../services/order_pricing.dart';
import 'pagination_controls.dart';
import 'sales_widgets.dart';

class CarPicker extends StatefulWidget {
  const CarPicker({
    super.key,
    required this.repository,
    required this.selected,
    this.title = 'Автомобили для расчёта',
  });
  final CarRepository repository;
  final Set<int> selected;
  final String title;
  @override
  State<CarPicker> createState() => _CarPickerState();
}

class _CarPickerState extends State<CarPicker> {
  CarQuery _query = const CarQuery();
  PageResult<Car>? _page;
  String? _error;
  bool _loading = true;
  Timer? _debounce;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ticket = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.repository.find(_query);
      if (!mounted || ticket != _generation) return;
      setState(() {
        _page = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || ticket != _generation) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _generation++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 680,
        maxHeight: MediaQuery.sizeOf(context).height * .85,
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: 'Закрыть выбор автомобиля',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Найти по марке, модели или VIN',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (text) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), () {
                  _query = _query.copyWith(search: text.trim());
                  _load();
                });
              },
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? SingleChildScrollView(
                      child: SalesNotice(
                        'Не удалось загрузить автомобили',
                        _error!,
                        action: TextButton(
                          onPressed: _load,
                          child: const Text('Повторить'),
                        ),
                      ),
                    )
                  : _page!.items.isEmpty
                  ? const Center(child: Text('Автомобили не найдены'))
                  : ListView.separated(
                      itemCount: _page!.items.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (context, index) {
                        final car = _page!.items[index],
                            added = widget.selected.contains(car.id);
                        final minor = MoneyInput.tryParse(car.price.toString());
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${car.brand} ${car.model}'),
                          subtitle: Text(
                            'VIN: ${car.vin}\n${minor == null ? 'Цена недоступна' : MoneyInput.format(minor)}',
                          ),
                          isThreeLine: true,
                          trailing: Icon(
                            added
                                ? Icons.check_circle_outline
                                : Icons.add_circle_outline,
                          ),
                          enabled:
                              !added &&
                              minor != null &&
                              minor > 0 &&
                              !car.isDeleted,
                          onTap: () => Navigator.pop(context, car),
                        );
                      },
                    ),
            ),
            if (_page != null && !_loading)
              PaginationControls(
                result: _page!,
                onPage: (page) {
                  _query = _query.copyWith(page: page);
                  _load();
                },
                onSize: (size) {
                  _query = _query.copyWith(size: size);
                  _load();
                },
              ),
          ],
        ),
      ),
    ),
  );
}
