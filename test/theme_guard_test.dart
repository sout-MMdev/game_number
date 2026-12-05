import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Linhas (arquivo:número) de `lib/` que casam com [pattern], fora das pastas
/// em [skipDirs] e das linhas marcadas com `// tema:`.
List<String> _offenders(
  RegExp pattern, {
  required List<String> onlyDirs,
  List<String> skipDirs = const [],
}) {
  final found = <String>[];
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));
  for (final file in files) {
    final path = file.path.replaceAll('\\', '/');
    if (!onlyDirs.any(path.contains)) continue;
    if (skipDirs.any(path.contains)) continue;
    final lines = file.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].contains('// tema:')) continue;
      if (pattern.hasMatch(lines[i])) found.add('$path:${i + 1}');
    }
  }
  return found;
}

void main() {
  test('AppColors só aparece dentro de lib/core/theme', () {
    final found = _offenders(
      RegExp(r'AppColors\.'),
      onlyDirs: const ['lib/'],
      skipDirs: const ['lib/core/theme/'],
    );
    expect(found, isEmpty, reason: 'Use context.palette em:\n${found.join('\n')}');
  });

  test('sem Color(0x nem Colors.white fixos nas telas', () {
    final found = _offenders(
      RegExp(r'Color\(0x|Colors\.(white|black|grey)'),
      onlyDirs: const ['lib/features/', 'lib/core/widgets/'],
    );
    expect(
      found,
      isEmpty,
      reason: 'Cor fixa (ou marque com "// tema:") em:\n${found.join('\n')}',
    );
  });
}
