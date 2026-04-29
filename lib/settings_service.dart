import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  static const _keyIntervalMinutes = 'interval_minutes';
  static const _keyStartHour = 'start_hour';
  static const _keyStartMinute = 'start_minute';
  static const _keyEndHour = 'end_hour';
  static const _keyEndMinute = 'end_minute';
  static const _keyEnabled = 'reminders_enabled';

  static Future<Map<String, dynamic>> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'intervalMinutes': prefs.getInt(_keyIntervalMinutes) ?? 60,
      'startHour': prefs.getInt(_keyStartHour) ?? 8,
      'startMinute': prefs.getInt(_keyStartMinute) ?? 0,
      'endHour': prefs.getInt(_keyEndHour) ?? 22,
      'endMinute': prefs.getInt(_keyEndMinute) ?? 0,
      'enabled': prefs.getBool(_keyEnabled) ?? false,
    };
  }

  static Future<void> saveSettings({
    required int intervalMinutes,
    required int startHour,
    required int startMinute,
    required int endHour,
    required int endMinute,
    required bool enabled,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyIntervalMinutes, intervalMinutes);
    await prefs.setInt(_keyStartHour, startHour);
    await prefs.setInt(_keyStartMinute, startMinute);
    await prefs.setInt(_keyEndHour, endHour);
    await prefs.setInt(_keyEndMinute, endMinute);
    await prefs.setBool(_keyEnabled, enabled);
  }
}
