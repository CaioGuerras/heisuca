import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/media/ids.dart';
import 'package:heisuca/media/media_backend.dart';
import 'package:heisuca/media/media_item.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/media/media_server_client.dart';
import 'package:heisuca/media/media_source_info.dart';
import 'package:heisuca/mpv/mpv.dart';
import 'package:heisuca/services/episode_track_carry.dart';
import 'package:heisuca/services/settings_service.dart';
import 'package:heisuca/services/subtitle_preference.dart';
import 'package:heisuca/services/track_selection_service.dart';

import '../test_helpers/media_items.dart';
import '../test_helpers/prefs.dart';

MediaItem episode({
  String id = 'ep-1',
  String? series = 'series-a',
  String? server = 'srv-1',
  MediaKind kind = MediaKind.episode,
  MediaBackend backend = MediaBackend.jellyfin,
}) => testMediaItem(id: id, kind: kind, backend: backend, serverId: server, grandparentId: series);

class _Client implements MediaServerClient, ScopedMediaServerClient {
  @override
  ServerId get serverId => ServerId('srv-1');
  @override
  MediaBackend get backend => MediaBackend.jellyfin;
  @override
  String scopedServerId = 'srv-1/user-a';
  @override
  Object authenticationSessionId = Object();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Client client;
  late EpisodeTrackScope scope;
  setUp(() {
    client = _Client();
    scope = EpisodeTrackScope.capture(episode(), client)!;
  });

  test('mesma série permite trocar temporada e episódio', () {
    expect(scope.accepts(episode(id: 'ep-2'), client), isTrue);
  });
  for (final target in [
    episode(series: 'series-b'),
    episode(series: null),
    episode(series: ''),
    episode(server: 'srv-2'),
    episode(server: null),
    episode(kind: MediaKind.movie),
    episode(backend: MediaBackend.plex),
  ]) {
    test('limite recusa ${target.kind}/${target.grandparentId}/${target.serverId}/${target.backend}', () {
      expect(scope.accepts(target, client), isFalse);
    });
  }
  test('não captura filme, série sem identidade ou cliente ausente', () {
    expect(EpisodeTrackScope.capture(episode(kind: MediaKind.movie), client), isNull);
    expect(EpisodeTrackScope.capture(episode(series: null), client), isNull);
    expect(EpisodeTrackScope.capture(episode(), null), isNull);
  });
  test('troca de usuário no mesmo servidor recusa a herança', () {
    client.scopedServerId = 'srv-1/user-b';
    expect(scope.accepts(episode(id: 'ep-2'), client), isFalse);
  });
  test('troca da sessão autenticada recusa mesmo com namespace igual', () {
    client.authenticationSessionId = Object();
    expect(scope.accepts(episode(id: 'ep-2'), client), isFalse);
    expect(scope.accepts(episode(id: 'ep-2'), null), isFalse);
  });
  test('remove índice e URL, preserva papel completo e sem legenda', () {
    final carry = EpisodeTrackCarry(
      scope: scope,
      audio: const AudioTrack(id: '2', language: 'por', channels: 6),
      subtitle: const SubtitlePreference.track(
        SubtitleTrack(id: 'source:10', language: 'por', title: 'Completa', uri: 'file:///ep-1.srt', isExternal: true),
      ),
      secondary: const SubtitlePreference.off(),
    );
    expect(carry.audio!.id, carriedAudioTrackId);
    expect(carry.audio!.channels, 6);
    expect(carry.subtitle, isA<SubtitleIntentPreference>());
    expect((carry.subtitle! as SubtitleIntentPreference).intent.forced, isFalse);
    expect(carry.secondary, const SubtitlePreference.off());
  });
  test('sem escolha explícita não cria preferência', () {
    final carry = EpisodeTrackCarry(scope: scope);
    expect(carry.audio, isNull);
    expect(carry.subtitle, isNull);
    expect(carry.secondary, isNull);
  });

  for (final language in ['pt', 'por', 'pt-BR']) {
    test('índices reordenados e $language resolvem no catálogo novo', () {
      final carry = EpisodeTrackCarry(
        scope: scope,
        audio: const AudioTrack(id: '2', language: 'por'),
        subtitle: const SubtitlePreference.track(SubtitleTrack(id: 'source:10', language: 'por')),
      );
      final service = TrackSelectionService(metadata: episode(id: 'ep-2'));
      final audio = service.selectAudioTrack([
        AudioTrack(id: '1', language: language),
        const AudioTrack(id: '2', language: 'eng'),
      ], carry.audio);
      final subtitle = service.selectSubtitleTrack(
        [SubtitleTrack(id: '3', language: language), const SubtitleTrack(id: '10', language: 'fra')],
        carry.subtitle,
        audio!.track,
      );
      expect(audio.track.id, '1');
      expect(subtitle!.track.id, '3');
      expect(audio.priority, TrackSelectionPriority.navigation);
      expect(subtitle.priority, TrackSelectionPriority.navigation);
      // A mesma intenção também resolve nos índices negociados da fonte.
      expect(
        findSourceAudioTrackForIntent(carry.audio!, [
          MediaAudioTrack(id: 30, languageCode: language, selected: false),
          MediaAudioTrack(id: 2, languageCode: 'eng', selected: false),
        ])!.id,
        30,
      );
      expect(
        findSourceTrackForIntent((carry.subtitle! as SubtitleIntentPreference).intent, [
          MediaSubtitleTrack(id: 40, languageCode: language, selected: false, forced: false),
          MediaSubtitleTrack(id: 10, languageCode: 'fra', selected: false, forced: false),
        ])!.id,
        40,
      );
    });
  }

  test('idioma ausente usa a escolha do servidor para áudio e legenda', () {
    final carry = EpisodeTrackCarry(
      scope: scope,
      audio: const AudioTrack(id: '2', language: 'por'),
      subtitle: const SubtitlePreference.track(SubtitleTrack(id: '2', language: 'por')),
    );
    final service = TrackSelectionService(
      metadata: episode(id: 'ep-2'),
      plexMediaInfo: MediaSourceInfo(
        videoUrl: '',
        chapters: const [],
        audioTracks: [MediaAudioTrack(id: 8, languageCode: 'eng', selected: true)],
        subtitleTracks: [MediaSubtitleTrack(id: 9, languageCode: 'fra', selected: true, forced: false)],
      ),
    );
    final audio = service.selectAudioTrack(const [AudioTrack(id: '1', language: 'eng')], carry.audio)!;
    final subtitle = service.selectSubtitleTrack(
      const [SubtitleTrack(id: '1', language: 'fra')],
      carry.subtitle,
      audio.track,
    )!;
    expect(audio.priority, TrackSelectionPriority.serverSelected);
    expect(subtitle.priority, TrackSelectionPriority.serverSelected);
    expect(audio.track.language, 'eng');
    expect(subtitle.track.language, 'fra');
  });
  test('intenção recusada usa o servidor mesmo com preferência geral por português', () async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    final settings = await SettingsService.getInstance();
    await settings.write(SettingsService.heisucaPreferPortugueseAudio, true);
    final carry = EpisodeTrackCarry(
      scope: scope,
      audio: const AudioTrack(id: '2', language: 'eng'),
    );
    final service = TrackSelectionService(
      metadata: episode(id: 'ep-2'),
      plexMediaInfo: MediaSourceInfo(
        videoUrl: '',
        chapters: const [],
        subtitleTracks: const [],
        audioTracks: [
          MediaAudioTrack(id: 1, languageCode: 'por', selected: false),
          MediaAudioTrack(id: 2, languageCode: 'jpn', selected: true),
        ],
      ),
    );
    const tracks = [AudioTrack(id: '1', language: 'por'), AudioTrack(id: '2', language: 'jpn')];
    final result = service.selectAudioTrack(tracks, carry.audio)!;
    expect(result.track.language, 'jpn');
    expect(result.priority, TrackSelectionPriority.serverSelected);
    // Sem intenção transportada, a opção geral conserva seu comportamento.
    expect(service.selectAudioTrack(tracks, null)!.track.language, 'por');
  });
  test('sem legenda vence até uma legenda padrão forçada', () {
    final carry = EpisodeTrackCarry(scope: scope, subtitle: const SubtitlePreference.off());
    final result = TrackSelectionService(metadata: episode()).selectSubtitleTrack(
      const [SubtitleTrack(id: '1', language: 'por', isDefault: true, isForced: true)],
      carry.subtitle,
      null,
    );
    expect(result!.track, SubtitleTrack.off);
    expect(result.priority, TrackSelectionPriority.navigation);
  });
  test('duas faixas do mesmo idioma usam título e canais, nunca posição', () {
    final carry = EpisodeTrackCarry(
      scope: scope,
      audio: const AudioTrack(id: '1', language: 'por', title: 'Comentários', channels: 2),
    );
    final match = findNativeAudioTrackForIntent(carry.audio!, const [
      AudioTrack(id: '1', language: 'por', title: 'Principal', channels: 6),
      AudioTrack(id: '9', language: 'por', title: 'Comentários', channels: 2),
    ]);
    expect(match!.id, '9');
  });
  test('duas faixas indistinguíveis declinam mesmo reutilizando o id', () {
    final carry = EpisodeTrackCarry(
      scope: scope,
      audio: const AudioTrack(id: '2', language: 'por'),
      subtitle: const SubtitlePreference.track(SubtitleTrack(id: '2', language: 'por')),
    );
    expect(
      findNativeAudioTrackForIntent(carry.audio!, const [
        AudioTrack(id: '1', language: 'por'),
        AudioTrack(id: '2', language: 'por'),
      ]),
      isNull,
    );
    expect(
      findNativeTrackForIntent((carry.subtitle! as SubtitleIntentPreference).intent, const [
        SubtitleTrack(id: '1', language: 'por'),
        SubtitleTrack(id: '2', language: 'por'),
      ]),
      isNull,
    );
  });
  for (final forced in [false, true]) {
    test('preserva papel da legenda: forced=$forced', () {
      final carry = EpisodeTrackCarry(
        scope: scope,
        subtitle: SubtitlePreference.track(SubtitleTrack(id: '2', language: 'por', isForced: forced)),
      );
      final intent = (carry.subtitle! as SubtitleIntentPreference).intent;
      final tracks = [
        SubtitleTrack(id: '1', language: 'por', isForced: forced),
        SubtitleTrack(id: '2', language: 'por', isForced: !forced),
      ];
      expect(findNativeTrackForIntent(intent, tracks)!.id, '1');
      expect(findNativeTrackForIntent(intent, [tracks.last]), isNull);
    });
  }
}
