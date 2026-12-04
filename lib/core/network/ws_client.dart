import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../../models/game_models.dart';

class WsEvent {
  final String event;
  final Map<String, dynamic> payload;

  const WsEvent(this.event, this.payload);
}

/// Cliente WebSocket reativo para convites, lobby e partidas em tempo real.
///
/// Após uma queda não intencional, reconecta sozinho com espera crescente
/// (ver [defaultReconnectDelay]) até a conexão voltar ou [disconnect] ser
/// chamado.
class WsClient {
  WsClient({
    required Future<String> Function() idToken,
    WebSocketChannel Function(Uri uri)? connector,
    Duration Function(int attempt)? reconnectDelay,
  }) : _tokenProvider = idToken,
       _connector = connector ?? WebSocketChannel.connect,
       _reconnectDelay = reconnectDelay ?? defaultReconnectDelay;

  /// Código com que o servidor fecha uma conexão substituída por outra do
  /// mesmo jogador (mesmo valor de `WsHandler.replacedCloseCode` no backend).
  static const int replacedCloseCode = 4000;

  /// Código com que o servidor recusa a conexão por falta de login ou token
  /// inválido (mesmo valor do backend).
  static const int unauthorizedCloseCode = 4001;

  /// Código com que o servidor fecha quando não conseguiu conferir o token
  /// agora (ex.: sem rede para buscar as chaves do Google). Não é falta de
  /// login: conta como queda comum e o cliente reconecta, como no 1011.
  static const int unavailableCloseCode = 4002;

  /// Espera antes da tentativa [attempt] (1, 2, 3...): 1 s, 2 s, 4 s, 8 s e
  /// depois 10 s para sempre.
  static Duration defaultReconnectDelay(int attempt) {
    if (attempt >= 5) return const Duration(seconds: 10);
    if (attempt <= 1) return const Duration(seconds: 1);
    return Duration(seconds: 1 << (attempt - 1));
  }

  final Future<String> Function() _tokenProvider;
  final WebSocketChannel Function(Uri uri) _connector;
  final Duration Function(int attempt) _reconnectDelay;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  final _eventsController = StreamController<WsEvent>.broadcast();

  Uri? _uri;
  String? _host;
  bool _isConnected = false;
  bool _shouldReconnect = false;
  int _attempt = 0;
  int _openGeneration = 0;

  /// Há uma abertura buscando o token (ainda sem canal).
  bool _opening = false;

  /// A abertura em andamento, para quem chama `connect()` durante ela.
  Future<void>? _pendingOpen;

  Stream<WsEvent> get events => _eventsController.stream;
  bool get isConnected => _isConnected;

  Future<void> connect({required String host}) async {
    if (_host == host) {
      if (_opening) {
        await _pendingOpen;
        return;
      }
      if (_isConnected) return;
    }
    await disconnect();
    _host = host;
    _uri = Uri(
      scheme: 'ws',
      host: host.contains(':') ? host.split(':').first : host,
      port: host.contains(':')
          ? int.tryParse(host.split(':').last) ?? 8080
          : 8080,
      path: '/ws',
    );
    _shouldReconnect = true;
    _attempt = 0;
    await _open();
  }

  /// Cada abertura busca um token novo e o manda como primeira mensagem
  /// (o token nunca vai na URL).
  Future<void> _open() {
    final future = _openNow();
    _pendingOpen = future;
    future.then((_) {}, onError: (Object _) {}).whenComplete(() {
      if (identical(_pendingOpen, future)) _pendingOpen = null;
    });
    return future;
  }

  Future<void> _openNow() async {
    final uri = _uri;
    if (uri == null || !_shouldReconnect) return;

    final generation = ++_openGeneration;
    final String token;
    _opening = true;
    try {
      token = await _tokenProvider();
    } catch (_) {
      if (generation == _openGeneration) _opening = false;
      if (generation != _openGeneration || !_shouldReconnect) return;
      _eventsController.add(const WsEvent('disconnected', {}));
      _scheduleReconnect();
      return;
    }
    if (generation == _openGeneration) _opening = false;
    // disconnect() (ou outro connect) aconteceu enquanto o token era buscado.
    if (generation != _openGeneration || !_shouldReconnect) return;

    final channel = _connector(uri);
    _channel = channel;
    channel.sink.add(
      jsonEncode({
        'action': 'auth',
        'payload': {'token': token},
      }),
    );
    // Mensagens enviadas antes do handshake terminar ficam em buffer no canal.
    _isConnected = true;
    // Falhas de handshake também chegam pelo stream (erro + done); aqui só
    // evitamos que o erro do `ready` vire exceção não tratada.
    channel.ready.then((_) {}, onError: (Object _) {});

    _subscription = channel.stream.listen(
      (raw) {
        final decoded = jsonDecode(raw as String) as Map<String, dynamic>;
        final event = decoded['event'] as String? ?? '';
        final payload =
            (decoded['payload'] as Map<String, dynamic>?) ?? const {};
        if (event == 'connected') _attempt = 0;
        _eventsController.add(WsEvent(event, payload));
      },
      onDone: () => _handleDrop(channel),
      onError: (_) => _handleDrop(channel),
      cancelOnError: true,
    );
  }

  void _handleDrop(WebSocketChannel channel) {
    if (!identical(channel, _channel)) return;
    _isConnected = false;
    _channel = null;
    _subscription = null;

    // O servidor substituiu esta conexão por outra do mesmo jogador (ex.: o
    // jogo foi aberto em outra aba). Reconectar derrubaria a outra, em loop.
    if (channel.closeCode == replacedCloseCode) {
      _shouldReconnect = false;
      _reconnectTimer?.cancel();
      _eventsController.add(const WsEvent('replaced', {}));
      return;
    }

    // Sem login (ou token recusado): reconectar só repetiria o erro.
    if (channel.closeCode == unauthorizedCloseCode) {
      _shouldReconnect = false;
      _reconnectTimer?.cancel();
      _eventsController.add(const WsEvent('unauthorized', {}));
      return;
    }

    _eventsController.add(const WsEvent('disconnected', {}));
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_shouldReconnect) return;
    _reconnectTimer?.cancel();
    _attempt++;
    _reconnectTimer = Timer(
      _reconnectDelay(_attempt),
      () => unawaited(_open()),
    );
  }

  Future<void> disconnect() async {
    _shouldReconnect = false;
    _openGeneration++;
    _opening = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _isConnected = false;
    final subscription = _subscription;
    final channel = _channel;
    _subscription = null;
    _channel = null;
    await subscription?.cancel();
    // Não aguarda: com handshake pendente (host que não responde) o close()
    // só completaria quando a conexão se resolvesse — ou nunca.
    if (channel != null) {
      unawaited(channel.sink.close().catchError((Object _) {}));
    }
  }

  bool createLobby({
    required SecretMode secretMode,
    required NumberRange range,
    bool cardsEnabled = true,
  }) {
    return _send('create_lobby', {
      'secretMode': secretMode.name,
      'maxRange': range.maxValue,
      'cardsEnabled': cardsEnabled,
    });
  }

  bool updateLobbyConfig({
    required String matchId,
    SecretMode? secretMode,
    NumberRange? range,
    bool? cardsEnabled,
  }) {
    return _send('update_lobby_config', {
      'matchId': matchId,
      if (secretMode != null) 'secretMode': secretMode.name,
      if (range != null) 'maxRange': range.maxValue,
      'cardsEnabled': ?cardsEnabled,
    });
  }

  bool leaveLobby() => _send('leave_lobby', {});

  bool sendInvite({required String matchId, required String targetNick}) {
    return _send('send_invite', {'matchId': matchId, 'targetNick': targetNick});
  }

  bool respondInvite({
    required String inviteId,
    required bool accepted,
    PlayerColor? chosenColor,
  }) {
    return _send('respond_invite', {
      'inviteId': inviteId,
      'accepted': accepted,
      if (chosenColor != null) 'chosenColor': chosenColor.name,
    });
  }

  bool startMatch(String matchId) {
    return _send('start_match', {'matchId': matchId});
  }

  bool submitSecret({required String matchId, required int secretNumber}) {
    return _send('submit_secret', {
      'matchId': matchId,
      'secretNumber': secretNumber,
    });
  }

  bool makeGuess({
    required String matchId,
    required String targetPlayerId,
    int? guessValue,
  }) {
    return _send('make_guess', {
      'matchId': matchId,
      'targetPlayerId': targetPlayerId,
      'guessValue': ?guessValue,
    });
  }

  bool useCard({
    required String matchId,
    required CardType card,
    String? targetPlayerId,
    int? newSecret,
  }) {
    return _send('use_card', {
      'matchId': matchId,
      'card': card.name,
      'targetPlayerId': ?targetPlayerId,
      'newSecret': ?newSecret,
    });
  }

  bool respondShield({required String matchId, required bool use}) {
    return _send('respond_shield', {'matchId': matchId, 'use': use});
  }

  bool respondFireball({required String matchId, required bool use}) {
    return _send('respond_fireball', {'matchId': matchId, 'use': use});
  }

  bool chooseNewSecret({required String matchId, required int secretNumber}) {
    return _send('choose_new_secret', {
      'matchId': matchId,
      'secretNumber': secretNumber,
    });
  }

  bool resync({String? matchId, required bool inLobby}) {
    return _send('resync', {'matchId': ?matchId, 'inLobby': inLobby});
  }

  bool _send(String action, Map<String, dynamic> payload) {
    final channel = _channel;
    if (channel == null || !_isConnected) return false;
    channel.sink.add(jsonEncode({'action': action, 'payload': payload}));
    return true;
  }

  void dispose() {
    disconnect();
    _eventsController.close();
  }
}
