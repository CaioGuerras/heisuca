import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/design/cor_poster/cor_poster_cache.dart';
import 'package:heisuca/design/cor_poster/paleta_poster.dart';
import 'package:heisuca/design/cor_poster/temas_cor_poster.dart';
import 'package:heisuca/design/componentes/cartao.dart';
import 'package:heisuca/design/componentes/pilula_de_perfil.dart';
import 'package:heisuca/design/tema.dart';
import 'package:heisuca/features/casca/casca.dart';
import 'package:heisuca/features/inicio/destaque.dart';
import 'package:heisuca/features/inicio/fileira.dart';
import 'package:heisuca/features/inicio/modelo.dart';
import 'package:heisuca/features/inicio/tela_inicio.dart';
import 'package:heisuca/features/veu_do_topo.dart';

import '../../design/componentes/apoio.dart';

const _sonda = Key('sonda');

/// Uma "fileira" que só mostra a superfície que o tema entrega a quem está dentro da tela.
class _Sonda extends StatelessWidget {
  const _Sonda();
  @override
  Widget build(BuildContext context) => SizedBox(
    key: _sonda,
    height: 40,
    child: ColoredBox(color: TemaHeisuca.de(context).superficie),
  );
}

Color _superficieNaTela(WidgetTester tester) =>
    tester.widget<ColoredBox>(find.descendant(of: find.byKey(_sonda), matching: find.byType(ColoredBox))).color;

const _viagem = TituloEmDestaque(chave: 'a', titulo: 'A Viagem', anos: '2001');

void main() {
  final hashes = [
    for (final item in (jsonDecode(File('test/fixtures/cor_poster/blurhash_200.json').readAsStringSync()) as List))
      (item as Map<String, dynamic>)['primary'] as String,
  ];

  for (final tema in TemaHeisuca.todos) {
    testWidgets('${tema.nome}: destaque no topo, fileiras embaixo e a superfície neutra sem cor de pôster', (
      tester,
    ) async {
      await tester.pumpWidget(
        naTela(
          tema: tema,
          TelaInicio(destaques: const [_viagem], fileiras: const [_Sonda()], cores: CorPosterCache()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('A Viagem'), findsOneWidget);
      expect(find.byKey(_sonda), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(_sonda)).dy,
        greaterThan(tester.getBottomLeft(find.byType(Destaque)).dy - 0.5),
        reason: 'a primeira fileira começa depois do destaque',
      );
      expect(_superficieNaTela(tester), Color(PaletaPoster.neutra(TemasCorPoster.de(tema.nome)).superficie));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a cor do pôster do destaque tinge as superfícies de quem está na tela', (tester) async {
    final cores = CorPosterCache();
    final hash = hashes[0];
    await tester.pumpWidget(
      naTela(
        TelaInicio(
          destaques: [TituloEmDestaque(chave: 'a', titulo: 'A Viagem', hash: hash)],
          fileiras: const [_Sonda()],
          cores: cores,
        ),
      ),
    );
    final neutra = Color(PaletaPoster.neutra(TemasCorPoster.shikkoku).superficie);
    expect(_superficieNaTela(tester), neutra, reason: 'antes de a cor chegar a tela usa a superfície neutra');

    // A conta roda em outra thread: o relógio de verdade anda um pouco e a tela recebe o aviso no quadro seguinte.
    for (var volta = 0; volta < 200 && cores.ler(hash, TemasCorPoster.shikkoku) == null; volta++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    final paleta = cores.ler(hash, TemasCorPoster.shikkoku);
    expect(paleta, isNotNull);
    expect(_superficieNaTela(tester), Color(paleta!.superficie));
    expect(_superficieNaTela(tester), isNot(neutra));
    expect(tester.widget<Text>(find.text('A Viagem')).style!.color, TemaHeisuca.shikkoku.texto);
  });

  testWidgets('a primeira fileira cabe inteira entre o destaque e a barra de baixo', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final tela in const [Size(412, 914), Size(393, 852), Size(360, 800)]) {
      tester.view.physicalSize = tela;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      await tester.pumpWidget(
        naTela(
          TelaInicio(
            key: ValueKey(tela),
            destaques: const [_viagem],
            folgaInferior: Casca.reserva,
            cores: CorPosterCache(),
            fileiras: const [
              Fileira(
                dados: FileiraDoInicio(
                  chave: 'continuar',
                  titulo: 'Continuar assistindo',
                  formato: FormatoDoCartao.paisagem,
                  itens: [
                    ItemDaFileira(chave: '1', titulo: 'O Farol', subtitulo: 'T1:E2', progresso: 0.4, tempo: '32 min'),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final topoDaBarra = tela.height - 24 - Casca.reserva;
      expect(tester.getBottomLeft(find.byType(Cartao)).dy, lessThanOrEqualTo(topoDaBarra), reason: '$tela');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('o destaque respeita os limites em tela muito baixa e muito alta', (tester) async {
    Future<double> alturaEm(Size tela) async {
      tester.view.physicalSize = tela;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        naTela(TelaInicio(destaques: const [_viagem], fileiras: const [], cores: CorPosterCache())),
      );
      await tester.pumpAndSettle();
      return tester.getSize(find.byType(Destaque)).height;
    }

    addTearDown(tester.view.reset);
    expect(await alturaEm(const Size(400, 900)), lessThan(900 * TelaInicio.fracaoDoDestaque));
    expect(await alturaEm(const Size(400, 560)), TelaInicio.destaqueMinimo);
    expect(await alturaEm(const Size(400, 1400)), TelaInicio.destaqueMaximo);
  });

  testWidgets('enquanto os destaques carregam, o lugar deles fica guardado e as fileiras não sobem', (tester) async {
    await tester.pumpWidget(
      naTela(
        TelaInicio(
          destaques: const [],
          destaqueCarregando: true,
          noLugarDoDestaque: const Text('Não deu para carregar'),
          fileiras: const [_Sonda()],
          cores: CorPosterCache(),
        ),
      ),
    );
    expect(find.byType(Destaque), findsOneWidget);
    expect(find.text('Não deu para carregar'), findsNothing);
    expect(tester.getTopLeft(find.byKey(_sonda)).dy, greaterThanOrEqualTo(TelaInicio.destaqueMinimo));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sem destaque para mostrar, o aviso ocupa o topo e as fileiras continuam', (tester) async {
    await tester.pumpWidget(
      naTela(
        TelaInicio(
          destaques: const [],
          noLugarDoDestaque: const Text('Não deu para carregar'),
          fileiras: const [_Sonda()],
          aoBuscar: () {},
          cores: CorPosterCache(),
        ),
      ),
    );
    expect(find.byType(Destaque), findsNothing);
    expect(find.text('Não deu para carregar'), findsOneWidget);
    expect(find.byKey(_sonda), findsOneWidget);
    // O aviso começa abaixo do botão de busca, que continua no canto.
    expect(
      tester.getTopLeft(find.text('Não deu para carregar')).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.bySemanticsLabel('Buscar')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('o botão "Buscar" chama a busca, tem 48 de toque e some quando não há busca', (tester) async {
    final alca = tester.ensureSemantics();
    var buscas = 0;
    await tester.pumpWidget(
      naTela(
        TelaInicio(destaques: const [_viagem], fileiras: const [], aoBuscar: () => buscas++, cores: CorPosterCache()),
      ),
    );
    await tester.pumpAndSettle();
    final botao = find.bySemanticsLabel('Buscar');
    expect(botao, findsOneWidget);
    expect(tester.getSize(botao).shortestSide, greaterThanOrEqualTo(48));
    // O percurso do emulador acha o botão pela dica (sem a árvore de semântica) e exige que aceite toque.
    expect(find.byTooltip('Buscar').hitTestable(), findsOneWidget);
    await tester.tap(botao);
    await tester.pumpAndSettle();
    expect(buscas, 1);

    await tester.pumpWidget(
      naTela(TelaInicio(destaques: const [_viagem], fileiras: const [], cores: CorPosterCache())),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Buscar'), findsNothing);
    alca.dispose();
  });

  testWidgets('a pílula do perfil fica no topo, do lado oposto ao da busca, e recebe o toque', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var toques = 0;
    await tester.pumpWidget(
      naTela(
        TelaInicio(
          destaques: const [_viagem],
          fileiras: const [],
          aoBuscar: () {},
          perfil: PilulaDePerfil(nome: 'Marina', aoTocar: () => toques++),
          cores: CorPosterCache(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final pilula = tester.getRect(find.byType(PilulaDePerfil));
    final busca = tester.getRect(find.byTooltip('Buscar'));
    expect(pilula.left, lessThan(busca.left));
    expect(pilula.right, lessThanOrEqualTo(busca.left), reason: 'a pílula não entra debaixo da busca');
    expect(pilula.center.dy, closeTo(busca.center.dy, 1));
    expect(pilula.height, greaterThanOrEqualTo(48));

    await tester.tap(find.byType(PilulaDePerfil));
    expect(toques, 1);
  });

  testWidgets('nome longo e letra em 200%: a pílula encolhe e a tela não estoura', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      naTela(
        TelaInicio(
          destaques: const [_viagem],
          fileiras: const [],
          aoBuscar: () {},
          perfil: PilulaDePerfil(nome: 'Maria Antonieta das Neves', aoTocar: () {}),
          cores: CorPosterCache(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(MediaQuery.textScalerOf(tester.element(find.byType(TelaInicio))).scale(10), 20);

    expect(tester.takeException(), isNull);
    final pilula = tester.getRect(find.byType(PilulaDePerfil));
    expect(pilula.right, lessThanOrEqualTo(tester.getRect(find.byTooltip('Buscar')).left));
  });

  testWidgets('puxar para atualizar só existe quando a tela recebe o que fazer, e chama uma vez', (tester) async {
    var pedidos = 0;
    await tester.pumpWidget(
      naTela(
        TelaInicio(
          destaques: const [_viagem],
          fileiras: const [_Sonda()],
          aoAtualizar: () async => pedidos++,
          cores: CorPosterCache(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(RefreshIndicator), findsOneWidget);
    await tester.fling(find.byType(CustomScrollView), const Offset(0, 400), 1200);
    await tester.pumpAndSettle();
    expect(pedidos, 1);

    await tester.pumpWidget(
      naTela(TelaInicio(destaques: const [_viagem], fileiras: const [_Sonda()], cores: CorPosterCache())),
    );
    await tester.pumpAndSettle();
    expect(find.byType(RefreshIndicator), findsNothing);
  });

  testWidgets('letra em 200% e "remover animações": a tela monta sem estourar nos três temas', (tester) async {
    for (final tema in TemaHeisuca.todos) {
      await tester.pumpWidget(
        MaterialApp(
          theme: tema.paraMaterial(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 760),
              textScaler: TextScaler.linear(2.0),
              disableAnimations: true,
              padding: EdgeInsets.only(top: 32, bottom: 24),
            ),
            child: Scaffold(
              body: TelaInicio(
                destaques: const [
                  TituloEmDestaque(
                    chave: 'a',
                    titulo: 'A Viagem de Chihiro',
                    nota: '8,6',
                    anos: '2001',
                    generos: 'Animação, Fantasia, Família',
                    classificacao: 'L',
                    sinopse: 'Uma menina atravessa um mundo de espíritos para salvar os pais.',
                  ),
                ],
                fileiras: const [_Sonda()],
                aoBuscar: () {},
                cores: CorPosterCache(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: tema.nome);
    }
  });

  // O texto do destaque (título, nota, sinopse) não pode se misturar com o nome da pessoa e a busca.
  group('véu do topo sobre o destaque', () {
    const comTexto = TituloEmDestaque(
      chave: 'c',
      titulo: 'Uma viagem para lembrar',
      nota: '8,1',
      anos: '2001',
      generos: 'Animação, Fantasia',
      sinopse: 'Uma menina atravessa um túnel e chega a uma cidade onde só os espíritos moram.',
    );
    const semSinopse = TituloEmDestaque(chave: 'd', titulo: 'Outro', anos: '1999');

    Future<ScrollController> abrir(WidgetTester tester, {double letra = 1}) async {
      tester.view.physicalSize = const Size(412, 914);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = letra;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final controle = ScrollController();
      addTearDown(controle.dispose);
      await tester.pumpWidget(
        naTela(
          TelaInicio(
            destaques: const [comTexto, semSinopse],
            fileiras: const [SizedBox(height: 2000)],
            aoBuscar: () {},
            perfil: PilulaDePerfil(nome: 'Marina', aoTocar: () {}),
            controle: controle,
            cores: CorPosterCache(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return controle;
    }

    double barra(WidgetTester tester) => VeuDoTopo.forcaNaTela(tester.element(find.byType(VeuDoTopo)));
    double fundoDosBotoes(WidgetTester tester) => tester.getRect(find.byTooltip('Buscar')).bottom;

    for (final letra in [1.0, 2.0]) {
      testWidgets('letra em ${(letra * 100).round()}%: a barra entra antes de o título chegar aos botões', (
        tester,
      ) async {
        final controle = await abrir(tester, letra: letra);
        final titulo = find.text(comTexto.titulo);
        final ateEncostar = tester.getRect(titulo).top - fundoDosBotoes(tester);
        expect(ateEncostar, greaterThan(100), reason: 'parada, a tela tem a arte entre os botões e o texto');

        controle.jumpTo(ateEncostar - 100);
        await tester.pumpAndSettle();
        expect(barra(tester), 0, reason: 'só a arte passou por baixo dos botões');

        controle.jumpTo(ateEncostar);
        await tester.pump();
        expect(barra(tester), 1, reason: 'o título encostou nos botões: nem um quadro sem a barra');

        controle.jumpTo(0);
        await tester.pumpAndSettle();
        expect(barra(tester), 0);
      });
    }

    testWidgets('trocou de título: o ponto da barra acompanha o texto do título à frente', (tester) async {
      final controle = await abrir(tester);
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1200);
      await tester.pumpAndSettle();
      final ateEncostar = tester.getRect(find.text(semSinopse.titulo)).top - fundoDosBotoes(tester);

      controle.jumpTo(ateEncostar - 80);
      await tester.pumpAndSettle();
      expect(barra(tester), 0, reason: 'este título não tem sinopse: o texto começa mais embaixo');
      controle.jumpTo(ateEncostar);
      await tester.pumpAndSettle();
      expect(barra(tester), 1);
    });

    testWidgets('letra em 200%: o título do destaque aparece em duas linhas inteiras', (tester) async {
      await abrir(tester, letra: 2);
      final titulo = tester.renderObject<RenderParagraph>(find.text(comTexto.titulo));
      final linhas = titulo.getMaxIntrinsicHeight(titulo.size.width);
      expect(titulo.size.height, greaterThanOrEqualTo(linhas), reason: 'a caixa corta a segunda linha');
      expect(tester.takeException(), isNull);
    });
  });
}
