// Ações dos cartões do CGFLIX: tocar direto, abrir a página do título, Minha lista.
// Usa os fluxos do upstream (player, detalhes, favoritos) sem duplicar regra nenhuma.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../media/ids.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_server_client.dart';
import '../../providers/multi_server_provider.dart';
import '../../utils/app_logger.dart';
import '../../utils/live_tv_player_navigation.dart';
import '../../utils/media_navigation_helper.dart';
import '../../utils/provider_extensions.dart';
import '../../utils/snackbar_helper.dart';
import '../../utils/video_player_navigation.dart';

/// Etiqueta "T2:E5" de um episódio (vazia se faltar número).
String cgflixEpisodeLabel(MediaItem item) {
  final season = item.parentIndex;
  final episode = item.index;
  if (season == null || episode == null) return '';
  return 'T$season:E$episode';
}

/// "T2:E5", como no botão "Continuar T2:E5" (Etapa 1D: mesmo padrão dos cartões; antes "S02E05").
String cgflixEpisodeCode(MediaItem item) => cgflixEpisodeLabel(item);

/// Pôster que representa o item num cartão (episódio usa o da série).
String? cgflixPosterPath(MediaItem item) => switch (item.kind) {
  MediaKind.episode => item.grandparentThumbPath ?? item.parentThumbPath ?? item.thumbPath,
  MediaKind.season => item.parentThumbPath ?? item.thumbPath,
  _ => item.thumbPath,
};

/// Imagem larga (16:9): miniatura do episódio ou fundo do título.
String? cgflixWidePath(MediaItem item) {
  if (item.kind == MediaKind.episode && (item.thumbPath?.isNotEmpty ?? false)) return item.thumbPath;
  final backdrops = item.heroBackdropPaths;
  if (backdrops.isNotEmpty) return backdrops.first;
  return item.thumbPath;
}

MediaServerClient? cgflixClientFor(BuildContext context, MediaItem item) =>
    context.tryGetMediaClientForServer(serverIdOrNull(item.serverId));

// ---------------------------------------------------------------------------
// Transição de elemento compartilhado (pôster -> página do título)

final _pendingHeroTags = <String, String>{};

/// Guarda qual cartão abriu a página deste item, para a página usar a mesma tag no Hero.
void cgflixRememberHeroTag(MediaItem item, String tag) => _pendingHeroTags[item.globalKey] = tag;

/// Tag do Hero da página do título (null quando ela não foi aberta por um cartão do CGFLIX).
String? cgflixDetailHeroTag(MediaItem item) => _pendingHeroTags[item.globalKey];

/// Limpa a origem ao fechar a ficha Heisuca.
void cgflixForgetHeroTag(MediaItem item) => _pendingHeroTags.remove(item.globalKey);

/// Abre a página do título (com a animação do pôster quando houver [heroTag]).
Future<void> cgflixOpenDetails(BuildContext context, MediaItem item, {String? heroTag}) async {
  if (heroTag != null) {
    cgflixRememberHeroTag(item, heroTag);
  } else {
    _pendingHeroTags.remove(item.globalKey);
  }
  await navigateToMediaItemDetails(context, item);
  // Página fechada: a tag não vale mais (outra tela que abrir este título não "voa" de um cartão escondido).
  if (_pendingHeroTags[item.globalKey] == heroTag) _pendingHeroTags.remove(item.globalKey);
}

/// O que o "Assistir" toca: filme, episódio e clipe tocam como estão; série toca o próximo
/// episódio quando o servidor sabe qual é, senão o 1º episódio. Devolve null quando não há
/// o que tocar (quem chama abre a página do título). O Início da TV também usa (17/11: o
/// destaque-série da TV mandava a série ao player e dava "O servidor não mandou nenhuma versão").
Future<MediaItem?> cgflixResolvePlayable(MediaServerClient? client, MediaItem item) async {
  if (item.kind == MediaKind.movie || item.kind == MediaKind.episode || item.kind == MediaKind.clip) {
    return item;
  }
  if (item.kind != MediaKind.show || client == null) return null;
  try {
    final result = await client.fetchItemWithOnDeck(item.id).timeout(const Duration(seconds: 10));
    final next = result.onDeckEpisode;
    if (next != null) return next;
  } catch (e) {
    appLogger.w('CGFLIX: próximo episódio não encontrado', error: e);
  }
  try {
    final episodes = await client.fetchPlayableDescendants(item.id).timeout(const Duration(seconds: 10));
    if (episodes.isNotEmpty) return episodes.first;
  } catch (e) {
    appLogger.w('CGFLIX: falha ao buscar episódios da série', error: e);
  }
  return null;
}

/// "Assistir": filme e episódio tocam direto; série toca o próximo episódio quando o
/// servidor sabe qual é, senão abre a página (para escolher a temporada). [isOffline]
/// toca o arquivo baixado sem exigir servidor.
Future<void> cgflixPlay(BuildContext context, MediaItem item, {bool isOffline = false}) async {
  unawaited(HapticFeedback.lightImpact());
  if (isLiveTvChannelItem(item)) {
    final servidores = Provider.of<MultiServerProvider>(context, listen: false);
    if (await openLiveTvChannelItem(context, item, multiServer: servidores) || !context.mounted) return;
  }
  final playable = await cgflixResolvePlayable(cgflixClientFor(context, item), item);
  if (!context.mounted) return;
  if (playable != null) {
    await navigateToVideoPlayer(context, metadata: playable, isOffline: isOffline);
    return;
  }
  await cgflixOpenDetails(context, item);
}

/// "Minha lista" = favoritos do Jellyfin/Plex. Devolve o novo estado (ou o antigo, se falhar).
Future<bool> cgflixToggleMyList(BuildContext context, MediaItem item, bool current) async {
  final client = cgflixClientFor(context, item);
  if (client == null) return current;
  try {
    await client.setFavorite(item, !current);
    if (context.mounted) {
      showSuccessSnackBar(context, current ? 'Removido da Minha lista' : 'Adicionado à Minha lista');
    }
    return !current;
  } catch (e) {
    appLogger.w('CGFLIX: Minha lista falhou', error: e);
    if (context.mounted) showErrorSnackBar(context, 'Não deu para atualizar a Minha lista');
    return current;
  }
}
