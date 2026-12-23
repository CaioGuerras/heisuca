import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_home_screen.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_inicio_fileiras.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/media_item.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/utils/platform_detector.dart';

import '../test_helpers/heisuca_p3_fixture.dart';
import '../test_helpers/prefs.dart';

/// O Início da TV no desenho do app da Samsung: medidas da tela e o caminho do controle.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HeisucaP3Fixture fixture;
  late int menusAbertos;

  setUp(() async {
    resetSharedPreferencesForTest();
    await LocaleSettings.setLocale(AppLocale.pt);
    TvDetectionService.debugSetTvOverride(true);
    fixture = HeisucaP3Fixture();
    await fixture.initialize(settings.ThemeMode.dark);
    menusAbertos = 0;
  });

  tearDown(() {
    TvDetectionService.debugSetTvOverride(null);
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  final continuar = [
    MediaItem.jellyfin(
      id: 'ep-1',
      serverId: 'srv-1',
      kind: MediaKind.episode,
      title: 'O fim da jornada',
      grandparentTitle: 'Frieren',
      parentIndex: 1,
      index: 9,
      year: 2023,
      contentRating: 'BR-12',
      summary: 'Sinopse do episódio.',
      durationMs: 24 * 60000,
      viewOffsetMs: 12 * 60000,
    ),
    for (var n = 2; n <= 6; n++)
      MediaItem.jellyfin(
        id: 'filme-$n',
        serverId: 'srv-1',
        kind: MediaKind.movie,
        title: 'Filme $n',
        year: 2000 + n,
        durationMs: 90 * 60000,
        viewOffsetMs: 10 * 60000,
      ),
  ];

  Future<HeisucaTvHomeScreenState> montar(
    WidgetTester tester, {
    List<MediaItem>? itens,
    Size tela = const Size(1920, 1080),
    double letra = 1,
  }) async {
    tester.view.physicalSize = tela;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      fixture.wrap(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(letra)),
            child: child!,
          ),
          home: Scaffold(
            body: HeisucaTvHomeScreen(continueWatchingItems: itens ?? continuar, onOpenMenu: () => menusAbertos++),
          ),
        ),
      ),
    );
    // As fileiras do acervo passam pelo cache em disco: tempo de verdade, não o do relógio do teste.
    for (var i = 0; i < 40 && find.text('Séries').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(find.text('Filmes'), findsOneWidget);
    expect(find.text('Séries'), findsOneWidget);
    return tester.state<HeisucaTvHomeScreenState>(find.byType(HeisucaTvHomeScreen));
  }

  Future<void> tecla(WidgetTester tester, LogicalKeyboardKey tecla, [int vezes = 1]) async {
    for (var i = 0; i < vezes; i++) {
      await tester.sendKeyEvent(tecla);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
    }
  }

  Finder cartoes(String fileira) => find.descendant(
    of: find.byWidgetPredicate((w) => w is HeisucaTvMediaRow && w.title == fileira),
    matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_CartaoDoInicio'),
  );

  HeisucaTvMediaRowState fileira(WidgetTester tester, String titulo) =>
      tester.state(find.byWidgetPredicate((w) => w is HeisucaTvMediaRow && w.title == titulo));

  bool visivel(WidgetTester tester, Finder alvo) => tester
      .widgetList<AnimatedOpacity>(find.ancestor(of: alvo, matching: find.byType(AnimatedOpacity)))
      .every((w) => w.opacity == 1);

  testWidgets('a primeira fileira já aparece inteira, e a próxima desponta embaixo', (tester) async {
    await montar(tester);

    // Medidas do app da Samsung em 1920 × 1080.
    expect(tester.getTopLeft(find.text('Continuar assistindo')).dy, closeTo(626, 1));
    final primeiro = tester.getRect(cartoes('Continuar assistindo').first);
    expect(primeiro.topLeft, offsetMoreOrLessEquals(const Offset(96, 682), epsilon: 1));
    expect(primeiro.width, 384);
    expect(primeiro.top + HeisucaTvMediaRow.alturaDaArte, lessThanOrEqualTo(898 + 1));
    final segundo = tester.getRect(cartoes('Continuar assistindo').at(1));
    expect(segundo.left - primeiro.right, 40);

    final proxima = tester.getTopLeft(find.text('Filmes'));
    expect(proxima.dy, closeTo(1004, 1));

    // Botões e marca nos lugares da Samsung.
    final assistir = tester.getRect(find.byKey(const Key('heisuca-tv-hero-play')));
    expect(assistir.topLeft, offsetMoreOrLessEquals(const Offset(96, 490), epsilon: 1));
    expect(assistir.height, 60);
    final marca = tester.getRect(find.byKey(const Key('heisuca-tv-marca')));
    expect(marca.right, closeTo(1920 - 96, 1));
    expect(marca.top, closeTo(56, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('abre em cima do que a pessoa está vendo, com nome da série e botão Continuar', (tester) async {
    final tela = await montar(tester);
    expect(tela.heroPlayFocusNode.hasPrimaryFocus, isTrue);
    expect(
      find.descendant(of: find.byKey(const Key('heisuca-tv-hero-play')), matching: find.text('Continuar')),
      findsOneWidget,
    );
    // Ano, duração e a idade na caixinha.
    expect(find.textContaining('2023 · 24 min · ', findRichText: true), findsOneWidget);
    final idade = tester.widget<Container>(find.ancestor(of: find.text('12'), matching: find.byType(Container)).first);
    expect((idade.decoration! as BoxDecoration).border, isNotNull);
    expect(find.text('Sinopse do episódio.'), findsOneWidget);
  });

  testWidgets('o título da fileira fica claro só na fileira em foco', (tester) async {
    await montar(tester);
    Color cor(String titulo) => tester
        .renderObject<RenderParagraph>(find.descendant(of: find.text(titulo), matching: find.byType(RichText)))
        .text
        .style!
        .color!;
    final apagado = cor('Continuar assistindo');
    expect(cor('Filmes'), apagado);

    await tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(cor('Continuar assistindo'), isNot(apagado));
    expect(cor('Continuar assistindo').computeLuminance(), greaterThan(apagado.computeLuminance()));
    expect(cor('Filmes'), apagado);

    await tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(cor('Filmes'), isNot(apagado));
  });

  testWidgets('sem nada pela metade, o botão diz Assistir e as fileiras do acervo sobem', (tester) async {
    await montar(tester, itens: const []);
    expect(find.text('Continuar assistindo'), findsNothing);
    expect(find.text('Assistir'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Filmes')).dy, closeTo(626, 1));
  });

  testWidgets('↓ entra na fileira, → troca a obra do alto e ↑ volta aos botões com ela', (tester) async {
    final tela = await montar(tester);
    final botoes = find.byKey(const Key('heisuca-tv-hero-play'));
    expect(visivel(tester, botoes), isTrue);

    await tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(fileira(tester, 'Continuar assistindo').temFoco, isTrue);
    expect(find.text('T1:E9 · restam 12 min'), findsOneWidget);
    expect(visivel(tester, botoes), isFalse, reason: 'na fileira, os botões dão lugar à dica');
    expect(find.text('Segure '), findsOneWidget);

    await tecla(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('2002 · 1 h 30 min'), findsOneWidget, reason: 'o alto segue o cartão em foco');

    await tecla(tester, LogicalKeyboardKey.arrowUp);
    expect(tela.heroPlayFocusNode.hasPrimaryFocus, isTrue);
    expect(find.text('2002 · 1 h 30 min'), findsOneWidget, reason: 'os botões valem para o cartão de onde ela saiu');
    expect(visivel(tester, botoes), isTrue);
  });

  testWidgets('uma fileira por vez, no mesmo lugar da tela, e cada uma lembra a coluna', (tester) async {
    await montar(tester);
    await tecla(tester, LogicalKeyboardKey.arrowDown);
    await tecla(tester, LogicalKeyboardKey.arrowRight, 2);
    final antes = tester.getTopLeft(find.text('Continuar assistindo')).dy;

    await tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(fileira(tester, 'Filmes').temFoco, isTrue);
    expect(tester.getTopLeft(find.text('Filmes')).dy, closeTo(antes, 1));

    await tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(fileira(tester, 'Séries').temFoco, isTrue);
    expect(tester.getTopLeft(find.text('Séries')).dy, closeTo(antes, 1), reason: 'a última também sobe até o topo');

    await tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(fileira(tester, 'Séries').temFoco, isTrue, reason: 'acabou: o foco não se perde');

    await tecla(tester, LogicalKeyboardKey.arrowUp, 2);
    expect(fileira(tester, 'Continuar assistindo').temFoco, isTrue);
    expect(fileira(tester, 'Continuar assistindo').itemEmFoco?.id, 'filme-3');
    expect(tester.getTopLeft(find.text('Continuar assistindo')).dy, closeTo(antes, 1));
  });

  testWidgets('da quarta coluna em diante o cartão em foco para no mesmo lugar', (tester) async {
    await montar(tester);
    await tecla(tester, LogicalKeyboardKey.arrowDown);
    double focado() {
      final estado = fileira(tester, 'Continuar assistindo');
      final alvo = cartoes('Continuar assistindo').evaluate().firstWhere(
        (e) => find
            .descendant(of: find.byElementPredicate((x) => identical(x, e)), matching: find.byType(Text))
            .evaluate()
            .any(
              (t) => (t.widget as Text).data == nomeDaObraTv(estado.itemEmFoco!) && (t.widget as Text).maxLines == 1,
            ),
      );
      return tester.getTopLeft(find.byElementPredicate((x) => identical(x, alvo))).dx;
    }

    expect(focado(), closeTo(96, 1));
    await tecla(tester, LogicalKeyboardKey.arrowRight, 2);
    expect(focado(), closeTo(96 + 2 * 424, 1));
    await tecla(tester, LogicalKeyboardKey.arrowRight);
    expect(focado(), closeTo(96 + 2 * 424, 1));
    await tecla(tester, LogicalKeyboardKey.arrowRight, 5);
    expect(fileira(tester, 'Continuar assistindo').itemEmFoco?.id, 'filme-6', reason: 'para no último cartão');
  });

  testWidgets('← no primeiro cartão ou no primeiro botão abre o menu; segurar ← não', (tester) async {
    await montar(tester);
    await tecla(tester, LogicalKeyboardKey.arrowLeft);
    expect(menusAbertos, 1);

    await tecla(tester, LogicalKeyboardKey.arrowDown);
    await tecla(tester, LogicalKeyboardKey.arrowRight);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(fileira(tester, 'Continuar assistindo').itemEmFoco?.id, 'ep-1');
    expect(menusAbertos, 1, reason: 'quem segura a seta para no primeiro cartão');

    await tecla(tester, LogicalKeyboardKey.arrowLeft);
    expect(menusAbertos, 2);
  });

  testWidgets('os botões andam em linha: Continuar, Favoritar e Detalhes; ↑ chega ao avatar', (tester) async {
    final tela = await montar(tester);
    await tecla(tester, LogicalKeyboardKey.arrowRight);
    expect(tela.heroListaFocusNode.hasPrimaryFocus, isTrue);
    expect(find.text('Favoritar'), findsOneWidget);
    await tecla(tester, LogicalKeyboardKey.arrowRight, 2);
    expect(tela.heroDetailsFocusNode.hasPrimaryFocus, isTrue);
    expect(find.text('Detalhes'), findsOneWidget);
    await tecla(tester, LogicalKeyboardKey.arrowUp);
    expect(tela.avatarFocusNode.hasFocus, isTrue);
    await tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(tela.heroPlayFocusNode.hasPrimaryFocus, isTrue);
  });

  testWidgets('voltar ao topo devolve o destaque e o foco no primeiro botão', (tester) async {
    final tela = await montar(tester);
    await tecla(tester, LogicalKeyboardKey.arrowDown, 3);
    expect(tela.isAtHeroDestaque, isFalse);
    tela.scrollToDestaqueAndFocus();
    await tester.pumpAndSettle();
    expect(tela.isAtHeroDestaque, isTrue);
    expect(find.text('Sinopse do episódio.'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Continuar assistindo')).dy, closeTo(626, 1));
  });

  testWidgets('letra grande e 960 × 540 não estouram nem cobrem os botões', (tester) async {
    await montar(tester, tela: const Size(960, 540), letra: 1.3);
    expect(tester.takeException(), isNull);
    final assistir = tester.getRect(find.byKey(const Key('heisuca-tv-hero-play')));
    final sinopse = tester.getRect(find.text('Sinopse do episódio.'));
    final titulo = tester.getRect(find.text('Continuar assistindo'));
    expect(sinopse.bottom, lessThanOrEqualTo(assistir.top));
    expect(assistir.bottom, lessThanOrEqualTo(titulo.top));
  });
}
