import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

/// Guarda do fork: player neutro, nenhum servidor embutido ou pré-preenchido.
void main() {
  test('nenhum servidor de mídia embutido', () {
    final offenders = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final code = lines[i].replaceFirst(RegExp(r'(?<!:)//.*'), '');
        if (code.contains('docaio.com.br')) offenders.add('${file.path}:${i + 1}');
      }
    }
    expect(offenders, isEmpty);
  });
}
