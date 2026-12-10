import 'package:shared_preferences/shared_preferences.dart';

/// Thin wrapper around the phone's own storage, for the user's choices in
/// Settings. They stay on the phone.
class SettingsService {
  SharedPreferencesAsync? _store;

  SharedPreferencesAsync get _prefs => _store ??= SharedPreferencesAsync();

  Future<String?> readString(String key) => _prefs.getString(key);

  Future<bool?> readBool(String key) => _prefs.getBool(key);

  Future<void> writeString(String key, String value) =>
      _prefs.setString(key, value);

  Future<void> writeBool(String key, bool value) => _prefs.setBool(key, value);
}
