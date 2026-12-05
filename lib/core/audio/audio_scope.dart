import 'package:flutter/widgets.dart';

import 'audio_service.dart';

/// Entrega o [AudioService] à árvore de widgets.
class AudioScope extends InheritedNotifier<AudioService> {
  const AudioScope({
    super.key,
    required AudioService audio,
    required super.child,
  }) : super(notifier: audio);

  static final AudioService _mudo = AudioService.silent();

  /// Sem escopo, devolve um serviço silencioso compartilhado.
  static AudioService of(BuildContext context) {
    final escopo = context.dependOnInheritedWidgetOfExactType<AudioScope>();
    return escopo?.notifier ?? _mudo;
  }
}

/// Envolve a ação de um botão para tocar o clique antes dela.
/// Devolve `null` (botão desabilitado) quando [acao] é `null`.
VoidCallback? comClique(BuildContext context, VoidCallback? acao) {
  if (acao == null) return null;
  final audio = AudioScope.of(context);
  return () {
    audio.playSfx(Sfx.clique);
    acao();
  };
}
