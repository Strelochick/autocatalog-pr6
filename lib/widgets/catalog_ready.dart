import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/catalog_store.dart';
import 'app_sidebar.dart';

/// Load cards and lookups before creating the existing synchronous PR3 form.
class CatalogReady extends StatefulWidget {
  final String kind;
  final int? id;
  final Widget child;
  const CatalogReady({
    super.key,
    required this.kind,
    this.id,
    required this.child,
  });
  @override
  State<CatalogReady> createState() => _CatalogReadyState();
}

class _CatalogReadyState extends State<CatalogReady> {
  late Future<void> _load = context.read<CatalogStore>().prepare(
    widget.kind,
    widget.id,
  );
  @override
  void didUpdateWidget(CatalogReady old) {
    super.didUpdateWidget(old);
    if (old.kind != widget.kind || old.id != widget.id) {
      _load = context.read<CatalogStore>().prepare(widget.kind, widget.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (context.read<CatalogStore>().remote == null) return widget.child;
    return FutureBuilder<void>(
      future: _load,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const AppSidebar(
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return AppSidebar(
            child: Column(
              children: [
                Text('Не удалось загрузить данные: ${snapshot.error}'),
                OutlinedButton(
                  onPressed: () => setState(
                    () => _load = context.read<CatalogStore>().prepare(
                      widget.kind,
                      widget.id,
                    ),
                  ),
                  child: const Text('Повторить'),
                ),
              ],
            ),
          );
        }
        return widget.child;
      },
    );
  }
}
