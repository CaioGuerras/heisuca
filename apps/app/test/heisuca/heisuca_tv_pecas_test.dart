import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:heisuca/design/tema.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_pecas.dart';

/// Peças da TV (`BotaoTv`, `CartaoTv`): a fileira reserva para o texto a altura que o texto ocupa de verdade, em
/// qualquer tamanho de letra, e o foco do controle chega ao cartão e ao botão.
///
/// Antes, `alturaDoTexto` fazia `fontSize × height`; o motor arredonda a linha e a coluna do episódio passava 0,4 px
/// da fileira (G1.3: "RenderFlex overflowed by 0.400 pixels").
void main() {
  Widget montar(Widget filho, {double letra = 1}) => MaterialApp(
    theme: ThemeData(extensions: const [TemaHeisuca.glicinia]),
    home: MediaQuery(
      data: MediaQueryData(size: const Size(1920, 1080), textScaler: TextScaler.linear(letra)),
      child: Scaffold(body: filho),
    ),
  );

  for (final letra in [1.0, 1.3, 2.0]) {
    for (final comLegenda in [true, false]) {
      testWidgets('CartaoTv cabe na altura que reserva (letra ${letra * 100} %, legenda: $comLegenda)', (tester) async {
        await tester.pumpWidget(
          montar(
            Builder(
              builder: (context) {
                final tema = TemaHeisuca.de(context);
                return Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    height: 216 + CartaoTv.alturaDoTexto(context, tema, comLegenda: comLegenda),
                    child: CartaoTv(
                      largura: 384,
                      alturaDaArte: 216,
                      titulo: 'E1 · O Fim da Jornada',
                      legenda: comLegenda ? '24 min' : null,
                      progresso: 0.4,
                    ),
                  ),
                );
              },
            ),
            letra: letra,
          ),
        );
        // Um estouro de layout vira exceção no teste; nada de ClipRect escondendo.
        expect(tester.takeException(), isNull);
        final coluna = tester.getSize(find.descendant(of: find.byType(CartaoTv), matching: find.byType(Column)));
        final caixa = tester.getSize(find.ancestor(of: find.byType(CartaoTv), matching: find.byType(SizedBox)).first);
        expect(coluna.height, lessThanOrEqualTo(caixa.height));
      });
    }
  }

  testWidgets('A caixinha da idade não mostra o prefixo do país', (tester) async {
    await tester.pumpWidget(
      montar(const LinhaDeDadosTv(antes: ['2024'], idade: 'BR-14', depois: ['Drama'], estilo: TextStyle(fontSize: 24))),
    );
    expect(find.text('14'), findsOneWidget);
    expect(find.text('BR-14'), findsNothing);

    await tester.pumpWidget(montar(const LinhaDeDadosTv(idade: 'TV-MA', estilo: TextStyle(fontSize: 24))));
    expect(find.text('TV-MA'), findsOneWidget);
  });

  testWidgets('D-pad leva o foco do botão ao cartão e o OK aciona cada um', (tester) async {
    var botao = 0;
    var cartao = 0;
    await tester.pumpWidget(
      montar(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BotaoTv(rotulo: 'Assistir', principal: true, autofocus: true, aoTocar: () => botao++),
            CartaoTv(largura: 200, alturaDaArte: 300, titulo: 'Frieren', aoTocar: () => cartao++),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    expect(botao, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    expect(cartao, 1);
    expect(botao, 1);
  });

  Color? fundoDe(WidgetTester tester, Finder alvo) =>
      (tester
                  .widget<AnimatedContainer>(find.descendant(of: alvo, matching: find.byType(AnimatedContainer)).first)
                  .decoration!
              as ShapeDecoration)
          .color;

  testWidgets('branco cheio só no botão em foco, e o botão não cresce nem anda', (tester) async {
    final principal = FocusNode();
    final outro = FocusNode();
    addTearDown(principal.dispose);
    addTearDown(outro.dispose);
    await tester.pumpWidget(
      montar(
        Row(
          children: [
            BotaoTv(rotulo: 'Continuar', principal: true, focusNode: principal, aoTocar: () {}),
            BotaoTv(rotulo: 'Outro', focusNode: outro, aoTocar: () {}),
          ],
        ),
      ),
    );
    const branco = Color(0xFFFFFFFF);
    final continuar = find.widgetWithText(BotaoTv, 'Continuar');
    final segundo = find.widgetWithText(BotaoTv, 'Outro');
    outro.requestFocus();
    await tester.pumpAndSettle();
    final parado = tester.getRect(find.descendant(of: continuar, matching: find.byType(AnimatedContainer)));
    expect(fundoDe(tester, continuar), isNot(branco));
    expect(fundoDe(tester, segundo), branco);

    principal.requestFocus();
    await tester.pumpAndSettle();
    expect(fundoDe(tester, continuar), branco);
    expect(fundoDe(tester, segundo), isNot(branco));
    expect(tester.getRect(find.descendant(of: continuar, matching: find.byType(AnimatedContainer))), parado);
    expect(parado.height, 60);
  });

  testWidgets('botão redondo fica do mesmo tamanho em foco e mostra o nome embaixo', (tester) async {
    final no = FocusNode();
    addTearDown(no.dispose);
    await tester.pumpWidget(
      montar(
        Padding(
          padding: const EdgeInsets.all(200),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BotaoRedondoTv(rotulo: 'Favoritar', icone: Icons.favorite, focusNode: no, aoTocar: () {}),
              const SizedBox(width: 14),
              BotaoRedondoTv(key: const Key('vizinho'), rotulo: 'Detalhes', icone: Icons.info, aoTocar: () {}),
            ],
          ),
        ),
      ),
    );
    final alvo = find.byType(BotaoRedondoTv).first;
    final antes = tester.getRect(alvo);
    final vizinho = tester.getRect(find.byKey(const Key('vizinho')));
    expect(antes.size, const Size(60, 60));
    expect(find.text('Favoritar'), findsNothing);

    no.requestFocus();
    await tester.pumpAndSettle();
    expect(tester.getRect(alvo), antes);
    expect(tester.getRect(find.byKey(const Key('vizinho'))), vizinho);
    final nome = tester.getRect(find.text('Favoritar'));
    expect(nome.top, closeTo(antes.top + 72, 1));
    expect(nome.center.dx, closeTo(antes.center.dx, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sair (Ajustes e Voltar da Fire TV): o foco nasce em Cancelar; só "Sair" confirma', (tester) async {
    late BuildContext contexto;
    await tester.pumpWidget(
      montar(
        Builder(
          builder: (context) {
            contexto = context;
            return const SizedBox.expand();
          },
        ),
      ),
    );
    bool? resposta;
    unawaited(ConfirmarSaidaTv.mostrar(contexto).then((v) => resposta = v));
    await tester.pumpAndSettle();
    expect(find.text('Sair do Heisuca?'), findsOneWidget);
    // OK sem querer: cai no Cancelar e o app não fecha.
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(resposta, isFalse);

    unawaited(ConfirmarSaidaTv.mostrar(contexto).then((v) => resposta = v));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sair'));
    await tester.pumpAndSettle();
    expect(resposta, isTrue);
  });

  // Bancada da TV (25/11): "foco invisível" em todas as telas. O Semantics(excludeSemantics) por fora do detector de
  // foco apagava a marca "focado" e a ação de toque: o TalkBack e a bancada não sabiam onde estava o foco.
  testWidgets('Acessibilidade vê o foco e o toque do botão e do cartão', (tester) async {
    final semantica = tester.ensureSemantics();
    var tocou = 0;
    final noBotao = FocusNode();
    final noCartao = FocusNode();
    addTearDown(noBotao.dispose);
    addTearDown(noCartao.dispose);
    await tester.pumpWidget(
      montar(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BotaoTv(rotulo: 'Assistir', focusNode: noBotao, aoTocar: () => tocou++),
            CartaoTv(largura: 200, alturaDaArte: 300, titulo: 'Frieren', focusNode: noCartao, aoTocar: () => tocou++),
          ],
        ),
      ),
    );
    noBotao.requestFocus();
    await tester.pump();
    expect(
      tester.getSemantics(find.byType(BotaoTv)),
      containsSemantics(label: 'Assistir', isButton: true, isFocusable: true, isFocused: true, hasTapAction: true),
    );
    noCartao.requestFocus();
    await tester.pump();
    await tester.pump();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Frieren')),
      containsSemantics(label: 'Frieren', isButton: true, isFocusable: true, isFocused: true, hasTapAction: true),
    );
    semantica.dispose();
  });
}
