import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/models/game_models.dart';

Map<String, dynamic> _matchJson({
  List<Map<String, dynamic>> players = const [],
  List<Map<String, dynamic>> events = const [],
  Map<String, dynamic>? extra,
}) => {
  'matchId': 'm1',
  'hostId': 'p1',
  'gameType': 'multiplayer',
  'secretMode': 'random',
  'maxRange': 100,
  'status': 'inProgress',
  'currentTurnPlayerId': 'p1',
  'players': players,
  'history': <Map<String, dynamic>>[],
  'events': events,
  ...?extra,
};

Map<String, dynamic> _player(String id, [Map<String, dynamic>? extra]) => {
  'playerId': id,
  'nick': id,
  'color': 'blue',
  ...?extra,
};

void main() {
  test('lê cartas, avisos e eventos do match_state', () {
    final match = MatchState.fromJson(
      _matchJson(
        players: [
          _player('p1', {
            'cards': ['shield', 'freeze', 'desconhecida'],
            'cardCount': 3,
            'isFrozen': true,
            'hasLightning': true,
          }),
          _player('p2', {'cardCount': 2}),
        ],
        events: [
          {
            'seq': 1,
            'afterGuess': 0,
            'kind': 'cardUsed',
            'actorId': 'p1',
            'targetId': 'p2',
            'card': 'freeze',
          },
          {
            'seq': 2,
            'afterGuess': 0,
            'kind': 'rangeRevealed',
            'actorId': 'p1',
            'targetId': 'p2',
            'card': 'revealRange',
            'rangeMin': 10,
            'rangeMax': 20,
          },
          {'seq': 3, 'afterGuess': 0, 'kind': 'evento_novo', 'actorId': 'p1'},
        ],
        extra: {
          'cardsEnabled': true,
          'cardUsedThisTurn': true,
          'pendingPrompt': {
            'id': 'pr1',
            'kind': 'shield',
            'playerId': 'p2',
            'attackerId': 'p1',
            'deadline': '2026-12-03T12:00:10.000Z',
          },
          'shieldDuel': {'attackerId': 'p1', 'targetId': 'p2'},
        },
      ),
    );

    expect(match.cardsEnabled, isTrue);
    expect(match.cardUsedThisTurn, isTrue);
    final p1 = match.players[0];
    expect(p1.cards, [CardType.shield, CardType.freeze]);
    expect(p1.cardCount, 3);
    expect(p1.isFrozen, isTrue);
    expect(p1.hasLightning, isTrue);
    expect(match.players[1].cards, isEmpty);
    expect(match.players[1].cardCount, 2);

    expect(match.events, hasLength(2));
    expect(match.events[0].kind, MatchEventKind.cardUsed);
    expect(match.events[0].card, CardType.freeze);
    expect(match.events[1].rangeMin, 10);
    expect(match.events[1].rangeMax, 20);

    final prompt = match.pendingPrompt!;
    expect(prompt.kind, PromptKind.shield);
    expect(prompt.playerId, 'p2');
    expect(prompt.attackerId, 'p1');
    expect(prompt.deadline, DateTime.utc(2026, 12, 3, 12, 0, 10));
    expect(match.shieldDuel!.attackerId, 'p1');
    expect(match.shieldDuel!.targetId, 'p2');
  });

  test('aviso de outro jogador chega como waiting', () {
    final match = MatchState.fromJson(
      _matchJson(
        extra: {
          'pendingPrompt': {
            'id': 'pr1',
            'kind': 'waiting',
            'playerId': 'p2',
            'deadline': '2026-12-03T12:00:10.000Z',
          },
        },
      ),
    );
    expect(match.pendingPrompt!.kind, PromptKind.waiting);
  });

  test('JSON sem campos de cartas continua válido', () {
    final match = MatchState.fromJson(
      {
        ..._matchJson(players: [_player('p1')]),
      }..remove('events'),
    );
    expect(match.cardsEnabled, isFalse);
    expect(match.cardUsedThisTurn, isFalse);
    expect(match.events, isEmpty);
    expect(match.pendingPrompt, isNull);
    expect(match.shieldDuel, isNull);
    expect(match.players.single.cards, isEmpty);
    expect(match.players.single.cardCount, 0);
    expect(match.players.single.isFrozen, isFalse);
    expect(match.players.single.hasLightning, isFalse);

    final lobby = LobbyRoom.fromJson({
      'matchId': 'L1',
      'hostId': 'p1',
      'secretMode': 'random',
      'maxRange': 100,
      'players': <Map<String, dynamic>>[],
    });
    expect(lobby.cardsEnabled, isTrue);
  });

  test('palpite antes de uma troca de número fica antigo', () {
    Map<String, dynamic> guess(int turn, String target) => {
      'turnNumber': turn,
      'fromPlayerId': 'p1',
      'fromNick': 'p1',
      'targetPlayerId': target,
      'targetNick': target,
      'guessValue': 50,
      'hint': 'higher',
      'createdAt': '2026-12-03T12:00:00.000Z',
    };
    final json = _matchJson(
      events: [
        {'seq': 1, 'afterGuess': 1, 'kind': 'numberChanged', 'actorId': 'p2'},
      ],
    );
    json['history'] = [guess(1, 'p2'), guess(2, 'p2'), guess(3, 'p3')];
    final match = MatchState.fromJson(json);

    expect(match.isHistoryEntryStale(0), isTrue);
    expect(match.isHistoryEntryStale(1), isFalse);
    expect(match.isHistoryEntryStale(2), isFalse);
  });

  test('CardType expõe rótulo, emoji e flags', () {
    expect(CardType.freeze.labelPt, 'Congelar');
    expect(CardType.revealRange.labelPt, 'Coringa de margem');
    expect(CardType.shield.emoji, '🛡️');
    expect(CardType.lightning.isActive, isTrue);
    expect(CardType.shield.isActive, isFalse);
    expect(CardType.freeze.needsTarget, isTrue);
    expect(CardType.swapNumber.needsTarget, isFalse);
    expect(CardType.fromKey('nao_existe'), isNull);
  });
}
