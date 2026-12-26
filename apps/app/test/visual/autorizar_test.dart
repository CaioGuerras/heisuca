// "Autorizar aparelho" e a Conexão Rápida da tela de login no celular, com dados de exemplo.
//   HEISUCA_SNAPSHOT=1 flutter test test/visual/autorizar_test.dart --update-goldens
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_palette.dart';
import 'package:heisuca/design/tema.dart';
import 'package:heisuca/exceptions/media_server_exceptions.dart';
import 'package:heisuca/features/adicionar/tela_adicionar.dart';
import 'package:heisuca/features/autorizar/autorizar.dart';
import 'package:heisuca/features/autorizar/tela_autorizar.dart';
import 'package:heisuca/heisuca/heisuca_login_screen.dart';
import 'package:heisuca/utils/platform_detector.dart';

import '../test_helpers/prefs.dart';
import 'heisuca_snapshot.dart';

const _temas = <(String, TemaHeisuca, CgflixPalette)>[
  ('shikkoku', TemaHeisuca.shikkoku, CgflixPalette.isis),
  ('hisui', TemaHeisuca.hisui, CgflixPalette.heitor),
  ('sumi', TemaHeisuca.sumi, CgflixPalette.sumi),
];

AlvoDaAutorizacao _alvo(
  String servidor, {
  String? endereco,
  bool ligada = true,
  Future<void> Function(String)? autorizar,
}) => AlvoDaAutorizacao(
  chave: endereco ?? servidor,
  servidor: servidor,
  endereco: endereco ?? '${servidor.toLowerCase()}.example.com',
  usuario: 'ana',
  ligada: () async => ligada,
  autorizar: autorizar ?? (_) async {},
);

Future<void> _digitar(WidgetTester tester, String codigo) async {
  await tester.enterText(find.byType(EditableText), codigo);
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _digitarEAutorizar(WidgetTester t) async {
  await _digitar(t, '482913');
  await t.pump(const Duration(milliseconds: 400));
  await t.tap(find.text('Autorizar').hitTestable());
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(() {
    resetSharedPreferencesForTest();
    TvDetectionService.debugSetTvOverride(false);
    PlatformDetector.debugSetIsDesktopOSOverride(false);
  });
  tearDown(() {
    TvDetectionService.debugReset();
    PlatformDetector.debugSetIsDesktopOSOverride(null);
  });

  Future<void> foto(
    WidgetTester tester,
    String nome,
    Widget tela, {
    TemaHeisuca tema = TemaHeisuca.shikkoku,
    CgflixPalette paleta = CgflixPalette.isis,
    Size tamanho = const Size(412, 914),
    double letra = 1,
    Future<void> Function()? antes,
  }) async {
    await tester.runAsync(heisucaLoadFonts);
    tester.view.physicalSize = tamanho * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: tema.paraMaterial().copyWith(extensions: [paleta, tema]),
        builder: (context, filho) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(letra)),
          child: filho!,
        ),
        home: tela,
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await antes?.call();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/autorizar_$nome.png'));
  }

  final erro = MediaServerHttpException(type: MediaServerHttpErrorType.unknown, message: 'não achado', statusCode: 404);

  group('autorizar aparelho', () {
    for (final (nome, tema, paleta) in _temas) {
      testWidgets(
        'digitando, $nome',
        (t) => foto(
          t,
          'a_digitando_$nome',
          TelaAutorizar(alvos: [_alvo('Sala')]),
          tema: tema,
          paleta: paleta,
          antes: () => _digitar(t, '482'),
        ),
      );
      testWidgets(
        'login, $nome',
        (t) => foto(t, 'g_login_$nome', const HeisucaLoginScreen(), tema: tema, paleta: paleta),
      );
    }
    testWidgets(
      'código errado com dois servidores',
      (t) => foto(
        t,
        'b_erro',
        TelaAutorizar(
          alvos: [
            _alvo('Servidor da casa dos avós', autorizar: (_) async => throw erro),
            _alvo('Sala'),
          ],
        ),
        tema: TemaHeisuca.hisui,
        paleta: CgflixPalette.heitor,
        antes: () => _digitarEAutorizar(t),
      ),
    );
    for (final (nome, tamanho) in [
      ('n_conferir', const Size(412, 915)),
      ('o_conferir_pequena', const Size(360, 640)),
    ]) {
      testWidgets(
        'duas contas, antes de autorizar: $nome',
        (t) => foto(
          t,
          nome,
          TelaAutorizar(alvos: [_alvo('Servidor da casa dos avós'), _alvo('Sala')]),
          tamanho: tamanho,
          antes: () async {
            await _digitar(t, '482913');
            // A tela rola até o botão.
            await t.pump(const Duration(milliseconds: 400));
          },
        ),
      );
    }
    testWidgets(
      'autorizando',
      (t) => foto(
        t,
        'c_enviando',
        TelaAutorizar(alvos: [_alvo('Sala', autorizar: (_) => Completer<void>().future)]),
        antes: () => _digitar(t, '482913'),
      ),
    );
    testWidgets(
      'pronto',
      (t) => foto(t, 'd_pronto', TelaAutorizar(alvos: [_alvo('Sala')]), antes: () => _digitar(t, '482913')),
    );
    testWidgets('desligada', (t) => foto(t, 'e_desligada', TelaAutorizar(alvos: [_alvo('Sala', ligada: false)])));
    testWidgets(
      'letra grande em tela pequena',
      (t) => foto(t, 'f_letra', TelaAutorizar(alvos: [_alvo('Sala')]), tamanho: const Size(320, 640), letra: 1.6),
    );
    testWidgets(
      'login com letra grande em tela pequena',
      (t) => foto(t, 'h_login_letra', const HeisucaLoginScreen(), tamanho: const Size(320, 640), letra: 1.6),
    );
    testWidgets(
      'login com a maior letra em tela pequena',
      (t) => foto(t, 'k_login_letra_2', const HeisucaLoginScreen(), tamanho: const Size(320, 640), letra: 2),
    );
    testWidgets('sem resposta, servidores de mesmo nome', (t) async {
      var envios = 0;
      Future<void> falhar(String _) async => throw MediaServerHttpException(
        type: MediaServerHttpErrorType.receiveTimeout,
        statusCode: envios++ == 0 ? null : 500,
        message: 'x',
      );
      await foto(
        t,
        'l_sem_resposta',
        TelaAutorizar(
          alvos: [
            _alvo('Sala', endereco: 'sala.example.com', autorizar: falhar),
            _alvo('Sala', endereco: 'casa.example.com:8096'),
          ],
        ),
        antes: () => _digitarEAutorizar(t),
      );
      await foto(
        t,
        'm_repetido',
        TelaAutorizar(
          key: UniqueKey(),
          alvos: [_alvo('Sala', autorizar: falhar)],
        ),
        antes: () async {
          envios = 0;
          await _digitar(t, '482913');
          await t.tap(find.text('Tentar de novo'));
          await t.pump(const Duration(milliseconds: 400));
        },
      );
    });
    testWidgets(
      'código para mostrar em outro aparelho',
      (t) => foto(t, 'i_codigo', EtapaDoCodigo(codigo: '482913', erro: null, aoCancelar: () {})),
    );
  }, skip: !heisucaSnapshotEnabled);
}
