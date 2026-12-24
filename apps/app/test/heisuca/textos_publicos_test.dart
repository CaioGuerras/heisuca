// O app é público: nenhum aviso novo pode mandar a pessoa falar com alguém pelo nome.
// Os dois avisos antigos da TV ficam como estão até a versão da TV ser mexida; o celular tem os dele.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nenhum texto do app manda falar com uma pessoa pelo nome', () {
    final pedidoComNome = RegExp(r'(avise|fale com|chame|peça a|procure) (o|a) [A-ZÀ-Ú]', caseSensitive: true);
    final pedidoNoComeco = RegExp(r'(Avise|Fale com|Chame|Peça a|Procure) (o|a) [A-ZÀ-Ú]');
    final avisoAntigoDaTv = RegExp(r"\bserverLimitBody\b|403 when PlatformDetector\.isTvOrDesktopOS\(\)");
    final achados = <String>[];
    for (final arquivo in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!arquivo.path.endsWith('.dart') && !arquivo.path.endsWith('.i18n.json')) continue;
      final linhas = arquivo.readAsLinesSync();
      for (var i = 0; i < linhas.length; i++) {
        final linha = linhas[i];
        if (linha.trimLeft().startsWith('//') || avisoAntigoDaTv.hasMatch(linha)) continue;
        if (pedidoComNome.hasMatch(linha) || pedidoNoComeco.hasMatch(linha)) achados.add('${arquivo.path}:${i + 1}');
      }
    }
    expect(achados, isEmpty);
  });
}
