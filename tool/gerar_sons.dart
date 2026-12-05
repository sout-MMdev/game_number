// Gera os efeitos sonoros do jogo em src/audio/efeitos/.
// Uso (na raiz do repositório): dart run tool/gerar_sons.dart
// Determinístico: a mesma execução sempre produz os mesmos bytes.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const int taxa = 22050;
const double pico = 0.8;
const double ataque = 0.005;

/// Envelope: ataque linear de 5 ms, decaimento exponencial e soltura
/// linear até zero nos últimos 5 ms (evita estalo no fim).
double envelope(double t, double duracao, double decaimento) {
  final subida = min(1.0, t / ataque);
  final soltura = min(1.0, (duracao - t) / ataque);
  return subida * max(0.0, soltura) * exp(-decaimento * t / duracao);
}

/// Senoide com 2º harmônico a 30%.
double timbre(double fase) => sin(fase) + 0.3 * sin(2 * fase);

/// Uma nota (ou acorde, se vierem várias frequências).
List<double> nota(List<double> freqs, double duracao, double decaimento) {
  final n = (duracao * taxa).round();
  return List<double>.generate(n, (i) {
    final t = i / taxa;
    var soma = 0.0;
    for (final f in freqs) {
      soma += timbre(2 * pi * f * t);
    }
    return soma / freqs.length * envelope(t, duracao, decaimento);
  });
}

/// Senoide varrendo de [de] a [ate] Hz, com decaimento rápido.
List<double> varredura(double de, double ate, double duracao) {
  final n = (duracao * taxa).round();
  var fase = 0.0;
  return List<double>.generate(n, (i) {
    final t = i / taxa;
    final f = de + (ate - de) * t / duracao;
    fase += 2 * pi * f / taxa;
    return timbre(fase) * envelope(t, duracao, 6);
  });
}

List<double> juntar(List<List<double>> partes) =>
    [for (final p in partes) ...p];

Uint8List paraWav(List<double> amostras) {
  var maior = 0.0;
  for (final a in amostras) {
    if (a.abs() > maior) maior = a.abs();
  }
  final ganho = maior == 0 ? 0.0 : pico / maior;
  final tamanho = amostras.length * 2;
  final dados = ByteData(44 + tamanho);
  void texto(int pos, String s) {
    for (var i = 0; i < s.length; i++) {
      dados.setUint8(pos + i, s.codeUnitAt(i));
    }
  }

  texto(0, 'RIFF');
  dados.setUint32(4, 36 + tamanho, Endian.little);
  texto(8, 'WAVE');
  texto(12, 'fmt ');
  dados.setUint32(16, 16, Endian.little);
  dados.setUint16(20, 1, Endian.little); // PCM
  dados.setUint16(22, 1, Endian.little); // mono
  dados.setUint32(24, taxa, Endian.little);
  dados.setUint32(28, taxa * 2, Endian.little);
  dados.setUint16(32, 2, Endian.little);
  dados.setUint16(34, 16, Endian.little);
  texto(36, 'data');
  dados.setUint32(40, tamanho, Endian.little);
  for (var i = 0; i < amostras.length; i++) {
    final v = (amostras[i] * ganho * 32767).round().clamp(-32767, 32767);
    dados.setInt16(44 + i * 2, v, Endian.little);
  }
  return dados.buffer.asUint8List();
}

void main() {
  const c5 = 523.25, e5 = 659.25, g5 = 783.99, c6 = 1046.5;

  final sons = <String, List<double>>{
    'clique': varredura(1200, 900, 0.045),
    'inicio': juntar([
      nota([c5], 0.09, 1.5),
      nota([e5], 0.09, 1.5),
      nota([g5], 0.09, 1.5),
      nota([c6], 0.22, 3),
    ]),
    'vitoria': juntar([
      nota([c5], 0.11, 1.5),
      nota([e5], 0.11, 1.5),
      nota([g5], 0.11, 1.5),
      nota([c6], 0.11, 1.5),
      nota([c5, e5, g5, c6], 0.70, 3),
    ]),
    'derrota': juntar([
      nota([392], 0.18, 1.5),
      nota([329.63], 0.18, 1.5),
      nota([261.63], 0.42, 3),
    ]),
  };

  final pasta = Directory('src/audio/efeitos')..createSync(recursive: true);
  sons.forEach((nome, amostras) {
    final arquivo = File('${pasta.path}/$nome.wav');
    arquivo.writeAsBytesSync(paraWav(amostras));
    stdout.writeln('${arquivo.path}: ${arquivo.lengthSync()} bytes');
  });
}
