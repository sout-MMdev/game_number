import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

/// Lê largura e altura do cabeçalho IHDR do PNG (bytes 16 a 23, big-endian).
(int, int) _tamanhoPng(String caminho) {
  final bytes = File(caminho).readAsBytesSync();
  final dados = ByteData.sublistView(bytes);
  return (dados.getUint32(16), dados.getUint32(20));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const icones = <String, int>{
    'web/icons/Icon-192.png': 192,
    'web/icons/Icon-512.png': 512,
    'web/icons/Icon-maskable-192.png': 192,
    'web/icons/Icon-maskable-512.png': 512,
    'web/icons/apple-touch-icon.png': 180,
    'web/favicon.png': 32,
  };

  group('ícones do site', () {
    icones.forEach((caminho, lado) {
      test('$caminho tem $lado x $lado', () {
        expect(_tamanhoPng(caminho), (lado, lado));
      });

      test('$caminho é opaco e usa o fundo do jogo', () async {
        final bytes = File(caminho).readAsBytesSync();
        final codec = await ui.instantiateImageCodec(bytes);
        final quadro = await codec.getNextFrame();
        final rgba = (await quadro.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final inicio = (1 * lado + 1) * 4;
        expect(rgba.getUint8(inicio + 3), 255);
        expect((rgba.getUint8(inicio) - 0x0F).abs(), lessThanOrEqualTo(8));
        expect((rgba.getUint8(inicio + 1) - 0x13).abs(), lessThanOrEqualTo(8));
        expect((rgba.getUint8(inicio + 2) - 0x22).abs(), lessThanOrEqualTo(8));
      });
    });
  });

  test('manifest.json descreve o app instalável', () {
    final m = jsonDecode(File('web/manifest.json').readAsStringSync())
        as Map<String, dynamic>;
    expect(m['background_color'], '#0F1322');
    expect(m['theme_color'], '#0F1322');
    expect(m['display'], 'standalone');
    expect(m['name'], 'Guess the number');
    // Nome curto embaixo do ícone (a tela inicial corta perto de 12 letras).
    expect(m['short_name'], 'Guess!');
    final srcs = (m['icons'] as List).map((i) => (i as Map)['src']).toSet();
    expect(srcs, {
      'icons/Icon-192.png',
      'icons/Icon-512.png',
      'icons/Icon-maskable-192.png',
      'icons/Icon-maskable-512.png',
    });
  });

  test('index.html tem metas de app e captura da instalação', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html, contains('name="apple-mobile-web-app-capable" content="yes"'));
    expect(html, contains('name="apple-mobile-web-app-title" content="Guess!"'));
    expect(html,
        contains('rel="apple-touch-icon" href="icons/apple-touch-icon.png"'));
    expect(
        RegExp(r'<meta name="theme-color"[^>]*#F2F4FA[^>]*light').hasMatch(html),
        isTrue);
    expect(
        RegExp(r'<meta name="theme-color"[^>]*#0F1322[^>]*dark').hasMatch(html),
        isTrue);
    expect(html, contains('beforeinstallprompt'));
    expect(html, contains('appinstalled'));
    expect(html, contains('gtnInstallPrompt'));
    expect(html, contains('gtn-instalacao'));
    expect(html, contains('pageshow'));
    expect(html, contains('persisted'));
  });
}
