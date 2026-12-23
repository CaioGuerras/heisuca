import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../cgflix/home/cgflix_actions.dart';
import '../../design/componentes/botao.dart';
import '../../design/componentes/cartao.dart';
import '../../design/forma.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../../heisuca/heisuca_context_menu.dart';
import '../../heisuca/heisuca_home_style.dart';
import '../../heisuca/heisuca_state_store.dart';
import '../../heisuca/heisuca_title_logo.dart';
import '../../heisuca/heisuca_title_parts.dart';
import '../../heisuca/heisuca_title_sheet.dart';
import '../../heisuca/tv/heisuca_tv_playback_warmup.dart';
import '../../media/media_backend.dart';
import '../../media/media_file_info.dart';
import '../../media/media_hub.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_role.dart';
import '../../media/media_server_client.dart';
import '../../media/media_version.dart';
import '../../providers/download_provider.dart';
import '../../providers/multi_server_provider.dart';
import '../../screens/actor_media_screen.dart';
import '../../services/media_source_ranker.dart';
import '../../services/settings_service.dart';
import '../../utils/download_utils.dart';
import '../../utils/duracao_da_obra.dart';
import '../../utils/live_tv_player_navigation.dart';
import '../../utils/media_image_helper.dart';
import '../../utils/media_version_resolver.dart';
import '../../utils/video_player_navigation.dart';
import '../../widgets/optimized_media_image.dart';
import '../inicio/fileira.dart';
import '../inicio/ligacao.dart' as inicio show restam;
import '../inicio/ligacao.dart' show juntar, notaDe, progressoDe;
import '../inicio/modelo.dart';
import '../tema_da_v2.dart';
import 'dados_da_ficha_tv.dart';
import 'elenco.dart';
import 'episodios.dart';
import 'generos.dart';
import 'info_da_midia.dart';
import 'modelo.dart';
import 'tela_titulo.dart';
import 'tela_titulo_tv.dart';

export '../../utils/duracao_da_obra.dart' show duracaoDe;

/// O texto do botão principal. "Continuar" só quando há posição salva; em série, leva o código do episódio.
@visibleForTesting
String rotuloDeAssistirDe(MediaItem item, MediaItem? alvo) {
  if (item.kind != MediaKind.show) return (item.viewOffsetMs ?? 0) > 0 ? 'Continuar' : 'Assistir';
  if (alvo == null) return 'Assistir';
  final verbo = (alvo.viewOffsetMs ?? 0) > 0 ? 'Continuar' : 'Assistir';
  final codigo = cgflixEpisodeCode(alvo);
  return codigo.isEmpty ? verbo : '$verbo $codigo';
}

/// A temporada que abre primeiro: a pedida, senão a do episódio que vai tocar, senão a primeira que não é
/// de especiais, senão a primeira. Devolve o índice na lista; lista vazia, 0.
@visibleForTesting
int temporadaInicialDe(List<MediaItem> temporadas, {String? pedida, MediaItem? alvo}) {
  int onde(bool Function(MediaItem) serve) => temporadas.indexWhere(serve);
  final candidatas = [
    if (pedida != null) onde((t) => t.id == pedida),
    if (alvo != null) onde((t) => t.id == alvo.parentId || (alvo.parentIndex != null && t.index == alvo.parentIndex)),
    onde((t) => (t.index ?? 0) > 0),
  ];
  for (final indice in candidatas) {
    if (indice >= 0) return indice;
  }
  return 0;
}

/// O nome próprio do episódio; vazio quando o servidor só repete o nome da série ou não tem nome.
@visibleForTesting
String nomeDoEpisodio(MediaItem episodio) {
  final nome = episodio.title?.trim() ?? '';
  return nome == episodio.grandparentTitle?.trim() ? '' : nome;
}

/// Só as temporadas, na ordem do número.
@visibleForTesting
List<MediaItem> soTemporadas(Iterable<MediaItem> filhos) =>
    filhos.where((filho) => filho.kind == MediaKind.season).toList()
      ..sort((a, b) => (a.index ?? 0).compareTo(b.index ?? 0));

/// Só os episódios, na ordem do número.
@visibleForTesting
List<MediaItem> soEpisodios(Iterable<MediaItem> filhos) =>
    filhos.where((filho) => filho.kind == MediaKind.episode).toList()
      ..sort((a, b) => (a.index ?? 0).compareTo(b.index ?? 0));

/// De onde sai o cliente do servidor de um item. Os testes trocam por um de mentira.
/// Os títulos parecidos, sem repetir e sem o próprio título. O servidor manda em grupos; a tela mostra uma fileira só.
@visibleForTesting
List<MediaItem> parecidosDe(List<MediaHub> grupos, String menos) {
  final vistos = <String, MediaItem>{};
  for (final grupo in grupos) {
    for (final item in grupo.items) {
      if (item.id != menos) vistos.putIfAbsent(item.globalKey, () => item);
    }
  }
  return vistos.values.toList();
}

/// O arquivo em grupos de linhas ("Vídeo", "Áudio", "Legendas"), já sem linha vazia. Vale a primeira versão.
@visibleForTesting
List<GrupoDeInfo> gruposDeInfoDe(MediaFileInfo? info) {
  final versao = info?.versions.firstOrNull;
  if (versao == null) return const [];
  return [
    for (final cartao in heisucaMediaInfoCards(versao))
      if (cartao.rows.isNotEmpty) GrupoDeInfo(titulo: cartao.title, icone: cartao.icon, linhas: cartao.rows),
  ];
}

typedef ClienteDe = MediaServerClient? Function(BuildContext context, MediaItem item);

/// Liga a tela Título da V2 ao acervo e ao player.
///
/// Recebe o item tocado (filme, série, temporada ou episódio). Episódio e temporada abrem a página da série,
/// com aquele episódio como o próximo a tocar ou aquela temporada aberta.
class LigacaoDoTitulo extends StatefulWidget {
  const LigacaoDoTitulo({
    super.key,
    required this.item,
    this.episodio,
    this.clienteDe = cgflixClientFor,
    this.alternarVisto,
    this.naTv = false,
  });

  final MediaItem item;

  /// Monta a página no desenho da TV ([TelaTituloTv]); os dados e as ações são os mesmos do celular.
  final bool naTv;

  /// O episódio que o botão principal deve tocar, quando quem abriu já sabe qual é.
  final MediaItem? episodio;

  final ClienteDe clienteDe;

  /// Quem grava o "Já vi" no servidor. Sem ele, vale o estado do app; os testes põem o deles.
  final Future<void> Function(BuildContext context, MediaItem item)? alternarVisto;

  /// Abre a página do título por cima da tela atual.
  static Future<void> abrir(BuildContext context, MediaItem item, {MediaItem? episodio, bool naTv = false}) async {
    // Canal de TV não tem detalhe: um toque já sintoniza.
    if (isLiveTvChannelItem(item)) {
      final servidores = Provider.of<MultiServerProvider>(context, listen: false);
      if (await openLiveTvChannelItem(context, item, multiServer: servidores) || !context.mounted) return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LigacaoDoTitulo(item: item, episodio: episodio, naTv: naTv),
      ),
    );
  }

  @override
  State<LigacaoDoTitulo> createState() => _LigacaoDoTituloState();
}

class _LigacaoDoTituloState extends State<LigacaoDoTitulo> {
  late MediaItem _item = widget.item;
  MediaItem? _alvo;
  List<MediaItem>? _temporadas;
  final Map<String, List<MediaItem>> _episodios = {};
  int _aberta = 0;
  bool _falhou = false;
  bool _entradaUsada = false;

  /// O que vem depois da página pronta, sem segurar nada: parecidos e os dados do arquivo.
  List<MediaItem>? _parecidos;
  MediaFileInfo? _info;
  String? _infoDe;

  /// As versões do que o botão vai tocar (só na TV) e a que está valendo.
  List<MediaVersion> _versoes = const [];
  String? _versoesDe;
  int _versaoEscolhida = 0;
  int _geracao = 0;

  @override
  void initState() {
    super.initState();
    final entrada = widget.item;
    _alvo = widget.episodio ?? (entrada.kind == MediaKind.episode ? entrada : null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Depois de carregar: aberto por um episódio, o título da página passa a ser a série.
      unawaited(_carregar().whenComplete(_conferirLista));
    });
  }

  /// Em servidor Plex a "Minha lista" é da conta: a resposta chega depois e o botão se acerta.
  Future<void> _conferirLista() async {
    if (!mounted) return;
    await HeisucaStateStore.instance.conferirLista(context, _item);
    if (mounted) setState(() {});
  }

  bool get _ehSerie => _item.kind == MediaKind.show;

  Future<void> _carregar({bool denovo = false}) async {
    final geracao = ++_geracao;
    bool velho() => !mounted || geracao != _geracao;
    if (_falhou) setState(() => _falhou = false);
    try {
      final cliente = widget.clienteDe(context, _item);
      if (cliente == null) throw StateError('sem servidor');
      final entrada = widget.item;
      final serie = _ehSerie ? null : heisucaSeriesIdFor(entrada);
      // As temporadas saem junto com o item: a página não espera uma ida ao servidor depois da outra.
      final conhecida = serie ?? (_ehSerie ? _item.id : null);
      final filhos = conhecida == null || (denovo && _temporadas != null)
          ? null
          : Future.sync(() => cliente.fetchChildren(conhecida));
      filhos?.ignore();

      var resposta = await cliente.fetchItemWithOnDeck(
        serie ?? _item.id,
        onItemReady: (pronto) {
          if (velho()) return;
          if (serie == null || pronto.kind == MediaKind.show) setState(() => _item = pronto);
        },
      );
      if (velho()) return;
      // Só vira a página da série se o servidor confirmou a série; senão fica no próprio item.
      if (serie != null && resposta.item?.kind != MediaKind.show) {
        resposta = await cliente.fetchItemWithOnDeck(entrada.id);
        if (velho()) return;
        setState(() {
          _item = resposta.item ?? entrada;
          _alvo = null;
          _temporadas = null;
        });
        unawaited(_carregarComplementos(cliente, geracao));
        return;
      }
      setState(() {
        _item = resposta.item ?? _item;
        // Na primeira abertura vale o episódio tocado; depois de assistir, o próximo que o servidor indicar.
        final tocado = _entradaUsada ? null : (widget.episodio ?? (entrada.kind == MediaKind.episode ? entrada : null));
        _alvo = _ehSerie ? (tocado ?? resposta.onDeckEpisode ?? (denovo ? null : _alvo)) : null;
      });
      unawaited(_carregarComplementos(cliente, geracao));
      if (!_ehSerie) return;

      if (filhos != null || _temporadas == null) {
        final temporadas = soTemporadas(await (filhos ?? cliente.fetchChildren(_item.id)));
        if (velho()) return;
        setState(() {
          _temporadas = temporadas;
          _aberta = temporadaInicialDe(
            temporadas,
            pedida: !_entradaUsada && entrada.kind == MediaKind.season ? entrada.id : null,
            alvo: _alvo,
          );
        });
      }
      _entradaUsada = true;
      await _carregarTemporada(_aberta, denovo: denovo);
    } catch (_) {
      if (!velho()) setState(() => _falhou = true);
    }
  }

  /// Parecidos e dados do arquivo. Se o servidor não responder, a seção só não aparece.
  Future<void> _carregarComplementos(MediaServerClient cliente, int geracao) async {
    bool velho() => !mounted || geracao != _geracao;
    final alvo = _ehSerie ? _alvo : _item;
    await Future.wait([
      if (_parecidos == null)
        () async {
          try {
            final parecidos = parecidosDe(await cliente.fetchRelatedHubs(_item.id), _item.id);
            if (!velho()) setState(() => _parecidos = parecidos);
          } catch (_) {}
        }(),
      if (alvo != null) _carregarArquivo(cliente, alvo, velho),
    ]);
  }

  Future<void> _carregarArquivo(MediaServerClient cliente, MediaItem alvo, bool Function() velho) => Future.wait([
    if (alvo.id != _infoDe)
      () async {
        try {
          final info = await cliente.getFileInfo(alvo);
          if (velho()) return;
          setState(() {
            _info = info;
            _infoDe = alvo.id;
          });
        } catch (_) {}
      }(),
    if (widget.naTv) _carregarVersoes(cliente, alvo, velho),
  ]);

  /// A escolha é relida a cada volta à ficha: dá para trocar de versão também dentro do player.
  Future<void> _carregarVersoes(MediaServerClient cliente, MediaItem alvo, bool Function() velho) async {
    try {
      final versoes = alvo.id == _versoesDe ? _versoes : await resolveMediaVersions(alvo, cliente);
      if (velho()) return;
      final salva = versoes.length < 2
          ? null
          : await resolveSavedMediaVersionFor(alvo.copyWith(mediaVersions: versoes));
      if (velho()) return;
      setState(() {
        _versoes = versoes;
        _versoesDe = alvo.id;
        // Sem escolha guardada, quem decide é a mesma conta que o player faz.
        _versaoEscolhida = salva?.index ?? (versoes.length < 2 ? 0 : rankMediaVersions(versoes).firstOrNull ?? 0);
      });
    } catch (_) {}
  }

  Future<void> _escolherVersao(MediaItem alvo, int indice) async {
    if (!mounted || alvo.id != _versoesDe) return;
    setState(() => _versaoEscolhida = indice);
    await saveMediaVersionPreferenceFor(alvo, index: indice, versions: _versoes);
  }

  Future<void> _carregarTemporada(int indice, {bool denovo = false}) async {
    final temporadas = _temporadas;
    if (temporadas == null || indice < 0 || indice >= temporadas.length) return;
    final temporada = temporadas[indice];
    if (!denovo && _episodios.containsKey(temporada.id)) return;
    final geracao = _geracao;
    try {
      final cliente = widget.clienteDe(context, _item);
      if (cliente == null) throw StateError('sem servidor');
      final episodios = soEpisodios(await cliente.fetchChildren(temporada.id));
      if (!mounted || geracao != _geracao) return;
      final semAlvo = _alvo == null;
      setState(() {
        _episodios[temporada.id] = episodios;
        if (indice == _aberta) {
          _alvo ??= episodios.where((e) => e.isUnwatchedOrInProgress).firstOrNull ?? episodios.firstOrNull;
        }
      });
      // Sem episódio em andamento, só agora se sabe o que o botão da TV vai tocar.
      final alvo = _alvo;
      if (widget.naTv && semAlvo && alvo != null) {
        unawaited(_carregarArquivo(cliente, alvo, () => !mounted || geracao != _geracao));
      }
    } catch (_) {
      // A temporada continua como "carregando" e tenta de novo na próxima vez que for aberta.
      if (mounted && geracao == _geracao && indice == _aberta) setState(() => _falhou = true);
    }
  }

  void _mudarTemporada(int indice) {
    _aberta = indice;
    unawaited(_carregarTemporada(indice));
  }

  // --- O que cada toque faz ------------------------------------------------------
  // O player e os menus abrem com o contexto desta ligação, acima do tema da V2.

  // O menu fica no navegador raiz e pode sobreviver a esta tela (perfil trocado com ele aberto): quem saiu não age.

  Future<void> _assistir(MediaItem alvo) async {
    if (!mounted) return;
    await cgflixPlay(context, alvo);
    if (mounted) await _carregar(denovo: true);
  }

  Future<void> _assistirDoInicio(MediaItem alvo) async {
    if (!mounted) return;
    await navigateToVideoPlayer(context, metadata: alvo.copyWith(viewOffsetMs: 0), resolveWatchState: false);
    if (mounted) await _carregar(denovo: true);
  }

  /// "Já vi" vale para o que foi tocado: na cabeça da página é o título inteiro (numa série, todos os episódios);
  /// no menu de um episódio, só aquele episódio.
  Future<void> _alternarVisto(MediaItem item) async {
    if (!mounted) return;
    await (widget.alternarVisto ?? HeisucaStateStore.instance.toggleWatched)(context, item);
    if (mounted) await _carregar(denovo: true);
  }

  Future<void> _alternarLista() async {
    if (!mounted) return;
    await HeisucaStateStore.instance.toggleFavorite(context, _item);
    if (mounted) setState(() {});
  }

  void _baixar(MediaItem item) {
    if (!mounted) return;
    final cliente = widget.clienteDe(context, item);
    if (cliente == null) return;
    unawaited(
      queueDownloadWithFeedback(
        context,
        metadata: item,
        client: cliente,
        downloadProvider: Provider.of<DownloadProvider>(context, listen: false),
      ),
    );
  }

  void _menu(MediaItem item, {VoidCallback? aoAssistir}) {
    if (!mounted) return;
    unawaited(
      HeisucaContextMenu.show(
        context,
        item: item,
        onPlay: aoAssistir,
        onDownload: () => _baixar(item),
        onToggleWatched: () => unawaited(_alternarVisto(item)),
        onToggleFavorite: identical(item, _item) ? () => unawaited(_alternarLista()) : null,
      ),
    );
  }

  // --- Do acervo para a tela -----------------------------------------------------

  bool get _escondeSpoilers => SettingsService.instanceOrNull?.read(SettingsService.hideSpoilers) ?? true;

  PaginaDoTitulo _pagina({Alignment alinhamentoDoLogo = Alignment.center}) {
    final item = _item;
    final alvo = _ehSerie ? _alvo : item;
    final estado = HeisucaStateStore.instance;
    final generos = item.genres?.where((genero) => genero.trim().isNotEmpty).take(widget.naTv ? 2 : 3).join(', ');
    final sinopse = item.summary?.trim();
    final classificacao = item.contentRating?.trim();
    final temporadas = _temporadas?.where((t) => (t.index ?? 0) > 0).length ?? 0;
    // Daqui até a página, só a TV: o celular mostra o arquivo na seção "Sobre a mídia".
    final naTv = widget.naTv;
    final versoes = naTv && alvo != null && alvo.id == _versoesDe ? _versoes : const <MediaVersion>[];
    final arquivo = naTv && alvo != null && alvo.id == _infoDe
        ? arquivoDaVersao(_info, versoes, _versaoEscolhida)
        : null;
    final falta = naTv && alvo != null ? inicio.restam(alvo.durationMs, alvo.viewOffsetMs) : null;
    return PaginaDoTitulo(
      chave: item.globalKey,
      titulo: item.displayTitle,
      arte: (context, tamanho) {
        final candidatas = item.heroArtCandidates(containerAspectRatio: tamanho.width / tamanho.height);
        return OptimizedMediaImage(
          key: ValueKey('titulo_arte_${item.globalKey}'),
          client: widget.clienteDe(context, item),
          imagePath: item.artPath ?? candidatas.firstOrNull,
          width: tamanho.width,
          height: tamanho.height,
          imageType: ImageType.art,
          alignment: const Alignment(0, -0.64),
        );
      },
      logo: (context, tamanho, semLogo) => HeisucaTitleLogo(
        item: item,
        client: widget.clienteDe(context, item),
        width: tamanho.width,
        height: tamanho.height,
        fallbackWidth: tamanho.width,
        fallbackBuilder: (_) => semLogo,
        alignment: alinhamentoDoLogo,
      ),
      hash: heisucaArtworkHash(item),
      nota: notaDe(item.rating),
      anos: item.year?.toString(),
      generos: generos == null || generos.isEmpty ? null : generos,
      classificacao: classificacao == null || classificacao.isEmpty ? null : classificacao,
      detalhes: [
        if (_ehSerie && temporadas > 0) temporadas == 1 ? '1 temporada' : '$temporadas temporadas',
        if (!_ehSerie) ?duracaoDe(item.durationMs),
      ],
      sinopse: sinopse == null || sinopse.isEmpty ? null : sinopse,
      rotuloDeAssistir: rotuloDeAssistirDe(item, _alvo),
      progresso: alvo == null ? null : progressoDe(alvo.durationMs, alvo.viewOffsetMs),
      aoAssistir: alvo == null ? null : () => unawaited(_assistir(alvo)),
      naLista: estado.isFavorite(item),
      listaDaConta: item.backend == MediaBackend.plex,
      aoAlternarLista: () => unawaited(_alternarLista()),
      visto: estado.isWatched(item),
      aoAlternarVisto: () => unawaited(_alternarVisto(item)),
      linhaCurta: linhaCurtaDe(arquivo),
      restam: falta == null ? null : '${falta[0].toUpperCase()}${falta.substring(1)}',
      aoDoInicio: naTv && alvo != null && (alvo.viewOffsetMs ?? 0) > 0
          ? () => unawaited(_assistirDoInicio(alvo))
          : null,
      versoes: [
        if (alvo != null && versoes.length > 1)
          for (final (indice, versao) in versoes.indexed)
            VersaoDoTitulo(
              chave: versao.id.isEmpty ? '$indice' : versao.id,
              nome: versao.displayLabel,
              escolhida: indice == _versaoEscolhida,
              aoEscolher: () => unawaited(_escolherVersao(alvo, indice)),
            ),
      ],
      fichaTecnica: naTv ? fichaTecnicaDe(item, arquivo) : const [],
    );
  }

  EpisodioDoTitulo _emEpisodio(MediaItem episodio) {
    final escondido = _escondeSpoilers && !episodio.isWatched && !episodio.hasActiveProgress;
    final caminho = escondido ? null : (cgflixWidePath(episodio) ?? episodio.thumbPath);
    final sinopse = escondido ? null : episodio.summary?.trim();
    return EpisodioDoTitulo(
      chave: episodio.globalKey,
      numero: episodio.index ?? 0,
      nome: escondido ? '' : nomeDoEpisodio(episodio),
      arte: caminho == null
          ? null
          : (context, tamanho) => OptimizedMediaImage(
              client: widget.clienteDe(context, episodio),
              imagePath: caminho,
              width: tamanho.width,
              height: tamanho.height,
              imageType: ImageType.thumb,
            ),
      duracao: juntar([duracaoDe(episodio.durationMs)]),
      progresso: progressoDe(episodio.durationMs, episodio.viewOffsetMs),
      sinopse: sinopse == null || sinopse.isEmpty ? null : sinopse,
      visto: episodio.isWatched,
      atual: episodio.id == _alvo?.id,
      aoTocar: () => unawaited(_assistir(episodio)),
      aoSegurar: () => _menu(episodio, aoAssistir: () => unawaited(_assistir(episodio))),
    );
  }

  List<TemporadaDoTitulo> _emTemporadas(List<MediaItem> temporadas) => [
    for (final temporada in temporadas)
      TemporadaDoTitulo(
        chave: temporada.id,
        nome: heisucaSeasonLabel(temporada),
        episodios: _episodios[temporada.id]?.map(_emEpisodio).toList(),
      ),
  ];

  List<PessoaDoTitulo> _emElenco(MediaServerClient? cliente) => [
    for (final (indice, MediaRole papel) in (_item.roles ?? const <MediaRole>[]).indexed)
      if (papel.tag.trim().isNotEmpty)
        PessoaDoTitulo(
          chave: '${papel.id ?? papel.tag}-$indice',
          nome: papel.tag,
          papel: papel.role,
          foto: papel.thumbPath == null || papel.thumbPath!.isEmpty
              ? null
              : (context, tamanho) => OptimizedMediaImage(
                  client: cliente,
                  imagePath: papel.thumbPath,
                  width: tamanho.width,
                  height: tamanho.height,
                  imageType: ImageType.square,
                ),
          aoTocar: cliente == null || papel.id == null || papel.id!.isEmpty ? null : () => _abrirPessoa(cliente, papel),
        ),
  ];

  void _abrirPessoa(MediaServerClient cliente, MediaRole papel) {
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ActorMediaScreen(
            actorName: papel.tag,
            personId: papel.id!,
            actorThumb: papel.thumbPath,
            characterName: papel.role,
            serverId: cliente.serverId.value,
            serverName: cliente.serverName,
            backend: cliente.backend,
          ),
        ),
      ),
    );
  }

  ItemDaFileira _emParecido(MediaItem item) => ItemDaFileira(
    chave: item.globalKey,
    titulo: item.displayTitle,
    arte: (context, tamanho) => OptimizedMediaImage(
      client: widget.clienteDe(context, item),
      imagePath: cgflixPosterPath(item),
      width: tamanho.width,
      height: tamanho.height,
    ),
    hash: heisucaArtworkHash(item),
    nota: notaDe(item.rating),
    aoTocar: () => unawaited(LigacaoDoTitulo.abrir(context, item, naTv: widget.naTv)),
    aoSegurar: () => _menu(item),
  );

  @override
  Widget build(BuildContext context) {
    final cliente = widget.clienteDe(context, _item);
    final elenco = _emElenco(cliente);
    final parecidos = _parecidos ?? const <MediaItem>[];
    final generos = [
      for (final genero in _item.genres ?? const <String>[])
        if (genero.trim().isNotEmpty) GeneroDoTitulo(nome: genero.trim()),
    ];
    final info = gruposDeInfoDe(_info);
    final codigo = _ehSerie && _alvo != null ? cgflixEpisodeCode(_alvo!) : '';
    final temporadas = _temporadas;
    final alvo = _ehSerie ? _alvo : _item;
    final tituloDaInfo = codigo.isEmpty ? 'Sobre a mídia' : 'Sobre a mídia · $codigo';
    if (widget.naTv) {
      // Gêneros ficam na linha de dados do topo; o menu longo do episódio não existe no controle remoto.
      return SobOTemaDaV2(
        child: TelaTituloTv(
          pagina: _pagina(alinhamentoDoLogo: Alignment.bottomLeft),
          temporadas: _ehSerie && temporadas != null && temporadas.isNotEmpty ? _emTemporadas(temporadas) : null,
          carregandoEpisodios: _ehSerie && temporadas == null && !_falhou,
          aberta: _aberta,
          aoMudarTemporada: _mudarTemporada,
          elenco: elenco,
          parecidos: [for (final item in parecidos) _emParecido(item)],
          falhou: _falhou,
          aoTentar: () => unawaited(_carregar()),
          aoFocarAssistir: alvo == null ? null : () => HeisucaTvPlaybackWarmup.onCardFocused(context, alvo),
        ),
      );
    }
    return SobOTemaDaV2(
      child: Scaffold(
        body: TelaTitulo(
          pagina: _pagina(),
          aoAbrirMenu: () => _menu(_item, aoAssistir: alvo == null ? null : () => unawaited(_assistir(alvo))),
          secoes: [
            if (_ehSerie && temporadas != null && temporadas.isNotEmpty)
              Episodios(
                // Monta de novo quando as temporadas chegam: a temporada aberta é escolhida ao montar.
                key: ValueKey('episodios-${_item.id}-${temporadas.length}'),
                temporadas: _emTemporadas(temporadas),
                inicial: _aberta,
                aoMudarTemporada: _mudarTemporada,
              ),
            if (elenco.isNotEmpty) Elenco(pessoas: elenco),
            if (parecidos.isNotEmpty)
              Fileira(
                dados: FileiraDoInicio(
                  chave: 'parecidos-${_item.id}',
                  titulo: 'Mais como este',
                  formato: FormatoDoCartao.poster,
                  itens: [for (final item in parecidos) _emParecido(item)],
                ),
              ),
            if (generos.isNotEmpty) Generos(generos: generos),
            if (info.isNotEmpty) InfoDaMidia(grupos: info, titulo: tituloDaInfo),
            if (_falhou) _Falha(aoTentar: () => unawaited(_carregar())),
          ],
        ),
      ),
    );
  }
}

/// O aviso de que o servidor não respondeu, com o caminho para tentar de novo.
class _Falha extends StatelessWidget {
  const _Falha({required this.aoTentar});

  final VoidCallback aoTentar;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Forma.espaco4, vertical: Forma.espaco4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Não deu para carregar tudo deste título.', style: Tipo.texto(tema).copyWith(color: tema.texto2)),
          const SizedBox(height: Forma.espaco3),
          Botao(rotulo: 'Tentar de novo', tipo: TipoDeBotao.secundario, aoTocar: aoTentar),
        ],
      ),
    );
  }
}
