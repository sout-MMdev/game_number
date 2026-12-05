import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/game_models.dart';

/// Persistência local do identificador do dispositivo e configurações do servidor.
class LocalStorage {
  static const _keyPlayerId = 'rn_player_id';
  static const _keyServerHost = 'rn_server_host';
  static const _keyLastNick = 'rn_last_nick';
  static const _keyLastColor = 'rn_last_color';
  static const _keyThemeMode = 'rn_theme_mode';
  static const _keyMusicOn = 'rn_music_on';
  static const _keySfxOn = 'rn_sfx_on';
  static const _keyInstallHintDismissed = 'rn_install_hint_dismissed';

  static String get defaultServerHost {
    if (kIsWeb && Uri.base.host.isNotEmpty) {
      return '${Uri.base.host}:8080';
    }
    return '127.0.0.1:8080';
  }

  final SharedPreferences _prefs;

  LocalStorage._(this._prefs);

  static Future<LocalStorage> init() async {
    final prefs = await SharedPreferences.getInstance();
    return LocalStorage._(prefs);
  }

  /// Id de jogador de antes do login (guardado no aparelho), usado só para
  /// recuperar o perfil antigo. Não cria nada.
  String? get legacyPlayerId {
    final id = _prefs.getString(_keyPlayerId);
    return id == null || id.isEmpty ? null : id;
  }

  Future<void> clearLegacyPlayerId() => _prefs.remove(_keyPlayerId);

  String get serverHost {
    final saved = _prefs.getString(_keyServerHost);
    if (saved == null || saved.isEmpty) {
      return defaultServerHost;
    }
    // Se abriu via Web usando o IP da rede local e ainda tinha 127.0.0.1 salvo,
    // ajusta automaticamente para o host da página.
    if (kIsWeb &&
        saved.startsWith('127.0.0.1') &&
        Uri.base.host.isNotEmpty &&
        Uri.base.host != '127.0.0.1' &&
        Uri.base.host != 'localhost') {
      return defaultServerHost;
    }
    return saved;
  }

  Future<void> setServerHost(String host) async {
    var cleaned = host
        .trim()
        .replaceFirst(RegExp(r'^https?://'), '')
        .replaceFirst(RegExp(r'^wss?://'), '')
        .replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) {
      cleaned = defaultServerHost;
    } else if (!cleaned.contains(':')) {
      cleaned = '$cleaned:8080';
    }
    await _prefs.setString(_keyServerHost, cleaned);
  }

  String? get lastNick => _prefs.getString(_keyLastNick);

  PlayerColor? get lastColor {
    final raw = _prefs.getString(_keyLastColor);
    return raw != null ? PlayerColor.fromKey(raw) : null;
  }

  Future<void> saveProfileDraft(String nick, PlayerColor color) async {
    await _prefs.setString(_keyLastNick, nick);
    await _prefs.setString(_keyLastColor, color.name);
  }

  /// Apaga o rascunho de nick e cor (ao sair: a próxima conta não pode ver o
  /// nick nem a cor da anterior).
  Future<void> clearProfileDraft() async {
    await _prefs.remove(_keyLastNick);
    await _prefs.remove(_keyLastColor);
  }

  /// Modo de tema escolhido no aparelho; ausente ou inválido vale `system`.
  ThemeMode get themeMode {
    final raw = _prefs.getString(_keyThemeMode);
    return ThemeMode.values.firstWhere(
      (m) => m.name == raw,
      orElse: () => ThemeMode.system,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) =>
      _prefs.setString(_keyThemeMode, mode.name);

  /// Música de fundo ligada; ausente vale true.
  bool get musicOn => _prefs.getBool(_keyMusicOn) ?? true;

  Future<void> setMusicOn(bool value) => _prefs.setBool(_keyMusicOn, value);

  /// A pessoa fechou a dica de instalação na tela inicial.
  bool get installHintDismissed =>
      _prefs.getBool(_keyInstallHintDismissed) ?? false;

  Future<void> setInstallHintDismissed(bool value) =>
      _prefs.setBool(_keyInstallHintDismissed, value);

  /// Efeitos sonoros ligados; ausente vale true.
  bool get sfxOn => _prefs.getBool(_keySfxOn) ?? true;

  Future<void> setSfxOn(bool value) => _prefs.setBool(_keySfxOn, value);
}
