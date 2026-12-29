import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// O atualizador próprio só entra na versão do site e no Heisuca Teste (canal de teste, com código).
/// A da Play nunca recebe o endereço do feed.
void main() {
  final linhas = File('../../.github/workflows/heisuca-android.yml').readAsLinesSync();
  final builds = linhas.where((l) => l.contains('flutter build ')).toList();

  test('só os builds direct recebem a configuração do feed', () {
    final direct = builds.where((l) => l.contains('--flavor direct')).toList();
    expect(direct, hasLength(2));
    for (final linha in direct) {
      expect(linha, contains('"\${feed_args[@]}"'));
    }
    for (final linha in builds.where((l) => !l.contains('--flavor direct'))) {
      expect(linha, isNot(contains('feed_args')));
      expect(linha, isNot(contains('HEISUCA_UPDATE')));
    }
    expect(builds.where((l) => l.contains('--flavor play')), hasLength(1));
  });

  test('o feed é https, do nosso site, e só nos ramos de produção e do Heisuca Teste', () {
    // Pelo índice: as duas linhas são iguais, e procurar pelo texto acharia sempre a primeira.
    final feed = [
      for (var i = 0; i < linhas.length; i++)
        if (linhas[i].contains('HEISUCA_UPDATE_FEED_URL=')) i,
    ];
    expect(feed, hasLength(2));
    for (final i in feed) {
      expect(linhas[i], contains('--dart-define=HEISUCA_UPDATE_FEED_URL=https://heisuca.docaio.com.br/pacotes/ '));
      expect(linhas[i], contains('--dart-define=HEISUCA_UPDATE_APK_HOSTS=heisuca.docaio.com.br '));
      final avisoUrl = RegExp(r'--dart-define=HEISUCA_AVISOS_URL=([^\s)]+)').firstMatch(linhas[i]);
      expect(avisoUrl, isNotNull);
      expect(Uri.parse(avisoUrl!.group(1)!).scheme, 'https');
      expect(Uri.parse(avisoUrl.group(1)!).path, '/__push/');
      final hosts = RegExp(r'--dart-define=HEISUCA_AVISOS_SERVIDORES=([^\s)]+)').firstMatch(linhas[i]);
      // Os endereços vêm do segredo do repositório; escritos aqui, ficariam públicos.
      expect(hosts?.group(1), r'"$AVISOS_SERVIDORES"');
      expect(
        linhas[i - 1].trim(),
        r'if [[ "$GITHUB_REF_NAME" == claude/producao-* || "$GITHUB_REF_NAME" == claude/heisuca-* ]]; then',
      );
    }
  });

  test('os servidores dos avisos são conferidos antes de compilar e chegam às duas compilações', () {
    const segredo = r'AVISOS_SERVIDORES: ${{ secrets.HEISUCA_AVISOS_SERVIDORES }}';
    expect(linhas.where((l) => l.trim() == segredo), hasLength(3));
    final confere = linhas.indexWhere((l) => l.contains('scripts/heisuca-conferir-avisos.sh'));
    expect(confere, greaterThan(0));
    expect(confere, lessThan(linhas.indexWhere((l) => l.contains('flutter build '))));
  });

  test('cada job que recebe a chave de assinatura apaga a cópia depois da última compilação', () {
    final texto = linhas.join('\n');
    final jobs = texto.split(RegExp(r'^  (?=\w+:$)', multiLine: true)).where((j) => j.contains('secrets.HEISUCA_PLAY_'));
    expect(jobs, hasLength(2));
    for (final job in jobs) {
      final limpa = job.indexOf('if: always()\n        run: rm -f android/app/upload-keystore.p12 android/key.properties');
      expect(limpa, greaterThan(job.lastIndexOf('flutter build ')));
    }
    expect(texto, contains('\npermissions:\n  contents: read\n'));
  });

  test('a Play não recebe a configuração dos avisos e o worker participa dos testes nativos', () {
    final play = builds.singleWhere((line) => line.contains('--flavor play'));
    expect(play, isNot(contains('HEISUCA_AVISOS')));
    expect(play, isNot(contains('feed_args')));
    expect(linhas.where((line) => line.contains('HEISUCA_AVISOS_URL=')), hasLength(2));
    expect(linhas.join('\n'), contains('--tests app.heisuca.avisos.AvisosWorkerTest'));
  });

  test('o número da versão é um só; a loja só acrescenta o "p"', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    String sabor(String nome) => gradle.split('create("$nome") {')[1].split('\n    }')[0];
    expect(sabor('play'), contains('versionNameSuffix = "p"'));
    expect(sabor('direct'), isNot(contains('versionNameSuffix')));
    expect('versionNameSuffix'.allMatches(gradle), hasLength(1));
    expect(File('scripts/heisuca-validar-aab.py').readAsStringSync(), contains("versao + 'p'"));
  });
}
