// Gerador dos ícones do site (moeda dourada com "?" sobre fundo azul-marinho).
//
// Roda com: flutter test tool/icone/gerar_icones_test.dart
// É um "teste" só para ter o motor do Flutter e poder desenhar; não faz parte
// da suíte normal (`flutter test` roda apenas test/).
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';

const _fundo = ui.Color(0xFF0F1322);
const _ciano = ui.Color(0xFF4CC9F0);
const _ouroClaro = ui.Color(0xFFFFE29A);
const _ouro = ui.Color(0xFFFFC857);
const _ouroEscuro = ui.Color(0xFFE0A030);
const _aro = ui.Color(0xFFB07A12);

Future<void> _gravar(String caminho, int s, {required bool maskable}) async {
  final gravador = ui.PictureRecorder();
  final canvas = ui.Canvas(gravador);
  final lado = s.toDouble();

  // Fundo opaco.
  canvas.drawRect(ui.Rect.fromLTWH(0, 0, lado, lado), ui.Paint()..color = _fundo);

  // Brilho ciano suave atrás da moeda.
  final centroBrilho = ui.Offset(0.5 * lado, 0.45 * lado);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, lado, lado),
    ui.Paint()
      ..shader = ui.Gradient.radial(
        centroBrilho,
        0.5 * lado,
        [_ciano.withValues(alpha: 0.35), _ciano.withValues(alpha: 0)],
      ),
  );

  // Moeda.
  final r = (maskable ? 0.30 : 0.36) * lado;
  final centro = ui.Offset(0.5 * lado, 0.5 * lado);
  canvas.drawCircle(
    centro,
    r,
    ui.Paint()
      ..shader = ui.Gradient.radial(
        centro + ui.Offset(-0.25 * r, -0.3 * r),
        1.25 * r,
        [_ouroClaro, _ouro, _ouroEscuro],
        [0.0, 0.55, 1.0],
      ),
  );
  canvas.drawCircle(
    centro,
    r,
    ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 0.035 * lado
      ..color = _aro,
  );
  canvas.drawCircle(
    centro,
    0.82 * r,
    ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 0.012 * lado
      ..color = _aro.withValues(alpha: 0.6),
  );

  // "?" centralizado pelo tamanho medido do parágrafo.
  final construtor = ui.ParagraphBuilder(
    ui.ParagraphStyle(),
  )
    ..pushStyle(ui.TextStyle(
      fontFamily: 'LilitaOne',
      fontSize: 1.25 * r,
      color: _fundo,
    ))
    ..addText('?');
  final texto = construtor.build()
    ..layout(const ui.ParagraphConstraints(width: 10000));
  canvas.drawParagraph(
    texto,
    centro - ui.Offset(texto.longestLine / 2, texto.height / 2),
  );

  // Brilho em estrela de 4 pontas (só na versão normal).
  if (!maskable) _estrela(canvas, ui.Offset(0.70 * lado, 0.28 * lado), 0.06 * lado);

  final imagem = await gravador.endRecording().toImage(s, s);
  final dados = await imagem.toByteData(format: ui.ImageByteFormat.png);
  File(caminho).writeAsBytesSync(dados!.buffer.asUint8List());
}

void _estrela(ui.Canvas canvas, ui.Offset c, double tamanho) {
  final caminho = ui.Path();
  for (var i = 0; i < 8; i++) {
    final raio = i.isEven ? tamanho : tamanho * 0.25;
    final angulo = -math.pi / 2 + i * math.pi / 4;
    final p = c + ui.Offset(math.cos(angulo) * raio, math.sin(angulo) * raio);
    if (i == 0) {
      caminho.moveTo(p.dx, p.dy);
    } else {
      caminho.lineTo(p.dx, p.dy);
    }
  }
  caminho.close();
  canvas.drawPath(
    caminho,
    ui.Paint()..color = const ui.Color(0xFFFFFFFF).withValues(alpha: 0.9),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('gera os ícones do site', () async {
    final fonte = FontLoader('LilitaOne')
      ..addFont(Future.value(
        File('src/fonts/LilitaOne-Regular.ttf').readAsBytesSync().buffer.asByteData(),
      ));
    await fonte.load();

    await _gravar('web/icons/Icon-192.png', 192, maskable: false);
    await _gravar('web/icons/Icon-512.png', 512, maskable: false);
    await _gravar('web/icons/Icon-maskable-192.png', 192, maskable: true);
    await _gravar('web/icons/Icon-maskable-512.png', 512, maskable: true);
    await _gravar('web/icons/apple-touch-icon.png', 180, maskable: false);
    await _gravar('web/favicon.png', 32, maskable: false);
  });
}
