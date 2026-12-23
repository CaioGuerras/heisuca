// Painéis do player da TV (tela de referência de 1600 em 1920×1080), para revisão visual.
//   HEISUCA_SNAPSHOT=1 flutter test test/visual/tv_painel_player_test.dart --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_canvas.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/media_source_info.dart';
import 'package:heisuca/mpv/mpv.dart';
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/utils/platform_detector.dart';
import 'package:heisuca/widgets/overlay_sheet.dart';
import 'package:heisuca/widgets/video_controls/models/track_controls_state.dart';
import 'package:heisuca/widgets/video_controls/sheets/chapter_sheet.dart';
import 'package:heisuca/widgets/video_controls/sheets/track_sheet.dart';
import 'package:heisuca/widgets/video_controls/sheets/video_settings_sheet.dart';

import '../test_helpers/heisuca_p3_fixture.dart';
import '../test_helpers/player_streams.dart';
import '../test_helpers/prefs.dart';
import 'heisuca_snapshot.dart';

void main() {
  late HeisucaP3Fixture fixture;

  setUp(() async {
    resetSharedPreferencesForTest();
    await LocaleSettings.setLocale(AppLocale.pt);
    TvDetectionService.debugSetTvOverride(true);
    fixture = HeisucaP3Fixture();
    await fixture.initialize(settings.ThemeMode.dark);
  });

  tearDown(() => TvDetectionService.debugSetTvOverride(null));

  final player = _PlayerDaCaptura();
  final telas = <(String, WidgetBuilder, int)>[
    ('faixas', (_) => TrackSheet(player: player, trackControlsState: const TrackControlsState(canControl: true)), 1),
    (
      'ajustes',
      (_) => VideoSettingsSheet(player: player, trackControlsState: const TrackControlsState(canControl: true)),
      1,
    ),
    (
      'capitulos',
      (_) => ChapterSheet(
        player: player,
        chapters: [
          for (var i = 0; i < 9; i++)
            MediaChapter(
              id: i,
              index: i,
              title: i == 0 ? 'Abertura' : 'Capítulo ${i + 1}',
              startTimeOffset: i * 300000,
              endTimeOffset: (i + 1) * 300000,
            ),
        ],
        chaptersLoaded: true,
        canControl: true,
      ),
      1,
    ),
  ];

  for (final (nomeDoTema, tema) in [('glicinia', CgflixThemeVariant.glicinia), ('oled', CgflixThemeVariant.oled)]) {
    for (final (nome, painel, descidas) in telas) {
      testWidgets('Painel do player na TV ($nomeDoTema): $nome', (tester) async {
        await heisucaLoadFonts();
        tester.view.physicalSize = const Size(1920, 1080);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          fixture.wrap(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: cgflixAppTheme(tema),
              home: HeisucaTvCanvas(
                larguraReferencia: HeisucaTvCanvas.larguraReferenciaPlayer,
                child: OverlaySheetHost(
                  colunaNaTv: true,
                  child: Scaffold(
                    // Um quadro claro no lugar do vídeo: mostra a borda do painel e o véu.
                    backgroundColor: const Color(0xFF5B6B7A),
                    body: Builder(
                      builder: (context) => TextButton(
                        onPressed: () => OverlaySheetController.of(context).show<void>(builder: painel),
                        child: const Text('Abrir'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        for (var i = 0; i < descidas; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/tv_painel_${nomeDoTema}_$nome.png'));
      }, skip: !heisucaSnapshotEnabled);
    }
  }
}

class _PlayerDaCaptura implements Player {
  final PlayerStreams _streams = emptyPlayerStreams();

  @override
  PlayerState get state => const PlayerState(
    duration: Duration(minutes: 45),
    position: Duration(minutes: 6),
    tracks: Tracks(
      audio: [
        AudioTrack(id: 'a1', language: 'por', codec: 'eac3', channels: 6),
        AudioTrack(id: 'a2', language: 'eng', codec: 'aac', channels: 2),
        AudioTrack(id: 'a3', title: 'Comentários do diretor', language: 'eng', codec: 'aac', channels: 2),
      ],
      subtitle: [
        SubtitleTrack(id: 's1', language: 'por', codec: 'subrip'),
        SubtitleTrack(id: 's2', title: 'Forced', language: 'por', codec: 'ass', isForced: true),
        SubtitleTrack(id: 's3', title: 'SDH', language: 'eng', codec: 'subrip'),
        SubtitleTrack(id: 's4', language: 'spa', codec: 'subrip'),
      ],
    ),
    track: TrackSelection(
      audio: AudioTrack(id: 'a1'),
      subtitle: SubtitleTrack(id: 's1'),
    ),
  );

  @override
  PlayerStreams get streams => _streams;

  @override
  String get playerType => 'exoplayer';

  @override
  bool get supportsSecondarySubtitles => false;

  @override
  Future<bool> isHdrOutputSupported() async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
