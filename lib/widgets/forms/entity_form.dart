import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../repositories/catalog_repository.dart';
import '../app_sidebar.dart';
import 'form_exit_guard.dart';
import 'unload_guard.dart';

class EntityForm extends StatefulWidget {
  final String title, listPath;
  final bool editing;
  final Widget child;
  final Future<String> Function() onSubmit;
  final ValueChanged<Map<String, String>> onFieldErrors;
  const EntityForm({
    super.key,
    required this.title,
    required this.listPath,
    required this.child,
    required this.editing,
    required this.onSubmit,
    required this.onFieldErrors,
  });
  @override
  State<EntityForm> createState() => _EntityFormState();
}

class _EntityFormState extends State<EntityForm> {
  final _key = GlobalKey<FormState>();
  bool _dirty = false, _saving = false;
  String? _error;
  late final Future<bool> Function() _exitCallback = _confirmExit;
  late final UnloadGuard _unload;
  @override
  void initState() {
    super.initState();
    FormExitGuard.active = _exitCallback;
    _unload = UnloadGuard(() => _dirty);
  }

  Future<bool> _confirmExit() async {
    if (_saving) return false;
    if (!_dirty) return true;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Несохранённые изменения'),
        content: const Text(
          'У вас есть несохранённые изменения. Покинуть страницу без сохранения?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Продолжить редактирование'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Покинуть страницу'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) setState(() => _dirty = false);
    return yes == true;
  }

  Future<void> _submit() async {
    if (_saving) return;
    widget.onFieldErrors({});
    if (!_key.currentState!.validate()) {
      setState(
        () => _error = 'Проверьте поля формы. Ошибки указаны под полями.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final destination = await widget.onSubmit();
      if (!mounted) return;
      setState(() {
        _dirty = false;
        _saving = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Запись успешно сохранена')));
      context.go(destination);
    } on ValidationException catch (e) {
      if (!mounted) return;
      widget.onFieldErrors(e.errors);
      _key.currentState!.validate();
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Исправьте ошибки в полях';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Не удалось сохранить: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    if (FormExitGuard.active == _exitCallback) FormExitGuard.active = null;
    _unload.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_dirty && !_saving,
    onPopInvokedWithResult: (didPop, result) async {
      if (didPop) return;
      if (await _confirmExit() && context.mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(widget.listPath);
        }
      }
    },
    child: AppSidebar(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton.icon(
              onPressed: _saving ? null : () => context.go(widget.listPath),
              icon: const Icon(Icons.chevron_left),
              label: const Text('В каталог'),
            ),
            Text(
              widget.title,
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Поля со звёздочкой обязательны. Даты вводятся в формате ГГГГ-ММ-ДД.',
            ),
            const SizedBox(height: 24),
            Form(
              key: _key,
              onChanged: () {
                if (!_dirty) setState(() => _dirty = true);
              },
              child: AbsorbPointer(absorbing: _saving, child: widget.child),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.icon(
                  onPressed: _saving ? null : _submit,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: Text(
                    _saving
                        ? 'Сохранение…'
                        : widget.editing
                        ? 'Сохранить изменения'
                        : 'Создать',
                  ),
                ),
                OutlinedButton(
                  onPressed: _saving ? null : () => context.go(widget.listPath),
                  child: const Text('Отмена'),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    ),
  );
}
