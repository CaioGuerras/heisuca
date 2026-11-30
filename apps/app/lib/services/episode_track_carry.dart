import '../media/media_backend.dart';
import '../media/media_item.dart';
import '../media/media_item_types.dart';
import '../media/media_server_client.dart';
import '../mpv/mpv.dart';
import 'subtitle_preference.dart';
import 'track_selection_service.dart';

/// Limite da escolha explícita: série, servidor e sessão autenticada.
/// Não guarda credenciais nem persiste escolhas entre rotas independentes.
final class EpisodeTrackScope {
  EpisodeTrackScope._(this.seriesId, this.serverId, this.backend, this.clientScope, this.authentication);

  final String seriesId;
  final String serverId;
  final MediaBackend backend;
  final String clientScope;
  final Object authentication;

  static EpisodeTrackScope? capture(MediaItem item, MediaServerClient? client) {
    final series = item.grandparentId;
    if (!item.isEpisode ||
        series == null ||
        series.trim().isEmpty ||
        item.serverId == null ||
        client == null ||
        client.serverId != item.serverId ||
        client.backend != item.backend) {
      return null;
    }
    return EpisodeTrackScope._(
      series,
      item.serverId!,
      item.backend,
      client.cacheServerId,
      client.authenticationSessionId,
    );
  }

  bool accepts(MediaItem item, MediaServerClient? client) =>
      item.isEpisode &&
      item.grandparentId == seriesId &&
      item.serverId == serverId &&
      item.backend == backend &&
      client != null &&
      client.serverId == serverId &&
      client.backend == backend &&
      client.cacheServerId == clientScope &&
      identical(client.authenticationSessionId, authentication);
}

/// Somente intenção: índices, ids de fonte e URLs do episódio anterior saem
/// antes de entrar na negociação do próximo. Null significa "usar o servidor".
final class EpisodeTrackCarry {
  EpisodeTrackCarry({
    required this.scope,
    AudioTrack? audio,
    SubtitlePreference? subtitle,
    SubtitlePreference? secondary,
  }) : audio = audio == null ? null : itemAgnosticAudioCarry(audio),
       subtitle = SubtitlePreference.demoteToIntent(subtitle),
       secondary = SubtitlePreference.demoteToIntent(secondary);

  final EpisodeTrackScope scope;
  final AudioTrack? audio;
  final SubtitlePreference? subtitle;
  final SubtitlePreference? secondary;
}
