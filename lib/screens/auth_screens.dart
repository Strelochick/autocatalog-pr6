import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../auth/app_user.dart';
import '../auth/role.dart';
import '../core/api_exceptions.dart';
import '../state/auth_notifier.dart';
import '../widgets/app_sidebar.dart';
import '../repositories/sales_repository.dart';
import 'managed_accounts_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.from,
    this.reason,
    this.registered = false,
  });
  final String? from;
  final String? reason;
  final bool registered;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final auth = context.read<AuthNotifier>();
    setState(() => _error = null);
    try {
      await auth.login(_email.text, _password.text);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              auth.lastError ??
              'Не удалось войти. Проверьте соединение с сервером.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Form(
                key: _form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.directions_car_filled,
                      size: 44,
                      color: Color(0xff496b91),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Вход в AutoCatalog',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    if (widget.reason != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        switch (widget.reason) {
                          'idle' =>
                            'Сессия завершена после трёх минут бездействия.',
                          'absolute' =>
                            'Сессия завершена по максимальному времени.',
                          _ => 'Срок действия сессии истёк. Войдите снова.',
                        },
                        key: const Key('session-ended'),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (widget.registered && widget.reason == null) ...[
                      const SizedBox(height: 10),
                      const Text(
                        'Аккаунт создан. Теперь войдите с указанной почтой и паролем.',
                        key: Key('registration-complete'),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [
                        AutofillHints.username,
                        AutofillHints.email,
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Электронная почта',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Введите электронную почту'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      obscureText: _obscure,
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Пароль',
                        suffixIcon: IconButton(
                          tooltip: _obscure
                              ? 'Показать пароль'
                              : 'Скрыть пароль',
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) => value == null || value.isEmpty
                          ? 'Введите пароль'
                          : null,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _error!,
                        key: const Key('login-error'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Consumer<AuthNotifier>(
                      builder: (context, auth, _) => FilledButton(
                        onPressed: auth.isBusy ? null : _submit,
                        child: auth.isBusy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Войти'),
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.go('/register'),
                      child: const Text('Создать аккаунт'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  String? _error;
  final Map<String, String> _fieldErrors = {};
  bool get _longEnough => _password.text.length >= 8;
  bool get _hasDigit => RegExp(r'\d').hasMatch(_password.text);
  bool get _hasSpecial => RegExp(r'[^A-Za-z0-9]').hasMatch(_password.text);

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthNotifier>().register(
        name: _name.text,
        email: _email.text,
        password: _password.text,
      );
      if (mounted) context.go('/login?registered=1');
    } on ValidationException catch (error) {
      if (mounted) {
        setState(() {
          _fieldErrors
            ..clear()
            ..addAll(error.errors);
          _error = error.errors.isEmpty ? error.message : null;
        });
      }
      if (mounted) _form.currentState!.validate();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Не удалось зарегистрироваться. Проверьте соединение с сервером.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _rule(String text, bool passed) => Padding(
    padding: const EdgeInsets.only(right: 12, bottom: 4),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          passed ? Icons.check_circle : Icons.circle_outlined,
          size: 16,
          color: passed ? Colors.green : Colors.blueGrey,
        ),
        const SizedBox(width: 5),
        Text(text, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Регистрация',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _name,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) =>
                          setState(() => _fieldErrors.remove('name')),
                      decoration: const InputDecoration(labelText: 'Имя'),
                      validator: (v) =>
                          _fieldErrors['name'] ??
                          (v == null || v.trim().length < 2
                              ? 'Введите имя (не менее 2 символов)'
                              : null),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) =>
                          setState(() => _fieldErrors.remove('email')),
                      decoration: const InputDecoration(
                        labelText: 'Электронная почта',
                      ),
                      validator: (v) =>
                          _fieldErrors['email'] ??
                          (v == null ||
                                  !RegExp(
                                    r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                                  ).hasMatch(v.trim())
                              ? 'Введите корректную почту'
                              : null),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _password,
                      obscureText: true,
                      onChanged: (_) => setState(() {
                        _fieldErrors.remove('password');
                      }),
                      decoration: const InputDecoration(labelText: 'Пароль'),
                      validator: (_) =>
                          _fieldErrors['password'] ??
                          (!_longEnough || !_hasDigit || !_hasSpecial
                              ? 'Добавьте 8 символов, цифру и специальный символ'
                              : null),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      children: [
                        _rule('8 символов', _longEnough),
                        _rule('цифра', _hasDigit),
                        _rule('спецсимвол', _hasSpecial),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _confirmation,
                      obscureText: true,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Повторите пароль',
                      ),
                      validator: (v) =>
                          v != _password.text ? 'Пароли не совпадают' : null,
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const CircularProgressIndicator()
                          : const Text('Зарегистрироваться'),
                    ),
                    TextButton(
                      onPressed: () => context.go('/login'),
                      child: const Text('Уже есть аккаунт? Войти'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class ForbiddenScreen extends StatelessWidget {
  const ForbiddenScreen({super.key});
  @override
  Widget build(BuildContext context) => AppSidebar(
    child: Center(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 48),
              const SizedBox(height: 12),
              Text(
                'Доступ запрещён',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text('У вашей роли нет разрешения на этот экран.'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => context.go('/'),
                child: const Text('На главную'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class CustomerCabinetScreen extends StatelessWidget {
  const CustomerCabinetScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthNotifier>().user!;
    return AppSidebar(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Личный кабинет клиента',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 18),
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(user.name),
              subtitle: Text(user.email),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Ваши заказы, история оплат и данные для связи с автосалоном.',
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                onPressed: () => context.go('/my-orders'),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Мои заказы'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/cabinet/contacts'),
                icon: const Icon(Icons.contact_mail_outlined),
                label: const Text('Контактные данные'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ManagerWorkspaceScreen extends StatelessWidget {
  const ManagerWorkspaceScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthNotifier>().user!;
    return AppSidebar(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Рабочее место менеджера',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Здравствуйте, ${user.name}. Здесь доступны рабочие каталоги AutoCatalog.',
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                onPressed: () => context.go('/orders'),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Заказы'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/manager/quote'),
                icon: const Icon(Icons.calculate_outlined),
                label: const Text('Рассчитать стоимость'),
              ),
              FilledButton.icon(
                onPressed: () => context.go('/cars'),
                icon: const Icon(Icons.directions_car),
                label: const Text('Автомобили'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/customers'),
                icon: const Icon(Icons.people),
                label: const Text('Клиенты'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/manufacturers'),
                icon: const Icon(Icons.factory),
                label: const Text('Производители'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/models'),
                icon: const Icon(Icons.car_repair),
                label: const Text('Модели и справочники'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key, this.uri});
  final Uri? uri;
  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  Future<List<AppUser>>? _users;
  int? _updating;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!context.read<SalesRepository>().supportsAccounts) {
      _users ??= context.read<AuthNotifier>().fetchUsers();
    }
  }

  Future<void> _reload() async {
    setState(() => _users = context.read<AuthNotifier>().fetchUsers());
  }

  Future<void> _change(AppUser user, AppRole? role) async {
    if (role == null || role == user.role) return;
    setState(() => _updating = user.id);
    try {
      await context.read<AuthNotifier>().changeRole(user.id, role);
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Роль изменена на сервере.')),
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _updating = null);
    }
  }

  @override
  Widget build(BuildContext context) =>
      context.read<SalesRepository>().supportsAccounts
      ? ManagedAccountsScreen(uri: widget.uri ?? Uri(path: '/admin/users'))
      : AppSidebar(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Пользователи и роли',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  IconButton(
                    onPressed: _reload,
                    tooltip: 'Обновить',
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Роль меняется запросом к серверу. Публичная регистрация не может создать администратора.',
              ),
              const SizedBox(height: 18),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: () => context.go('/admin/users/new'),
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Новая учётная запись'),
                ),
              ),
              const SizedBox(height: 18),
              FutureBuilder<List<AppUser>>(
                future: _users,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Card(
                      child: ListTile(
                        title: const Text('Не удалось загрузить пользователей'),
                        subtitle: Text(snapshot.error.toString()),
                        trailing: IconButton(
                          onPressed: _reload,
                          tooltip: 'Повторить загрузку пользователей',
                          icon: const Icon(Icons.refresh),
                        ),
                      ),
                    );
                  }
                  final users = snapshot.data ?? const <AppUser>[];
                  return Card(
                    child: Column(
                      children: [
                        for (final user in users)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Wrap(
                              spacing: 16,
                              runSpacing: 12,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const CircleAvatar(
                                  child: Icon(Icons.person_outline),
                                ),
                                SizedBox(
                                  width: 220,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(user.name),
                                      Text(user.email),
                                    ],
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () => context.go(
                                    '/admin/users/${user.id}/edit',
                                  ),
                                  icon: const Icon(Icons.edit_outlined),
                                  label: const Text('Карточка пользователя'),
                                ),
                                SizedBox(
                                  width: 190,
                                  child: DropdownButtonFormField<AppRole>(
                                    key: ValueKey('${user.id}-${user.role}'),
                                    initialValue: user.role,
                                    decoration: const InputDecoration(
                                      labelText: 'Роль',
                                    ),
                                    items: AppRole.values
                                        .map(
                                          (role) => DropdownMenuItem(
                                            value: role,
                                            child: Text(_roleLabel(role)),
                                          ),
                                        )
                                        .toList(),
                                    isExpanded: true,
                                    onChanged: _updating == null
                                        ? (role) => _change(user, role)
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        );
}

String _roleLabel(AppRole role) => switch (role) {
  AppRole.customer => 'Клиент',
  AppRole.manager => 'Менеджер',
  AppRole.administrator => 'Администратор',
};
