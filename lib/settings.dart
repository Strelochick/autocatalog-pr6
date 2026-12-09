import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'logic/currency.dart';

/// Здесь только настройки. Исходные данные расчёта находятся в URL.
class AppSettings extends ChangeNotifier {
  AppSettings(this.preferences)
    : dark = preferences.getBool('dark') ?? false,
      from = _currency(preferences.getString('from'), 'USD'),
      to = _currency(preferences.getString('to'), 'RUB');
  final SharedPreferences preferences;
  bool dark;
  String from;
  String to;
  static String _currency(String? code, String fallback) =>
      ratesInRub.containsKey(code) ? code! : fallback;
  Future<void> toggleTheme() async {
    dark = !dark;
    notifyListeners();
    await preferences.setBool('dark', dark);
  }

  Future<void> setPair(String source, String target) async {
    from = source;
    to = target;
    notifyListeners();
    await preferences.setString('from', from);
    await preferences.setString('to', to);
  }
}

class SettingsScope extends InheritedNotifier<AppSettings> {
  const SettingsScope({
    super.key,
    required AppSettings settings,
    required super.child,
  }) : super(notifier: settings);
  static AppSettings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsScope>()!.notifier!;
}
