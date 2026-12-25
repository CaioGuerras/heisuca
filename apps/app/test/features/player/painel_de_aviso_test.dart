import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/design/componentes/botao.dart';
import 'package:heisuca/features/player/painel_de_aviso.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/utils/dialogs.dart';

typedef _Tela = ({String nome, Size tamanho, double letra});

const _telas = <_Tela>[
  (nome: 'deitada', tamanho: Size(914, 412), letra: 1),
  (nome: 'deitada baixa com letra grande', tamanho: Size(640, 320), letra: 1.3),
  (nome: 'em pé', tamanho: Size(412, 914), letra: 1),
  (nome: 'em pé pequena com letra grande', tamanho: Size(360, 640), letra: 1.3),
  (nome: 'deitada com a maior letra', tamanho: Size(914, 412), letra: 2),
];

void main() {
  setUp(() => LocaleSettings.setLocale(AppLocale.pt));

  Future<BuildContext> abrir(WidgetTester tester, _Tela tela) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = tela.tamanho;
    addTearDown(tester.view.reset);
    late BuildContext anfitriao;
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          builder: (context, filho) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(tela.letra)),
            child: filho!,
          ),
          home: Builder(
            builder: (context) {
              anfitriao = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    return anfitriao;
  }

  Future<UnplayableMediaAction> lento(BuildContext context, {String? alternativa = '720p'}) =>
      showUnplayableMediaDialog(
        context,
        formatReason: 'HEVC 10-bit em 4K',
        cause: UnplayableMediaCause.slowDeliveryOrDevice,
        alternativeResolution: alternativa,
      );

  Future<UnplayableMediaAction> semSuporte(BuildContext context, {String? alternativa = '1080p'}) =>
      showUnplayableMediaDialog(context, formatReason: 'HEVC 10-bit em 4K', alternativeResolution: alternativa);

  for (final tela in _telas) {
    testWidgets('${tela.nome}: os botões cabem inteiros e o texto se lê até o fim', (tester) async {
      final context = await abrir(tester, tela);
      final resposta = semSuporte(context);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final area = Offset.zero & tela.tamanho;
      final botoes = find.byType(Botao);
      expect(botoes, findsNWidgets(3));
      for (var i = 0; i < 3; i++) {
        final botao = tester.getRect(botoes.at(i));
        expect(area.contains(botao.topLeft) && area.contains(botao.bottomRight - const Offset(1, 1)), isTrue);
      }

      final janela = tester.getRect(find.byType(SingleChildScrollView));
      final detalhe = find.text('Formato: HEVC 10-bit em 4K');
      await tester.ensureVisible(detalhe);
      await tester.pumpAndSettle();
      expect(tester.getRect(detalhe).bottom, lessThanOrEqualTo(janela.bottom + 0.5));

      await tester.tap(find.text('Voltar'));
      await tester.pumpAndSettle();
      expect(await resposta, UnplayableMediaAction.back);
    });
  }

  // A janela flutuante do Android num Pixel 6: 316×178 px a 210 dpi, com a barra de status ainda contada na transição.
  testWidgets('janela flutuante: o aviso não estoura, e os botões voltam quando ela cresce', (tester) async {
    final context = await abrir(tester, (nome: 'flutuante', tamanho: const Size(241, 136), letra: 1));
    tester.view.padding = const FakeViewPadding(top: 27);
    final resposta = lento(context, alternativa: null);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final titulo = tester.getRect(find.text('O vídeo está chegando devagar'));
    expect((Offset.zero & const Size(241, 136)).overlaps(titulo), isTrue);
    expect(titulo.left, greaterThanOrEqualTo(0));
    expect(titulo.right, lessThanOrEqualTo(241));

    tester.view
      ..padding = FakeViewPadding.zero
      ..physicalSize = const Size(914, 412);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final nome in ['Continuar assim', 'Voltar']) {
      expect(find.text(nome).hitTestable(), findsOneWidget);
    }
    await tester.tap(find.text('Continuar assim'));
    await tester.pumpAndSettle();
    expect(await resposta, UnplayableMediaAction.tryAnyway);
  });

  testWidgets('tela dividida baixa: tudo rola e dá para tocar em cada botão', (tester) async {
    final context = await abrir(tester, (nome: 'dividida', tamanho: const Size(412, 200), letra: 1.3));
    final resposta = semSuporte(context);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Voltar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voltar'));
    await tester.pumpAndSettle();
    expect(await resposta, UnplayableMediaAction.back);
  });

  testWidgets('deitada, fica à direita de cima a baixo e deixa a cena à vista', (tester) async {
    final context = await abrir(tester, _telas.first);
    final resposta = lento(context);
    await tester.pumpAndSettle();

    final painel = tester.getRect(
      find.descendant(of: find.byType(PainelDeAviso), matching: find.byType(Material)).first,
    );
    expect(painel.right, 914);
    expect(painel.top, 0);
    expect(painel.bottom, 412);
    expect(painel.left, greaterThan(914 / 2));

    await tester.tap(find.text('Continuar assim'));
    await tester.pumpAndSettle();
    await resposta;
  });

  testWidgets('em pé, sobe de baixo na largura toda', (tester) async {
    final context = await abrir(tester, _telas[2]);
    final resposta = lento(context);
    await tester.pumpAndSettle();

    final painel = tester.getRect(
      find.descendant(of: find.byType(PainelDeAviso), matching: find.byType(Material)).first,
    );
    expect(painel.bottom, 914);
    expect(painel.width, 412);
    expect(painel.top, greaterThan(914 * 0.29));

    await tester.tap(find.text('Continuar assim'));
    await tester.pumpAndSettle();
    await resposta;
  });

  testWidgets('lento com versão mais leve: diz qual e troca', (tester) async {
    final context = await abrir(tester, _telas.first);
    final resposta = lento(context);
    await tester.pumpAndSettle();

    expect(find.text('O vídeo está chegando devagar'), findsOneWidget);
    expect(find.text('Em 720p ele deve seguir sem parar.'), findsOneWidget);
    expect(find.textContaining('HEVC'), findsNothing);
    expect(find.byType(Botao), findsNWidgets(2));

    await tester.tap(find.text('Trocar para 720p'));
    await tester.pumpAndSettle();
    expect(await resposta, UnplayableMediaAction.playVersion);
  });

  testWidgets('lento sem versão mais leve: não promete troca', (tester) async {
    final context = await abrir(tester, _telas.first);
    final resposta = lento(context, alternativa: null);
    await tester.pumpAndSettle();

    expect(find.textContaining('Trocar'), findsNothing);
    expect(find.text('Voltar'), findsOneWidget);
    await tester.tap(find.text('Continuar assim'));
    await tester.pumpAndSettle();
    expect(await resposta, UnplayableMediaAction.tryAnyway);
  });

  testWidgets('versão sem resolução conhecida aparece pelo número', (tester) async {
    final context = await abrir(tester, _telas.first);
    final resposta = semSuporte(context, alternativa: '2');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tocar versão 2'));
    await tester.pumpAndSettle();
    expect(await resposta, UnplayableMediaAction.playVersion);
  });

  testWidgets('tocar fora não fecha; o voltar do aparelho sai do vídeo', (tester) async {
    final context = await abrir(tester, _telas.first);
    final resposta = lento(context);
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(40, 200));
    await tester.pumpAndSettle();
    expect(find.byType(PainelDeAviso), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(await resposta, UnplayableMediaAction.back);
  });

  testWidgets('os avisos do servidor cabem na tela baixa e fecham', (tester) async {
    final context = await abrir(tester, _telas[1]);
    for (final avisar in [
      showPlaybackNotAllowedDialog,
      showServerLimitDialog,
      showMediaUnreadableDialog,
      showServerBusyDialog,
    ]) {
      final fechou = avisar(context);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.getRect(find.byType(Botao)).bottom, lessThanOrEqualTo(320));
      await tester.tap(find.text('Fechar'));
      await tester.pumpAndSettle();
      await fechou;
    }
  });
}
