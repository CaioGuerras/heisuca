// A tela do teste completo: o aviso pequeno enquanto ele roda, o toque que o para e o resultado no fim.
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/heisuca/teste_completo/aviso_do_teste.dart';
import 'package:heisuca/heisuca/teste_completo/resultado_do_teste.dart';
import 'package:heisuca/heisuca/teste_completo/roteiro.dart';
import 'package:heisuca/heisuca/teste_completo/teste_completo.dart';

void main() {
  late Completer<void> segundo;
  late int rodadas;
  late int toquesNoApp;
  late List<bool> acesa;
  late GlobalKey<NavigatorState> navegador;
  late Roteiro roteiro;
  late TesteCompleto teste;

  Future<void> abrir(WidgetTester tester) async {
    segundo = Completer<void>();
    rodadas = 0;
    toquesNoApp = 0;
    acesa = [];
    navegador = GlobalKey<NavigatorState>();
    roteiro = Roteiro(
      preparar: () => rodadas++,
      passos: [
        Passo(nome: 'Servidores respondem', corpo: (e) => e.dormir(const Duration(seconds: 1))),
        Passo(
          nome: 'Busca',
          corpo: (e) async {
            e.nota('achou em 2 s');
            e.notaSoNaTela('sem resposta: Cinemateca');
            await e.aguardar(segundo.future);
            e.conferir(false, 'a busca não trouxe nada');
          },
        ),
        Passo(nome: 'Girar a tela', corpo: (e) async => e.pular('o aparelho não gira')),
      ],
      encerrar: () async {},
    );
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navegador,
        theme: cgflixAppTheme(CgflixThemeVariant.isis),
        home: Scaffold(
          body: SizedBox.expand(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => toquesNoApp++,
              child: const Text('app'),
            ),
          ),
        ),
      ),
    );
    teste = TesteCompleto(
      navegador: navegador.currentState!,
      roteiro: roteiro,
      telaAcesa: (sim) async => acesa.add(sim),
      descrever: () async => 'Heisuca 2.0.57\nAparelho de teste',
    );
  }

  /// Do segundo passo até a tela de resultado.
  Future<void> terminar(WidgetTester tester) async {
    segundo.complete();
    await tester.pump();
    await tester.pumpAndSettle();
  }

  /// O segundo passo nunca responde: o teste espera um pouco por ele antes de encerrar.
  Future<void> interromperDeVez(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
  }

  testWidgets('enquanto roda, o aviso diz o passo e não fica na frente do toque', (tester) async {
    await abrir(tester);
    unawaited(teste.rodar());
    await tester.pump();
    expect(find.text('1 de 3 · Servidores respondem'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('2 de 3 · Busca'), findsOneWidget);

    final resultado = HitTestResult();
    final aviso = tester.renderObject(find.text('2 de 3 · Busca'));
    WidgetsBinding.instance.hitTestInView(resultado, tester.getCenter(find.text('2 de 3 · Busca')), tester.view.viewId);
    expect(resultado.path.any((p) => p.target == aviso), isFalse, reason: 'o dedo do teste precisa passar por ele');

    await terminar(tester);
    expect(find.byType(AvisoDoTeste), findsNothing);
  });

  testWidgets('continua à vista por cima das telas que o teste abre', (tester) async {
    await abrir(tester);
    unawaited(teste.rodar());
    await tester.pump(const Duration(seconds: 2));
    unawaited(
      navegador.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('título')))),
    );
    await tester.pumpAndSettle();
    expect(find.text('título').hitTestable(), findsOneWidget);
    expect(find.text('2 de 3 · Busca'), findsOneWidget);
    await terminar(tester);
  });

  testWidgets('no fim, a lista diz o que deu certo, o que falhou e por quê', (tester) async {
    await abrir(tester);
    unawaited(teste.rodar());
    await tester.pump(const Duration(seconds: 2));
    await terminar(tester);

    expect(find.text('1 de 2 deu certo, 1 pulado'), findsOneWidget);
    expect(find.textContaining('Levou '), findsOneWidget);
    expect(find.text('Servidores respondem'), findsOneWidget);
    expect(find.text('Busca'), findsOneWidget);
    expect(find.text('A busca não trouxe nada'), findsOneWidget);
    expect(find.text('O aparelho não gira'), findsOneWidget);
    expect(find.text('Sem resposta: Cinemateca'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Falhou')), findsOneWidget);
  });

  testWidgets('o toque da pessoa para o teste e não chega ao app', (tester) async {
    await abrir(tester);
    unawaited(teste.rodar());
    await tester.pump(const Duration(seconds: 2));
    await tester.tapAt(const Offset(200, 200));
    await interromperDeVez(tester);

    expect(toquesNoApp, 0);
    expect(find.text('Interrompido no passo 2 de 3'), findsOneWidget);
    expect(find.byType(AvisoDoTeste), findsNothing);

    navegador.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 200));
    expect(toquesNoApp, 1, reason: 'depois do teste, o toque volta a valer');
  });

  testWidgets('sair do app para o teste', (tester) async {
    await abrir(tester);
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    unawaited(teste.rodar());
    await tester.pump(const Duration(seconds: 2));
    for (final estado in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(estado);
    }
    await tester.pump();
    for (final estado in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(estado);
    }
    await interromperDeVez(tester);
    expect(find.text('Interrompido no passo 2 de 3'), findsOneWidget);
  });

  testWidgets('uma janela do sistema por cima não para o teste', (tester) async {
    await abrir(tester);
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    unawaited(teste.rodar());
    await tester.pump(const Duration(seconds: 2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(roteiro.fase, FaseDoRoteiro.rodando);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await terminar(tester);
  });

  testWidgets('a tela fica acesa durante o teste e só durante ele', (tester) async {
    await abrir(tester);
    unawaited(teste.rodar());
    await tester.pump();
    expect(acesa, [true]);
    // O player apaga esse pedido quando fecha: o teste repete enquanto roda.
    await tester.pump(const Duration(seconds: 11));
    expect(acesa.length, greaterThan(1));
    expect(acesa, everyElement(isTrue));
    await terminar(tester);
    expect(acesa.last, isFalse);
    final vezes = acesa.length;
    await tester.pump(const Duration(seconds: 30));
    expect(acesa.length, vezes);
  });

  testWidgets('Copiar resultado leva o aparelho, a versão e a lista, e avisa que copiou', (tester) async {
    String? copiado;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (chamada) async {
      if (chamada.method == 'Clipboard.setData') copiado = (chamada.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await abrir(tester);
    unawaited(teste.rodar());
    await tester.pump(const Duration(seconds: 2));
    await terminar(tester);
    expect(copiado, isNull, reason: 'nada sai sozinho');
    await tester.tap(find.text('Copiar resultado'));
    await tester.pumpAndSettle();
    expect(copiado, startsWith('Heisuca 2.0.57\nAparelho de teste\n'));
    expect(copiado, contains('FALHOU: Busca'));
    expect(copiado, isNot(contains('Cinemateca')), reason: 'nome de servidor só aparece na tela');
    expect(find.text('Resultado copiado'), findsOneWidget);
  });

  testWidgets('Testar de novo fecha o resultado e roda desde o começo', (tester) async {
    await abrir(tester);
    unawaited(teste.rodar());
    await tester.pump(const Duration(seconds: 2));
    await terminar(tester);
    expect(rodadas, 1);
    segundo = Completer<void>();
    await tester.tap(find.text('Testar de novo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(rodadas, 2);
    expect(find.byType(ResultadoDoTeste), findsNothing);
    expect(find.text('1 de 3 · Servidores respondem'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await terminar(tester);
    expect(find.byType(ResultadoDoTeste), findsOneWidget);
  });

  for (final (nome, tamanho) in [('em pé', const Size(320, 569)), ('deitado', const Size(569, 320))]) {
    testWidgets('celular pequeno $nome com a maior letra: nada estoura e os dois botões ficam à mão', (tester) async {
      tester.view.physicalSize = tamanho;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await abrir(tester);
      unawaited(teste.rodar());
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      await terminar(tester);
      expect(tester.takeException(), isNull);
      for (final botao in ['Copiar resultado', 'Testar de novo']) {
        await tester.ensureVisible(find.text(botao));
        await tester.pumpAndSettle();
        expect(find.text(botao).hitTestable(), findsOneWidget, reason: botao);
      }
    });
  }

  test('só o app de teste tem o teste completo', () {
    expect(ehOAppDeTeste('app.heisuca.player.teste.home'), isTrue);
    for (final outro in ['app.heisuca.player', 'app.heisuca.player.teste', '']) {
      expect(ehOAppDeTeste(outro), isFalse, reason: outro);
    }
  });
}
