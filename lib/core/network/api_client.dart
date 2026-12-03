import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../models/game_models.dart';

class ApiException implements Exception {
  final String message;
  const ApiException(this.message);

  @override
  String toString() => message;
}

class ApiClient {
  String _host;
  final http.Client _http;

  ApiClient({required String host, http.Client? httpClient})
      : _host = host,
        _http = httpClient ?? http.Client();

  void updateHost(String host) => _host = host;

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.http(_host, path, query);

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

  Future<PlayerProfile> syncPlayer({
    required String id,
    required String nick,
    required PlayerColor color,
  }) async {
    try {
      final res = await _http
          .post(
            _uri('/players/sync'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({
              'id': id,
              'nick': nick,
              'color': color.name,
            }),
          )
          .timeout(const Duration(seconds: 5));

      final data = _decode(res);
      return PlayerProfile.fromJson(data);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(
        'Não foi possível conectar ao servidor em $_host. Verifique se o backend está rodando e se a porta 8080 está liberada no Wi-Fi.',
      );
    }
  }

  Future<PlayerProfile?> getPlayer(String id) async {
    final res = await _http
        .get(_uri('/players/$id'))
        .timeout(const Duration(seconds: 5));
    if (res.statusCode == 404) return null;
    return PlayerProfile.fromJson(_decode(res));
  }

  Future<List<PlayerProfile>> searchOnline({
    required String query,
    required String excludePlayerId,
  }) async {
    final res = await _http
        .get(_uri('/players/online/search', {
          'nick': query,
          'excludeId': excludePlayerId,
        }))
        .timeout(const Duration(seconds: 5));
    final data = _decode(res);
    final list = data['players'] as List<dynamic>? ?? [];
    return list
        .map((e) => PlayerProfile.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<MatchState> createSinglePlayerMatch({
    required String playerId,
    required SecretMode secretMode,
    required NumberRange range,
    bool cardsEnabled = true,
  }) async {
    final res = await _http
        .post(
          _uri('/matches/single'),
          headers: {'content-type': 'application/json'},
          body: jsonEncode({
            'playerId': playerId,
            'secretMode': secretMode.name,
            'maxRange': range.maxValue,
            'cardsEnabled': cardsEnabled,
          }),
        )
        .timeout(const Duration(seconds: 5));
    return MatchState.fromJson(_decode(res));
  }

  Map<String, dynamic> _decode(http.Response res) {
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      throw ApiException(
        map['error'] as String? ?? 'Erro de comunicação (${res.statusCode}).',
      );
    }
    return map;
  }
}
