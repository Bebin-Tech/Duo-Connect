import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsProvider with ChangeNotifier {
  static const String _prefThemeKey = 'dc_theme_mode';
  static const String _prefWallpaperKey = 'dc_chat_wallpaper';
  static const String _prefNotificationsKey = 'dc_notifications_enabled';
  static const String _prefAutoLockMinutesKey = 'dc_auto_lock_minutes';

  ThemeMode _themeMode = ThemeMode.dark;
  String _chatWallpaper = 'default';
  bool _notificationsEnabled = true;
  int _autoLockMinutes = 1; // Auto lock after 1 min in background

  ThemeMode get themeMode => _themeMode;
  String get chatWallpaper => _chatWallpaper;
  bool get notificationsEnabled => _notificationsEnabled;
  int get autoLockMinutes => _autoLockMinutes;

  SettingsProvider() {
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();

    final themeStr = prefs.getString(_prefThemeKey) ?? 'dark';
    if (themeStr == 'light') {
      _themeMode = ThemeMode.light;
    } else if (themeStr == 'system') {
      _themeMode = ThemeMode.system;
    } else {
      _themeMode = ThemeMode.dark;
    }

    _chatWallpaper = prefs.getString(_prefWallpaperKey) ?? 'default';
    _notificationsEnabled = prefs.getBool(_prefNotificationsKey) ?? true;
    _autoLockMinutes = prefs.getInt(_prefAutoLockMinutesKey) ?? 1;

    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefThemeKey, mode.name);
  }

  Future<void> setChatWallpaper(String wallpaperId) async {
    _chatWallpaper = wallpaperId;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefWallpaperKey, wallpaperId);
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    _notificationsEnabled = enabled;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefNotificationsKey, enabled);
  }

  Future<void> setAutoLockMinutes(int minutes) async {
    _autoLockMinutes = minutes;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefAutoLockMinutesKey, minutes);
  }
}
