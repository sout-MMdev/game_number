enum PlayerColor {
  blue('Azul'),
  red('Vermelho'),
  pink('Rosa'),
  yellow('Amarelo'),
  green('Verde'),
  purple('Roxo');

  final String labelPt;
  const PlayerColor(this.labelPt);

  static PlayerColor fromKey(String key) {
    return PlayerColor.values.firstWhere(
      (c) => c.name == key,
      orElse: () => PlayerColor.blue,
    );
  }
}

enum GameType {
  singlePlayer('Single Player'),
  multiplayer('Multiplayer');

  final String labelPt;
  const GameType(this.labelPt);

  static GameType fromKey(String key) {
    return GameType.values.firstWhere(
      (e) => e.name == key,
      orElse: () => GameType.singlePlayer,
    );
  }
}

enum SecretMode {
  random('Número Aleatório'),
  chosen('Escolher Número');

  final String labelPt;
  const SecretMode(this.labelPt);

  static SecretMode fromKey(String key) {
    return SecretMode.values.firstWhere(
      (e) => e.name == key,
      orElse: () => SecretMode.random,
    );
  }
}

enum NumberRange {
  r100(100),
  r150(150),
  r200(200),
  r300(300);

  final int maxValue;
  const NumberRange(this.maxValue);

  static NumberRange fromMaxValue(int value) {
    return NumberRange.values.firstWhere(
      (r) => r.maxValue == value,
      orElse: () => NumberRange.r100,
    );
  }
}

enum MatchStatus {
  lobby,
  choosingNumbers,
  inProgress,
  finished;

  static MatchStatus fromKey(String key) {
    return MatchStatus.values.firstWhere(
      (e) => e.name == key,
      orElse: () => MatchStatus.lobby,
    );
  }
}

enum GuessHint {
  higher,
  lower,
  exact,
  hidden;

  static GuessHint fromKey(String key) {
    return GuessHint.values.firstWhere(
      (e) => e.name == key,
      orElse: () => GuessHint.hidden,
    );
  }
}

/// Cálculo puro de progresso de nível (Lvl 1 até Lvl 30).
class LevelProgress {
  static const int maxLevel = 30;
  static const int xpPerStandardLevel = 100;
  static const int xpForLevel30 = 400;
  static const int xpToReachLevel29 = 28 * xpPerStandardLevel; // 2800
  static const int xpToReachLevel30 = xpToReachLevel29 + xpForLevel30; // 3200

  final int level;
  final int xpInCurrentLevel;
  final int xpRequiredForNextLevel;
  final bool isMaxLevel;

  const LevelProgress({
    required this.level,
    required this.xpInCurrentLevel,
    required this.xpRequiredForNextLevel,
    required this.isMaxLevel,
  });

  double get fraction => isMaxLevel
      ? 1.0
      : (xpInCurrentLevel / xpRequiredForNextLevel).clamp(0.0, 1.0);

  factory LevelProgress.fromTotalXp(int totalXp) {
    final safeXp = totalXp < 0 ? 0 : totalXp;
    if (safeXp < xpToReachLevel29) {
      return LevelProgress(
        level: (safeXp ~/ xpPerStandardLevel) + 1,
        xpInCurrentLevel: safeXp % xpPerStandardLevel,
        xpRequiredForNextLevel: xpPerStandardLevel,
        isMaxLevel: false,
      );
    }
    if (safeXp < xpToReachLevel30) {
      return LevelProgress(
        level: 29,
        xpInCurrentLevel: safeXp - xpToReachLevel29,
        xpRequiredForNextLevel: xpForLevel30,
        isMaxLevel: false,
      );
    }
    return const LevelProgress(
      level: maxLevel,
      xpInCurrentLevel: xpForLevel30,
      xpRequiredForNextLevel: xpForLevel30,
      isMaxLevel: true,
    );
  }
}

class PlayerProfile {
  final String id;
  final String nick;
  final PlayerColor color;
  final int wins;
  final int losses;
  final int totalXp;
  final bool isOnline;

  const PlayerProfile({
    required this.id,
    required this.nick,
    required this.color,
    this.wins = 0,
    this.losses = 0,
    this.totalXp = 0,
    this.isOnline = false,
  });

  int get matchesPlayed => wins + losses;
  LevelProgress get levelProgress => LevelProgress.fromTotalXp(totalXp);

  factory PlayerProfile.fromJson(Map<String, dynamic> json) {
    return PlayerProfile(
      id: json['id'] as String,
      nick: json['nick'] as String,
      color: PlayerColor.fromKey(json['color'] as String),
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      losses: (json['losses'] as num?)?.toInt() ?? 0,
      totalXp: (json['totalXp'] as num?)?.toInt() ?? 0,
      isOnline: (json['isOnline'] as bool?) ?? false,
    );
  }
}

/// Cartas especiais (mesmos nomes do backend).
enum CardType {
  freeze('Congelar', '❄️'),
  fireball('Bola de fogo', '☄️'),
  swapNumber('Coringa: trocar número', '🃏'),
  revealRange('Coringa de margem', '🔍'),
  lightning('Raio', '⚡'),
  change('Change', '🔄'),
  shield('Escudo', '🛡️');

  final String labelPt;
  final String emoji;
  const CardType(this.labelPt, this.emoji);

  /// O que a carta faz, em linguagem simples (confirmação e dicas).
  String get descriptionPt => switch (this) {
    freeze => 'O alvo perde a próxima vez dele.',
    fireball =>
      'Quando você estiver no gelo, quebra o gelo e você joga normalmente.',
    swapNumber => 'Você escolhe um número novo para você.',
    revealRange =>
      'Mostra só para você uma faixa de 11 números com o número do alvo.',
    lightning =>
      'Na próxima vez do alvo, o número do chute dele será sorteado.',
    change => 'Você e o alvo recebem números novos sorteados.',
    shield => 'Se alguém chutar a até 6 do seu número, você dá só mais 1 chance e depois troca de número.',
  };

  /// Cartas que o jogador ativa por conta própria na sua vez.
  bool get isActive => switch (this) {
    freeze || swapNumber || revealRange || lightning || change => true,
    fireball || shield => false,
  };

  /// Cartas que exigem escolher um oponente como alvo.
  bool get needsTarget => switch (this) {
    freeze || revealRange || lightning || change => true,
    swapNumber || fireball || shield => false,
  };

  /// Chave desconhecida vira null (cartas novas do servidor não quebram o app).
  static CardType? fromKey(String? key) {
    for (final c in CardType.values) {
      if (c.name == key) return c;
    }
    return null;
  }
}

enum MatchEventKind {
  cardGained,
  cardUsed,
  rangeRevealed,
  numberChanged,
  frozenSkipped,
  fireballUsed,
  shieldActivated;

  static MatchEventKind? fromKey(String? key) {
    for (final k in MatchEventKind.values) {
      if (k.name == key) return k;
    }
    return null;
  }
}

/// Evento de carta. O servidor só envia a cada jogador o que ele pode ver.
class MatchEvent {
  final int seq;

  /// Tamanho do histórico de palpites quando o evento aconteceu.
  final int afterGuess;
  final MatchEventKind kind;
  final String actorId;
  final String? targetId;
  final CardType? card;
  final int? rangeMin;
  final int? rangeMax;

  const MatchEvent({
    required this.seq,
    required this.afterGuess,
    required this.kind,
    required this.actorId,
    this.targetId,
    this.card,
    this.rangeMin,
    this.rangeMax,
  });

  /// Dono do número trocado num `numberChanged`: o servidor manda o jogador
  /// em `actorId` e não preenche `targetId`.
  String get numberOwnerId => targetId ?? actorId;

  /// Retorna null para tipos de evento desconhecidos.
  static MatchEvent? tryParse(Map<String, dynamic> json) {
    final kind = MatchEventKind.fromKey(json['kind'] as String?);
    if (kind == null) return null;
    return MatchEvent(
      seq: (json['seq'] as num).toInt(),
      afterGuess: (json['afterGuess'] as num?)?.toInt() ?? 0,
      kind: kind,
      actorId: json['actorId'] as String,
      targetId: json['targetId'] as String?,
      card: CardType.fromKey(json['card'] as String?),
      rangeMin: (json['rangeMin'] as num?)?.toInt(),
      rangeMax: (json['rangeMax'] as num?)?.toInt(),
    );
  }
}

/// `waiting`: aviso de outro jogador (o tipo real só o dono enxerga).
enum PromptKind {
  shield,
  fireball,
  newSecret,
  waiting;

  static PromptKind fromKey(String? key) => PromptKind.values.firstWhere(
    (k) => k.name == key,
    orElse: () => PromptKind.waiting,
  );
}

class PendingPrompt {
  final String id;
  final PromptKind kind;
  final String playerId;
  final String? attackerId;
  final DateTime deadline;

  const PendingPrompt({
    required this.id,
    required this.kind,
    required this.playerId,
    this.attackerId,
    required this.deadline,
  });

  factory PendingPrompt.fromJson(Map<String, dynamic> json) {
    return PendingPrompt(
      id: json['id'] as String,
      kind: PromptKind.fromKey(json['kind'] as String?),
      playerId: json['playerId'] as String,
      attackerId: json['attackerId'] as String?,
      deadline: DateTime.parse(json['deadline'] as String),
    );
  }
}

class ShieldDuel {
  final String attackerId;
  final String targetId;

  const ShieldDuel({required this.attackerId, required this.targetId});

  factory ShieldDuel.fromJson(Map<String, dynamic> json) => ShieldDuel(
    attackerId: json['attackerId'] as String,
    targetId: json['targetId'] as String,
  );
}

List<CardType> _parseCards(Object? raw) => [
  for (final key in (raw as List<dynamic>? ?? const []))
    ?CardType.fromKey(key as String?),
];

class MatchPlayer {
  final String playerId;
  final String nick;
  final PlayerColor color;
  final bool isBot;
  final bool isHost;
  final bool hasChosenSecret;
  final bool isEliminated;
  final int? secretNumber;

  /// Só vem preenchida para o próprio jogador; os demais têm só [cardCount].
  final List<CardType> cards;
  final int cardCount;
  final bool isFrozen;
  final bool hasLightning;

  const MatchPlayer({
    required this.playerId,
    required this.nick,
    required this.color,
    this.isBot = false,
    this.isHost = false,
    this.hasChosenSecret = false,
    this.isEliminated = false,
    this.secretNumber,
    this.cards = const [],
    this.cardCount = 0,
    this.isFrozen = false,
    this.hasLightning = false,
  });

  factory MatchPlayer.fromJson(Map<String, dynamic> json) {
    return MatchPlayer(
      playerId: json['playerId'] as String,
      nick: json['nick'] as String,
      color: PlayerColor.fromKey(json['color'] as String),
      isBot: (json['isBot'] as bool?) ?? false,
      isHost: (json['isHost'] as bool?) ?? false,
      hasChosenSecret: (json['hasChosenSecret'] as bool?) ?? false,
      isEliminated: (json['isEliminated'] as bool?) ?? false,
      secretNumber: (json['secretNumber'] as num?)?.toInt(),
      cards: _parseCards(json['cards']),
      cardCount: (json['cardCount'] as num?)?.toInt() ?? 0,
      isFrozen: (json['isFrozen'] as bool?) ?? false,
      hasLightning: (json['hasLightning'] as bool?) ?? false,
    );
  }
}

class GuessRecord {
  final int turnNumber;
  final String fromPlayerId;
  final String fromNick;
  final String targetPlayerId;
  final String targetNick;
  final int guessValue;
  final GuessHint hint;
  final DateTime createdAt;

  const GuessRecord({
    required this.turnNumber,
    required this.fromPlayerId,
    required this.fromNick,
    required this.targetPlayerId,
    required this.targetNick,
    required this.guessValue,
    required this.hint,
    required this.createdAt,
  });

  factory GuessRecord.fromJson(Map<String, dynamic> json) {
    return GuessRecord(
      turnNumber: (json['turnNumber'] as num).toInt(),
      fromPlayerId: json['fromPlayerId'] as String,
      fromNick: json['fromNick'] as String,
      targetPlayerId: json['targetPlayerId'] as String,
      targetNick: json['targetNick'] as String,
      guessValue: (json['guessValue'] as num).toInt(),
      hint: GuessHint.fromKey(json['hint'] as String),
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class MatchState {
  final String matchId;
  final String hostId;
  final GameType gameType;
  final SecretMode secretMode;
  final int maxRange;
  final MatchStatus status;
  final String? currentTurnPlayerId;
  final String? winnerId;
  final List<MatchPlayer> players;
  final List<GuessRecord> history;
  final Map<String, int> xpGainedByPlayer;
  final bool cardsEnabled;
  final bool cardUsedThisTurn;
  final PendingPrompt? pendingPrompt;
  final ShieldDuel? shieldDuel;
  final List<MatchEvent> events;

  const MatchState({
    required this.matchId,
    required this.hostId,
    required this.gameType,
    required this.secretMode,
    required this.maxRange,
    required this.status,
    required this.players,
    this.currentTurnPlayerId,
    this.winnerId,
    this.history = const [],
    this.xpGainedByPlayer = const {},
    this.cardsEnabled = false,
    this.cardUsedThisTurn = false,
    this.pendingPrompt,
    this.shieldDuel,
    this.events = const [],
  });

  List<MatchPlayer> get alivePlayers =>
      players.where((p) => !p.isEliminated).toList();

  /// A dica do palpite [index] do histórico é antiga se o número do alvo
  /// mudou depois dele.
  bool isHistoryEntryStale(int index) {
    if (index < 0 || index >= history.length) return false;
    final targetId = history[index].targetPlayerId;
    return events.any(
      (e) =>
          e.kind == MatchEventKind.numberChanged &&
          e.numberOwnerId == targetId &&
          e.afterGuess > index,
    );
  }

  /// A faixa revelada [range] é antiga se o número do alvo mudou depois dela.
  bool isRangeStale(MatchEvent range) {
    if (range.kind != MatchEventKind.rangeRevealed) return false;
    return events.any(
      (e) =>
          e.kind == MatchEventKind.numberChanged &&
          e.numberOwnerId == range.targetId &&
          e.seq > range.seq,
    );
  }

  factory MatchState.fromJson(Map<String, dynamic> json) {
    final xpRaw = (json['xpGainedByPlayer'] as Map<String, dynamic>?) ?? {};
    return MatchState(
      matchId: json['matchId'] as String,
      hostId: json['hostId'] as String,
      gameType: GameType.fromKey(json['gameType'] as String),
      secretMode: SecretMode.fromKey(json['secretMode'] as String),
      maxRange: (json['maxRange'] as num).toInt(),
      status: MatchStatus.fromKey(json['status'] as String),
      currentTurnPlayerId: json['currentTurnPlayerId'] as String?,
      winnerId: json['winnerId'] as String?,
      players: (json['players'] as List<dynamic>? ?? [])
          .map((e) => MatchPlayer.fromJson(e as Map<String, dynamic>))
          .toList(),
      history: (json['history'] as List<dynamic>? ?? [])
          .map((e) => GuessRecord.fromJson(e as Map<String, dynamic>))
          .toList(),
      xpGainedByPlayer: {
        for (final entry in xpRaw.entries)
          entry.key: (entry.value as num).toInt(),
      },
      cardsEnabled: (json['cardsEnabled'] as bool?) ?? false,
      cardUsedThisTurn: (json['cardUsedThisTurn'] as bool?) ?? false,
      pendingPrompt: json['pendingPrompt'] == null
          ? null
          : PendingPrompt.fromJson(
              json['pendingPrompt'] as Map<String, dynamic>,
            ),
      shieldDuel: json['shieldDuel'] == null
          ? null
          : ShieldDuel.fromJson(json['shieldDuel'] as Map<String, dynamic>),
      events: [
        for (final e in (json['events'] as List<dynamic>? ?? const []))
          ?MatchEvent.tryParse(e as Map<String, dynamic>),
      ],
    );
  }
}

class LobbyRoom {
  final String matchId;
  final String hostId;
  final SecretMode secretMode;
  final int maxRange;
  final List<MatchPlayer> players;
  final bool cardsEnabled;

  const LobbyRoom({
    required this.matchId,
    required this.hostId,
    required this.secretMode,
    required this.maxRange,
    required this.players,
    this.cardsEnabled = true,
  });

  factory LobbyRoom.fromJson(Map<String, dynamic> json) {
    return LobbyRoom(
      matchId: json['matchId'] as String,
      hostId: json['hostId'] as String,
      secretMode: SecretMode.fromKey(json['secretMode'] as String),
      maxRange: (json['maxRange'] as num).toInt(),
      players: (json['players'] as List<dynamic>? ?? [])
          .map((e) => MatchPlayer.fromJson(e as Map<String, dynamic>))
          .toList(),
      cardsEnabled: (json['cardsEnabled'] as bool?) ?? true,
    );
  }
}

class InvitePayload {
  final String inviteId;
  final String matchId;
  final String fromPlayerId;
  final String fromNick;
  final SecretMode secretMode;
  final int maxRange;
  final List<PlayerColor> usedColors;

  const InvitePayload({
    required this.inviteId,
    required this.matchId,
    required this.fromPlayerId,
    required this.fromNick,
    required this.secretMode,
    required this.maxRange,
    required this.usedColors,
  });

  factory InvitePayload.fromJson(Map<String, dynamic> json) {
    return InvitePayload(
      inviteId: json['inviteId'] as String,
      matchId: json['matchId'] as String,
      fromPlayerId: json['fromPlayerId'] as String,
      fromNick: json['fromNick'] as String,
      secretMode: SecretMode.fromKey(json['secretMode'] as String),
      maxRange: (json['maxRange'] as num).toInt(),
      usedColors: (json['usedColors'] as List<dynamic>? ?? [])
          .map((e) => PlayerColor.fromKey(e as String))
          .toList(),
    );
  }
}
