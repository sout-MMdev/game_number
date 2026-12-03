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

class MatchPlayer {
  final String playerId;
  final String nick;
  final PlayerColor color;
  final bool isBot;
  final bool isHost;
  final bool hasChosenSecret;
  final bool isEliminated;
  final int? secretNumber;

  const MatchPlayer({
    required this.playerId,
    required this.nick,
    required this.color,
    this.isBot = false,
    this.isHost = false,
    this.hasChosenSecret = false,
    this.isEliminated = false,
    this.secretNumber,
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
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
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
  });

  List<MatchPlayer> get alivePlayers =>
      players.where((p) => !p.isEliminated).toList();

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
    );
  }
}

class LobbyRoom {
  final String matchId;
  final String hostId;
  final SecretMode secretMode;
  final int maxRange;
  final List<MatchPlayer> players;

  const LobbyRoom({
    required this.matchId,
    required this.hostId,
    required this.secretMode,
    required this.maxRange,
    required this.players,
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
