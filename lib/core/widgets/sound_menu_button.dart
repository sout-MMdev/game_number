import 'package:flutter/material.dart';

import '../audio/audio_scope.dart';

/// Botão da barra com o menu de som: Música e Efeitos, marcáveis.
class SoundMenuButton extends StatelessWidget {
  const SoundMenuButton({required Key super.key});

  @override
  Widget build(BuildContext context) {
    final audio = AudioScope.of(context);
    // O ícone vira "mudo" só quando música e efeitos estão desligados.
    final mudo = !audio.musicOn && !audio.sfxOn;
    return PopupMenuButton<String>(
      tooltip: 'Som',
      icon: Icon(mudo ? Icons.volume_off_rounded : Icons.volume_up_rounded),
      onSelected: (valor) {
        if (valor == 'musica') {
          audio.setMusicOn(!audio.musicOn);
        } else {
          audio.setSfxOn(!audio.sfxOn);
        }
      },
      itemBuilder: (_) => [
        CheckedPopupMenuItem<String>(
          value: 'musica',
          checked: audio.musicOn,
          child: const Text('Música'),
        ),
        CheckedPopupMenuItem<String>(
          value: 'efeitos',
          checked: audio.sfxOn,
          child: const Text('Efeitos'),
        ),
      ],
    );
  }
}
