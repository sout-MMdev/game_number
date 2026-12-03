import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/game_models.dart';
import '../network/api_client.dart';
import '../network/ws_client.dart';
import '../storage/local_storage.dart';

/// Controlador central do app: gerencia perfil, conexão local, lobby e partida.
class GameController extends ChangeNotifier {
  /// Mensagem exibida quando um comando não pôde ser enviado ao servidor.
  static const offlineMessage =
      'Sem conexão com o servidor. Tentando reconectar…';

  /// Mensagem exibida quando o servidor tirou o jogador da sala (ficou fora
  /// além da tolerância).
  static const lobbyLostMessage =
      'Você saiu da sala porque ficou desconectado por muito tempo.';

  /// Mensagem exibida quando o servidor não conhece mais a partida atual.
  static const matchNotFoundMessage =
      'Esta partida não existe mais no servidor (ele pode ter sido reiniciado).';

  /// Mensagem exibida quando o servidor trocou esta conexão por outra do
  /// mesmo jogador (jogo aberto em outra aba ou aparelho).
  static const replacedMessage =
      'Você abriu o jogo em outra aba ou aparelho. Esta tela foi desconectada.';

  final LocalStorage _storage;
  final ApiClient _apiClient;
  final WsClient _wsClient;

  StreamSubscription<WsEvent>? _wsSub;

  late String _playerId;
  PlayerProfile? _profile;
  LobbyRoom? _currentLobby;
  MatchState? _currentMatch;
  InvitePayload? _pendingInvite;
  GuessRecord? _lastGuessRecord;

  bool _isConnected = false;
  bool _connectionReplaced = false;

  /// O jogador saiu da sala sem conexão: o pedido vai ao reconectar.
  bool _pendingLeaveLobby = false;
  bool _isLoading = false;
  String? _errorMessage;
  String? _infoMessage;
  int? _lastXpGained;
  int? _previousLevelBeforeMatch;

  GameController({
    required LocalStorage storage,
    required ApiClient apiClient,
    required WsClient wsClient,
  }) : _storage = storage,
       _apiClient = apiClient,
       _wsClient = wsClient;

  String get playerId => _playerId;
  String get serverHost => _storage.serverHost;
  String? get savedNick => _storage.lastNick;
  PlayerColor? get savedColor => _storage.lastColor;
  PlayerProfile? get profile => _profile;
  LobbyRoom? get currentLobby => _currentLobby;
  MatchState? get currentMatch => _currentMatch;
  InvitePayload? get pendingInvite => _pendingInvite;
  GuessRecord? get lastGuessRecord => _lastGuessRecord;
  bool get isConnected => _isConnected;

  /// Se a faixa "Reconectando…" deve aparecer.
  bool get showReconnecting => !_isConnected && !_connectionReplaced;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get infoMessage => _infoMessage;
  int? get lastXpGained => _lastXpGained;
  bool get didLevelUpLastMatch =>
      _previousLevelBeforeMatch != null &&
      _profile != null &&
      _profile!.levelProgress.level > _previousLevelBeforeMatch!;

  Future<void> initialize() async {
    _playerId = await _storage.getOrCreatePlayerId();
    _apiClient.updateHost(_storage.serverHost);

    _wsSub = _wsClient.events.listen(_handleWsEvent);
    await _tryRestoreProfile();
  }

  Future<void> _tryRestoreProfile() async {
    try {
      final existing = await _apiClient.getPlayer(_playerId);
      if (existing != null) {
        _profile = existing;
        await _storage.saveProfileDraft(existing.nick, existing.color);
        await _ensureWsConnected();
      }
    } catch (_) {
      // Servidor local pode ainda não estar configurado; o usuário pode configurar na tela inicial.
    }
    notifyListeners();
  }

  Future<void> updateServerHost(String host) async {
    await _storage.setServerHost(host);
    _apiClient.updateHost(_storage.serverHost);
    await _wsClient.disconnect();
    _isConnected = false;
    await _tryRestoreProfile();
    notifyListeners();
  }

  Future<bool> checkServerHealth() => _apiClient.checkHealth();

  Future<bool> syncProfile({
    required String nick,
    required PlayerColor color,
  }) async {
    _setLoading(true);
    _clearMessages();
    try {
      final synced = await _apiClient.syncPlayer(
        id: _playerId,
        nick: nick,
        color: color,
      );
      if (synced.id != _playerId) {
        // Aparelho novo com um nick que já existia: o servidor devolveu o perfil
        // antigo (com o placar); este aparelho passa a usá-lo daqui em diante.
        _playerId = synced.id;
        await _storage.savePlayerId(synced.id);
      }
      _profile = synced;
      await _storage.saveProfileDraft(synced.nick, synced.color);
      await _ensureWsConnected();
      _setLoading(false);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  Future<void> refreshProfile() async {
    try {
      final fetched = await _apiClient.getPlayer(_playerId);
      if (fetched != null) {
        _profile = fetched;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<List<PlayerProfile>> searchOnlinePlayers(String query) async {
    try {
      return await _apiClient.searchOnline(
        query: query,
        excludePlayerId: _playerId,
      );
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return [];
    }
  }

  Future<bool> startSinglePlayer({
    required SecretMode secretMode,
    required NumberRange range,
    bool cardsEnabled = true,
  }) async {
    _setLoading(true);
    _clearMessages();
    try {
      await _ensureWsConnected();
      _previousLevelBeforeMatch = _profile?.levelProgress.level;
      _lastXpGained = null;
      _lastGuessRecord = null;

      final match = await _apiClient.createSinglePlayerMatch(
        playerId: _playerId,
        secretMode: secretMode,
        range: range,
        cardsEnabled: cardsEnabled,
      );
      _currentMatch = match;
      _currentLobby = null;
      _setLoading(false);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  Future<void> createMultiplayerLobby({
    required SecretMode secretMode,
    required NumberRange range,
    bool cardsEnabled = true,
  }) async {
    _clearMessages();
    await _ensureWsConnected();
    _previousLevelBeforeMatch = _profile?.levelProgress.level;
    _lastXpGained = null;
    _lastGuessRecord = null;
    _reportIfNotSent(
      _wsClient.createLobby(
        secretMode: secretMode,
        range: range,
        cardsEnabled: cardsEnabled,
      ),
    );
  }

  void updateLobbyConfig({
    SecretMode? secretMode,
    NumberRange? range,
    bool? cardsEnabled,
  }) {
    final lobby = _currentLobby;
    if (lobby == null) return;
    _reportIfNotSent(
      _wsClient.updateLobbyConfig(
        matchId: lobby.matchId,
        secretMode: secretMode,
        range: range,
        cardsEnabled: cardsEnabled,
      ),
    );
  }

  void leaveLobby() {
    final sent = _wsClient.leaveLobby();
    _currentLobby = null;
    _pendingLeaveLobby = !sent;
    _reportIfNotSent(sent);
    notifyListeners();
  }

  void invitePlayerByNick(String nick) {
    final lobby = _currentLobby;
    if (lobby == null) return;
    _clearMessages();
    _reportIfNotSent(
      _wsClient.sendInvite(matchId: lobby.matchId, targetNick: nick),
    );
  }

  void respondToPendingInvite({
    required bool accepted,
    PlayerColor? chosenColor,
  }) {
    final invite = _pendingInvite;
    if (invite == null) return;
    _previousLevelBeforeMatch = _profile?.levelProgress.level;
    _lastXpGained = null;
    _lastGuessRecord = null;
    final sent = _wsClient.respondInvite(
      inviteId: invite.inviteId,
      accepted: accepted,
      chosenColor: chosenColor,
    );
    _pendingInvite = null;
    _reportIfNotSent(sent);
    notifyListeners();
  }

  void startMultiplayerMatch() {
    final lobby = _currentLobby;
    if (lobby == null) return;
    _clearMessages();
    _reportIfNotSent(_wsClient.startMatch(lobby.matchId));
  }

  void submitSecretNumber(int secretNumber) {
    final match = _currentMatch;
    if (match == null) return;
    _clearMessages();
    _reportIfNotSent(
      _wsClient.submitSecret(
        matchId: match.matchId,
        secretNumber: secretNumber,
      ),
    );
  }

  void submitGuess({required String targetPlayerId, int? guessValue}) {
    final match = _currentMatch;
    if (match == null) return;
    _clearMessages();
    _reportIfNotSent(
      _wsClient.makeGuess(
        matchId: match.matchId,
        targetPlayerId: targetPlayerId,
        guessValue: guessValue,
      ),
    );
  }

  void useCard(CardType card, {String? targetPlayerId, int? newSecret}) {
    final match = _currentMatch;
    if (match == null) return;
    _clearMessages();
    _reportIfNotSent(
      _wsClient.useCard(
        matchId: match.matchId,
        card: card,
        targetPlayerId: targetPlayerId,
        newSecret: newSecret,
      ),
    );
  }

  void respondShield(bool use) {
    final match = _currentMatch;
    if (match == null) return;
    _reportIfNotSent(_wsClient.respondShield(matchId: match.matchId, use: use));
  }

  void respondFireball(bool use) {
    final match = _currentMatch;
    if (match == null) return;
    _reportIfNotSent(
      _wsClient.respondFireball(matchId: match.matchId, use: use),
    );
  }

  void chooseNewSecret(int secretNumber) {
    final match = _currentMatch;
    if (match == null) return;
    _reportIfNotSent(
      _wsClient.chooseNewSecret(
        matchId: match.matchId,
        secretNumber: secretNumber,
      ),
    );
  }

  void exitFinishedMatch() {
    // Não limpa a sala: pode ser uma sala nova (convite aceito no resultado).
    _currentMatch = null;
    _lastGuessRecord = null;
    _lastXpGained = null;
    _previousLevelBeforeMatch = null;
    notifyListeners();
  }

  void consumeMessages() {
    _errorMessage = null;
    _infoMessage = null;
  }

  Future<void> _ensureWsConnected() async {
    if (_wsClient.isConnected) return;
    await _wsClient.connect(host: _storage.serverHost, playerId: _playerId);
  }

  void _handleWsEvent(WsEvent wsEvent) {
    switch (wsEvent.event) {
      case 'connected':
        _isConnected = true;
        _connectionReplaced = false;
        var leftLobby = false;
        if (_pendingLeaveLobby) {
          leftLobby = _wsClient.leaveLobby();
          _pendingLeaveLobby = !leftLobby;
        }
        // Acabou de sair da sala de propósito: nada a recuperar.
        if (!leftLobby) _resyncIfNeeded();
      case 'disconnected':
        _isConnected = false;
      case 'replaced':
        _isConnected = false;
        _connectionReplaced = true;
        _errorMessage = replacedMessage;
      case 'invite_received':
        _pendingInvite = InvitePayload.fromJson(wsEvent.payload);
      case 'invite_sent':
        final targetNick = wsEvent.payload['targetNick'] as String? ?? '';
        _infoMessage = 'Convite enviado para $targetNick!';
      case 'invite_declined':
        final nick = wsEvent.payload['nick'] as String? ?? 'Jogador';
        _infoMessage = '$nick recusou o convite.';
      case 'lobby_updated':
        _currentLobby = LobbyRoom.fromJson(wsEvent.payload);
        // Entrou numa sala nova: a partida anterior (já terminada) não serve
        // mais e reabriria o resultado antigo.
        if (_currentMatch?.status == MatchStatus.finished) {
          _currentMatch = null;
          _lastGuessRecord = null;
        }
      case 'left_lobby':
        // Saída pedida pelo jogador já limpa a sala localmente; se ela ainda
        // existe aqui, foi o servidor que o removeu.
        if (_currentLobby != null) _infoMessage = lobbyLostMessage;
        _currentLobby = null;
      case 'match_state':
        _currentLobby = null;
        _currentMatch = MatchState.fromJson(wsEvent.payload);
      case 'guess_result':
        final rec = wsEvent.payload['record'] as Map<String, dynamic>?;
        if (rec != null) {
          _lastGuessRecord = GuessRecord.fromJson(rec);
        }
      case 'match_not_found':
        final matchId = wsEvent.payload['matchId'] as String?;
        if (matchId != null && matchId == _currentMatch?.matchId) {
          _currentMatch = null;
          _lastGuessRecord = null;
          _errorMessage = matchNotFoundMessage;
        }
      case 'match_finished':
        _lastXpGained = (wsEvent.payload['xpGained'] as num?)?.toInt();
        final profileJson = wsEvent.payload['profile'] as Map<String, dynamic>?;
        if (profileJson != null) {
          _profile = PlayerProfile.fromJson(profileJson);
        }
        final matchJson = wsEvent.payload['match'] as Map<String, dynamic>?;
        if (matchJson != null) {
          _currentMatch = MatchState.fromJson(matchJson);
        }
      case 'error_event':
        _errorMessage =
            wsEvent.payload['message'] as String? ?? 'Erro inesperado.';
    }
    notifyListeners();
  }

  /// Após (re)conectar com sala ou partida em andamento, pede ao servidor o
  /// estado atual: eventos podem ter sido perdidos enquanto estava offline.
  void _resyncIfNeeded() {
    final match = _currentMatch;
    final inMatch = match != null && match.status != MatchStatus.finished;
    final lobby = _currentLobby;
    // Sem nada em memória (ex.: página recarregada) o resync vai sem matchId e
    // o servidor devolve a partida ativa do jogador, se houver.
    // Na sala, envia o id dela: se o host iniciou a partida enquanto estávamos
    // fora, a partida tem esse mesmo id e o servidor a devolve.
    _wsClient.resync(
      matchId: inMatch ? match.matchId : lobby?.matchId,
      inLobby: lobby != null,
    );
  }

  void _reportIfNotSent(bool sent) {
    if (sent) return;
    _errorMessage = offlineMessage;
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _clearMessages() {
    _errorMessage = null;
    _infoMessage = null;
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _wsClient.dispose();
    super.dispose();
  }
}
