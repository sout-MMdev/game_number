import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const esperados = {
    'clique': 0.045,
    'inicio': 0.49,
    'vitoria': 1.14,
    'derrota': 0.78,
  };

  esperados.forEach((nome, segundos) {
    test('$nome.wav é WAV PCM 16 bits mono 22050 Hz com a duração certa', () {
      final bytes = File('src/audio/efeitos/$nome.wav').readAsBytesSync();
      final dados = ByteData.sublistView(bytes);

      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
      expect(dados.getUint16(20, Endian.little), 1, reason: 'formato PCM');
      expect(dados.getUint16(22, Endian.little), 1, reason: 'mono');
      expect(dados.getUint32(24, Endian.little), 22050, reason: 'taxa');
      expect(dados.getUint16(34, Endian.little), 16, reason: 'bits');

      final tamanhoDados = dados.getUint32(40, Endian.little);
      final duracao = tamanhoDados / 44100;
      expect(duracao, closeTo(segundos, 0.02));

      var pico = 0;
      for (var i = 44; i + 1 < bytes.length; i += 2) {
        final amostra = dados.getInt16(i, Endian.little).abs();
        if (amostra > pico) pico = amostra;
      }
      expect(pico, lessThanOrEqualTo((0.8 * 32767).round() + 1));
    });
  });
}
