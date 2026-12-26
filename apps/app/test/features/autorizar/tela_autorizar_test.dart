import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/design/componentes/botao.dart';
import 'package:heisuca/design/componentes/pilula_de_escolha.dart';
import 'package:heisuca/design/tema.dart';
import 'package:heisuca/exceptions/media_server_exceptions.dart';
import 'package:heisuca/features/autorizar/autorizar.dart';
import 'package:heisuca/features/autorizar/campo_de_codigo.dart';
import 'package:heisuca/features/autorizar/tela_autorizar.dart';

import '../../visual/heisuca_snapshot.dart' show heisucaLoadFonts;

class _Servidor {
  _Servidor(this.nome, {this.usuario = 'Ana', this.endereco = 'sala.example.com'});

  final String nome;
  final String usuario;
  final String endereco;
  final codigos = <String>[];
  Future<bool> Function() ligada = () async => true;
  Future<void> Function() resposta = () async {};

  late final alvo = AlvoDaAutorizacao(
    chave: '$endereco/$usuario',
    servidor: nome,
    endereco: endereco,
    usuario: usuario,
    ligada: () => ligada(),
    autorizar: (codigo) {
      codigos.add(codigo);
      return resposta();
    },
  );
}

Never _falhar(int status) =>
    throw MediaServerHttpException(type: MediaServerHttpErrorType.unknown, statusCode: status, message: 'x');

Future<void> _abrir(
  WidgetTester tester,
  List<_Servidor> servidores, {
  TemaHeisuca tema = TemaHeisuca.shikkoku,
  double letra = 1,
  Size tamanho = const Size(412, 915),
}) async {
  tester.view.physicalSize = tamanho;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: tema.paraMaterial(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(letra)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => TelaAutorizar(alvos: [for (final s in servidores) s.alvo]))),
          child: const Text('abrir'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

Future<void> _digitar(WidgetTester tester, String texto) async {
  await tester.enterText(find.byType(TextField), texto);
  await tester.pumpAndSettle();
}

/// Só vale o botão que está à vista: a pessoa não rola para procurar.
Future<void> _tocarEm(WidgetTester tester, String botao) async {
  await tester.tap(find.widgetWithText(Botao, botao).hitTestable());
  await tester.pumpAndSettle();
}

String _noCampo(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField)).controller!.text;

void main() {
  testWidgets('diz com que conta o aparelho entra e já recebe os números', (tester) async {
    await _abrir(tester, [_Servidor('Sala')]);
    expect(find.text('Autorizar aparelho'), findsOneWidget);
    expect(find.textContaining('vai entrar como Ana, no servidor Sala.', findRichText: true), findsOneWidget);
    expect(find.byType(PilulaDeEscolha), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
    expect(find.bySemanticsLabel('Código da TV'), findsOneWidget);
  });

  testWidgets('envia sozinho no sexto número, uma vez só', (tester) async {
    final sala = _Servidor('Sala');
    final espera = Completer<void>();
    sala.resposta = () => espera.future;
    await _abrir(tester, [sala]);

    await _digitar(tester, '48291');
    expect(sala.codigos, isEmpty);
    await tester.enterText(find.byType(TextField), '482913');
    await tester.pump();
    expect(sala.codigos, ['482913']);
    expect(find.text('Autorizando…'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '111111');
    await tester.pump();
    expect(sala.codigos, ['482913']);
    expect(_noCampo(tester), '482913');

    espera.complete();
    await tester.pumpAndSettle();
    expect(find.text('Pronto, o aparelho já pode entrar'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('colar com espaço ou traço vale', (tester) async {
    final sala = _Servidor('Sala');
    await _abrir(tester, [sala]);
    await _digitar(tester, '482-913');
    expect(sala.codigos, ['482913']);
  });

  testWidgets('código recusado limpa as casas, guarda a mensagem e deixa digitar de novo', (tester) async {
    final sala = _Servidor('Sala')..resposta = () async => _falhar(404);
    await _abrir(tester, [sala]);
    await _digitar(tester, '482913');
    expect(find.textContaining('Esse código não existe ou já venceu.'), findsOneWidget);
    expect(find.textContaining('Veja também'), findsNothing);
    expect(find.widgetWithText(Botao, 'Tentar de novo'), findsNothing);
    expect(_noCampo(tester), '');
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);

    sala.resposta = () async {};
    await _digitar(tester, '5');
    expect(find.textContaining('Esse código não existe'), findsNothing);
    await _digitar(tester, '555666');
    expect(sala.codigos, ['482913', '555666']);
    expect(find.text('Pronto, o aparelho já pode entrar'), findsOneWidget);
  });

  testWidgets('sem rede guarda o código e oferece tentar de novo', (tester) async {
    final sala = _Servidor('Sala')
      ..resposta = () async =>
          throw MediaServerHttpException(type: MediaServerHttpErrorType.connectionError, message: 'x');
    await _abrir(tester, [sala]);
    await _digitar(tester, '482913');
    expect(find.textContaining('Confira a internet'), findsOneWidget);
    expect(_noCampo(tester), '482913');

    sala.resposta = () async {};
    await tester.tap(find.widgetWithText(Botao, 'Tentar de novo'));
    await tester.pumpAndSettle();
    expect(sala.codigos, ['482913', '482913']);
    expect(find.text('Pronto, o aparelho já pode entrar'), findsOneWidget);
  });

  testWidgets('a resposta se perdeu e a repetição foi recusada: manda olhar o aparelho antes', (tester) async {
    final sala = _Servidor('Sala')
      ..resposta = () async =>
          throw MediaServerHttpException(type: MediaServerHttpErrorType.receiveTimeout, message: 'x');
    for (final status in [500, 404]) {
      await _abrir(tester, [sala]);
      sala.resposta = () async =>
          throw MediaServerHttpException(type: MediaServerHttpErrorType.receiveTimeout, message: 'x');
      await _digitar(tester, '482913');
      sala.resposta = () async => _falhar(status);
      await tester.tap(find.widgetWithText(Botao, 'Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Veja se o aparelho já entrou'), findsOneWidget, reason: '$status');
      expect(_noCampo(tester), '');

      // Outro código recusado é outra história.
      await _digitar(tester, '555666');
      expect(find.textContaining('Veja se o aparelho já entrou'), findsNothing, reason: '$status');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('sem rede e troca de servidor: o código fica e só vai com um toque', (tester) async {
    final sala = _Servidor('Sala')
      ..resposta = () async =>
          throw MediaServerHttpException(type: MediaServerHttpErrorType.connectionError, message: 'x');
    final casa = _Servidor('Casa', endereco: 'casa.example.com')..resposta = () async => _falhar(500);
    await _abrir(tester, [sala, casa]);
    await _digitar(tester, '482913');
    await _tocarEm(tester, 'Autorizar');
    expect(sala.codigos, ['482913']);
    await tester.tap(find.widgetWithText(PilulaDeEscolha, 'Casa'));
    await tester.pumpAndSettle();
    expect(_noCampo(tester), '482913');
    expect(casa.codigos, isEmpty);
    expect(find.widgetWithText(Botao, 'Tentar de novo'), findsNothing);

    await tester.tap(find.widgetWithText(Botao, 'Autorizar'));
    await tester.pumpAndSettle();
    expect(casa.codigos, ['482913']);
    expect(find.textContaining('Veja se o aparelho já entrou'), findsNothing);
    expect(find.widgetWithText(Botao, 'Autorizar'), findsNothing);
  });

  testWidgets('com mais de uma conta, o sexto número não envia: mostra a conta e espera o toque', (tester) async {
    final ana = _Servidor('Sala');
    final bia = _Servidor('Sala', usuario: 'Bia');
    await _abrir(tester, [ana, bia]);
    await _digitar(tester, '482913');
    expect([...ana.codigos, ...bia.codigos], isEmpty);
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isFalse);
    final conta = find.textContaining('vai entrar como Ana', findRichText: true);
    expect(tester.getBottomLeft(conta).dy, lessThan(tester.getTopLeft(find.widgetWithText(Botao, 'Autorizar')).dy));

    await tester.tap(find.widgetWithText(PilulaDeEscolha, 'Sala · Bia'));
    await tester.pumpAndSettle();
    await _tocarEm(tester, 'Autorizar');
    expect(ana.codigos, isEmpty);
    expect(bia.codigos, ['482913']);
  });

  testWidgets('colar um código inteiro troca o que já estava nas casas', (tester) async {
    final sala = _Servidor('Sala');
    await _abrir(tester, [sala, _Servidor('Casa')]);
    await _digitar(tester, '12');
    await _digitar(tester, '12482 913');
    expect(_noCampo(tester), '482913');
    await _digitar(tester, '482913555-666');
    expect(_noCampo(tester), '555666');
    await _digitar(tester, '5556667');
    expect(_noCampo(tester), '555666');
  });

  testWidgets('apagar um número tira o botão de enviar', (tester) async {
    await _abrir(tester, [_Servidor('Sala'), _Servidor('Casa', endereco: 'casa.example.com')]);
    await _digitar(tester, '482913');
    expect(find.widgetWithText(Botao, 'Autorizar'), findsOneWidget);
    await _digitar(tester, '48291');
    expect(find.widgetWithText(Botao, 'Autorizar'), findsNothing);
  });

  testWidgets('desligada no servidor: explica e não pede código', (tester) async {
    await _abrir(tester, [_Servidor('Sala')..ligada = () async => false]);
    expect(find.textContaining('está desligada neste servidor'), findsOneWidget);
    expect(find.byType(CampoDeCodigo), findsNothing);
  });

  testWidgets('desligada só na hora de enviar', (tester) async {
    await _abrir(tester, [_Servidor('Sala')..resposta = () async => throw const ConexaoRapidaDesligada()]);
    await _digitar(tester, '482913');
    expect(find.textContaining('está desligada neste servidor'), findsOneWidget);
    expect(find.byType(CampoDeCodigo), findsNothing);
  });

  testWidgets('sem saber se está ligada, deixa tentar', (tester) async {
    await _abrir(tester, [_Servidor('Sala')..ligada = () async => _falhar(503)]);
    expect(find.byType(CampoDeCodigo), findsOneWidget);
  });

  testWidgets('com mais de um servidor, escolhe antes e o erro lembra de conferir', (tester) async {
    final sala = _Servidor('Sala')..ligada = () async => false;
    final casa = _Servidor('Casa', usuario: 'Bia')..resposta = () async => _falhar(404);
    await _abrir(tester, [sala, casa]);
    expect(find.byType(PilulaDeEscolha), findsNWidgets(2));
    expect(find.byType(CampoDeCodigo), findsNothing);

    await tester.tap(find.widgetWithText(PilulaDeEscolha, 'Casa'));
    await tester.pumpAndSettle();
    expect(find.textContaining('vai entrar como Bia, no servidor Casa.', findRichText: true), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isFalse);

    await _digitar(tester, '482913');
    await _tocarEm(tester, 'Autorizar');
    expect(sala.codigos, isEmpty);
    expect(casa.codigos, ['482913']);
    expect(find.textContaining('Veja também se a TV está no servidor Casa.'), findsOneWidget);
  });

  testWidgets('a resposta atrasada de um servidor não vale para o outro', (tester) async {
    final resposta = Completer<bool>();
    final sala = _Servidor('Sala')..ligada = () => resposta.future;
    await _abrir(tester, [sala, _Servidor('Casa')]);
    await tester.tap(find.widgetWithText(PilulaDeEscolha, 'Casa'));
    await tester.pumpAndSettle();
    resposta.complete(false);
    await tester.pumpAndSettle();
    expect(find.byType(CampoDeCodigo), findsOneWidget);
  });

  testWidgets('"desligada" que chega atrasada não derruba o envio nem o "Autorizar outro"', (tester) async {
    final ligada = Completer<bool>();
    final envio = Completer<void>();
    final sala = _Servidor('Sala')
      ..ligada = (() => ligada.future)
      ..resposta = () => envio.future;
    await _abrir(tester, [sala]);
    await tester.enterText(find.byType(TextField), '482913');
    await tester.pump();
    ligada.complete(false);
    await tester.pump();
    expect(find.text('Autorizando…'), findsOneWidget);
    envio.complete();
    await tester.pumpAndSettle();
    await _tocarEm(tester, 'Autorizar outro');
    expect(find.byType(CampoDeCodigo), findsOneWidget);
  });

  testWidgets('"desligada" que chega depois de pronto não trava o "Autorizar outro"', (tester) async {
    final ligada = Completer<bool>();
    await _abrir(tester, [_Servidor('Sala')..ligada = () => ligada.future]);
    await _digitar(tester, '482913');
    ligada.complete(false);
    await tester.pumpAndSettle();
    await _tocarEm(tester, 'Autorizar outro');
    expect(find.byType(CampoDeCodigo), findsOneWidget);
  });

  testWidgets('mesmo nome e mesmo usuário em servidores diferentes: o endereço separa', (tester) async {
    final outro = _Servidor('Sala', endereco: 'casa.example.com')..resposta = () async => _falhar(404);
    await _abrir(tester, [_Servidor('Sala'), outro, _Servidor('Quarto', endereco: 'quarto.example.com')]);
    expect(find.widgetWithText(PilulaDeEscolha, 'Sala (sala.example.com) · Ana'), findsOneWidget);
    expect(find.widgetWithText(PilulaDeEscolha, 'Quarto'), findsOneWidget);
    await tester.tap(find.widgetWithText(PilulaDeEscolha, 'Sala (casa.example.com) · Ana'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('vai entrar como Ana, no servidor Sala (casa.example.com).', findRichText: true),
      findsOneWidget,
    );
    await _digitar(tester, '482913');
    await _tocarEm(tester, 'Autorizar');
    expect(find.textContaining('Veja também se a TV está no servidor Sala (casa.example.com).'), findsOneWidget);
  });

  testWidgets('muitas contas em tela pequena: o botão fica à vista depois do sexto número', (tester) async {
    final contas = [for (var i = 0; i < 6; i++) _Servidor('Servidor número $i de nome comprido')];
    await _abrir(tester, contas, tamanho: const Size(360, 640));
    await tester.scrollUntilVisible(find.byType(CampoDeCodigo), 80, scrollable: find.byType(Scrollable).first);
    await _digitar(tester, '482913');
    expect(find.textContaining('vai entrar como', findRichText: true).hitTestable(), findsOneWidget);
    await _tocarEm(tester, 'Autorizar');
    expect(contas.first.codigos, ['482913']);
  });

  testWidgets('dois usuários no mesmo servidor aparecem com o nome', (tester) async {
    await _abrir(tester, [_Servidor('Sala'), _Servidor('Sala', usuario: 'Bia')]);
    expect(find.text('Sala · Ana'), findsOneWidget);
    expect(find.text('Sala · Bia'), findsOneWidget);
  });

  testWidgets('depois de pronto: autorizar outro começa vazio; concluir volta', (tester) async {
    await _abrir(tester, [_Servidor('Sala')]);
    await _digitar(tester, '482913');
    await tester.tap(find.widgetWithText(Botao, 'Autorizar outro'));
    await tester.pumpAndSettle();
    expect(_noCampo(tester), '');
    await _digitar(tester, '482914');
    await tester.tap(find.widgetWithText(Botao, 'Concluir'));
    await tester.pumpAndSettle();
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('pronto é lido em voz alta, e autorizar outro põe o cursor no campo com duas contas', (tester) async {
    final leitor = tester.ensureSemantics();
    await _abrir(tester, [_Servidor('Sala'), _Servidor('Casa')]);
    await _digitar(tester, '482913');
    await _tocarEm(tester, 'Autorizar');
    final aviso = find.bySemanticsLabel(RegExp('^Pronto, o aparelho já pode entrar. Em alguns segundos'));
    expect(tester.getSemantics(aviso), isSemantics(isLiveRegion: true));
    await _tocarEm(tester, 'Autorizar outro');
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
    leitor.dispose();
  });

  testWidgets('sair durante o envio não quebra', (tester) async {
    final espera = Completer<void>();
    await _abrir(tester, [_Servidor('Sala')..resposta = () => espera.future]);
    await tester.enterText(find.byType(TextField), '482913');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    espera.completeError(StateError('x'));
    await tester.pumpAndSettle();
    expect(find.text('abrir'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (nome, tema) in [
    ('shikkoku', TemaHeisuca.shikkoku),
    ('hisui', TemaHeisuca.hisui),
    ('sumi', TemaHeisuca.sumi),
  ]) {
    testWidgets('letra a 200 % em tela de 320 sem estourar: $nome', (tester) async {
      // A fonte padrão do teste é bem mais larga que a do app.
      await tester.runAsync(heisucaLoadFonts);
      final sala = _Servidor('Servidor da sala de casa com nome comprido')..resposta = () async => _falhar(404);
      await _abrir(tester, [sala, _Servidor('Casa')], tema: tema, letra: 2, tamanho: const Size(320, 640));
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.byType(CampoDeCodigo), 120, scrollable: find.byType(Scrollable).first);
      await _digitar(tester, '482913');
      expect(tester.takeException(), isNull);
      await _tocarEm(tester, 'Autorizar');
      expect(sala.codigos, ['482913']);
      expect(tester.takeException(), isNull);
    });
  }
}
