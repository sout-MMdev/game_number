import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Servidor WebSocket local mínimo para exercitar a reconexão de verdade.
class FakeWsServer {
  final HttpServer _http;
  final int rejectFirst;
  final List<WebSocket> sockets = [];
  final List<Map<String, dynamic>> received = [];

  /// Endereço de cada conexão aceita (ex.: para conferir que não há token na URL).
  final List<Uri> connectionUris = [];

  /// Token de cada mensagem `auth` recebida (a 1ª mensagem de cada conexão).
  final List<String> authTokens = [];
  int requests = 0;

  /// Chamado a cada conexão aceita (índice 0 = primeira).
  void Function(WebSocket socket, int index)? onConnection;

  FakeWsServer._(this._http, this.rejectFirst) {
    _http.listen((request) async {
      requests++;
      if (requests <= rejectFirst) {
        request.response.statusCode = HttpStatus.serviceUnavailable;
        await request.response.close();
        return;
      }
      connectionUris.add(request.uri);
      final socket = await WebSocketTransformer.upgrade(request);
      final index = sockets.length;
      sockets.add(socket);
      // Como o servidor real: só responde `connected` depois do `auth`, que
      // não entra em `received`.
      socket.listen((raw) {
        final msg = jsonDecode(raw as String) as Map<String, dynamic>;
        if (msg['action'] == 'auth') {
          final payload = msg['payload'] as Map<String, dynamic>;
          authTokens.add(payload['token'] as String);
          socket.add(jsonEncode({'event': 'connected', 'payload': {}}));
          return;
        }
        received.add(msg);
      }, onError: (_) {});
      onConnection?.call(socket, index);
    });
  }

  static Future<FakeWsServer> start({int rejectFirst = 0}) async {
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return FakeWsServer._(http, rejectFirst);
  }

  String get host => '127.0.0.1:${_http.port}';

  Future<void> close() async {
    for (final s in sockets) {
      await s.close();
    }
    await _http.close(force: true);
  }
}

Future<void> waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Condição não atendida em ${timeout.inMilliseconds} ms.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}
