import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_exceptions.dart';
import '../app_sidebar.dart';
import '../sales_widgets.dart';
import 'form_exit_guard.dart';
import 'unload_guard.dart';

class SalesForm extends StatefulWidget {
  const SalesForm({
    super.key,
    required this.title,
    required this.backPath,
    required this.child,
    required this.onFieldErrors,
    this.onSubmit,
    this.subtitle = 'Поля со звёздочкой обязательны.',
  });
  final String title, backPath;
  final String subtitle;
  final Widget child;
  final Future<String> Function()? onSubmit;
  final ValueChanged<Map<String, String>> onFieldErrors;
  @override
  State<SalesForm> createState() => _SalesFormState();
}

class _SalesFormState extends State<SalesForm> {
  final _form = GlobalKey<FormState>();
  bool _dirty = false, _busy = false;
  String? _error;
  late final Future<bool> Function() _exit = _canLeave;
  late final UnloadGuard _unload;
  @override
  void initState() {
    super.initState();
    FormExitGuard.active = _exit;
    _unload = UnloadGuard(() => _dirty);
  }

  Future<bool> _canLeave() async {
    if (!mounted) return true;
    if (_busy) return false;
    if (!_dirty) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Несохранённые изменения'),
        content: const Text('Покинуть страницу и потерять введённые данные?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Остаться'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Покинуть страницу'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) setState(() => _dirty = false);
    return leave == true;
  }

  Future<void> _submit() async {
    if (_busy) return;
    widget.onFieldErrors({});
    if (!_form.currentState!.validate()) {
      setState(() => _error = 'Проверьте поля, отмеченные ошибками.');
      return;
    }
    if (widget.onSubmit == null) {
      setState(
        () => _error =
            'Поля заполнены корректно. Для сохранения требуется подключение хранилища.',
      );
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final path = await widget.onSubmit!();
      if (!mounted) return;
      setState(() {
        _dirty = false;
        _busy = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Изменения сохранены')));
      context.go(path);
    } on ValidationException catch (e) {
      if (!mounted) return;
      widget.onFieldErrors(e.errors);
      _form.currentState!.validate();
      setState(() => _error = 'Исправьте ошибки в полях.');
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    if (FormExitGuard.active == _exit) FormExitGuard.active = null;
    _unload.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_dirty && !_busy,
    onPopInvokedWithResult: (didPop, _) async {
      if (!didPop && await _canLeave() && context.mounted) {
        context.go(widget.backPath);
      }
    },
    child: AppSidebar(
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _busy ? null : () => context.go(widget.backPath),
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('Назад'),
                ),
              ),
              SalesHeading(widget.title, widget.subtitle),
              if (widget.onSubmit == null)
                const Padding(
                  padding: EdgeInsets.only(bottom: 20),
                  child: SalesNotice(
                    'Форма подготовлена',
                    'Сохранение станет доступно после подключения хранилища данных. '
                        'Сейчас можно проверить поля и структуру формы.',
                  ),
                ),
              Form(
                key: _form,
                onChanged: () {
                  if (!_dirty) setState(() => _dirty = true);
                },
                child: AbsorbPointer(absorbing: _busy, child: widget.child),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton.icon(
                    onPressed: _busy ? null : _submit,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check),
                    label: Text(
                      _busy
                          ? 'Сохранение…'
                          : widget.onSubmit == null
                          ? 'Проверить поля'
                          : 'Сохранить',
                    ),
                  ),
                  OutlinedButton(
                    onPressed: _busy ? null : () => context.go(widget.backPath),
                    child: const Text('Отмена'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    ),
  );
}
