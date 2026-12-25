import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/database/app_database.dart';
import 'package:heisuca/design/componentes/toque.dart';
import 'package:heisuca/features/baixados/ligacao.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/ids.dart';
import 'package:heisuca/media/media_backend.dart';
import 'package:heisuca/media/media_item.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/media/media_server_client.dart';
import 'package:heisuca/models/download_models.dart';
import 'package:heisuca/mpv/player/player_base.dart';
import 'package:heisuca/profiles/active_profile_provider.dart';
import 'package:heisuca/providers/account_preferences_controller.dart';
import 'package:heisuca/providers/download_provider.dart';
import 'package:heisuca/providers/multi_server_provider.dart';
import 'package:heisuca/providers/playback_state_provider.dart';
import 'package:heisuca/providers/shader_provider.dart';
import 'package:heisuca/screens/video_player_screen.dart';
import 'package:heisuca/services/background_work_diagnostics_service.dart';
import 'package:heisuca/services/download_storage_service.dart';
import 'package:heisuca/services/multi_server_manager.dart';
import 'package:heisuca/services/music/music_playback_service.dart';
import 'package:heisuca/services/offline_watch_sync_service.dart';
import 'package:heisuca/services/playback_coordinator.dart';
import 'package:heisuca/services/settings_service.dart';
import 'package:heisuca/utils/video_player_navigation.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';

import '../design/componentes/apoio.dart';
import '../test_helpers/download_fixtures.dart';
import '../test_helpers/hdr_startup.dart';
import '../test_helpers/io_fakes.dart';
import '../test_helpers/mock_player_channels.dart';
import '../test_helpers/multi_server_fixtures.dart';
import '../test_helpers/pump.dart';
import '../test_helpers/stub_music_playback_service.dart';

/// Relato de 24/12: conta só do Plex, episódio baixado, modo avião. Sem rede o
/// Plex não registra cliente nenhum, e o player aberto pela aba Baixados parava
/// em "Nenhum servidor disponível" com o arquivo no aparelho. Só um dos testes
/// monta o player: uma segunda tela no mesmo isolate não chega ao `initialize`
/// (ver [installHdrStartupHarness]).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory pasta;
  late PathProviderPlatform caminhosDeAntes;
  late AppDatabase banco;

  setUp(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    await initializeDateFormatting('en');
    pasta = await Directory.systemTemp.createTemp('baixado_sem_conexao_test_');
    caminhosDeAntes = PathProviderPlatform.instance;
    PathProviderPlatform.instance = FakePathProvider(pasta);
    await installHdrStartupHarness();
    DownloadStorageService.resetForTesting();
    await DownloadStorageService.instance.initialize(SettingsService.instance);
    banco = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await banco.close();
    DownloadStorageService.resetForTesting();
    SettingsService.resetForTesting();
    PathProviderPlatform.instance = caminhosDeAntes;
    if (await pasta.exists()) await pasta.delete(recursive: true);
  });

  Future<_Cena> montar(WidgetTester tester) async {
    final arquivo = File(p.join(pasta.path, 'episodio.mkv'))..writeAsBytesSync(const [1, 2, 3]);
    late DownloadedMediaItem linha;
    await tester.runAsync(() async {
      await banco.insertDownload(
        serverId: ServerId('casa'),
        ratingKey: 'e1',
        globalKey: 'casa:e1',
        type: 'episode',
        status: DownloadStatus.completed.index,
      );
      await banco.update(banco.downloadedMedia).write(DownloadedMediaCompanion(videoFilePath: Value(arquivo.path)));
      linha = await banco.select(banco.downloadedMedia).getSingle();
    });

    final servidores = testMultiServer();
    final baixados = _UmEpisodioPronto(linha);
    final perfis = _PerfilAtivo();
    final progresso = OfflineWatchSyncService(database: banco, serverManager: servidores.manager);
    final contas = AccountPreferencesController();
    final mensageiro = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const janela = MethodChannel('window_manager');
    const midia = MethodChannel('com.edde746.os_media_controls/methods');
    const eventosDeMidia = MethodChannel('com.edde746.os_media_controls/events');
    mensageiro.setMockMethodCallHandler(janela, (call) async => call.method.startsWith('is') ? false : null);
    mensageiro.setMockMethodCallHandler(midia, (call) async => null);
    mensageiro.setMockMethodCallHandler(eventosDeMidia, (call) async => null);
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 3;
    addTearDown(() {
      mensageiro.setMockMethodCallHandler(janela, null);
      mensageiro.setMockMethodCallHandler(midia, null);
      mensageiro.setMockMethodCallHandler(eventosDeMidia, null);
      tester.view.reset();
      progresso.dispose();
      contas.dispose();
      baixados.dispose();
      perfis.dispose();
    });

    final rotas = _RotasAbertas();
    final tela = MultiProvider(
      providers: [
        ChangeNotifierProvider<DownloadProvider>.value(value: baixados),
        ChangeNotifierProvider<ActiveProfileProvider>.value(value: perfis),
        ChangeNotifierProvider<MultiServerProvider>.value(value: servidores.provider),
        ChangeNotifierProvider<OfflineWatchSyncService>.value(value: progresso),
        ChangeNotifierProvider<AccountPreferencesController>.value(value: contas),
        ChangeNotifierProvider(create: (_) => PlaybackStateProvider()),
        ChangeNotifierProvider(create: (_) => ShaderProvider()),
        ChangeNotifierProvider<MusicPlaybackService>(create: (_) => StubMusicPlaybackService()),
        Provider<AppDatabase>.value(value: banco),
      ],
      child: naTela(
        Navigator(
          observers: [rotas],
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => LigacaoDosBaixados(aoExplorar: () {}, medirEspaco: () async => null),
          ),
        ),
      ),
    );
    return (arquivo: arquivo.path, tela: tela, rotas: rotas, servidores: servidores.manager);
  }

  Future<void> tocarEmAssistir(WidgetTester tester) async {
    final assistir = find.byWidgetPredicate((w) => w is Toque && w.rotulo == 'Episódio 1, Pronto, assistir');
    await pumpUntil(tester, () => assistir.evaluate().isNotEmpty, describe: () => 'o episódio não apareceu');
    await tester.pumpAndSettle();
    await tester.tap(assistir);
  }

  testWidgets('sem servidor nenhum, o episódio baixado abre pelo arquivo do aparelho', (tester) async {
    final cena = await montar(tester);
    final abertos = <String>[];
    await withMockPlayerChannels(
      methodChannelName: 'app.heisuca/mpv_player',
      eventChannelName: 'app.heisuca/mpv_player/events',
      methodHandler: (call) async {
        if (call.method == 'initialize') return true;
        if (call.method != 'command') return null;
        final args = (call.arguments as Map?)?['args'];
        if (args is! List || args.isEmpty || args.first != 'loadfile') return null;
        abertos.add(args[1] as String);
        final player =
            tester.state<VideoPlayerScreenState>(find.byType(VideoPlayerScreen, skipOffstage: false)).player!
                as PlayerBase;
        player.handlePlayerEvent('start-file', {'sourceId': abertos.length});
        player.handlePlayerEvent('file-loaded', {'sourceId': abertos.length});
        player.handlePlayerEvent('playback-restart', {'sourceId': abertos.length, 'positionSeconds': 0.0});
        return null;
      },
      testBody: () async {
        await tester.pumpWidget(cena.tela);
        await tocarEmAssistir(tester);

        final semServidor = find.textContaining(t.messages.serverUnavailableForProfile);
        // Sem rede o player espera até 2 s pelas preferências da conta antes de abrir.
        for (var i = 0; i < 60 && abertos.isEmpty && semServidor.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        }
        expect(semServidor, findsNothing, reason: 'o arquivo está no aparelho: não depende de servidor');
        expect(abertos, [contains(cena.arquivo)]);

        var encerrado = false;
        final fim = PlaybackCoordinator.instance.shutdownVideo().whenComplete(() => encerrado = true);
        await pumpUntil(tester, () => encerrado);
        await fim;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });

  // Nestes dois o player não chega a montar: basta saber com que modo a rota nasceu.
  Future<bool> abreSemServidor(WidgetTester tester, _Cena cena) async {
    await tester.pumpWidget(cena.tela);
    await tocarEmAssistir(tester);
    for (var i = 0; i < 50 && cena.rotas.player == null; i++) {
      await tester.idle();
    }
    final rota = cena.rotas.player;
    expect(rota, isNotNull, reason: 'o toque não abriu o player');
    final contexto = tester.element(find.byType(LigacaoDosBaixados));
    var tela = rota!.builder(contexto);
    while (tela is! VideoPlayerScreen) {
      tela = switch (tela) {
        Builder(:final builder) => builder(contexto),
        Theme(:final child) => child,
        AnnotatedRegion<SystemUiOverlayStyle>(:final child?) => child,
        _ => throw TestFailure('camada inesperada em volta do player: ${tela.runtimeType}'),
      };
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    return tela.isOffline;
  }

  testWidgets('com o servidor no ar, o player continua no modo com servidor', (tester) async {
    final cena = await montar(tester);
    cena.servidores.debugRegisterClientForTesting(_ServidorPlex());
    expect(await abreSemServidor(tester, cena), isFalse, reason: 'a fila de episódios do servidor depende disto');
  });

  testWidgets('com o servidor conhecido mas fora do ar, abre só pelo arquivo', (tester) async {
    final cena = await montar(tester);
    cena.servidores.debugRegisterClientForTesting(_ServidorPlex(), online: false);
    expect(await abreSemServidor(tester, cena), isTrue);
  });
}

typedef _Cena = ({String arquivo, Widget tela, _RotasAbertas rotas, MultiServerManager servidores});

class _RotasAbertas extends NavigatorObserver {
  VideoPlayerRoute? player;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is VideoPlayerRoute) player = route;
  }
}

class _ServidorPlex implements MediaServerClient {
  @override
  ServerId get serverId => ServerId('casa');
  @override
  MediaBackend get backend => MediaBackend.plex;
  @override
  void close() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Um episódio do Plex já baixado, com a linha real do banco.
class _UmEpisodioPronto extends ChangeNotifier implements DownloadProvider {
  _UmEpisodioPronto(this.linha);

  final DownloadedMediaItem linha;
  static final _item = MediaItem.plex(
    id: 'e1',
    kind: MediaKind.episode,
    title: 'Episódio 1',
    serverId: 'casa',
    grandparentId: 'serie',
    grandparentTitle: 'Nome da série',
    parentIndex: 1,
    index: 1,
  );
  static const _progresso = DownloadProgress(globalKey: 'casa:e1', status: DownloadStatus.completed);

  @override
  Map<String, DownloadProgress> get downloads => {'casa:e1': _progresso};
  @override
  MediaItem? getMetadata(String chave) => chave == 'casa:e1' ? _item : null;
  @override
  DownloadProgress? getProgress(String chave) => downloads[chave];
  @override
  bool isDownloaded(String chave) => chave == 'casa:e1';
  @override
  Future<DownloadedMediaItem?> getCompletedDownload(String chave) async => isDownloaded(chave) ? linha : null;
  @override
  List<MediaItem> getDownloadedEpisodesForShow(String chave) => [_item];
  @override
  String? getArtworkLocalPath(ServerId id, String? caminho) => null;
  @override
  Future<void> ensureInitialized() async {}
  @override
  DownloadActivitySnapshot downloadActivitySnapshot() => (
    activeTasks: 0,
    completedTasks: 1,
    failedTasks: 0,
    downloadedBytes: 3,
    progressUnits: 0,
    networkAvailable: false,
    networkStateGeneration: 0,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PerfilAtivo extends ChangeNotifier implements ActiveProfileProvider {
  @override
  String? get activeId => 'perfil-1';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
