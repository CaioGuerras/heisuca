import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/heisuca/heisuca_brand_colors.dart';

import 'package:package_info_plus/package_info_plus.dart';

import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/media_item.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/services/device_performance.dart';
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/utils/media_image_helper.dart';
import 'package:heisuca/utils/platform_detector.dart';

import 'package:heisuca/heisuca/tv/heisuca_tv_header.dart';
import 'package:heisuca/heisuca/heisuca_logo.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_menu.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_home_screen.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_title_screen.dart';
import 'package:heisuca/features/titulo/modelo.dart';
import 'package:heisuca/features/titulo/tela_titulo_tv.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_settings_screen.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_back_handler.dart';
import 'package:heisuca/heisuca/heisuca_opening_splash.dart';

import '../test_helpers/heisuca_p3_fixture.dart';
import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HeisucaP3Fixture fixture;

  setUpAll(() async {
    PackageInfo.setMockInitialValues(
      appName: 'Heisuca',
      packageName: 'app.heisuca.player.teste.home',
      version: '2.0.34',
      buildNumber: '2036',
      buildSignature: '',
    );
  });

  setUp(() async {
    resetSharedPreferencesForTest();
    await LocaleSettings.setLocale(AppLocale.pt);
    TvDetectionService.debugSetTvOverride(true);
    fixture = HeisucaP3Fixture();
    await fixture.initialize(settings.ThemeMode.dark);
  });

  tearDown(() {
    TvDetectionService.debugSetTvOverride(null);
  });

  group('TV-1 G1: Telas de TV no Modelo A', () {
    for (final variante in [CgflixThemeVariant.isis, CgflixThemeVariant.sumi]) {
      testWidgets('Marca oficial acompanha o tema $variante sem ampliar o cabeçalho', (tester) async {
        final tema = cgflixAppTheme(variante);
        await tester.pumpWidget(
          MaterialApp(
            theme: tema,
            home: Scaffold(
              body: HeisucaTvHeader(onOpenMenu: () {}, padding: EdgeInsets.zero),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
        final loader = svg.bytesLoader as SvgAssetLoader;
        expect(loader.assetName, 'assets/heisuca/marca_site_shikkoku.svg');
        expect((loader.colorMapper! as HeisucaBrandColors).palette, tema.extension<CgflixPalette>());
        expect(tester.getSize(find.byType(HeisucaTvHeader)).height, 64);
        expect(find.byType(FocusableActionDetector), findsOneWidget, reason: 'só o avatar recebe foco');
      });
    }

    testWidgets('G1.1 Navegação: avatar no topo esquerdo e menu abre/fecha', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      addTearDown(() => unawaited(tester.binding.setSurfaceSize(null)));

      var selectedDestination = '';
      await tester.pumpWidget(
        fixture.wrap(
          MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  HeisucaTvHeader(
                    onOpenMenu: () {
                      showDialog(
                        context: tester.element(find.byType(Scaffold)),
                        builder: (ctx) => HeisucaTvMenu(
                          onSelectDestination: (dest) {
                            selectedDestination = dest;
                            Navigator.of(ctx).pop();
                          },
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Avatar e Logo HEISUCA visíveis no topo
      expect(find.byType(HeisucaTvHeader), findsOneWidget);
      expect(find.byType(HeisucaLogo), findsOneWidget);
      expect(find.text('HEISUCA'), findsNothing);
      expect(tester.getSize(find.byType(HeisucaLogo)).height, lessThanOrEqualTo(64));
      expect(find.descendant(of: find.byType(HeisucaLogo), matching: find.byType(Focus)), findsNothing);

      // Foca o avatar e ativa
      final avatarFinder = find.byKey(const Key('heisuca-tv-avatar-button'));
      expect(avatarFinder, findsOneWidget);
      await tester.tap(avatarFinder);
      await tester.pumpAndSettle();

      // Menu aberto: perfil + itens
      expect(find.byType(HeisucaTvMenu), findsOneWidget);
      expect(find.text('Trocar perfil'), findsOneWidget);
      expect(find.text('Início'), findsOneWidget);
      expect(find.text('Filmes'), findsOneWidget);
      expect(find.text('Séries'), findsOneWidget);
      expect(find.text('Animes'), findsOneWidget);
      expect(find.text('Buscar'), findsOneWidget);
      expect(find.text('Ajustes'), findsOneWidget);

      // Clicar em Filmes
      await tester.tap(find.text('Filmes'));
      await tester.pumpAndSettle();
      expect(selectedDestination, 'Filmes');
      expect(find.byType(HeisucaTvMenu), findsNothing);
    });

    testWidgets('G1.1b Menu do avatar anda só com D-Pad: foco em Início, desce até Buscar e abre', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      addTearDown(() => unawaited(tester.binding.setSurfaceSize(null)));

      var selectedDestination = '';
      await tester.pumpWidget(
        fixture.wrap(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  autofocus: true,
                  onPressed: () => showDialog(
                    context: context,
                    builder: (ctx) => HeisucaTvMenu(
                      onSelectDestination: (dest) {
                        selectedDestination = dest;
                        Navigator.of(ctx).pop();
                      },
                    ),
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(HeisucaTvMenu), findsOneWidget);

      // O foco abre num item do menu (Início), não no cartão.
      final foco = FocusManager.instance.primaryFocus!.context!;
      expect(find.descendant(of: find.byWidget(foco.widget), matching: find.text('Início')), findsOneWidget);

      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(selectedDestination, 'Buscar');
      expect(find.byType(HeisucaTvMenu), findsNothing);
    });

    testWidgets('G1.2 Início Modelo A: destaque em tela cheia com Assistir focado e Continuar abaixo', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      addTearDown(() => unawaited(tester.binding.setSurfaceSize(null)));

      final testItem = MediaItem.jellyfin(
        id: 'destaque-1',
        serverId: 'srv-1',
        title: 'O Menino e a Garça',
        summary: 'Um jovem garoto entra em um mundo mágico compartilhado pelos vivos e os mortos.',
        kind: MediaKind.movie,
        year: 2024,
        rating: 8.5,
        durationMs: 7440000,
      );

      final cwItem = MediaItem.jellyfin(
        id: 'cw-1',
        serverId: 'srv-1',
        title: 'Frieren e a Jornada para o Além',
        kind: MediaKind.episode,
        parentTitle: 'Temporada 1',
        index: 3,
        durationMs: 1440000,
        viewOffsetMs: 720000,
      );

      await tester.pumpWidget(
        fixture.wrap(
          MaterialApp(
            home: Scaffold(
              body: HeisucaTvHomeScreen(heroItem: testItem, continueWatchingItems: [cwItem]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Nada inventado na tela: sem posição fictícia no ranking nem "Dublado" sem dado do servidor.
      expect(find.text('EM ALTA NO BRASIL · Nº 1'), findsNothing);
      expect(find.textContaining('Dublado'), findsNothing);
      expect(find.text('O Menino e a Garça'), findsOneWidget);

      // Botões Assistir e Detalhes
      final assistirFinder = find.byKey(const Key('heisuca-tv-hero-play'));
      final detalhesFinder = find.byKey(const Key('heisuca-tv-hero-details'));
      expect(assistirFinder, findsOneWidget);
      expect(detalhesFinder, findsOneWidget);

      // Linha Continuar assistindo
      expect(find.text('Continuar assistindo'), findsOneWidget);
      expect(find.byKey(const Key('heisuca-tv-continue-row')), findsOneWidget);
      expect(find.byType(HeisucaLogo), findsOneWidget);
      final primeiraFileira = tester.getRect(find.byKey(const Key('heisuca-tv-continue-row')));
      expect(primeiraFileira.top, greaterThan(0));
      expect(primeiraFileira.bottom, lessThanOrEqualTo(1080));
    });

    testWidgets('G1.2d Arte do destaque sangra até as bordas da tela (sem retângulo no meio)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      addTearDown(() => unawaited(tester.binding.setSurfaceSize(null)));
      final comArte = MediaItem.jellyfin(
        id: 'destaque-arte',
        serverId: 'srv-1',
        title: 'Togo',
        kind: MediaKind.movie,
        artPath: '/Items/destaque-arte/Images/Backdrop',
      );
      await tester.pumpWidget(
        fixture.wrap(
          MaterialApp(
            home: Scaffold(body: HeisucaTvHomeScreen(heroItem: comArte)),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      final arte = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('arte:'),
      );
      expect(arte, findsOneWidget);
      // O AnimatedSwitcher solto deixava a imagem carregada no tamanho dela, centrada (1280×720 numa tela de
      // 1920×1080). Sem rede no teste a imagem não carrega: conferir as restrições, que têm de ser justas.
      expect(tester.getRect(arte), const Rect.fromLTWH(0, 0, 1920, 1080));
      final restricoes = tester.renderObject<RenderBox>(arte).constraints;
      expect(restricoes, BoxConstraints.tight(const Size(1920, 1080)));
    });

    testWidgets('G1.2b Início Modelo A cabe na TV 1080p real (960×540 dp, densidade 2)', (tester) async {
      // O Google TV trabalha em 960×540 dp: sem a tela de referência (HeisucaTvCanvas) o destaque
      // de 1080 de altura passava da tela e Assistir/Detalhes ficavam fora dela (bancada de 30/10).
      await tester.binding.setSurfaceSize(const Size(960, 540));
      addTearDown(() => unawaited(tester.binding.setSurfaceSize(null)));

      final testItem = MediaItem.jellyfin(
        id: 'destaque-1',
        serverId: 'srv-1',
        title: 'O Menino e a Garça',
        kind: MediaKind.movie,
        year: 2024,
        durationMs: 7440000,
      );

      await tester.pumpWidget(
        fixture.wrap(
          MaterialApp(
            home: Scaffold(body: HeisucaTvHomeScreen(heroItem: testItem)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      const tela = Rect.fromLTWH(0, 0, 960, 540);
      for (final chave in ['heisuca-tv-hero-play', 'heisuca-tv-hero-details', 'heisuca-tv-avatar-button']) {
        final rect = tester.getRect(find.byKey(Key(chave)));
        expect(
          tela.contains(rect.topLeft) && tela.contains(rect.bottomRight - const Offset(0.01, 0.01)),
          isTrue,
          reason: '$chave fora da tela: $rect',
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('G1.2c Assistir no destaque-SÉRIE não manda a série ao player: sem episódio, abre a ficha', (
      tester,
    ) async {
      // 17/11 (bancada googletv-36, run 43900149189): o destaque era uma série e o Assistir mandava
      // a própria série ao player ("O servidor não mandou nenhuma versão deste vídeo…"). Agora a
      // série resolve o próximo episódio ou o 1º; sem servidor que responda, abre a ficha da TV.
      final serie = MediaItem.jellyfin(
        id: 'serie-destaque',
        serverId: 'sem-servidor',
        title: 'Série do destaque',
        kind: MediaKind.show,
        year: 2025,
      );

      await tester.pumpWidget(
        fixture.wrap(
          MaterialApp(
            home: Scaffold(body: HeisucaTvHomeScreen(heroItem: serie)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HeisucaTvTitleScreen), findsNothing);

      await tester.tap(find.byKey(const Key('heisuca-tv-hero-play')));
      await tester.pumpAndSettle();

      expect(find.byType(HeisucaTvTitleScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('G1.3 Título TV: dados reais, Assistir em foco, D-pad até os episódios e troca de temporada', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      addTearDown(() => unawaited(tester.binding.setSurfaceSize(null)));

      var assistiu = 0;
      var tocouEpisodio = 0;
      final temporadasAbertas = <int>[];
      final pagina = PaginaDoTitulo(
        chave: 'serie-tv-1',
        titulo: 'Sousou no Frieren',
        nota: '8.9',
        anos: '2023–2024',
        generos: 'Animação, Aventura',
        classificacao: '12',
        sinopse: 'A maga elfa Frieren e seus companheiros derrotaram o Rei Demônio.',
        rotuloDeAssistir: 'Continuar T1 E1',
        progresso: 0.4,
        aoAssistir: () => assistiu++,
        aoAlternarLista: () {},
        aoAlternarVisto: () {},
      );
      final temporadas = [
        TemporadaDoTitulo(
          chave: 't1',
          nome: 'Temporada 1',
          episodios: [
            EpisodioDoTitulo(
              chave: 'ep-1',
              numero: 1,
              nome: 'O Fim da Jornada',
              duracao: '24 min',
              atual: true,
              aoTocar: () => tocouEpisodio++,
            ),
          ],
        ),
        const TemporadaDoTitulo(chave: 't2', nome: 'Temporada 2'),
      ];

      await tester.pumpWidget(
        fixture.wrap(
          MaterialApp(
            home: TelaTituloTv(pagina: pagina, temporadas: temporadas, aoMudarTemporada: temporadasAbertas.add),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sousou no Frieren'), findsOneWidget);
      expect(find.text('Temporada 1'), findsOneWidget);
      expect(find.text('Temporada 2'), findsOneWidget);
      // O nome do botão redondo só aparece com ele em foco; o leitor de tela ouve sempre.
      expect(find.bySemanticsLabel('Favoritar'), findsOneWidget);
      expect(find.bySemanticsLabel('Já vi'), findsOneWidget);
      // Sem arte, o cartão repete o título no centro: o rótulo aparece na arte e embaixo dela.
      expect(find.textContaining('O Fim da Jornada'), findsWidgets);
      // Os textos inventados da ficha antiga não voltam.
      expect(find.text('Versão: 1080p'), findsNothing);
      expect(find.text('Áudio e legenda'), findsNothing);

      // O Assistir nasce com o foco e o OK do controle toca.
      final play = find.byKey(const Key('heisuca-tv-title-play'));
      expect(play, findsOneWidget);
      expect(Focus.of(tester.element(find.text('Continuar T1 E1'))).hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(assistiu, 1);

      // Para baixo: as temporadas; OK na 2ª troca a temporada (que ainda carrega).
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(Focus.of(tester.element(find.text('Temporada 1'))).hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(temporadasAbertas, [1]);
      expect(find.bySemanticsLabel('Carregando os episódios'), findsOneWidget);

      // Volta à 1ª e desce até o episódio: o OK toca o episódio.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(temporadasAbertas, [1, 0]);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(tocouEpisodio, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('G1.4 Voltar: no início leva ao destaque; no destaque sai/confirma', (tester) async {
      var exitRequested = false;
      var confirmationShown = false;

      final handler = HeisucaTvBackHandler(
        isFireTv: false,
        isAtHeroDestaque: () => false,
        onScrollToDestaque: () {},
        onExitApp: () => exitRequested = true,
        onShowConfirmation: () => confirmationShown = true,
      );

      // Quando não está no destaque: volta ao destaque
      var handled = handler.handleBack();
      expect(handled, true);
      expect(exitRequested, false);

      // Quando está no destaque em Android TV: sai
      final handlerAtHero = HeisucaTvBackHandler(
        isFireTv: false,
        isAtHeroDestaque: () => true,
        onScrollToDestaque: () {},
        onExitApp: () => exitRequested = true,
        onShowConfirmation: () => confirmationShown = true,
      );
      handled = handlerAtHero.handleBack();
      expect(handled, true);
      expect(exitRequested, true);

      // Quando está no destaque em Fire TV: pede confirmação
      final handlerFire = HeisucaTvBackHandler(
        isFireTv: true,
        isAtHeroDestaque: () => true,
        onScrollToDestaque: () {},
        onExitApp: () {},
        onShowConfirmation: () => confirmationShown = true,
      );
      handled = handlerFire.handleBack();
      expect(handled, true);
      expect(confirmationShown, true);
    });

    testWidgets('G1.5 Ajustes na TV: dez itens, incluindo tema, desempenho e diagnóstico; Sair acessível pelo D-pad', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      addTearDown(() => unawaited(tester.binding.setSurfaceSize(null)));

      await tester.pumpWidget(fixture.wrap(const MaterialApp(home: Scaffold(body: HeisucaTvSettingsScreen()))));
      await tester.pumpAndSettle();

      expect(find.text('Perfil'), findsOneWidget);
      expect(find.text('Áudio padrão'), findsOneWidget);
      expect(find.text('Legenda padrão'), findsOneWidget);
      expect(find.text('Tamanho da legenda'), findsOneWidget);
      expect(find.text('Ainda está aí?'), findsOneWidget);
      expect(find.text('Desempenho na tela'), findsOneWidget);
      expect(find.text('Enviar diagnóstico'), findsOneWidget);
      expect(find.text('Tema'), findsOneWidget);
      for (var i = 0; i < 9; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(find.text('Sobre'), findsOneWidget);
      expect(find.text('Sair'), findsOneWidget);
      final focused = FocusManager.instance.primaryFocus!.context!;
      expect(find.descendant(of: find.byWidget(focused.widget), matching: find.text('Sair')), findsOneWidget);

      // Não deve ter opções de celular (Downloads, Geral, etc.)
      expect(find.text('Downloads'), findsNothing);
      expect(find.text('Geral'), findsNothing);
    });

    test('G1.6 Memória: teto de 50MB em TV com pouca RAM e dimensões limitadas', () {
      DevicePerformance.applyImageCacheBudget(lowRamOverride: true);
      expect(PaintingBinding.instance.imageCache.maximumSizeBytes, 50 << 20);

      // Limite de pôster <= 720p em TV com pouca RAM
      final dims = MediaImageHelper.calculateOptimalDimensions(
        maxWidth: 600,
        maxHeight: 1200,
        pixelRatio: 2.0,
        imageType: ImageType.poster,
      );
      expect(dims.$2 <= 720, true);
    });

    Future<bool Function()> abrir(WidgetTester tester, Future<bool>? preload) async {
      var finished = false;
      await tester.pumpWidget(
        MaterialApp(
          home: HeisucaOpeningSplash(onAnimationFinished: () => finished = true, preloadFuture: preload),
        ),
      );
      return () => finished;
    }

    testWidgets('G1.7 Abertura com cache: piso de 1 s', (tester) async {
      final terminou = await abrir(tester, Future.delayed(const Duration(milliseconds: 200), () => true));
      await tester.pump(const Duration(milliseconds: 900));
      expect(terminou(), false);
      await tester.pump(const Duration(milliseconds: 150));
      expect(terminou(), true);
    });

    testWidgets('G1.7 Abertura sem cache: piso de 2,2 s', (tester) async {
      final terminou = await abrir(tester, Future.delayed(const Duration(milliseconds: 200), () => false));
      await tester.pump(const Duration(milliseconds: 2100));
      expect(terminou(), false);
      await tester.pump(const Duration(milliseconds: 150));
      expect(terminou(), true);
    });

    testWidgets('G1.7 Abertura com preload lento e cache: sai quando o preload responde', (tester) async {
      final terminou = await abrir(tester, Future.delayed(const Duration(milliseconds: 1500), () => true));
      await tester.pump(const Duration(milliseconds: 1400));
      expect(terminou(), false);
      await tester.pump(const Duration(milliseconds: 150));
      expect(terminou(), true);
    });

    testWidgets('G1.7 Abertura: teto de 4 s quando o preload não responde', (tester) async {
      final terminou = await abrir(tester, Completer<bool>().future);
      await tester.pump(const Duration(milliseconds: 3900));
      expect(terminou(), false);
      await tester.pump(const Duration(milliseconds: 150));
      expect(terminou(), true);
    });

    testWidgets('G1.7 Resiliência de preload: erro conta como sem cache e não trava a abertura', (tester) async {
      final erro = Future<bool>.error(Exception('rede indisponível'))..ignore();
      final terminou = await abrir(tester, erro);
      await tester.pump(const Duration(milliseconds: 2100));
      expect(terminou(), false);
      await tester.pump(const Duration(milliseconds: 150));
      expect(terminou(), true);
    });

    test('G1.1 Detecção de TV: Apple TV tem precedência mesmo se forceTv for falso', () {
      TvDetectionService.debugSetTvOverride(null);
      TvDetectionService.setForceTVSync(false);
      TvDetectionService.debugSetAppleTVOverride(true);
      expect(PlatformDetector.isTV(), true);

      TvDetectionService.debugSetAppleTVOverride(null);
      expect(PlatformDetector.isTV(), false);
    });

    test('G1.1 Detecção de TV: desligar o modo TV nas configurações não desliga uma TV', () {
      // Importar/restaurar configurações chama setForceTVSync(false); a TV continua TV.
      TvDetectionService.debugSetTvOverride(true);
      TvDetectionService.setForceTVSync(false);
      expect(PlatformDetector.isTV(), true);
      TvDetectionService.debugSetTvOverride(false);
      expect(PlatformDetector.isTV(), false);
    });
  });
}
