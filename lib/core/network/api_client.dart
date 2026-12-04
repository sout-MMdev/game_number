import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../models/game_models.dart';
import 'server_address.dart';

class ApiException implements Exception {
  final String message;
  const ApiException(this.message);

  @override
  String toString() => message;
}

/// Resposta 401: sem login, ou token recusado pelo servidor.
class UnauthorizedException extends ApiException {
  const UnauthorizedException() : super('Faça login para continuar.');
}

class ApiClient {
  ServerAddress _address;
  final Future<String> Function() _tokenProvider;
  final http.Client _http;

  ApiClient({
    required String host,
    required Future<String> Function() idToken,
    http.Client? httpClient,
  }) : _address = ServerAddress.parse(host),
       _tokenProvider = idToken,
       _http = httpClient ?? http.Client();

  void updateHost(String host) => _address = ServerAddress.parse(host);

  Uri _uri(String path, [Map<String, String>? query]) =>
      _address.http(path, query);

  /// Cabeçalhos com o token de login (buscado a cada chamada: o Firebase o
  /// renova sozinho quando está perto de vencer).
  Future<Map<String, String>> _headers({bool json = false}) async => {
    'authorization': 'Bearer ${await _tokenProvider()}',
    if (json) 'content-type': 'application/json',
  };

  Future<bool> checkHealth() async {
    try {
      final res = await _http
          .get(_uri('/health'))
          .timeout(const Duration(seconds: 3));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Perfil da conta logada; `null` se ela ainda não criou o perfil.
  Future<PlayerProfile?> getMyProfile() async {
    final res = await _http
        .get(_uri('/me'), headers: await _headers())
        .timeout(const Duration(seconds: 5));
    if (res.statusCode == 404) return null;
    return PlayerProfile.fromJson(_decode(res));
  }

  Future<PlayerProfile> saveMyProfile({
    required String nick,
    required PlayerColor color,
  }) async {
    try {
      final res = await _http
          .post(
            _uri('/me'),
            headers: await _headers(json: true),
            body: jsonEncode({'nick': nick, 'color': color.name}),
          )
          .timeout(const Duration(seconds: 5));

      final data = _decode(res);
      return PlayerProfile.fromJson(data);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(
        _address.secure
            ? 'Não foi possível conectar ao servidor. Tente de novo.'
            : 'Não foi possível conectar ao servidor em ${_address.host}:${_address.port}. Verifique se o backend está rodando e se a porta 8080 está liberada no Wi-Fi.',
      );
    }
  }

  /// Texto com que o servidor confirma que não há perfil antigo a recuperar.
  static const noLegacyProfileMessage = 'Nenhum perfil antigo para recuperar.';

  /// Traz para a conta logada o perfil antigo (id guardado no aparelho);
  /// `null` só quando o servidor confirma que não há perfil antigo (404 com
  /// [noLegacyProfileMessage]). Qualquer outra resposta de erro lança.
  Future<PlayerProfile?> migrateLegacyProfile(String legacyId) async {
    final res = await _http
        .post(
          _uri('/me/migrate'),
          headers: await _headers(json: true),
          body: jsonEncode({'legacyId': legacyId}),
        )
        .timeout(const Duration(seconds: 5));
    if (res.statusCode == 404 && _errorText(res) == noLegacyProfileMessage) {
      return null;
    }
    return PlayerProfile.fromJson(_decode(res));
  }

  /// Campo `error` do corpo JSON, ou null se o corpo não for isso.
  static String? _errorText(http.Response res) {
    try {
      final map = jsonDecode(res.body);
      return map is Map<String, dynamic> ? map['error'] as String? : null;
    } catch (_) {
      return null;
    }
  }

  Future<PlayerProfile?> getPlayer(String id) async {
    final res = await _http
        .get(_uri('/players/$id'), headers: await _headers())
        .timeout(const Duration(seconds: 5));
    if (res.statusCode == 404) return null;
    return PlayerProfile.fromJson(_decode(res));
  }

  /// Jogadores online pelo nick (o servidor já exclui quem está logado).
  Future<List<PlayerProfile>> searchOnline({required String query}) async {
    final res = await _http
        .get(
          _uri('/players/online/search', {'nick': query}),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 5));
    final data = _decode(res);
    final list = data['players'] as List<dynamic>? ?? [];
    return list
        .map((e) => PlayerProfile.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<MatchState> createSinglePlayerMatch({
    required SecretMode secretMode,
    required NumberRange range,
    bool cardsEnabled = true,
  }) async {
    final res = await _http
        .post(
          _uri('/matches/single'),
          headers: await _headers(json: true),
          body: jsonEncode({
            'secretMode': secretMode.name,
            'maxRange': range.maxValue,
            'cardsEnabled': cardsEnabled,
          }),
        )
        .timeout(const Duration(seconds: 5));
    return MatchState.fromJson(_decode(res));
  }

  Map<String, dynamic> _decode(http.Response res) {
    if (res.statusCode == 401) throw const UnauthorizedException();
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      throw ApiException(
        map['error'] as String? ?? 'Erro de comunicação (${res.statusCode}).',
      );
    }
    return map;
  }
}
