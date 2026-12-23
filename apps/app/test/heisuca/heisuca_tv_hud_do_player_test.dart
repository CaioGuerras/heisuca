import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'package:heisuca/database/app_database.dart';
import 'package:heisuca/features/player_tv/barra_do_player_tv.dart';
import 'package:heisuca/focus/input_mode_tracker.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/media_item.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/models/livetv_capture_buffer.dart';
import 'package:heisuca/mpv/mpv.dart';
import 'package:heisuca/providers/playback_state_provider.dart';
import 'package:heisuca/services/pip_service.dart';
import 'package:heisuca/services/settings_service.dart';
import 'package:heisuca/services/video_volume_controller.dart';
import 'package:heisuca/utils/platform_detector.dart';
import 'package:heisuca/widgets/app_bar_back_button.dart';
import 'package:heisuca/widgets/system_clock.dart';
import 'package:heisuca/widgets/video_controls/player_chrome_controller.dart';
import 'package:heisuca/widgets/video_controls/video_controls.dart';
import 'package:heisuca/widgets/video_controls/widgets/live_timeline_bar.dart';
import 'package:heisuca/widgets/video_controls/widgets/player_toast_indicator.dart';
import 'package:heisuca/widgets/video_controls/widgets/timeline_slider.dart';

import '../test_helpers/media_items.dart';
import '../test_helpers/prefs.dart';
import '../test_helpers/theme.dart';

/// Tamanho do player na TV: o `HeisucaTvCanvas` dele usa a referência de 1600.
const _tela = Size(1600, 900);

class _PlayerParado implements Player {
  @override
  String get playerType => 'mpv';

  @override
  PlayerState get state =>
      const PlayerState(playing: true, position: Duration(minutes: 5), duration: Duration(minutes: 30), seekable: true);

  @override
  PlayerStreams get streams => const PlayerStreams(
    playing: Stream<bool>.empty(),
    completed: Stream<bool>.empty(),
    buffering: Stream<bool>.empty(),
    position: Stream<Duration>.empty(),
    duration: Stream<Duration>.empty(),
    seekable: Stream<bool>.empty(),
    buffer: Stream<Duration>.empty(),
    volume: Stream<double>.empty(),
    rate: Stream<double>.empty(),
    tracks: Stream<Tracks>.empty(),
    track: Stream<TrackSelection>.empty(),
    log: Stream<PlayerLog>.empty(),
    error: Stream<PlayerError>.empty(),
    audioDevice: Stream<AudioDevice>.empty(),
    audioDevices: Stream<List<AudioDevice>>.empty(),
    bufferRanges: Stream<List<BufferRange>>.empty(),
    playbackRestart: Stream<void>.empty(),
    backendSwitched: Stream<void>.empty(),
  );

  @override
  Future<void> setProperty(String name, String value) async {}

  @override
  Future<String?> getProperty(String name) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase banco;
  late _PlayerParado player;
  late PlayerChromeController chrome;
  late PlayerToastController toast;
  late VideoVolumeController volume;
  late PlaybackStateProvider fila;
  late ValueNotifier<bool> temQuadro;

  setUp(() async {
    await LocaleSettings.setLocale(AppLocale.pt);
    await initializeDateFormatting('pt');
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    final ajustes = await SettingsService.getInstance();
    TvDetectionService.debugSetTvOverride(true);
    PipService().isPipActive.value = false;
    banco = AppDatabase.forTesting(NativeDatabase.memory());
    player = _PlayerParado();
    chrome = PlayerChromeController(initiallyVisible: false);
    toast = PlayerToastController();
    volume = VideoVolumeController(player: player, settings: ajustes, initialVolume: 100);
    fila = PlaybackStateProvider();
    temQuadro = ValueNotifier<bool>(true);
  });

  tearDown(() async {
    TvDetectionService.debugSetTvOverride(null);
    temQuadro.dispose();
    volume.dispose();
    fila.dispose();
    chrome.dispose();
    toast.dispose();
    await banco.close();
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  Future<void> abrir(WidgetTester tester, MediaItem item, {bool aoVivo = false, CaptureBuffer? guardado}) async {
    tester.view.physicalSize = _tela;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    chrome.show();
    await tester.pumpWidget(
      InputModeTracker(
        child: MultiProvider(
          providers: [
            Provider<AppDatabase>.value(value: banco),
            ChangeNotifierProvider<PlaybackStateProvider>.value(value: fila),
          ],
          child: MaterialApp(
            theme: ThemeData(extensions: const [testMonoTokens]),
            home: Scaffold(
              body: PlexVideoControls(
                player: player,
                volumeController: volume,
                metadata: item,
                toastController: toast,
                chromeController: chrome,
                hasFirstFrame: temQuadro,
                canNavigateMediaItems: true,
                canControl: true,
                isLive: aoVivo,
                captureBuffer: guardado,
                liveEpochForPosition: (posicao) => 1000 + posicao.inSeconds,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> fechar(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox.shrink());
  }

  MediaItem episodio() => testMediaItem(
    id: 'hud-episodio',
    kind: MediaKind.episode,
    title: 'A Tiny Happenstance',
    grandparentTitle: 'Star Blazers',
    parentIndex: 1,
    index: 1,
    durationMs: const Duration(minutes: 103).inMilliseconds,
  );

  testWidgets('todo texto do HUD fica dentro dos 5 % que a TV pode cortar', (tester) async {
    await abrir(tester, episodio());
    final segura = Rect.fromLTRB(_tela.width * .05, _tela.height * .05, _tela.width * .95, _tela.height * .95);
    final textos = find.byType(Text).evaluate().toList();
    expect(textos, isNotEmpty);
    for (final elemento in textos) {
      final caixa = tester.getRect(find.byElementPredicate((e) => e == elemento));
      final texto = (elemento.widget as Text).data;
      expect(caixa.left, greaterThanOrEqualTo(segura.left), reason: '"$texto" à esquerda');
      expect(caixa.top, greaterThanOrEqualTo(segura.top), reason: '"$texto" em cima');
      expect(caixa.right, lessThanOrEqualTo(segura.right), reason: '"$texto" à direita');
      expect(caixa.bottom, lessThanOrEqualTo(segura.bottom), reason: '"$texto" embaixo');
    }
    await fechar(tester);
  });

  testWidgets('relógio e "Termina às" no alto à direita, em tamanho de sofá', (tester) async {
    await abrir(tester, episodio());
    final relogio = tester.widget<Text>(find.descendant(of: find.byType(SystemClock), matching: find.byType(Text)));
    expect(relogio.style?.fontSize, greaterThanOrEqualTo(24));
    final termina = find.textContaining('Termina às');
    expect(termina, findsOneWidget);
    expect(tester.widget<Text>(termina).style?.fontSize, greaterThanOrEqualTo(18));
    expect(tester.getRect(termina).center.dx, greaterThan(_tela.width * .75));
    expect(tester.getRect(termina).bottom, lessThan(_tela.height * .25));
    await fechar(tester);
  });

  testWidgets('obra e episódio embaixo à esquerda, acima da barra de tempo', (tester) async {
    await abrir(tester, episodio());
    final obra = tester.getRect(find.text('Star Blazers'));
    final linha = tester.getRect(find.text('T1:E1 · A Tiny Happenstance'));
    final barra = tester.getRect(find.byType(TimelineSlider));
    expect(obra.top, greaterThan(_tela.height * .5));
    expect(obra.left, moreOrLessEquals(barra.left, epsilon: 1));
    expect(linha.left, moreOrLessEquals(barra.left, epsilon: 1));
    expect(linha.top, greaterThanOrEqualTo(obra.bottom));
    expect(linha.bottom, lessThanOrEqualTo(barra.top));
    await fechar(tester);
  });

  testWidgets('tempos sob a barra e a barra na largura toda', (tester) async {
    await abrir(tester, episodio());
    final barra = tester.getRect(find.byType(TimelineSlider));
    final passou = tester.getRect(find.text('5:00'));
    final falta = tester.getRect(find.text('-25:00'));
    expect(barra.width, moreOrLessEquals(_tela.width * .9, epsilon: 1));
    expect(passou.top, greaterThanOrEqualTo(barra.bottom));
    expect(passou.left, moreOrLessEquals(barra.left, epsilon: 1));
    expect(falta.right, moreOrLessEquals(barra.right, epsilon: 1));
    expect(tester.getRect(find.byType(BarraDoPlayerTv)).top, greaterThanOrEqualTo(passou.bottom));
    await fechar(tester);
  });

  testWidgets('sem botão de voltar na tela: o controle já tem a tecla', (tester) async {
    await abrir(tester, episodio());
    expect(find.byType(AppBarBackButton), findsNothing);
    await fechar(tester);
  });

  testWidgets('filme mostra ano e duração no formato da ficha', (tester) async {
    await abrir(
      tester,
      testMediaItem(
        id: 'hud-filme',
        kind: MediaKind.movie,
        title: 'Filme de Teste',
        year: 2021,
        durationMs: const Duration(minutes: 103).inMilliseconds,
      ),
    );
    expect(find.text('Filme de Teste'), findsOneWidget);
    expect(find.text('2021 · 1 h 43 min'), findsOneWidget);
    expect(find.textContaining('1h 43m'), findsNothing);
    await fechar(tester);
  });

  testWidgets('carregando, a obra já aparece no lugar em que vai ficar e a barra não', (tester) async {
    bool barraVisivel() => tester
        .widgetList<Visibility>(find.ancestor(of: find.byType(TimelineSlider), matching: find.byType(Visibility)))
        .every((camada) => camada.visible);
    temQuadro.value = false;
    await abrir(tester, episodio());
    final antes = tester.getRect(find.text('Star Blazers'));
    expect(barraVisivel(), isFalse);
    temQuadro.value = true;
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Star Blazers')), antes);
    expect(barraVisivel(), isTrue);
    await fechar(tester);
  });

  MediaItem canal() => testMediaItem(id: 'hud-canal', kind: MediaKind.clip, title: 'Canal de Teste');

  testWidgets('ao vivo não promete fim nem mostra barra de tempo de filme', (tester) async {
    await abrir(tester, canal(), aoVivo: true);
    expect(find.text('Canal de Teste'), findsOneWidget);
    expect(find.text('Ao vivo'), findsOneWidget);
    expect(find.textContaining('Termina às'), findsNothing);
    expect(find.byType(TimelineSlider), findsNothing);
    expect(find.byType(LiveTimelineBar), findsNothing);
    expect(tester.widget<BarraDoPlayerTv>(find.byType(BarraDoPlayerTv)).transporte, hasLength(1));
    await fechar(tester);
  });

  testWidgets('ao vivo com a transmissão guardada mostra a barra própria na largura toda', (tester) async {
    await abrir(
      tester,
      canal(),
      aoVivo: true,
      guardado: const CaptureBuffer(startedAt: 1000, seekStartSeconds: 0, seekEndSeconds: 600),
    );
    expect(find.byType(TimelineSlider), findsNothing);
    expect(tester.getRect(find.byType(LiveTimelineBar)).width, moreOrLessEquals(_tela.width * .9, epsilon: 1));
    expect(tester.widget<BarraDoPlayerTv>(find.byType(BarraDoPlayerTv)).transporte, hasLength(3));
    await fechar(tester);
  });
}
