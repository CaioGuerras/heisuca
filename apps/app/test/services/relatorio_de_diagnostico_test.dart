import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

import 'package:heisuca/services/fluidez_da_tela.dart';
import 'package:heisuca/services/playback_diagnostics.dart';
import 'package:heisuca/services/relatorio_de_diagnostico.dart';
import 'package:heisuca/utils/app_logger.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory pasta;
  late PlaybackDiagnosticStore reproducao;

  setUp(() async {
    MemoryLogOutput.clearLogs();
    pasta = await Directory.systemTemp.createTemp('heisuca-diagnostico-');
    reproducao = PlaybackDiagnosticStore(directory: () async => pasta);
  });

  tearDown(() async {
    MemoryLogOutput.clearLogs();
    await pasta.delete(recursive: true);
  });

  LogEntry registro(int minuto, String texto, {Object? erro}) =>
      LogEntry(timestamp: DateTime(2026, 12, 23, 20, minuto), level: Level.error, message: texto, error: erro);

  Future<String> montar({List<LogEntry> registros = const [], FluidezDaTela? fluidez, int? limite}) =>
      montarRelatorioDeDiagnostico(
        aparelho: () async => 'Heisuca v2.0.56\nFabricante Modelo da TV',
        reproducao: reproducao,
        fluidez: fluidez ?? FluidezDaTela(),
        registros: registros,
        maxBytes: limite ?? 256 * 1024,
      );

  group('fluidez da tela', () {
    test('conta os quadros que passaram do tempo e as travadas', () {
      final fluidez = FluidezDaTela();
      for (var i = 0; i < 96; i++) {
        fluidez.somar(const Duration(milliseconds: 9), hz: 60);
      }
      fluidez.somar(const Duration(milliseconds: 20), hz: 60);
      fluidez.somar(const Duration(milliseconds: 30), hz: 60);
      fluidez.somar(const Duration(milliseconds: 120), hz: 60);
      fluidez.somar(const Duration(milliseconds: 412), hz: 60);

      expect(fluidez.quadros, 100);
      expect(fluidez.atrasados, 4);
      expect(fluidez.travadas, 2);
      expect(
        fluidez.descrever(),
        'Fluidez da tela: 100 quadros a 60 Hz, 4,0 % atrasados, 2 travadas (mais de 100 ms), pior 412 ms',
      );
    });

    test('sem quadro medido, diz isso em vez de "0 % atrasados"', () {
      expect(FluidezDaTela().descrever(), 'Fluidez da tela: sem medição');
    });

    test('numa tela de 120 Hz o tempo de cada quadro é metade', () {
      final fluidez = FluidezDaTela()..somar(const Duration(milliseconds: 10), hz: 120);
      expect(fluidez.atrasados, 1);
    });
  });

  test('traz o aparelho, a fluidez, a reprodução e os registros, nesta ordem', () async {
    await reproducao.append({'event': 'sample', 'frameDropCount': 37});
    final texto = await montar(
      fluidez: FluidezDaTela()..somar(const Duration(milliseconds: 9), hz: 60),
      // O histórico devolve do mais novo ao mais antigo.
      registros: [
        registro(2, 'segundo erro', erro: 'causa do segundo'),
        registro(1, 'primeiro erro'),
      ],
    );

    final partes = [
      'Fabricante Modelo da TV',
      'Fluidez da tela: 1 quadros',
      '"frameDropCount":37',
      '[20:01:00.000] [ERROR] primeiro erro',
      '[20:02:00.000] [ERROR] segundo erro\nError: causa do segundo',
    ];
    var anterior = -1;
    for (final parte in partes) {
      final onde = texto.indexOf(parte);
      expect(onde, greaterThan(anterior), reason: parte);
      anterior = onde;
    }
  });

  test('cabe no limite, guarda o aparelho e corta o que é mais antigo', () async {
    for (var i = 0; i < 200; i++) {
      await reproducao.append({'event': 'sample', 'frameDropCount': i});
    }
    final texto = await montar(
      registros: [for (var i = 999; i >= 0; i--) registro(i % 60, 'registro número $i')],
      limite: 16 * 1024,
    );

    expect(utf8.encode(texto).length, lessThanOrEqualTo(16 * 1024));
    expect(texto, startsWith('Heisuca v2.0.56\nFabricante Modelo da TV'));
    expect(texto, contains('"frameDropCount":199'));
    expect(texto, isNot(contains('"frameDropCount":0,')));
    expect(texto, endsWith('registro número 999'));
    expect(texto, isNot(contains('registro número 0\n')));
  });

  test('só avisos e erros: o registro comum pode citar o que a pessoa assistiu', () async {
    LogEntry comum(Level nivel) =>
        LogEntry(timestamp: DateTime(2026, 12, 23), level: nivel, message: 'abriu o filme tal');
    final texto = await montar(
      registros: [
        registro(1, 'falhou'),
        LogEntry(timestamp: DateTime(2026, 12, 23), level: Level.warning, message: 'demorou'),
        comum(Level.info),
        comum(Level.debug),
      ],
    );
    expect(texto, contains('falhou'));
    expect(texto, contains('demorou'));
    expect(texto, isNot(contains('abriu o filme tal')));
  });

  test('nenhuma chave de acesso sai no texto', () async {
    final texto = await montar(
      registros: [registro(1, 'GET https://servidor.example/Items?api_key=segredo123', erro: 'token=segredo123')],
    );
    expect(texto, isNot(contains('segredo123')));
  });

  test('sem o arquivo de reprodução, o resto segue', () async {
    final texto = await montarRelatorioDeDiagnostico(
      aparelho: () async => throw MissingPluginException(),
      reproducao: PlaybackDiagnosticStore(directory: () async => throw const FileSystemException('sem pasta')),
      fluidez: FluidezDaTela(),
      registros: [registro(1, 'o que importa')],
    );
    expect(texto, contains('Aparelho: não foi possível ler'));
    expect(texto, endsWith('o que importa'));
  });
}
