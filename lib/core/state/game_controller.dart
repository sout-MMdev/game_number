import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;

import '../../models/game_models.dart';
import '../auth/auth_service.dart';
import '../config/app_config.dart';
import '../network/api_client.dart';
import '../network/ws_client.dart';
import '../storage/local_storage.dart';

/// Situação da sessão (o navegador raiz decide a tela por ela).
enum SessionState {
  /// Sem login.
  signedOut,

  /// Com login, mas o servidor ainda não confirmou se há perfil (rede caiu,
  /// prazo esgotado, erro 5xx...). **Não** é "sem perfil": a tela de nick não
  /// pode abrir, senão quem tem perfil antigo cria outro e fica sem ele.
  notLoaded,

  /// O servidor confirmou que a conta não tem perfil: `/me` respondeu 404 e
  /// não há id antigo no aparelho ou o `/me/migrate` respondeu 404 "Nenhum
  /// perfil antigo para recuperar.".
  noProfile,

  /// Perfil carregado.
  ready,
}

/// Situação do servidor publicado (o Render grátis dorme e leva cerca de 1 min
/// para acordar).
enum ServerWakeStatus {
  /// Ainda não verificado (ou não publicado, ou sem sessão desde a saída).
  idle,

  /// Verificando; ainda dentro do prazo curto de resposta.
  checking,

  /// Sem resposta no prazo curto: o servidor está acordando.
  waking,

  /// O servidor respondeu.
  awake,

  /// Nenhuma resposta até o prazo de desistência.
  failed,
}

/// Prazos de acordar o servidor (injetáveis para os testes).
class ServerWakeTimings {
  /// Prazo da primeira resposta antes de mostrar "Acordando o servidor…".
  final Duration quick;

  /// Intervalo entre as tentativas enquanto acorda.
  final Duration retryEvery;

  /// Depois deste tempo sem resposta, desiste ("O servidor não respondeu.").
  final Duration giveUpAfter;

  /// Intervalo do sinal de vida (impede o servidor de dormir durante o uso).
  final Duration heartbeat;

  const ServerWakeTimings({
    this.quick = const Duration(seconds: 2),
    this.retryEvery = const Duration(seconds: 3),
    this.giveUpAfter = const Duration(seconds: 90),
    this.heartbeat = const Duration(minutes: 2),
  });
}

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

  /// Mensagem exibida quando o servidor recusa o login da conexão.
  static const sessionExpiredMessage = 'Sua sessão expirou. Entre de novo.';

  /// Mensagem fixa após "Esqueci minha senha" (não revela se a conta existe).
  static const resetSentMessage =
      'Se existir uma conta com esse e-mail, enviamos um link para redefinir a senha.';

  static const emptyFieldsMessage = 'Preencha o e-mail e a senha.';
  static const passwordMismatchMessage = 'As senhas não conferem.';

  final LocalStorage _storage;
  final ApiClient _apiClient;
  final WsClient _wsClient;
  final AuthService _auth;
  final AppConfig _config;
  final ServerWakeTimings _timings;
  final Duration _bannerDelay;

  bool _disposed = false;

  ServerWakeStatus _wakeStatus = ServerWakeStatus.idle;
  Future<bool>? _wakeFuture;
  Completer<bool>? _wakeCompleter;
  Timer? _wakeQuickTimer;
  Timer? _wakeRetryTimer;
  Timer? _wakeGiveUpTimer;
  int _wakeRun = 0;

  Timer? _heartbeatTimer;

  /// A conexão já ficou caída por [_bannerDelay] seguidos.
  bool _reconnectBannerOn = false;
  Timer? _reconnectBannerTimer;

  StreamSubscription<WsEvent>? _wsSub;

  PlayerProfile? _profile;
  LobbyRoom? _currentLobby;
  MatchState? _currentMatch;
  InvitePayload? _pendingInvite;
  GuessRecord? _lastGuessRecord;

  /// Muda a cada troca de conta (entrar/sair). Chamadas assíncronas da conta
  /// anterior que terminam depois descartam o resultado.
  int _sessionGeneration = 0;

  /// O servidor respondeu sobre o perfil desta sessão (com perfil ou sem).
  bool _sessionLoaded = false;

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
    required AuthService auth,
    AppConfig config = const AppConfig(),
    ServerWakeTimings wakeTimings = const ServerWakeTimings(),
    Duration reconnectBannerDelay = const Duration(seconds: 5),
  }) : _config = config,
       _timings = wakeTimings,
       _bannerDelay = reconnectBannerDelay,
       _storage = storage,
       _apiClient = apiClient,
       _wsClient = wsClient,
       _auth = auth,
       _themeMode = ValueNotifier(storage.themeMode);

  /// Tema escolhido (Sistema/Claro/Escuro); o app escuta o notifier para
  /// trocar o tema sem recriar o `MaterialApp`.
  final ValueNotifier<ThemeMode> _themeMode;

  ThemeMode get themeMode => _themeMode.value;
  ValueListenable<ThemeMode> get themeModeListenable => _themeMode;

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode.value) return;
    _themeMode.value = mode;
    notifyListeners();
    await _storage.setThemeMode(mode);
  }

  bool get installHintDismissed => _storage.installHintDismissed;

  Future<void> dismissInstallHint() => _storage.setInstallHintDismissed(true);

  bool get isSignedIn => _auth.currentUser != null;

  SessionState get sessionState {
    if (!isSignedIn) return SessionState.signedOut;
    if (!_sessionLoaded) return SessionState.notLoaded;
    return _profile != null ? SessionState.ready : SessionState.noProfile;
  }

  /// Uid da conta logada; `''` sem login.
  String get playerId => _auth.currentUser?.uid ?? '';

  /// Endereço em uso: o fixo da publicação, ou o salvo no aparelho (local).
  String get serverHost => _config.serverUrl ?? _storage.serverHost;

  /// App publicado (endereço fixo, https/wss): sem escolha de servidor.
  bool get isPublished => _config.isPublished;
  String? get savedNick => _storage.lastNick;
  PlayerColor? get savedColor => _storage.lastColor;
  PlayerProfile? get profile => _profile;
  LobbyRoom? get currentLobby => _currentLobby;
  MatchState? get currentMatch => _currentMatch;
  InvitePayload? get pendingInvite => _pendingInvite;
  GuessRecord? get lastGuessRecord => _lastGuessRecord;
  bool get isConnected => _isConnected;

  /// Se a faixa "Reconectando…" deve aparecer: só depois de
  /// `reconnectBannerDelay` seguidos sem conexão (quedas curtas passam
  /// despercebidas). Ao reconectar, some na hora.
  bool get showReconnecting =>
      _reconnectBannerOn && !_isConnected && !_connectionReplaced;

  ServerWakeStatus get serverWakeStatus => _wakeStatus;

  /// A tela "Acordando o servidor…" deve cobrir o app.
  bool get showServerWake =>
      isPublished &&
      isSignedIn &&
      (_wakeStatus == ServerWakeStatus.waking ||
          _wakeStatus == ServerWakeStatus.failed);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get infoMessage => _infoMessage;
  int? get lastXpGained => _lastXpGained;
  bool get didLevelUpLastMatch =>
      _previousLevelBeforeMatch != null &&
      _profile != null &&
      _profile!.levelProgress.level > _previousLevelBeforeMatch!;

  Future<void> initialize() async {
    _apiClient.updateHost(serverHost);

    _wsSub = _wsClient.events.listen(_handleWsEvent);
    // Publicado: já começa a acordar o servidor, sem esperar o login.
    if (isPublished) unawaited(ensureServerAwake());
    await _auth.ready();
    _errorMessage = _auth.takeRedirectError() ?? _errorMessage;
    if (isSignedIn) {
      if (isPublished) {
        // Sem esperar: o servidor pode levar até 1 min para acordar e o main()
        // só desenha o app depois do initialize(). A tela inicial aparece já e
        // a de acordar a cobre depois do prazo curto. A _loadSession trata os
        // próprios erros e avisa quando termina; "ENTRAR NO JOGO" com a sessão
        // ainda não carregada chama reloadSession(), que reaproveita o mesmo
        // acordar.
        unawaited(_loadSession());
      } else {
        await _loadSession();
      }
    }
    notifyListeners();
  }

  /// Depois do login: carrega o perfil (migrando o perfil antigo do aparelho,
  /// se for o caso) e conecta o jogo.
  ///
  /// Devolve true só quando o servidor respondeu sobre o perfil: com perfil,
  /// ou confirmando que não há (ver [SessionState.noProfile]). Qualquer outra
  /// falha (rede, prazo, 5xx, 400...) deixa a sessão não carregada, com a
  /// mensagem em [errorMessage].
  Future<bool> _loadSession() async {
    final generation = _sessionGeneration;
    if (isPublished) {
      final awake = await ensureServerAwake();
      if (_disposed || generation != _sessionGeneration) return false;
      if (!awake) {
        // O motivo fica no estado `failed` (a tela de acordar explica).
        _sessionLoaded = false;
        notifyListeners();
        return false;
      }
    }
    try {
      var profile = await _apiClient.getMyProfile();
      if (generation != _sessionGeneration) return false;
      final legacyId = _storage.legacyPlayerId;
      if (profile == null && legacyId != null) {
        profile = await _apiClient.migrateLegacyProfile(legacyId);
        if (generation != _sessionGeneration) return false;
        if (profile != null) await _storage.clearLegacyPlayerId();
      }
      // Também sem perfil: não deixar o de outro servidor na tela.
      _profile = profile;
      _sessionLoaded = true;
      if (profile != null) {
        await _storage.saveProfileDraft(profile.nick, profile.color);
        if (generation != _sessionGeneration) return false;
        await _ensureWsConnected();
      }
    } on UnauthorizedException {
      if (generation != _sessionGeneration) return false;
      await _expireSession();
      return false;
    } on ApiException catch (e) {
      if (generation != _sessionGeneration) return false;
      _sessionLoaded = false;
      _errorMessage = e.message;
    } catch (_) {
      if (generation != _sessionGeneration) return false;
      _sessionLoaded = false;
      _errorMessage = _serverUnreachableMessage;
    }
    notifyListeners();
    return _sessionLoaded;
  }

  String get _serverUnreachableMessage => isPublished
      ? 'Não foi possível conectar ao servidor. Tente de novo.'
      : 'Não foi possível conectar ao servidor em $serverHost.';

  /// Tenta de novo carregar a sessão que não carregou (ex.: o servidor estava
  /// fora do ar ao abrir o app). Devolve true se carregou.
  Future<bool> reloadSession() async {
    if (!isSignedIn) return false;
    final generation = _sessionGeneration;
    _setLoading(true);
    _clearMessages();
    try {
      final loaded = await _loadSession();
      return loaded && generation == _sessionGeneration;
    } finally {
      // Só a chamada da sessão atual mexe no loading.
      if (generation == _sessionGeneration) _setLoading(false);
    }
  }

  Future<bool> signInWithEmail(String email, String password) {
    if (email.trim().isEmpty || password.isEmpty) {
      return _rejectInput(emptyFieldsMessage);
    }
    return _enter(() => _auth.signInWithEmail(email, password));
  }

  Future<bool> createAccount(
    String email,
    String password,
    String confirmPassword,
  ) {
    if (email.trim().isEmpty || password.isEmpty) {
      return _rejectInput(emptyFieldsMessage);
    }
    if (password != confirmPassword) {
      return _rejectInput(passwordMismatchMessage);
    }
    return _enter(() => _auth.createAccount(email, password));
  }

  Future<bool> signInWithGoogle() => _enter(_auth.signInWithGoogle);

  Future<void> sendPasswordReset(String email) async {
    _clearMessages();
    if (email.trim().isEmpty) {
      _errorMessage = emptyFieldsMessage;
      notifyListeners();
      return;
    }
    final generation = _sessionGeneration;
    _setLoading(true);
    try {
      await _auth.sendPasswordReset(email);
      if (generation != _sessionGeneration) return;
      _infoMessage = resetSentMessage;
    } on AuthFailure catch (failure) {
      if (generation != _sessionGeneration) return;
      _errorMessage = failure.message;
    } catch (_) {
      if (generation != _sessionGeneration) return;
      _errorMessage = authGenericMessage;
    } finally {
      // Só a chamada da sessão atual mexe no loading.
      if (generation == _sessionGeneration) _setLoading(false);
    }
  }

  /// Encerra a sessão e descarta tudo que era da conta anterior.
  Future<void> signOut() async {
    await _endSession();
    notifyListeners();
  }

  /// Limpa a sessão sem notificar (quem chama decide a notificação).
  Future<void> _endSession() async {
    _sessionGeneration++;
    _sessionLoaded = false;
    _isLoading = false;
    _cancelWake();
    // Desconectar é obrigatório: a próxima conta precisa de uma conexão nova,
    // autenticada com o token dela.
    await _wsClient.disconnect();
    _profile = null;
    _currentLobby = null;
    _currentMatch = null;
    _pendingInvite = null;
    _lastGuessRecord = null;
    _lastXpGained = null;
    _previousLevelBeforeMatch = null;
    _pendingLeaveLobby = false;
    _connectionReplaced = false;
    _isConnected = false;
    _clearMessages();
    // A próxima conta sem perfil não pode ver o nick e a cor desta.
    await _storage.clearProfileDraft();
    await _auth.signOut();
  }

  /// A mensagem já está no lugar quando a notificação única sai, para o
  /// navegador abrir o login com ela e as telas antigas não a consumirem.
  Future<void> _expireSession() async {
    await _endSession();
    _errorMessage = sessionExpiredMessage;
    notifyListeners();
  }

  Future<bool> _rejectInput(String message) async {
    _clearMessages();
    _errorMessage = message;
    notifyListeners();
    return false;
  }

  /// Entra e carrega a sessão. Devolve true só com a sessão carregada (ver
  /// [_loadSession]); senão a pessoa fica no login com a mensagem, e entrar de
  /// novo tenta outra vez.
  Future<bool> _enter(Future<void> Function() action) async {
    final generation = ++_sessionGeneration;
    _sessionLoaded = false;
    _setLoading(true);
    _clearMessages();
    try {
      try {
        await action();
      } on AuthFailure catch (failure) {
        if (generation == _sessionGeneration) _errorMessage = failure.message;
        return false;
      } catch (_) {
        if (generation == _sessionGeneration) {
          _errorMessage = authGenericMessage;
        }
        return false;
      }
      if (generation != _sessionGeneration) return false;
      final loaded = await _loadSession();
      // Outra troca de conta aconteceu enquanto carregava: o resultado não é
      // mais desta chamada.
      return loaded && generation == _sessionGeneration;
    } finally {
      // Só a chamada da sessão atual mexe no loading.
      if (generation == _sessionGeneration) _setLoading(false);
    }
  }

  Future<void> updateServerHost(String host) async {
    // Publicado: o endereço é fixo; o salvo no aparelho é ignorado.
    if (isPublished) return;
    await _storage.setServerHost(host);
    _apiClient.updateHost(serverHost);
    await _wsClient.disconnect();
    _isConnected = false;
    if (isSignedIn) await _loadSession();
    notifyListeners();
  }

  Future<bool> checkServerHealth() => _apiClient.checkHealth();

  /// Garante que o servidor publicado está respondendo. Um único Future
  /// enquanto estiver em curso. Não publicado: devolve true sem fazer nada.
  Future<bool> ensureServerAwake() {
    if (!isPublished) return Future.value(true);
    return _wakeFuture ??= _startWake(ServerWakeStatus.checking);
  }

  /// "Tentar de novo": volta a acordar o servidor; se der certo e houver
  /// sessão, carrega o perfil.
  Future<void> retryServerWake() async {
    if (!isPublished || _wakeFuture != null) return;
    if (_wakeStatus != ServerWakeStatus.failed) return;
    final generation = _sessionGeneration;
    final awake = await (_wakeFuture = _startWake(ServerWakeStatus.waking));
    if (_disposed || generation != _sessionGeneration) return;
    if (awake && isSignedIn) await reloadSession();
  }

  Future<bool> _startWake(ServerWakeStatus initial) {
    final run = ++_wakeRun;
    final completer = Completer<bool>();
    _wakeCompleter = completer;
    var attempting = false;

    bool current() => !_disposed && run == _wakeRun;

    void finish(bool ok) {
      if (!current()) return;
      // Encerra a rodada: respostas atrasadas de tentativas lentas não valem
      // mais (só `retryServerWake()` leva de `failed` a `awake`).
      _wakeRun++;
      _cancelWakeTimers();
      _wakeFuture = null;
      _wakeCompleter = null;
      _wakeStatus = ok ? ServerWakeStatus.awake : ServerWakeStatus.failed;
      completer.complete(ok);
      notifyListeners();
    }

    Future<void> attempt() async {
      if (attempting) return;
      attempting = true;
      try {
        final ok = await _apiClient.checkHealth();
        if (ok) finish(true);
      } finally {
        attempting = false;
      }
    }

    _wakeStatus = initial;
    _wakeQuickTimer = Timer(_timings.quick, () {
      if (!current() || _wakeStatus == ServerWakeStatus.waking) return;
      _wakeStatus = ServerWakeStatus.waking;
      notifyListeners();
    });
    _wakeRetryTimer = Timer.periodic(_timings.retryEvery, (_) {
      if (current()) unawaited(attempt());
    });
    // Prazo próprio: uma tentativa lenta não atrasa a desistência.
    _wakeGiveUpTimer = Timer(_timings.giveUpAfter, () => finish(false));
    notifyListeners();
    unawaited(attempt());
    return completer.future;
  }

  void _cancelWakeTimers() {
    _wakeQuickTimer?.cancel();
    _wakeRetryTimer?.cancel();
    _wakeGiveUpTimer?.cancel();
    _wakeQuickTimer = _wakeRetryTimer = _wakeGiveUpTimer = null;
  }

  /// Interrompe o acordar em curso (saída da conta ou descarte).
  void _cancelWake() {
    _wakeRun++;
    _cancelWakeTimers();
    final completer = _wakeCompleter;
    _wakeCompleter = null;
    _wakeFuture = null;
    _wakeStatus = ServerWakeStatus.idle;
    if (completer != null && !completer.isCompleted) completer.complete(false);
  }

  /// Sinal de vida: enquanto houver sessão carregada (publicado), pede
  /// `/health` de tempos em tempos para o servidor não dormir.
  void _syncHeartbeat() {
    final wanted = isPublished && isSignedIn && _sessionLoaded;
    if (!wanted) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
    } else {
      _heartbeatTimer ??= Timer.periodic(_timings.heartbeat, (_) {
        unawaited(_apiClient.checkHealth());
      });
    }
  }

  /// Liga o relógio do aviso de reconexão quando a conexão cai.
  void _syncReconnectBanner() {
    final lost = isSignedIn && !_isConnected && !_connectionReplaced;
    if (!lost) {
      _reconnectBannerTimer?.cancel();
      _reconnectBannerTimer = null;
      _reconnectBannerOn = false;
    } else if (!_reconnectBannerOn && _reconnectBannerTimer == null) {
      if (_bannerDelay <= Duration.zero) {
        _reconnectBannerOn = true;
      } else {
        _reconnectBannerTimer = Timer(_bannerDelay, () {
          _reconnectBannerTimer = null;
          if (_disposed) return;
          _reconnectBannerOn = true;
          notifyListeners();
        });
      }
    }
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    _syncHeartbeat();
    _syncReconnectBanner();
    super.notifyListeners();
  }

  /// Cria ou edita o perfil. Antes de criar o primeiro, tenta recuperar o
  /// perfil antigo do aparelho: criar outro deixaria o antigo preso (o
  /// servidor recusa migrar para quem já tem perfil). Se essa tentativa
  /// falhar, nada é criado.
  Future<bool> syncProfile({
    required String nick,
    required PlayerColor color,
  }) async {
    final generation = _sessionGeneration;
    _setLoading(true);
    _clearMessages();
    try {
      PlayerProfile? synced;
      final legacyId = _storage.legacyPlayerId;
      if (_profile == null && legacyId != null) {
        synced = await _apiClient.migrateLegacyProfile(legacyId);
        if (generation != _sessionGeneration) return false;
        if (synced != null) await _storage.clearLegacyPlayerId();
      }
      synced ??= await _apiClient.saveMyProfile(nick: nick, color: color);
      if (generation != _sessionGeneration) return false;
      _profile = synced;
      _sessionLoaded = true;
      await _storage.saveProfileDraft(synced.nick, synced.color);
      if (generation != _sessionGeneration) return false;
      await _ensureWsConnected();
      return true;
    } on UnauthorizedException {
      // Login vencido: igual ao /me (volta ao login com a mensagem).
      if (generation != _sessionGeneration) return false;
      await _expireSession();
      return false;
    } catch (e) {
      if (generation != _sessionGeneration) return false;
      _errorMessage = e is ApiException ? e.message : _serverUnreachableMessage;
      return false;
    } finally {
      // Só a chamada da sessão atual mexe no loading.
      if (generation == _sessionGeneration) _setLoading(false);
    }
  }

  Future<void> refreshProfile() async {
    final generation = _sessionGeneration;
    try {
      final fetched = await _apiClient.getMyProfile();
      if (generation != _sessionGeneration) return;
      if (fetched != null) {
        _profile = fetched;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<List<PlayerProfile>> searchOnlinePlayers(String query) async {
    try {
      return await _apiClient.searchOnline(query: query);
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
    final generation = _sessionGeneration;
    _setLoading(true);
    _clearMessages();
    try {
      await _ensureWsConnected();
      if (generation != _sessionGeneration) return false;
      _previousLevelBeforeMatch = _profile?.levelProgress.level;
      _lastXpGained = null;
      _lastGuessRecord = null;

      final match = await _apiClient.createSinglePlayerMatch(
        secretMode: secretMode,
        range: range,
        cardsEnabled: cardsEnabled,
      );
      if (generation != _sessionGeneration) return false;
      _currentMatch = match;
      _currentLobby = null;
      _setLoading(false);
      return true;
    } catch (e) {
      if (generation != _sessionGeneration) return false;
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
    await _wsClient.connect(host: serverHost);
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
      case 'unauthorized':
        if (isSignedIn) unawaited(_expireSession());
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
    _cancelWake();
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _reconnectBannerTimer?.cancel();
    _reconnectBannerTimer = null;
    _disposed = true;
    _themeMode.dispose();
    _wsSub?.cancel();
    _wsClient.dispose();
    super.dispose();
  }
}
