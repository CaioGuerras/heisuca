import 'dart:async';
import 'dart:ui' show FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/cgflix/search/cgflix_search_extras.dart';
import 'package:heisuca/connection/connection.dart';
import 'package:heisuca/features/casca/casca.dart';
import 'package:heisuca/heisuca/kids/heisuca_kids.dart';
import 'package:heisuca/heisuca/teste_completo/passos.dart';
import 'package:heisuca/heisuca/teste_completo/piloto_do_celular.dart';
import 'package:heisuca/heisuca/teste_completo/roteiro.dart';
import 'package:heisuca/heisuca/teste_completo/sem_rastro.dart';
import 'package:heisuca/navigation/profile_navigation_scope.dart';
import 'package:heisuca/profiles/active_profile_binder.dart';
import 'package:heisuca/profiles/plex_home_service.dart';
import 'package:heisuca/profiles/profile.dart' show computePinHash;
import 'package:heisuca/providers/catalog_sources_provider.dart';
import 'package:heisuca/providers/playback_state_provider.dart';
import 'package:heisuca/screens/main_screen.dart';
import 'package:heisuca/services/fluidez_da_tela.dart';
import 'package:heisuca/services/offline_watch_sync_service.dart';
import 'package:heisuca/services/plex_auth_service.dart';
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/utils/platform_detector.dart';
import '../../test_helpers/heisuca_p3_fixture.dart';
import '../../test_helpers/prefs.dart';

class _Binder implements ActiveProfileBinder {
  @override
  void start({bool allowInitialPinPrompt = true}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PlexHome implements PlexHomeService {
  @override
  Future<void> start() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends ChangeNotifier implements OfflineWatchSyncService {
  @override
  void onServersConnected() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _quadros(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// O piloto do teste completo mexendo na casca de verdade, com o servidor de mentira da fixture.
/// Os controles do player ficam em `piloto_no_player_test.dart`; o vídeo nativo só se prova no emulador ou no aparelho.
void main() {
  late HeisucaP3Fixture fixture;
  late PilotoDoCelular piloto;
  late GlobalKey<NavigatorState> navegador;
  final saidas = <String>[];

  Future<void> encerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await fixture.dispose();
    });
  }

  Future<void> montar(
    WidgetTester tester, {
    String cenario = 'normal',
    bool duasTemporadas = false,
    bool outraSerieNaBiblioteca = false,
  }) async {
    await tester.runAsync(() async {
      resetSharedPreferencesForTest();
      TvDetectionService.debugSetTvOverride(false);
      PlatformDetector.debugSetIsDesktopOSOverride(false);
      PackageInfo.setMockInitialValues(
        appName: 'Heisuca',
        packageName: 'app.heisuca.player.teste.home',
        version: '2.0.57',
        buildNumber: '3042',
        buildSignature: '',
      );
      saidas.clear();
      final canais = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      canais.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        saidas.add(call.method);
        return null;
      });
      canais.setMockMethodCallHandler(const MethodChannel('window_manager'), (call) async => null);
      HeisucaKids.instance.debugReset();
      fixture = HeisucaP3Fixture(
        scenario: cenario,
        duasTemporadas: duasTemporadas,
        outraSerieNaBiblioteca: outraSerieNaBiblioteca,
      );
      await fixture.initialize(settings.ThemeMode.dark);
    });
    addTearDown(() => encerrar(tester));
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    navegador = GlobalKey<NavigatorState>();
    final observer = RouteObserver<PageRoute<dynamic>>();
    await tester.pumpWidget(
      fixture.wrap(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => CatalogSourcesProvider()),
            ChangeNotifierProvider(create: (_) => PlaybackStateProvider()),
            Provider<ActiveProfileBinder>.value(value: _Binder()),
            Provider<PlexHomeService>.value(value: _PlexHome()),
            ChangeNotifierProvider<OfflineWatchSyncService>.value(value: _Sync()),
            ChangeNotifierProvider<HeisucaKids>.value(value: HeisucaKids.instance),
          ],
          child: MaterialApp(
            theme: cgflixDarkTheme(),
            navigatorKey: navegador,
            navigatorObservers: [observer],
            home: ProfileNavigationScope(
              navigatorKey: navegador,
              routeObserver: observer,
              mainScaffoldMessengerKey: GlobalKey<ScaffoldMessengerState>(),
              child: const MainScreen(initialPromptHandled: true, isOfflineMode: false),
            ),
          ),
        ),
      ),
    );
    // A Início tem animação contínua: quadros com tempo fixo, sem esperar tudo parar.
    await _quadros(tester, 12);
    expect(find.byType(Casca), findsOneWidget);
    piloto = PilotoDoCelular(servidores: fixture.servers, baixados: fixture.downloads);
  }

  /// Insiste como o passo do teste faz, até [feito] dizer que sim.
  Future<void> ate(WidgetTester tester, bool Function() feito, String motivo) async {
    for (var i = 0; i < 60; i++) {
      if (feito()) return;
      await tester.pump(const Duration(milliseconds: 250));
    }
    fail(motivo);
  }

  /// Roda os passos de verdade, pelo nome, e devolve o resultado de cada um.
  Future<List<ResultadoDoPasso>> rodar(WidgetTester tester, Set<String> nomes) async {
    final roteiro = Roteiro(
      passos: [
        for (final p in passosDoTeste(piloto))
          if (nomes.contains(p.nome)) p,
      ],
      preparar: piloto.preparar,
      encerrar: piloto.encerrar,
    );
    addTearDown(roteiro.dispose);
    expect(roteiro.resultados, hasLength(nomes.length));
    final fim = roteiro.rodar();
    for (var i = 0; i < 1200 && roteiro.ocupado; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      // O que a fixture carregou fora do relógio de mentira só responde no relógio de verdade.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    expect(roteiro.ocupado, isFalse, reason: 'o teste não terminou');
    await fim;
    expect(roteiro.encerrouBem, isTrue);
    return roteiro.resultados;
  }

  String contar(List<ResultadoDoPasso> r) =>
      r.map((x) => '${x.nome}: ${x.estado.name} ${x.motivo ?? ''} ${x.notas}').join('\n');

  tearDown(() {
    final canais = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    canais.setMockMethodCallHandler(const MethodChannel('window_manager'), null);
    canais.setMockMethodCallHandler(SystemChannels.platform, null);
    TvDetectionService.debugSetTvOverride(null);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
    HeisucaKids.instance.debugReset();
    SemRastro.desligar();
  });

  final celular = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('abre a aba tocada, e voltar leva ao Início sem sair do app', (tester) async {
    await montar(tester);
    expect(piloto.noInicio, isTrue);
    expect(piloto.abas, 4);

    await ate(tester, () => piloto.tocarAba(3), 'a aba não aceitou o toque');
    await ate(tester, () => piloto.abaAberta == 3, 'a aba não abriu');
    expect(piloto.noInicio, isFalse);

    piloto.voltar();
    await ate(tester, () => piloto.noInicio, 'não voltou ao Início');
    expect(piloto.abaAberta, 0);

    saidas.clear();
    piloto.voltar();
    await _quadros(tester, 2);
    expect(piloto.noInicio, isTrue);
    expect(saidas, isNot(contains('SystemNavigator.pop')));
  }, variant: celular);

  testWidgets('abre um título do Início e volta', (tester) async {
    await montar(tester);
    await ate(tester, () => piloto.inicioComTitulos, 'o Início não mostrou títulos');
    expect(piloto.tituloPronto, isFalse);
    await ate(tester, piloto.tocarTituloDoInicio, 'nenhum título aceitou o toque');
    await ate(tester, () => piloto.tituloPronto, 'a página não ficou pronta');
    expect(piloto.noInicio, isFalse);
    piloto.voltar();
    await ate(tester, () => piloto.noInicio, 'não voltou ao Início');
  }, variant: celular);

  testWidgets('a janela que está na frente fecha primeiro', (tester) async {
    await montar(tester);
    await ate(tester, piloto.tocarTituloDoInicio, 'nenhum título aceitou o toque');
    await ate(tester, () => piloto.tituloPronto, 'a página não ficou pronta');
    unawaited(
      showDialog<void>(
        context: navegador.currentContext!,
        builder: (_) => const AlertDialog(title: Text('Janela de teste')),
      ),
    );
    await _quadros(tester, 2);
    expect(find.text('Janela de teste'), findsOneWidget);

    piloto.voltar();
    await _quadros(tester, 2);
    expect(find.text('Janela de teste'), findsNothing);
    expect(piloto.tituloPronto, isTrue, reason: 'só a janela devia fechar');
  }, variant: celular);

  testWidgets('os passos sem vídeo dão certo no app inteiro e não deixam rastro', (tester) async {
    await montar(tester);
    await cgflixWriteSearchHistory(['busca antiga']);
    final gancho = FlutterError.onError;

    final r = await rodar(tester, {
      'Servidores respondem',
      'Início e abas',
      'Abrir um título e voltar',
      'Temporadas de uma série',
      'Busca',
    });

    final estados = {for (final x in r) x.nome: x.estado};
    expect(estados, {
      'Servidores respondem': EstadoDoPasso.passou,
      'Início e abas': EstadoDoPasso.passou,
      'Abrir um título e voltar': EstadoDoPasso.passou,
      // A série da fixture tem uma temporada só: não há outra para abrir.
      'Temporadas de uma série': EstadoDoPasso.pulado,
      'Busca': EstadoDoPasso.passou,
    }, reason: contar(r));
    expect(piloto.noInicio, isTrue);
    expect(await cgflixReadSearchHistory(), ['busca antiga']);
    expect(FlutterError.onError, same(gancho));
    expect(SemRastro.ativo, isFalse);
  }, variant: celular);

  testWidgets('troca de temporada pela lista e conta os episódios da outra', (tester) async {
    await montar(tester, duasTemporadas: true);
    final r = await rodar(tester, {'Temporadas de uma série'});
    expect(r.single.estado, EstadoDoPasso.passou, reason: contar(r));
    expect(r.single.notas, ['2 temporadas', '2 episódios na que foi aberta']);
  }, variant: celular);

  testWidgets('sem série que sirva no Início, procura na biblioteca', (tester) async {
    await montar(tester, outraSerieNaBiblioteca: true);
    final r = await rodar(tester, {'Temporadas de uma série'});
    expect(r.single.estado, EstadoDoPasso.passou, reason: contar(r));
    expect(r.single.notas, ['2 temporadas', '2 episódios na que foi aberta']);
  }, variant: celular);

  testWidgets('servidor que não responde às séries não prende o passo até o limite', (tester) async {
    await montar(tester, outraSerieNaBiblioteca: true);
    fixture.temporadasPresas = true;
    final r = await rodar(tester, {'Temporadas de uma série'});
    expect(r.single.estado, EstadoDoPasso.pulado, reason: contar(r));
    expect(r.single.duracao, lessThan(const Duration(seconds: 45)));
  }, variant: celular);

  testWidgets('no modo infantil não procura série fora do Início', (tester) async {
    await montar(tester, outraSerieNaBiblioteca: true);
    addTearDown(HeisucaKids.instance.debugReset);
    await tester.runAsync(
      () => HeisucaKids.instance.save(
        HeisucaKidsRecord(
          parentProfileId: 'pai',
          kidsProfileId: 'familia',
          variant: CgflixThemeVariant.ichigo,
          ceiling: 'livre',
          pinHash: computePinHash('2468'),
          name: 'Ana',
        ),
      ),
    );
    // A prateleira infantil troca as fileiras de sempre.
    for (var i = 0; i < 20 && find.text('Desenhos').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Desenhos'), findsOneWidget);
    final r = await rodar(tester, {'Temporadas de uma série'});
    expect(r.single.estado, EstadoDoPasso.pulado, reason: contar(r));
    expect(r.single.motivo, 'nenhuma série com mais de uma temporada foi encontrada');
  }, variant: celular);

  testWidgets('Plex de outra pessoa desligado não reprova; o seu, desligado, reprova', (tester) async {
    await montar(tester);
    PlexServer plex(String id, String nome, {required bool seu}) =>
        PlexServer(name: nome, clientIdentifier: id, accessToken: 'token', connections: const [], owned: seu);
    fixture.manager.markPlexConnectionAuthError(
      PlexAccountConnection(
        id: 'conta',
        accountToken: 'token',
        clientIdentifier: 'aparelho',
        accountLabel: 'Conta',
        servers: [plex('de-outro', 'Cinemateca', seu: false), plex('meu', 'Acervo antigo', seu: true)],
        createdAt: DateTime(2026),
      ),
      profileId: 'perfil',
    );

    fixture.servers.setExpectedVisibleServerIds({'srv-1', 'de-outro'});
    final comODeOutro = (await rodar(tester, {'Servidores respondem'})).single;
    expect(comODeOutro.estado, EstadoDoPasso.passou, reason: contar([comODeOutro]));
    expect(comODeOutro.notas, containsAll(['1 de 2 responderam', '1 compartilhado com você não respondeu']));
    expect(comODeOutro.soNaTela, ['sem resposta: Cinemateca']);

    fixture.servers.setExpectedVisibleServerIds({'srv-1', 'meu'});
    final comOMeu = (await rodar(tester, {'Servidores respondem'})).single;
    expect(comOMeu.estado, EstadoDoPasso.falhou, reason: contar([comOMeu]));
    expect(comOMeu.soNaTela, ['sem resposta: Acervo antigo']);
  }, variant: celular);

  testWidgets('com o Início vazio, o passo diz que não há título', (tester) async {
    await montar(tester, cenario: 'vazio');
    final r = await rodar(tester, {'Abrir um título e voltar'});
    expect(r.single.estado, EstadoDoPasso.falhou);
    expect(r.single.motivo, contains('o Início não mostrou nenhum título'));
  }, variant: celular);

  testWidgets('erro de tela durante o teste é contado, sem levar o texto do erro', (tester) async {
    await montar(tester);
    final gancho = FlutterError.onError;
    final repassados = <FlutterErrorDetails>[];
    FlutterError.onError = repassados.add;
    try {
      piloto.preparar();
      expect(SemRastro.ativo, isTrue);
      FlutterError.reportError(FlutterErrorDetails(exception: StateError('Nome da pessoa')));
      expect(piloto.colherErros(), ['StateError']);
      expect(piloto.colherErros(), isEmpty);
      expect(repassados, hasLength(1), reason: 'quem já ouvia os erros continua ouvindo');
      final fim = piloto.encerrar();
      await _quadros(tester, 4);
      await fim;
      expect(FlutterError.onError, equals(repassados.add));
    } finally {
      FlutterError.onError = gancho;
    }
    expect(SemRastro.ativo, isFalse);
  }, variant: celular);

  testWidgets('a medida de fluidez para de ouvir os quadros no fim', (tester) async {
    await montar(tester);
    void quadro() => tester.platformDispatcher.onReportTimings!([
      FrameTiming(
        vsyncStart: 0,
        buildStart: 0,
        buildFinish: 9000,
        rasterStart: 9000,
        rasterFinish: 12000,
        rasterFinishWallTime: 12000,
      ),
    ]);
    final outro = FluidezDaTela()..ligar();
    addTearDown(outro.desligar);
    piloto
      ..preparar()
      ..comecarMedida();
    quadro();
    expect(piloto.quadrosMedidos, 1);
    final fim = piloto.encerrar();
    await _quadros(tester, 4);
    await fim;
    quadro();
    expect(piloto.quadrosMedidos, 1);
    expect(outro.quadros, 2, reason: 'só a medida do teste para');
  }, variant: celular);

  testWidgets('depois de encerrar, o que sobrou de um passo não gira mais a tela', (tester) async {
    await montar(tester);
    piloto
      ..preparar()
      ..girar(deitada: true);
    final fim = piloto.encerrar();
    await _quadros(tester, 4);
    await fim;
    expect(saidas, contains('SystemChrome.setPreferredOrientations'));
    saidas.clear();
    piloto.girar(deitada: false);
    await tester.pump();
    expect(saidas, isNot(contains('SystemChrome.setPreferredOrientations')));
  }, variant: celular);

  testWidgets('se o app não voltou ao Início, o encerramento avisa', (tester) async {
    await montar(tester);
    piloto.preparar();
    unawaited(
      navegador.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const PopScope(canPop: false, child: Scaffold())),
      ),
    );
    await _quadros(tester, 2);
    Object? erro;
    var acabou = false;
    unawaited(
      piloto
          .encerrar()
          .catchError((Object e) {
            erro = e;
          })
          .whenComplete(() => acabou = true),
    );
    await _quadros(tester, 20);
    expect(acabou, isTrue);
    expect(erro, isA<StateError>());
    expect(SemRastro.ativo, isFalse, reason: 'o resto volta ao normal mesmo assim');
  }, variant: celular);

  testWidgets('quem saiu do app no meio só vê o aviso se ele não voltar ao Início', (tester) async {
    await montar(tester);
    piloto.preparar();
    await ate(tester, () => piloto.tocarAba(1) && piloto.abaAberta == 1, 'a aba não abriu');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    Object? erro;
    var acabou = false;
    unawaited(
      piloto
          .encerrar()
          .catchError((Object e) {
            erro = e;
          })
          .whenComplete(() => acabou = true),
    );
    await _quadros(tester, 20);
    expect(SemRastro.ativo, isFalse, reason: 'o que é da pessoa volta mesmo com o app escondido');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _quadros(tester, 4);
    expect(acabou, isTrue);
    expect(erro, isNull);
    expect(piloto.noInicio, isTrue);
  }, variant: celular);
}
