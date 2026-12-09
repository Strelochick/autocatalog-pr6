import 'package:shared_preferences/shared_preferences.dart';

abstract interface class StorageService {
  String? read(String key);
  Future<void> write(String key, String value);
}

class PreferencesStorage implements StorageService {
  final SharedPreferences preferences;
  PreferencesStorage(this.preferences);
  @override
  String? read(String key) => preferences.getString(key);
  @override
  Future<void> write(String key, String value) async {
    if (!await preferences.setString(key, value)) {
      throw StateError(
        'Не удалось сохранить данные. Проверьте свободное место в браузере.',
      );
    }
  }
}
