import 'dart:async';
import '../media/ids.dart';
import '../media/media_backend.dart';

import 'package:flutter/material.dart';
import '../i18n/strings.g.dart';

import '../media/media_item.dart';
import '../media/media_kind.dart';
import '../models/livetv_channel.dart';
import '../providers/multi_server_provider.dart';
import '../screens/video_player/live_tv_session_args.dart';
import '../screens/video_player_screen.dart';
import '../utils/app_logger.dart';
import '../utils/snackbar_helper.dart';
import '../utils/video_player_navigation.dart';
import '../services/playback_launch_observer.dart';

/// Navigate to the video player for a live TV channel — the single live
/// entry for both backends. The player starts the backend-neutral
/// `LiveTvPlaybackSession` itself (Plex tune / Jellyfin stream negotiation
/// run under its loading spinner), so this only validates that the
/// channel's server is reachable and packages the UX arguments.
///
/// [channels] is the full channel list for channel up/down navigation.
/// [startPosition] pre-answers the "watch from start" prompt shown when the
/// channel already has recorded history.
Future<void> navigateToLiveTv(
  BuildContext context, {
  required MultiServerProvider multiServer,
  required LiveTvChannel channel,
  required List<LiveTvChannel> channels,
  PlaybackLaunchObserver? launchObserver,
  bool Function()? isLaunchCurrent,
  LiveTvStartPosition startPosition = LiveTvStartPosition.ask,
}) async {
  if (!(isLaunchCurrent?.call() ?? true) || !(launchObserver?.isCurrent ?? true)) return;
  final serverInfo = liveTvServerInfoForChannel(multiServer, channel);
  if (serverInfo == null) {
    launchObserver?.mark('blocked', blocker: 'serverUnavailable');
    showErrorSnackBar(context, Translations.of(context).liveTv.serverUnavailable);
    return;
  }

  final client = multiServer.getClientForServer(ServerId(serverInfo.serverId));
  if (client == null) {
    launchObserver?.mark('blocked', blocker: 'serverUnavailable');
    showErrorSnackBar(context, Translations.of(context).liveTv.serverNotConnected);
    return;
  }

  final navigator = Navigator.of(context);
  appLogger.d('Navigating to live channel: ${channel.displayName} (${channel.key})');

  // The placeholder carries the actual backend through so any in-player
  // `metadata.backend` branch (transcoder hints, watch-state surfaces) sees
  // the right kind.
  final placeholder = liveTvChannelItem(channel, backend: client.backend, serverId: serverInfo.serverId);

  final normalizedChannels = List<LiveTvChannel>.of(channels);
  var currentChannelIndex = normalizedChannels.indexWhere(
    (ch) => liveTvChannelScopeKey(ch) == liveTvChannelScopeKey(channel),
  );
  if (currentChannelIndex < 0) {
    normalizedChannels.insert(0, channel);
    currentChannelIndex = 0;
    appLogger.w('Live TV launch channel was not present in navigation list; prepending ${channel.key}');
  }

  final route = VideoPlayerRoute(
    builder: (_) => VideoPlayerScreen(
      metadata: placeholder,
      live: LiveTvSessionArgs(
        channel: channel,
        channels: normalizedChannels,
        currentChannelIndex: currentChannelIndex,
        startPosition: startPosition,
      ),
      launchObserver: launchObserver,
      isLaunchCurrent: isLaunchCurrent,
    ),
  );

  unawaited(route.push(navigator));
  launchObserver?.mark('opening');
}

/// The backend-neutral placeholder item standing in for a tuned live channel.
///
/// Shared by the launch path and the in-player channel zap so the two cannot
/// drift: everything keyed off the screen's current metadata — the OS media
/// session, the client lookups, and the scoped player preferences — has to
/// describe the channel that is actually tuned. [thumbPath] feeds the media
/// session artwork through the same `MediaServerClient.thumbnailUrl` adapter
/// VOD uses, so the Now Playing card carries the channel logo.
///
/// [serverId] overrides the channel's own scope for a channel that does not
/// carry one: the live TV server the tune picks is the one that can serve its
/// logo.
MediaItem liveTvChannelItem(LiveTvChannel channel, {required MediaBackend backend, String? serverId}) {
  return MediaItem(
    id: channel.key,
    backend: backend,
    kind: MediaKind.clip,
    title: channel.displayName,
    serverId: serverId ?? channel.serverId,
    serverName: channel.serverName,
    thumbPath: channel.thumb ?? channel.art,
    raw: {'key': channel.key},
  );
}

/// Resolves the Live TV backend without weakening explicit channel ownership.
///
/// A channel scoped to a server and DVR must match that exact pair. A channel
/// scoped only to a server may use any DVR on that server. Only an unscoped
/// channel may retain the first-server fallback.
LiveTvServerInfo? liveTvServerInfoForChannel(MultiServerProvider multiServer, LiveTvChannel channel) {
  final serverId = channel.serverId;
  if (serverId == null) return multiServer.liveTvServers.firstOrNull;

  final dvrKey = channel.liveDvrKey;
  if (dvrKey != null) {
    return multiServer.liveTvServers.where((s) => s.serverId == serverId && s.dvrKey == dvrKey).firstOrNull;
  }
  return multiServer.liveTvServers.where((s) => s.serverId == serverId).firstOrNull;
}

/// Jellyfin TV channel that reached a regular title surface (home rows,
/// "continue watching", details): its raw dto says `Type: TvChannel`.
bool isLiveTvChannelItem(MediaItem item) => item.raw?['Type']?.toString().toLowerCase() == 'tvchannel';

/// The Live TV entry for [serverId], running the availability check first
/// when the server has not been through it yet (the player refuses a channel
/// whose server is missing from [MultiServerProvider.liveTvServers]). A failed
/// check is not fatal: the caller still lists channels and the player reports
/// the server on tap.
Future<LiveTvServerInfo?> ensureLiveTvServerInfo(MultiServerProvider multiServer, String serverId) async {
  LiveTvServerInfo? find() => multiServer.liveTvServers.where((s) => s.serverId == serverId).firstOrNull;
  if (find() == null) {
    try {
      await multiServer.checkLiveTvAvailability();
    } catch (e) {
      appLogger.d('Live TV check failed for $serverId', error: e);
    }
  }
  return find();
}

/// Opens a TV channel that arrived as a [MediaItem] straight in the live
/// player, with the server's channel list for channel up/down. Returns false
/// when the item is not a channel or the channel cannot be found, so the
/// caller keeps its regular route.
Future<bool> openLiveTvChannelItem(
  BuildContext context,
  MediaItem item, {
  required MultiServerProvider multiServer,
}) async {
  final serverId = item.serverId;
  if (!isLiveTvChannelItem(item) || serverId == null) return false;
  final client = multiServer.getClientForServer(ServerId(serverId));
  if (client == null) return false;
  try {
    final info = await ensureLiveTvServerInfo(multiServer, serverId);
    final channels = [
      for (final channel in await client.liveTv.fetchChannels(lineup: info?.lineup))
        channel.copyWith(serverId: serverId, liveDvrKey: info?.dvrKey),
    ];
    final channel = channels.where((c) => c.key == item.id).firstOrNull;
    if (channel == null || !context.mounted) return false;
    // navigateToLiveTv refuses (snackbar only) a channel whose server is not a
    // known Live TV server; report that as "not opened" so the caller falls
    // back to the detail screen.
    if (liveTvServerInfoForChannel(multiServer, channel) == null) return false;
    await navigateToLiveTv(context, multiServer: multiServer, channel: channel, channels: channels);
    return true;
  } catch (e) {
    appLogger.d('Could not open channel ${item.id} as live TV', error: e);
    return false;
  }
}
