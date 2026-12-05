import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/storage/local_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('sem valor salvo o modo é system', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await LocalStorage.init();
    expect(storage.themeMode, ThemeMode.system);
  });

  test('valor inválido vale system', () async {
    SharedPreferences.setMockInitialValues({'rn_theme_mode': 'roxo'});
    final storage = await LocalStorage.init();
    expect(storage.themeMode, ThemeMode.system);
  });

  test('grava e lê light e dark', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await LocalStorage.init();
    final prefs = await SharedPreferences.getInstance();

    await storage.setThemeMode(ThemeMode.light);
    expect(storage.themeMode, ThemeMode.light);
    expect(prefs.getString('rn_theme_mode'), 'light');

    await storage.setThemeMode(ThemeMode.dark);
    expect(storage.themeMode, ThemeMode.dark);
    expect(prefs.getString('rn_theme_mode'), 'dark');

    await storage.setThemeMode(ThemeMode.system);
    expect(storage.themeMode, ThemeMode.system);
    expect(prefs.getString('rn_theme_mode'), 'system');
  });
}
