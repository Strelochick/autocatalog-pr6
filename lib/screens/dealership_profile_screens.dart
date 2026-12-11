import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../auth/role.dart';
import '../core/api_exceptions.dart';
import '../models/dealership_profile.dart';
import '../repositories/sales_repository.dart';
import '../state/auth_notifier.dart';
import '../utils/validators.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/forms/form_section.dart';
import '../widgets/forms/sales_form.dart';
import '../widgets/sales_widgets.dart';

class AccountFormScreen extends StatefulWidget {
  const AccountFormScreen({super.key, this.id});
  final String? id;
  @override
  State<AccountFormScreen> createState() => _AccountFormScreenState();
}

class _AccountFormScreenState extends State<AccountFormScreen> {
  late final _repo = context.read<SalesRepository>();
  late Future<void> _ready;
  @override
  void initState() {
    super.initState();
    _ready = _load();
  }

  final _name = TextEditingController(), _email = TextEditingController();
  final _password = TextEditingController(), _confirm = TextEditingController();
  AppRole _role = AppRole.customer;
  bool _active = true;
  Map<String, String> _errors = {};
  Future<void> _load() async {
    if (widget.id == null) return;
    ManagedAccount? account;
    if (_repo.supportsAccounts) {
      account = await _repo.loadAccount(widget.id!);
    } else {
      // Preview an existing PR6 user with its original legacy identifier.
      // This is not an ID migration and cannot submit to PocketBase.
      final users = await context.read<AuthNotifier>().fetchUsers();
      final user = users.where((u) => u.id.toString() == widget.id).firstOrNull;
      if (user != null) {
        account = ManagedAccount(
          id: widget.id!,
          name: user.name,
          email: user.email,
          role: user.role,
        );
      }
    }
    if (!mounted) return;
    if (account == null) {
      throw const NotFoundException('Учётная запись не найдена.');
    }
    if (account.deletedAt != null) {
      throw const ConflictException('Сначала восстановите пользователя.');
    }
    _name.text = account.name;
    _email.text = account.email;
    _role = account.role;
    _active = account.active;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? _error(String key, String? local) => _errors[key] ?? local;
  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _ready,
    builder: (_, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const AppSidebar(
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (snap.hasError) {
        return AppSidebar(
          child: SalesNotice(
            'Не удалось открыть пользователя',
            '${snap.error}',
            action: TextButton(
              onPressed: () => setState(() {
                _ready = _load();
              }),
              child: const Text('Повторить'),
            ),
          ),
        );
      }
      return SalesForm(
        title: widget.id == null ? 'Новая учётная запись' : 'Учётная запись',
        backPath: '/admin/users',
        onFieldErrors: (e) => setState(() => _errors = {...e}),
        onSubmit: !_repo.supportsAccounts
            ? null
            : () async {
                await _repo.saveAccount(
                  AccountEdit(
                    account: ManagedAccount(
                      id: widget.id ?? '',
                      name: _name.text.trim(),
                      email: _email.text.trim(),
                      role: _role,
                      active: _active,
                    ),
                    initialPassword: widget.id == null ? _password.text : null,
                  ),
                );
                return '/admin/users';
              },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormSection(
              title: 'Пользователь',
              fields: [
                TextFormField(
                  controller: _name,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Имя *'),
                  validator: (v) => _error(
                    'name',
                    Validators.combine([
                      Validators.required,
                      Validators.minLength(2),
                      Validators.maxLength(80),
                    ])(v),
                  ),
                ),
                TextFormField(
                  controller: _email,
                  maxLength: 254,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Электронная почта *',
                  ),
                  validator: (v) => _error('email', Validators.email(v)),
                ),
                DropdownButtonFormField<AppRole>(
                  initialValue: _role,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Роль *',
                    errorText: _errors['role'],
                  ),
                  items: AppRole.values
                      .map(
                        (r) => DropdownMenuItem(value: r, child: Text(r.label)),
                      )
                      .toList(),
                  onChanged: (v) =>
                      setState(() => _role = v ?? AppRole.customer),
                ),
                FormField<bool>(
                  initialValue: _active,
                  builder: (field) => SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Учётная запись активна'),
                    value: _active,
                    onChanged: (v) {
                      field.didChange(v);
                      setState(() => _active = v);
                    },
                  ),
                ),
              ],
            ),
            if (widget.id == null)
              FormSection(
                title: 'Первоначальный пароль',
                fields: [
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    maxLength: 128,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Пароль *'),
                    validator: (v) => _error(
                      'password',
                      v != null &&
                              v.length >= 8 &&
                              RegExp(r'[A-Za-zА-Яа-я]').hasMatch(v) &&
                              RegExp(r'\d').hasMatch(v)
                          ? null
                          : 'Не менее 8 символов: буквы и цифры',
                    ),
                  ),
                  TextFormField(
                    controller: _confirm,
                    obscureText: true,
                    maxLength: 128,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Повтор пароля *',
                    ),
                    validator: (v) =>
                        v == _password.text ? null : 'Пароли не совпадают',
                  ),
                ],
              ),
            const Text(
              'Пароли существующих пользователей не отображаются. '
              'Публичная регистрация создаёт только клиента.',
            ),
          ],
        ),
      );
    },
  );
}

class ContactFormScreen extends StatefulWidget {
  const ContactFormScreen({super.key});
  @override
  State<ContactFormScreen> createState() => _ContactFormScreenState();
}

class _ContactFormScreenState extends State<ContactFormScreen> {
  late final _repo = context.read<SalesRepository>();
  late Future<void> _ready;
  final _data = <String, String>{};
  Map<String, String> _errors = {};
  CustomerContact? _contact;
  @override
  void initState() {
    super.initState();
    _ready = _load();
  }

  Future<void> _load() async {
    if (!_repo.supportsContacts) return;
    _contact = await _repo.loadOwnContact();
    final c = _contact;
    if (c == null) {
      if (!mounted) return;
      _data['email'] = context.read<AuthNotifier?>()?.user?.email ?? '';
      return;
    }
    _data.addAll({
      'firstName': c.firstName,
      'lastName': c.lastName,
      'patronymic': c.patronymic,
      'email': c.email,
      'phone': c.phone,
      'address': c.address,
    });
  }

  Widget _text(
    String key,
    String label,
    int max,
    String? Function(String?) validator,
  ) => TextFormField(
    initialValue: _data[key],
    maxLength: max,
    decoration: InputDecoration(labelText: label, errorMaxLines: 2),
    keyboardType: key == 'email'
        ? TextInputType.emailAddress
        : key == 'phone'
        ? TextInputType.phone
        : TextInputType.text,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    validator: (v) => _errors[key] ?? validator(v),
    onChanged: (v) {
      _data[key] = v;
      _errors.remove(key);
    },
  );
  String? _name(String? v) => Validators.combine([
    Validators.required,
    Validators.minLength(2),
    Validators.maxLength(80),
  ])(v);
  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _ready,
    builder: (_, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const AppSidebar(
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (snap.hasError) {
        return AppSidebar(
          child: SalesNotice(
            'Контактные данные недоступны',
            '${snap.error}',
            action: TextButton(
              onPressed: () => setState(() {
                _ready = _load();
              }),
              child: const Text('Повторить'),
            ),
          ),
        );
      }
      return SalesForm(
        title: 'Мои контактные данные',
        backPath: '/cabinet',
        onFieldErrors: (e) => setState(() => _errors = {...e}),
        onSubmit: !_repo.supportsContacts
            ? null
            : () async {
                await _repo.saveOwnContact(
                  CustomerContact(
                    id: _contact?.id ?? '',
                    firstName: _data['firstName']!.trim(),
                    lastName: _data['lastName']!.trim(),
                    patronymic: (_data['patronymic'] ?? '').trim(),
                    email: _data['email']!.trim(),
                    phone: _data['phone']!.trim(),
                    address: (_data['address'] ?? '').trim(),
                  ),
                );
                return '/cabinet';
              },
        child: FormSection(
          title: 'Данные для связи с автосалоном',
          fields: [
            _text('lastName', 'Фамилия *', 80, _name),
            _text('firstName', 'Имя *', 80, _name),
            _text('patronymic', 'Отчество', 80, (_) => null),
            _text('email', 'Email для связи *', 254, Validators.email),
            _text('phone', 'Телефон *', 22, Validators.phone),
            _text('address', 'Адрес', 300, (_) => null),
          ],
        ),
      );
    },
  );
}
