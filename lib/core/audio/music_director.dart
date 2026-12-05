// ignore_for_file: prefer_initializing_formals
import 'package:flutter/widgets.dart';

import '../../models/game_models.dart';
import '../state/game_controller.dart';
import 'audio_service.dart';

/// Escolhe a música e os efeitos conforme a cena do jogo (menu, partida, fim).
/// Só age quando a cena muda: o controlador notifica a cada jogada.
class MusicDirector {
  MusicDirector({
    required GameController controller,
    required AudioService audio,
    // Os testes de cena com E/S real não têm binding de widgets.
    bool observarCicloDeVida = true,
  })  : _controller = controller,
        _audio = audio,
        _observarCiclo = observarCicloDeVida;

  final GameController _controller;
  final AudioService _audio;
  final bool _observarCiclo;
  AppLifecycleListener? _ciclo;
  bool _ativo = false;

  // Cena aplicada por último: menu, partida (com id) ou fim (com id e resultado).
  String? _cena;
  final Set<String> _inicioTocado = {};
  final Set<String> _fimTocado = {};

  void start() {
    if (_ativo) return;
    _ativo = true;
    _controller.addListener(_aplicar);
    if (_observarCiclo) {
      _ciclo = AppLifecycleListener(onStateChange: _onCiclo);
    }
    _aplicar();
  }

  void dispose() {
    _controller.removeListener(_aplicar);
    _ciclo?.dispose();
    _ciclo = null;
    _ativo = false;
  }

  void _onCiclo(AppLifecycleState estado) {
    switch (estado) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _audio.pauseForBackground();
      case AppLifecycleState.resumed:
        _audio.resumeFromBackground();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  void _aplicar() {
    final partida = _controller.currentMatch;
    if (partida == null) {
      if (_cena == 'menu') return;
      _cena = 'menu';
      _audio.playMenuMusic();
      return;
    }
    final id = partida.matchId;
    if (partida.status == MatchStatus.finished) {
      final venceu = partida.winnerId == _controller.playerId;
      final cena = 'fim:$id:$venceu';
      if (_cena == cena) return;
      _cena = cena;
      _audio.stopMusic();
      if (_fimTocado.add(id)) {
        _audio.playSfx(venceu ? Sfx.vitoria : Sfx.derrota);
      }
      return;
    }
    final cena = 'partida:$id';
    if (_cena != cena) {
      _cena = cena;
      _audio.playMatchMusic(id);
    }
    // O status muda dentro da mesma cena (sala -> escolha -> jogo).
    if (partida.status == MatchStatus.inProgress && _inicioTocado.add(id)) {
      _audio.playSfx(Sfx.inicio);
    }
  }
}
