import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/design/tema.dart';
import 'package:heisuca/features/veu_do_topo.dart';

import 'componentes/apoio.dart';

/// Lista com o véu por cima, como na Início (limite = fim do destaque) e na Explorar (limite 0).
Widget _tela({double limite = 0, TemaHeisuca tema = TemaHeisuca.shikkoku}) => naTela(
  SizedBox(
    width: 400,
    height: 600,
    child: AreaDoVeu(
      limite: limite,
      child: Stack(
        children: [
          ListView(
            children: [
              for (var i = 0; i < 40; i++)
                SizedBox(
                  height: 80,
                  // Fileira horizontal: rolar para o lado não pode acender a barra.
                  child: ListView(
                    key: ValueKey('fileira-$i'),
                    scrollDirection: Axis.horizontal,
                    children: [for (var j = 0; j < 10; j++) SizedBox(width: 120, child: Text('$i-$j'))],
                  ),
                ),
            ],
          ),
          const VeuDoTopo(),
        ],
      ),
    ),
  ),
  tema: tema,
);

/// 0 = sem barra; 1 = barra inteira.
double _opacidadeDaBarra(WidgetTester tester) => VeuDoTopo.forcaNaTela(tester.element(find.byType(VeuDoTopo)));

void main() {
  for (final tema in [...TemaHeisuca.todos, ...TemaHeisuca.doKids]) {
    testWidgets('barra some no topo e aparece quando o conteúdo passa por baixo (${tema.nome})', (tester) async {
      await tester.pumpWidget(_tela(tema: tema));
      expect(_opacidadeDaBarra(tester), 0);

      await tester.drag(find.byKey(const ValueKey('fileira-1')), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(_opacidadeDaBarra(tester), 1);

      await tester.drag(find.byKey(const ValueKey('fileira-3')), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(_opacidadeDaBarra(tester), 0);
    });
  }

  testWidgets('na Início, a barra só aparece depois do destaque', (tester) async {
    await tester.pumpWidget(_tela(limite: 300));
    await tester.drag(find.byKey(const ValueKey('fileira-1')), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(_opacidadeDaBarra(tester), 0, reason: 'ainda sobre a arte do destaque');

    await tester.drag(find.byKey(const ValueKey('fileira-4')), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(_opacidadeDaBarra(tester), 1);
  });

  testWidgets('rolar uma fileira para o lado não acende a barra', (tester) async {
    await tester.pumpWidget(_tela());
    await tester.drag(find.byKey(const ValueKey('fileira-1')), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(_opacidadeDaBarra(tester), 0);
  });

  group('sem faixa cortada e sem atraso', () {
    /// Conteúdo claro por baixo do véu, que começa em [inicio] e passa a perder de vista.
    Future<ScrollController> abrir(WidgetTester tester, {required double inicio, required double limite}) async {
      final controle = ScrollController();
      addTearDown(controle.dispose);
      await tester.pumpWidget(
        naTela(
          RepaintBoundary(
            key: const ValueKey('foto'),
            child: SizedBox(
              width: 400,
              height: 600,
              child: AreaDoVeu(
                limite: limite,
                child: Stack(
                  children: [
                    ListView(
                      controller: controle,
                      children: [
                        SizedBox(height: inicio),
                        const ColoredBox(color: Colors.white, child: SizedBox(height: 3000)),
                      ],
                    ),
                    const VeuDoTopo(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      return controle;
    }

    testWidgets('o conteúdo chegou aos botões: a barra já está inteira no mesmo quadro', (tester) async {
      final controle = await abrir(tester, inicio: 300, limite: 200);
      controle.jumpTo(200);
      await tester.pump();
      expect(_opacidadeDaBarra(tester), 1);
    });

    testWidgets('a barra cresce com o dedo, sem saltar', (tester) async {
      final controle = await abrir(tester, inicio: 300, limite: 200);
      var antes = 0.0;
      for (var rolou = 150.0; rolou <= 210; rolou += 4) {
        controle.jumpTo(rolou);
        await tester.pump();
        final agora = _opacidadeDaBarra(tester);
        expect(agora, inInclusiveRange(antes, antes + 0.25), reason: 'em $rolou');
        antes = agora;
      }
      expect(antes, 1);
    });

    testWidgets('a borda de baixo se desfaz: nenhuma linha tem corte seco', (tester) async {
      final controle = await abrir(tester, inicio: 0, limite: 0);
      controle.jumpTo(400);
      await tester.pumpAndSettle();
      final foto = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('foto')));
      final claro = await tester.runAsync(() async {
        final imagem = await foto.toImage();
        final dados = (await imagem.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        final linhas = [for (var y = 0; y < 200; y++) dados.getUint8((y * imagem.width + 200) * 4)];
        imagem.dispose();
        return linhas;
      });
      expect(claro!.first, lessThan(110), reason: 'atrás dos botões, o papel cobre o conteúdo');
      expect(claro.last, 255, reason: 'mais embaixo, o conteúdo aparece inteiro');
      var maiorSalto = 0;
      for (var y = 1; y < claro.length; y++) {
        maiorSalto = math.max(maiorSalto, (claro[y] - claro[y - 1]).abs());
      }
      expect(maiorSalto, lessThan(25), reason: 'de uma linha para a outra a luz muda aos poucos');
    });

    testWidgets('o ponto da barra mudou com a tela parada: ela se ajusta', (tester) async {
      final controle = await abrir(tester, inicio: 300, limite: 200);
      controle.jumpTo(150);
      await tester.pump();
      expect(_opacidadeDaBarra(tester), 0);
      await abrir(tester, inicio: 300, limite: 100);
      await tester.pump();
      expect(_opacidadeDaBarra(tester), 1);
    });
  });

  // Girar o tablet ou o conteúdo chegar muda o tamanho da lista durante a montagem da tela. A rolagem
  // avisa ali mesmo, no meio do layout, quando a barra ainda não pode pedir outro desenho.
  group('a lista mudou de tamanho', () {
    late StateSetter trocar;
    late int itens;

    Future<ScrollController> abrir(WidgetTester tester) async {
      final controle = ScrollController();
      addTearDown(controle.dispose);
      itens = 40;
      await tester.pumpWidget(
        naTela(
          SizedBox(
            width: 400,
            height: 600,
            child: AreaDoVeu(
              child: Stack(
                children: [
                  StatefulBuilder(
                    builder: (_, set) {
                      trocar = set;
                      return ListView(
                        key: const ValueKey('lista'),
                        controller: controle,
                        children: [for (var i = 0; i < itens; i++) SizedBox(height: 80, child: Text('$i'))],
                      );
                    },
                  ),
                  const VeuDoTopo(),
                ],
              ),
            ),
          ),
        ),
      );
      return controle;
    }

    testWidgets('parada, e passou do fim: volta sem erro, e a barra fica inteira', (tester) async {
      final controle = await abrir(tester);
      expect(_opacidadeDaBarra(tester), 0);

      // O layout corrige a posição sem aviso; aqui ela já chega corrigida, além do novo fim.
      trocar(() => itens = 10);
      controle.position.correctPixels(300);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(controle.offset, 200);
      expect(_opacidadeDaBarra(tester), 1);
    });

    testWidgets('parada, e coube na tela: a barra some, mesmo sem aviso de rolagem', (tester) async {
      final controle = await abrir(tester);
      controle.jumpTo(300);
      await tester.pump();
      expect(_opacidadeDaBarra(tester), 1);

      trocar(() => itens = 3);
      await tester.pumpAndSettle();
      expect(controle.offset, 0);
      expect(_opacidadeDaBarra(tester), 0);
    });
  });

  testWidgets('sem AreaDoVeu fica só o degradê da barra de status', (tester) async {
    await tester.pumpWidget(naTela(const SizedBox(width: 400, height: 600, child: Stack(children: [VeuDoTopo()]))));
    expect(find.byKey(const ValueKey('veu-do-topo-barra')), findsNothing);
  });

  testWidgets('a barra não recebe toque', (tester) async {
    var tocou = false;
    await tester.pumpWidget(
      naTela(
        SizedBox(
          width: 400,
          height: 600,
          child: AreaDoVeu(
            child: Stack(
              children: [
                Positioned.fill(child: GestureDetector(onTap: () => tocou = true)),
                const VeuDoTopo(),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(200, 10));
    expect(tocou, isTrue);
  });
}
