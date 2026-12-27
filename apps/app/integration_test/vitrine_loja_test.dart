// Vitrine da loja: capturas para a ficha da Google Play com o servidor de demonstração que o próprio CI sobe
// (scripts/montar_vitrine.py), só com filmes abertos da Blender. Sem conta nossa, sem nome de pessoa. As imagens são tiradas pelo host (adb screencap),
// como na Bancada, para incluir o quadro nativo do vídeo; o teste só pede e espera a confirmação.
//
// Protocolo (arquivos no diretório privado do app, lidos por scripts/vitrine_loja.py via run-as):
//   files/heisuca-vitrine-event.json  {seq, nome?, voltar?}  ->  files/heisuca-vitrine-ack.json {seq, ok}
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/design/componentes/barra_flutuante.dart';
import 'package:heisuca/design/componentes/botao.dart';
import 'package:heisuca/design/componentes/cartao.dart';
import 'package:heisuca/design/componentes/pilula_de_perfil.dart';
import 'package:heisuca/features/autorizar/campo_de_codigo.dart';
import 'package:heisuca/features/busca/ligacao.dart';
import 'package:heisuca/features/explorar/ligacao.dart';
import 'package:heisuca/features/inicio/destaque.dart';
import 'package:heisuca/features/inicio/ligacao.dart';
import 'package:heisuca/features/titulo/ligacao.dart';
import 'package:heisuca/features/voce/ligacao.dart';
import 'package:heisuca/heisuca/heisuca_login_screen.dart';
import 'package:heisuca/main.dart' as app;
import 'package:heisuca/providers/theme_provider.dart';
import 'package:heisuca/screens/video_player_screen.dart';
import 'package:heisuca/services/settings_service.dart' as ajustes;
import 'package:heisuca/utils/pointer_scroll_axis.dart';
import 'package:heisuca/utils/semantics_tree_gate.dart';
import 'package:heisuca/widgets/video_controls/mobile_video_controls.dart';
import 'package:heisuca/widgets/video_controls/video_controls.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'support/bancada_clock.dart';

/// Vêm de .vitrine/servidor.json (--dart-define-from-file). A senha é sorteada a cada execução do CI.
const _servidor = String.fromEnvironment('VITRINE_SERVIDOR');
const _conta = String.fromEnvironment('VITRINE_CONTA');
const _senha = String.fromEnvironment('VITRINE_SENHA');

/// O único filme do acervo que toca de verdade, com legenda em português.
const _filme = 'Sintel';

class _VitrineBinding extends IntegrationTestWidgetsFlutterBinding with PointerScrollAxisLock, SemanticsTreeGate {
  _VitrineBinding() {
    configureBancadaFrames(this);
  }

  // Mesmo cuidado da Bancada: o app abre em debug um handle de semântica que dura a sessão.
  bool captureAppSemantics = false;
  final List<SemanticsHandle> appSemanticsHandles = [];

  @override
  SemanticsHandle ensureSemantics() {
    final handle = super.ensureSemantics();
    if (captureAppSemantics) appSemanticsHandles.add(handle);
    return handle;
  }

  void releaseAppSemantics() {
    for (final handle in appSemanticsHandles) {
      handle.dispose();
    }
    appSemanticsHandles.clear();
  }
}

void main() {
  final binding = HeisucaWidgetsBinding.ensureInitialized(createBinding: _VitrineBinding.new) as _VitrineBinding;

  testWidgets('vitrine da loja com o servidor de demonstração', (tester) async {
    // Sem faixa de debug em nenhuma tela (o app já desliga; isto cobre rotas que não passem pelo MaterialApp dele).
    WidgetsApp.debugAllowBannerOverride = false;
    final errorWidgetBuilder = ErrorWidget.builder;
    final flutterErrorHandler = FlutterError.onError;
    addTearDown(() {
      ErrorWidget.builder = errorWidgetBuilder;
      FlutterError.onError = flutterErrorHandler;
    });
    final support = await getApplicationSupportDirectory();
    final passos = <String>[];
    binding.reportData = {'passos': passos, 'testeEncerrado': false};
    binding.captureAppSemantics = true;
    app.main();

    Future<void> espera(Duration d) => waitBancada(binding, d);

    Future<void> ate(bool Function() pronto, String etapa, {int segundos = 90}) async {
      final limite = DateTime.now().add(Duration(seconds: segundos));
      while (!pronto()) {
        if (DateTime.now().isAfter(limite)) throw StateError('Tempo esgotado na etapa: $etapa.');
        await espera(const Duration(milliseconds: 250));
      }
      await espera(const Duration(milliseconds: 400));
    }

    var seq = 0;
    // Pede ao host uma captura (nome) e/ou o botão Voltar do sistema (voltar) e espera a confirmação.
    Future<void> host({String? nome, bool voltar = false}) async {
      await espera(const Duration(milliseconds: 600));
      final atual = ++seq;
      final tmp = File('${support.path}/heisuca-vitrine-event.tmp');
      await tmp.writeAsString(jsonEncode({'seq': atual, 'nome': ?nome, if (voltar) 'voltar': true}), flush: true);
      await tmp.rename('${support.path}/heisuca-vitrine-event.json');
      final ack = File('${support.path}/heisuca-vitrine-ack.json');
      final limite = DateTime.now().add(const Duration(seconds: 60));
      while (true) {
        if (await ack.exists()) {
          try {
            final dados = jsonDecode(await ack.readAsString()) as Map<String, dynamic>;
            if (dados['seq'] == atual && dados['ok'] == true) break;
          } on FormatException {
            // Arquivo em escrita: lê de novo.
          }
        }
        if (DateTime.now().isAfter(limite)) throw StateError('Host não confirmou: ${nome ?? 'voltar'}.');
        await espera(const Duration(milliseconds: 200));
      }
      if (nome != null) passos.add(nome);
      if (voltar) await espera(const Duration(milliseconds: 900));
    }

    Future<void> captura(String nome) => host(nome: nome);

    Future<void> voltarAte(bool Function() pronto, String etapa) async {
      for (var i = 0; i < 5 && !pronto(); i++) {
        await host(voltar: true);
        // Emulador lento: dá tempo de a tela sair antes de outro Voltar, que sairia do app.
        final limite = DateTime.now().add(const Duration(seconds: 6));
        while (!pronto() && DateTime.now().isBefore(limite)) {
          await espera(const Duration(milliseconds: 250));
        }
      }
      await ate(pronto, etapa, segundos: 20);
    }

    // Arte carregada = RawImage com ui.Image decodificada dentro da tela.
    int artes(Finder tela) => find
        .descendant(of: tela, matching: find.byWidgetPredicate((w) => w is RawImage && w.image != null))
        .evaluate()
        .length;

    Future<void> esperaArte(Finder tela, String etapa, {int minimo = 1, int segundos = 60}) async {
      final limite = DateTime.now().add(Duration(seconds: segundos));
      while (artes(tela) < minimo && DateTime.now().isBefore(limite)) {
        await espera(const Duration(milliseconds: 500));
      }
      // Sem arte suficiente a captura sai mesmo assim (melhor que nada); o log avisa.
      // ignore: avoid_print
      if (artes(tela) < minimo) print('VITRINE_AVISO: pouca arte em $etapa (${artes(tela)}/$minimo).');
      await espera(const Duration(seconds: 2)); // fade-in dos pôsteres
    }

    // ---- 08: folha "Adicionar Fontes e Servidores" (antes do login, nada digitado) ----
    await ate(() => find.byType(HeisucaLoginScreen).evaluate().isNotEmpty, 'login');
    binding.captureAppSemantics = false;
    await espera(const Duration(seconds: 2));
    final outros = find.text('Outros servidores e pastas locais');
    await ate(() => outros.evaluate().isNotEmpty, 'botão de outras fontes');
    await tester.ensureVisible(outros);
    await espera(const Duration(milliseconds: 300));
    await tester.tap(outros.hitTestable().first);
    final tituloFolha = find.text('Adicionar Fontes e Servidores');
    await ate(() => tituloFolha.evaluate().isNotEmpty && find.text('Servidor Emby').evaluate().isNotEmpty, 'folha');
    await espera(const Duration(seconds: 1));
    await captura('08-fontes');
    Navigator.of(tester.element(tituloFolha)).pop();
    await ate(() => tituloFolha.evaluate().isEmpty, 'fechar folha');

    // ---- login no servidor de demonstração ----
    Finder campo(String nome) =>
        find.descendant(of: find.byKey(ValueKey('heisuca-login-$nome')), matching: find.byType(TextField));
    await tester.enterText(campo('server'), _servidor);
    await tester.enterText(campo('user'), _conta);
    await tester.enterText(campo('password'), _senha);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.ensureVisible(find.text('Iniciar sessão'));
    await tester.tap(find.text('Iniciar sessão'));
    await ate(() => find.byType(LigacaoDoInicio).evaluate().isNotEmpty, 'Início', segundos: 120);

    // ---- 01: Início com pôsteres ----
    final inicio = find.byType(LigacaoDoInicio);
    await ate(() => find.descendant(of: inicio, matching: find.byType(Cartao)).evaluate().length >= 3, 'cartões');
    await esperaArte(inicio, 'Início', minimo: 6, segundos: 90);

    // O destaque sorteia a ordem a cada abertura: a captura escolhe o título pelo nome.
    Future<void> destacar(String titulo) async {
      final destaque = find.descendant(of: inicio, matching: find.byType(Destaque)).first;
      final indice = tester.widget<Destaque>(destaque).titulos.indexWhere((t) => t.titulo == titulo);
      if (indice < 0) throw StateError('$titulo não está no destaque.');
      final paginas = tester.widget<PageView>(find.descendant(of: destaque, matching: find.byType(PageView)).first);
      paginas.controller!.jumpToPage(indice);
      await espera(const Duration(seconds: 3)); // fundo, logo e cor da tela
    }

    await destacar('Spring');
    await captura('01-inicio');
    for (final (nome, titulo) in [('01b', 'Sprite Fright'), ('01c', 'Charge'), ('01d', 'Sintel')]) {
      await destacar(titulo);
      await captura('$nome-inicio');
    }

    // ---- 10 a 12: o mesmo Início rolado, no claro e no OLED (sobras para escolher; não são obrigatórias) ----
    ScrollPosition rolagem() => tester
        .stateList<ScrollableState>(find.descendant(of: inicio, matching: find.byType(Scrollable)))
        .firstWhere((s) => s.axisDirection == AxisDirection.down)
        .position;
    for (final (i, altura) in [420.0, 900.0, 1400.0].indexed) {
      rolagem().jumpTo(altura.clamp(0, rolagem().maxScrollExtent));
      await espera(const Duration(seconds: 3));
      await captura('10-fileiras-${i + 1}');
    }
    rolagem().jumpTo(0);
    for (final (nome, modo) in [
      ('11-inicio-claro', ajustes.ThemeMode.light),
      ('12-inicio-oled', ajustes.ThemeMode.sumi),
      (null, ajustes.ThemeMode.dark),
    ]) {
      await tester.element(inicio.first).read<ThemeProvider>().setThemeMode(modo);
      await espera(const Duration(seconds: 2));
      if (nome == null) continue;
      await destacar('Spring');
      await captura(nome);
    }

    // ---- 04: Explorar com filtros ----
    Finder destino(String rotulo) => find.descendant(of: find.byType(BarraFlutuante), matching: find.text(rotulo));
    await tester.tap(destino('Explorar').first);
    await ate(() => find.byType(LigacaoDoExplorar).evaluate().isNotEmpty, 'Explorar');
    await ate(
      () => find.text('Ordem e filtros').evaluate().isNotEmpty || find.byType(Cartao).evaluate().isNotEmpty,
      'filtros do Explorar',
      segundos: 60,
    );
    await esperaArte(find.byType(LigacaoDoExplorar), 'Explorar', minimo: 3);
    await captura('04-explorar');

    // ---- 06: Você ----
    await ate(() => find.byType(PilulaDePerfil).hitTestable().evaluate().isNotEmpty, 'pílula do perfil');
    await tester.tap(find.byType(PilulaDePerfil).hitTestable().first);
    await ate(() => find.byType(LigacaoDaVoce).evaluate().isNotEmpty, 'Você');
    await espera(const Duration(seconds: 1));
    await captura('06-voce');

    // ---- 09: Autorizar aparelho (Conexão Rápida). O código é inventado e fica incompleto: completo, ele é enviado.
    final autorizar = find.descendant(of: find.byType(LigacaoDaVoce), matching: find.text('Autorizar aparelho'));
    await ate(() => autorizar.evaluate().isNotEmpty, 'item Autorizar aparelho', segundos: 20);
    await tester.ensureVisible(autorizar.first);
    await espera(const Duration(milliseconds: 300));
    await tester.tap(autorizar.hitTestable().first);
    final codigo = find.descendant(of: find.byType(CampoDeCodigo), matching: find.byType(EditableText));
    await ate(() => codigo.evaluate().isNotEmpty, 'campo do código');
    await tester.enterText(codigo.first, '4827');
    FocusManager.instance.primaryFocus?.unfocus();
    await espera(const Duration(seconds: 1));
    await captura('09-autorizar');
    await voltarAte(() => find.byType(CampoDeCodigo).evaluate().isEmpty, 'voltar à Você');

    // Volta às abas pelo Voltar do sistema (como uma pessoa) e vai à Início.
    await voltarAte(() => find.byType(LigacaoDaVoce).evaluate().isEmpty, 'voltar às abas');
    await ate(() => destino('Início').hitTestable().evaluate().isNotEmpty, 'barra com Início');
    await tester.tap(destino('Início').hitTestable().first);
    await ate(() => find.byType(LigacaoDoInicio).hitTestable().evaluate().isNotEmpty, 'Início de novo');

    // ---- 03: busca com resultados ----
    final buscar = find.byTooltip('Buscar').hitTestable();
    await ate(() => buscar.evaluate().isNotEmpty, 'botão Buscar');
    await tester.tap(buscar.first);
    await ate(() => find.byType(LigacaoDaBusca).evaluate().isNotEmpty, 'busca');
    final busca = find.byType(LigacaoDaBusca);
    Finder resultados(String termo) => find.descendant(
      of: busca,
      matching: find.byWidgetPredicate((w) => w is Cartao && w.titulo.toLowerCase().contains(termo.toLowerCase())),
    );
    Future<void> buscarPor(String termo) async {
      final campo = find.descendant(of: busca, matching: find.byType(TextField)).first;
      await tester.enterText(campo, termo);
      await espera(const Duration(milliseconds: 500));
      // Na segunda busca o teclado pode ainda não estar ligado ao campo e o texto se perde.
      final texto = tester.widget<TextField>(campo).controller!;
      if (texto.text != termo) texto.text = termo;
      FocusManager.instance.primaryFocus?.unfocus();
      await ate(() => resultados(termo).evaluate().isNotEmpty, 'resultado de $termo', segundos: 40);
      await esperaArte(busca, 'busca', minimo: 1);
    }

    // Em série o rótulo traz o episódio: "Assistir T1:E1", "Continuar T1:E2".
    final assistir = find.byWidgetPredicate(
      (w) => w is Botao && (w.rotulo.startsWith('Assistir') || w.rotulo.startsWith('Continuar')),
    );
    // Abre a ficha do resultado com exatamente este título (a busca traz também os parecidos).
    Future<void> abrirFicha(String titulo) async {
      final alvo = find.descendant(
        of: busca,
        matching: find.byWidgetPredicate((w) => w is Cartao && w.titulo == titulo),
      );
      await tester.ensureVisible(alvo.first);
      await espera(const Duration(milliseconds: 300));
      await tester.tap(alvo.hitTestable().first);
      await ate(() => find.byType(LigacaoDoTitulo).evaluate().isNotEmpty && assistir.evaluate().isNotEmpty, 'ficha');
      await esperaArte(find.byType(LigacaoDoTitulo), 'ficha', minimo: 1);
    }

    // ---- 13: página da série, com os episódios ----
    await buscarPor('Caminandes');
    await captura('03-busca');
    await abrirFicha('Caminandes');
    await captura('13-serie');
    await voltarAte(() => find.byType(LigacaoDoTitulo).evaluate().isEmpty, 'voltar à busca');

    // ---- 02: ficha do filme ----
    await buscarPor(_filme);
    await abrirFicha(_filme);
    await captura('02-ficha');

    // ---- 07: player em paisagem com controles ----
    await ate(
      () => assistir.evaluate().isNotEmpty && (assistir.evaluate().first.widget as Botao).aoTocar != null,
      'Assistir habilitado',
    );
    final tocar = assistir.hitTestable();
    final limiteTocar = DateTime.now().add(const Duration(seconds: 30));
    while (tocar.evaluate().isEmpty) {
      await Scrollable.ensureVisible(tester.element(assistir.first), alignment: 0.5);
      await espera(const Duration(milliseconds: 250));
      if (DateTime.now().isAfter(limiteTocar)) throw StateError('Botão Assistir não ficou visível.');
    }
    await tester.tap(tocar.first);
    await espera(const Duration(seconds: 4));
    await captura('07z-abertura');
    await ate(() => find.byType(MobileVideoControls).evaluate().isNotEmpty, 'player', segundos: 60);
    final player = tester.widget<MobileVideoControls>(find.byType(MobileVideoControls).first).player;
    await ate(
      () =>
          player.state.hasRenderedFrame && player.state.playing && player.currentPosition >= const Duration(seconds: 1),
      'primeiro quadro',
      segundos: 120,
    );
    final ui.FlutterView vista = binding.platformDispatcher.views.first;
    await ate(() => vista.physicalSize.width > vista.physicalSize.height, 'paisagem', segundos: 20);
    bool emPortugues(String? idioma) => idioma != null && (idioma.startsWith('por') || idioma.startsWith('pt'));
    if (!emPortugues(player.state.track.subtitle?.language)) {
      await ate(
        () => player.state.tracks.subtitle.any((s) => emPortugues(s.language)),
        'legenda em português',
        segundos: 30,
      );
      await player.selectSubtitleTrack(player.state.tracks.subtitle.firstWhere((s) => emPortugues(s.language)));
    }
    // Cena da tenda: a fala legendada vai de 2:09,4 a 2:13,8.
    Future<void> cena() async {
      await player.seek(const Duration(seconds: 128));
      await ate(
        () {
          final agora = player.currentPosition;
          return agora >= const Duration(milliseconds: 129500) && agora < const Duration(seconds: 134);
        },
        'cena',
        segundos: 60,
      );
    }

    final chrome = tester.widget<PlexVideoControls>(find.byType(PlexVideoControls)).chromeController;
    Future<void> controles() async {
      chrome.show(restartAutoHide: false);
      await ate(() => chrome.controlsPresented, 'controles visíveis', segundos: 15);
    }

    await controles();
    await cena();
    if (!chrome.controlsPresented) chrome.show(restartAutoHide: false);
    await captura('07-player');
    // A mesma cena parada: não depende da velocidade do emulador.
    await cena();
    await player.pause();
    await captura('07b-player-pausado');
    await controles();
    await captura('07c-player-pausado');

    binding.reportData!['testeEncerrado'] = true;
    // Encerra a árvore aqui: o player solta o mpv e a sessão no servidor.
    expect(find.byType(VideoPlayerScreen), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    await espera(const Duration(seconds: 1));
    binding.releaseAppSemantics();
    ErrorWidget.builder = errorWidgetBuilder;
    FlutterError.onError = flutterErrorHandler;
  }, timeout: const Timeout(Duration(minutes: 18)));
}
