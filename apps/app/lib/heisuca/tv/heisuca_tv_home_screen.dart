import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../cgflix/home/cgflix_actions.dart';
import '../../cgflix/home/cgflix_home_logic.dart';
import '../../cgflix/home/cgflix_home_repository.dart';
import '../../design/forma.dart';
import '../../design/movimento.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../../features/navegacao_tv/trilho_da_tv.dart';
import '../../media/media_backend.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_library.dart';
import '../../mixins/refreshable.dart';
import '../../mixins/tab_visibility_aware.dart';
import '../../providers/discover_provider.dart';
import '../../providers/multi_server_provider.dart';
import '../../services/fluidez_da_tela.dart';
import '../../services/jellyfin_client.dart';
import '../../services/plex_client.dart';
import '../../utils/duracao_da_obra.dart';
import '../../utils/media_image_helper.dart';
import '../../utils/video_player_navigation.dart';
import '../../widgets/optimized_media_image.dart';
import '../heisuca_logo.dart';
import '../heisuca_plex_home_repository.dart';
import '../heisuca_state_store.dart';
import '../heisuca_title_logo.dart';
import '../kids/heisuca_kids_flow.dart';
import '../theme/heisuca_base.dart';
import 'heisuca_tv_area_segura.dart';
import 'heisuca_tv_canvas.dart';
import 'heisuca_tv_header.dart';
import 'heisuca_tv_inicio_fileiras.dart';
import 'heisuca_tv_menu.dart';
import 'heisuca_tv_pecas.dart';
import 'heisuca_tv_playback_warmup.dart';
import 'heisuca_tv_title_screen.dart';

/// Tempo que o foco precisa ficar parado num cartão antes de a tela trocar a arte e o texto.
///
/// É comportamento, não animação: segurar a seta passa por vários cartões e só o último conta, senão a TV
/// troca a arte de fundo a cada cartão e engasga.
const Duration _focoParado = Duration(milliseconds: 120);

/// Onde o foco está: nos botões do alto, em "Continuar assistindo" ou nas fileiras do acervo.
enum _Zona { botoes, continuar, acervo }

/// Início do Heisuca na TV, no mesmo desenho do app da Samsung: em cima, a obra em foco (logo, dados e sinopse);
/// embaixo, uma fileira inteira já à vista e a próxima despontando.
///
/// - Os dados vêm do mesmo repositório do Início do celular (cache primeiro, rede depois); nada é inventado na tela.
/// - A arte de fundo e o texto do alto seguem o cartão em foco.
/// - Com o foco nas fileiras, os botões dão lugar à dica do controle.
/// - ← no primeiro cartão ou no primeiro botão abre o menu; o avatar também.
/// - Tudo dentro da margem segura da TV (5 % de cada lado).
class HeisucaTvHomeScreen extends StatefulWidget {
  const HeisucaTvHomeScreen({
    super.key,
    this.heroItem,
    this.continueWatchingItems,
    this.onOpenMenu,
    this.onSelectDestination,
  });

  /// Destaque fixo (testes e telas de demonstração). Com ele, a tela não abre o repositório do acervo.
  final MediaItem? heroItem;
  final List<MediaItem>? continueWatchingItems;
  final VoidCallback? onOpenMenu;
  final ValueChanged<String>? onSelectDestination;

  @override
  State<HeisucaTvHomeScreen> createState() => HeisucaTvHomeScreenState();
}

class HeisucaTvHomeScreenState extends State<HeisucaTvHomeScreen>
    with WidgetsBindingObserver, Refreshable, FullRefreshable, FocusableTab, TabVisibilityAware {
  final FocusNode heroPlayFocusNode = FocusNode(debugLabel: 'heisuca-tv-hero-play');
  final FocusNode heroListaFocusNode = FocusNode(debugLabel: 'heisuca-tv-hero-lista');
  final FocusNode heroDetailsFocusNode = FocusNode(debugLabel: 'heisuca-tv-hero-details');
  final FocusNode avatarFocusNode = FocusNode(debugLabel: 'heisuca-tv-avatar');

  final _rolagem = ScrollController();

  /// Obra mostrada no alto e no fundo; `null` = o destaque.
  final _itemEmFoco = ValueNotifier<MediaItem?>(null);

  final _fileiras = FileirasDoInicio();
  final _zona = ValueNotifier<_Zona>(_Zona.botoes);

  DiscoverProvider? _discover;
  MultiServerProvider? _servidores;
  HeisucaHomeRepository? _repositorio;
  Object? _cliente;
  List<JellyfinClient> _fontes = const [];
  StreamSubscription<CgflixRowData>? _assinaturaDoDestaque;
  MediaItem? _destaque;
  Timer? _esperaDoFoco;
  int _geracao = 0;

  bool get _fixo => widget.heroItem != null;

  List<FocusNode> get _nosDoTopo => [heroPlayFocusNode, heroListaFocusNode, heroDetailsFocusNode, avatarFocusNode];

  /// O foco está no topo da tela: o voltar da tela principal sai do app daqui.
  bool get isAtHeroDestaque => _nosDoTopo.any((no) => no.hasFocus);

  /// Quem tem algo pela metade abre o app em cima dele; sem isso, vale o destaque do acervo.
  MediaItem? get _destaqueInicial => _fixo ? widget.heroItem : (_continuar.firstOrNull ?? _destaque);

  MediaItem? get _itemAtual => _itemEmFoco.value ?? _destaqueInicial;

  @override
  void initState() {
    super.initState();
    FluidezDaTela.instance.ligar();
    WidgetsBinding.instance.addObserver(this);
    for (final no in _nosDoTopo) {
      no.addListener(_focouNoTopo);
    }
    _destaque = widget.heroItem;
    if (_fixo) return;
    _discover = context.read<DiscoverProvider?>();
    _servidores = context.read<MultiServerProvider?>();
    _discover?.addListener(_mudou);
    _servidores?.addListener(_servidoresMudaram);
    _servidoresMudaram();
    unawaited(_discover?.load());
  }

  @override
  void didUpdateWidget(covariant HeisucaTvHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_fixo && widget.heroItem != oldWidget.heroItem) _destaque = widget.heroItem;
  }

  @override
  void dispose() {
    HeisucaTvPlaybackWarmup.onFocusLost();
    WidgetsBinding.instance.removeObserver(this);
    _discover?.removeListener(_mudou);
    _servidores?.removeListener(_servidoresMudaram);
    _assinaturaDoDestaque?.cancel();
    _repositorio?.dispose();
    _esperaDoFoco?.cancel();
    _rolagem.dispose();
    _itemEmFoco.dispose();
    _zona.dispose();
    for (final no in _nosDoTopo) {
      no.dispose();
    }
    super.dispose();
  }

  void _mudou() {
    if (!mounted) return;
    // Voltou do player: a obra mostrada ganha o progresso novo.
    final chave = _itemEmFoco.value?.globalKey;
    final novo = chave == null ? null : _continuar.where((item) => item.globalKey == chave).firstOrNull;
    if (novo != null) _itemEmFoco.value = novo;
    setState(() {});
  }

  void _focouNoTopo() {
    if (isAtHeroDestaque) _zona.value = _Zona.botoes;
  }

  /// Mesma escolha de fonte do Início do celular (`LigacaoDoInicio`): o servidor de navegação abre o repositório;
  /// com Plex, os Jellyfin visíveis alimentam as fileiras que o Plex não tem.
  void _servidoresMudaram() {
    final servidores = _servidores;
    if (servidores == null) return;
    final gerente = servidores.serverManager;
    final cliente = gerente.navigationOnlineClients.values.firstOrNull;
    final fontes = gerente.visibleOnlineClients.values.whereType<JellyfinClient>().toList();
    var mesmasFontes = fontes.length == _fontes.length;
    for (var i = 0; mesmasFontes && i < fontes.length; i++) {
      mesmasFontes = identical(fontes[i], _fontes[i]);
    }
    if (identical(cliente, _cliente) && mesmasFontes) {
      _mudou();
      return;
    }
    _repositorio?.dispose();
    _geracao++;
    _cliente = cliente;
    _fontes = fontes;
    _repositorio = switch (cliente) {
      final JellyfinClient jellyfin => CgflixHomeRepository(jellyfin),
      final PlexClient plex => HeisucaPlexHomeRepository(plex, feedClients: fontes),
      _ => null,
    };
    _assinarDestaque();
    _mudou();
  }

  void _assinarDestaque() {
    _assinaturaDoDestaque?.cancel();
    _assinaturaDoDestaque = _repositorio?.watchHero().listen(
      (dados) {
        final primeiro = dados.items.firstOrNull;
        if (primeiro == null || !mounted) return;
        setState(() => _destaque = primeiro);
      },
      // Sem rede, o destaque que já está na tela fica; as fileiras mostram o que o cache tiver.
      onError: (Object _) {},
    );
  }

  // ── Atualização (chamada pela tela principal) ────────────────────────────────────────────────

  @override
  void refresh() {
    final discover = _discover;
    if (discover == null || discover.refreshIfStale()) return;
    unawaited(discover.refreshContinueWatching());
  }

  @override
  void fullRefresh() {
    if (_fixo) return;
    _repositorio?.forgetMemory();
    unawaited(_discover?.load());
    _assinarDestaque();
    if (mounted) setState(() => _geracao++);
  }

  @override
  void primeRefresh() {
    if (_discover?.isLoadInFlight ?? false) return;
    fullRefresh();
  }

  @override
  void onTabShown() {
    _discover?.refreshIfStale();
  }

  @override
  void onTabHidden() {}

  @override
  void focusActiveTabIfReady() {
    if (!mounted) return;
    if (isAtHeroDestaque) return;
    final primario = FocusManager.instance.primaryFocus?.context;
    if (primario != null && primario.findAncestorStateOfType<HeisucaTvHomeScreenState>() == this) return;
    heroPlayFocusNode.requestFocus();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_discover?.refreshContinueWatching());
  }

  // ── Navegação ─────────────────────────────────────────────────────────────────────────────

  /// Volta ao topo e devolve o foco ao [Assistir] (voltar do controle, item "Início" do menu).
  void scrollToDestaqueAndFocus() {
    _esperaDoFoco?.cancel();
    _subirAoTopo();
    _itemEmFoco.value = null;
    heroPlayFocusNode.requestFocus();
  }

  void _subirAoTopo() {
    if (!_rolagem.hasClients || _rolagem.offset == 0) return;
    unawaited(_rolagem.animateTo(0, duration: Movimento.tempo(context, Movimento.tela), curve: Movimento.entra));
  }

  void _abrirMenu() {
    final abrir = widget.onOpenMenu;
    if (abrir != null) {
      abrir();
      return;
    }
    unawaited(HeisucaTvMenu.show(context, onSelectDestination: (destino) => widget.onSelectDestination?.call(destino)));
  }

  /// O caminho do controle: botões em cima, uma fileira por vez embaixo, cada uma na coluna em que a pessoa parou.
  KeyEventResult _teclou(FocusNode _, KeyEvent evento) {
    if (evento is KeyUpEvent) return KeyEventResult.ignored;
    final tecla = evento.logicalKey;
    final primeira = evento is KeyDownEvent;
    final fileira = _fileiras.comFoco;
    if (tecla == LogicalKeyboardKey.mediaPlayPause || tecla == LogicalKeyboardKey.mediaPlay) {
      final item = fileira?.itemEmFoco ?? _itemAtual;
      if (!primeira || item == null) return KeyEventResult.ignored;
      unawaited(_assistir(item));
      return KeyEventResult.handled;
    }
    final esquerda = tecla == LogicalKeyboardKey.arrowLeft;
    final direita = tecla == LogicalKeyboardKey.arrowRight;
    final cima = tecla == LogicalKeyboardKey.arrowUp;
    final baixo = tecla == LogicalKeyboardKey.arrowDown;
    if (!esquerda && !direita && !cima && !baixo) return KeyEventResult.ignored;

    if (fileira != null) {
      if (direita) fileira.mover(1);
      // Segurar ← para no primeiro cartão; o menu só abre num toque novo.
      if (esquerda && !fileira.mover(-1) && primeira) _abrirMenu();
      if (baixo) _fileiras.vizinha(fileira, 1)?.focar();
      if (cima) {
        final acima = _fileiras.vizinha(fileira, -1);
        acima == null ? _subirAosBotoes(fileira.itemEmFoco) : acima.focar();
      }
      return KeyEventResult.handled;
    }

    if (avatarFocusNode.hasFocus) {
      if (esquerda && primeira) _abrirMenu();
      if (baixo) heroPlayFocusNode.requestFocus();
      return KeyEventResult.handled;
    }

    final botoes = [
      heroPlayFocusNode,
      heroListaFocusNode,
      heroDetailsFocusNode,
    ].where((no) => no.context?.mounted ?? false).toList();
    final i = botoes.indexWhere((no) => no.hasFocus);
    if (i < 0) return KeyEventResult.ignored;
    if (direita && i + 1 < botoes.length) botoes[i + 1].requestFocus();
    if (esquerda && i > 0) botoes[i - 1].requestFocus();
    if (esquerda && i == 0 && primeira) _abrirMenu();
    if (cima) avatarFocusNode.requestFocus();
    if (baixo) _fileiras.emOrdem.firstOrNull?.focar();
    return KeyEventResult.handled;
  }

  Future<void> _assistir(MediaItem item) async {
    final playable = await cgflixResolvePlayable(cgflixClientFor(context, item), item);
    if (!mounted) return;
    if (playable == null) {
      _abrirFicha(item);
      return;
    }
    await navigateToVideoPlayer(context, metadata: playable);
  }

  void _abrirFicha(MediaItem item) {
    unawaited(HeisucaTvTitleScreen.show(context, item));
  }

  /// Foco num cartão: a obra do alto e a arte do fundo seguem o cartão, depois de ele parar.
  void _focouItem(MediaItem item, _Zona zona) {
    _zona.value = zona;
    HeisucaTvPlaybackWarmup.onCardFocused(context, item);
    _esperaDoFoco?.cancel();
    _esperaDoFoco = Timer(_focoParado, () => _itemEmFoco.value = item);
  }

  /// ↑ da primeira fileira: os botões passam a valer para o cartão de onde a pessoa saiu.
  void _subirAosBotoes(MediaItem? item) {
    _esperaDoFoco?.cancel();
    if (item != null) _itemEmFoco.value = item;
    heroPlayFocusNode.requestFocus();
  }

  // ── Tela ─────────────────────────────────────────────────────────────────────────────────

  List<MediaItem> get _continuar {
    if (_fixo) return widget.continueWatchingItems ?? const [];
    return widget.continueWatchingItems ?? _discover?.onDeck ?? const [];
  }

  @override
  Widget build(BuildContext context) {
    final tema = TrilhoDaTv.escuroDaTv(TemaHeisuca.de(context));
    final kids = heisucaKidsActive(context);
    return HeisucaTvCanvas(
      child: Theme(
        data: Theme.of(context).copyWith(extensions: [...Theme.of(context).extensions.values, tema]),
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _teclou,
          child: ColoredBox(
            color: tema.fundo,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _Fundo(itemEmFoco: _itemEmFoco, destaque: _destaqueInicial),
                LayoutBuilder(builder: (context, limites) => _conteudo(context, limites, tema, kids)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _conteudo(BuildContext context, BoxConstraints limites, TemaHeisuca tema, bool kids) {
    final margem = HeisucaTvAreaSegura.margem(MediaQuery.sizeOf(context));
    final repositorio = _fixo ? null : _repositorio;
    final continuar = _continuar;
    // Tela mais baixa que 16:9: quem encolhe é o bloco da obra, nunca a fileira.
    final sobra = min(0.0, limites.maxHeight - 1080);
    final topoDasFileiras = 608 + sobra;
    return Stack(
      children: [
        Positioned(
          left: margem.left,
          top: 56,
          width: 720,
          height: 414 + sobra,
          child: ValueListenableBuilder<MediaItem?>(
            valueListenable: _itemEmFoco,
            builder: (context, emFoco, _) {
              final item = emFoco ?? _destaqueInicial;
              return AnimatedSwitcher(
                duration: Movimento.tempo(context, Movimento.toque),
                layoutBuilder: (atual, anteriores) => Stack(fit: StackFit.expand, children: [...anteriores, ?atual]),
                child: item == null
                    ? const SizedBox.expand(key: ValueKey('sem-obra'))
                    : _Informacao(key: ValueKey('obra:${item.globalKey}'), item: item, tema: tema),
              );
            },
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: HeisucaTvHeader(
            showLogo: false,
            padding: EdgeInsets.only(left: margem.left, top: margem.top),
            focusNode: avatarFocusNode,
            onOpenMenu: _abrirMenu,
          ),
        ),
        Positioned(
          right: margem.right,
          top: 56,
          child: _Marca(key: const Key('heisuca-tv-marca'), tema: tema),
        ),
        Positioned(
          left: margem.left,
          right: margem.right,
          top: 490 + sobra,
          height: 60,
          child: ValueListenableBuilder<_Zona>(
            valueListenable: _zona,
            builder: (context, zona, botoes) => Stack(
              fit: StackFit.expand,
              children: [
                if (zona != _Zona.botoes) _Dica(continuar: zona == _Zona.continuar, tema: tema),
                AnimatedOpacity(
                  opacity: zona == _Zona.botoes ? 1 : 0,
                  duration: Movimento.tempo(context, Movimento.toque),
                  child: botoes,
                ),
              ],
            ),
            child: ListenableBuilder(
              listenable: Listenable.merge([_itemEmFoco, HeisucaStateStore.instance]),
              builder: (context, _) => _botoes(_itemAtual, tema),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: topoDasFileiras,
          bottom: 0,
          child: ClipRect(
            child: SingleChildScrollView(
              controller: _rolagem,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (continuar.isNotEmpty)
                    HeisucaTvMediaRow(
                      key: const Key('heisuca-tv-continue-row'),
                      title: 'Continuar assistindo',
                      items: continuar,
                      registro: _fileiras,
                      onItemTap: (item) => unawaited(_assistir(item)),
                      onItemHold: _abrirFicha,
                      aoFocarItem: (item) => _focouItem(item, _Zona.continuar),
                    ),
                  if (repositorio != null)
                    _Fileiras(
                      key: ValueKey('fileiras:${repositorio.client.serverId.value}:$_geracao:$kids'),
                      repositorio: repositorio,
                      kids: kids,
                      registro: _fileiras,
                      aoAbrir: _abrirFicha,
                      aoAssistir: (item) => unawaited(_assistir(item)),
                      aoFocar: (item) => _focouItem(item, _Zona.acervo),
                    ),
                  // A última fileira também para no topo da janela.
                  SizedBox(
                    height: max(0, limites.maxHeight - topoDasFileiras - HeisucaTvMediaRow.altura(context, tema)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _botoes(MediaItem? item, TemaHeisuca tema) {
    final plex = item?.backend == MediaBackend.plex;
    // A lista do Plex só aceita filme e série; no Jellyfin, todo título pode ser favorito.
    final temLista = item != null && (!plex || item.kind == MediaKind.movie || item.kind == MediaKind.show);
    final naLista = item != null && HeisucaStateStore.instance.isFavorite(item);
    return Row(
      children: [
        BotaoTv(
          key: const Key('heisuca-tv-hero-play'),
          rotulo: (item?.viewOffsetMs ?? 0) > 0 ? 'Continuar' : 'Assistir',
          icone: Symbols.play_arrow_rounded,
          principal: true,
          autofocus: true,
          focusNode: heroPlayFocusNode,
          aoTocar: item == null ? null : () => unawaited(_assistir(item)),
        ),
        if (temLista) ...[
          const SizedBox(width: 14),
          BotaoRedondoTv(
            key: const Key('heisuca-tv-hero-lista'),
            rotulo: plex ? (naLista ? 'Na minha lista' : 'Minha lista') : (naLista ? 'Favorito' : 'Favoritar'),
            icone: plex ? Symbols.bookmark_rounded : Symbols.favorite_rounded,
            selecionado: naLista,
            focusNode: heroListaFocusNode,
            aoTocar: () => unawaited(HeisucaStateStore.instance.toggleFavorite(context, item)),
          ),
        ],
        const SizedBox(width: 14),
        BotaoRedondoTv(
          key: const Key('heisuca-tv-hero-details'),
          rotulo: 'Detalhes',
          icone: Symbols.info_rounded,
          focusNode: heroDetailsFocusNode,
          aoTocar: item == null ? null : () => _abrirFicha(item),
        ),
      ],
    );
  }
}

/// Arte de fundo em tela cheia: a do cartão em foco ou a do destaque, com degradê para o texto ficar legível.
class _Fundo extends StatelessWidget {
  const _Fundo({required this.itemEmFoco, required this.destaque});

  final ValueListenable<MediaItem?> itemEmFoco;
  final MediaItem? destaque;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final fundo = tema.fundo;
    return Stack(
      fit: StackFit.expand,
      children: [
        ValueListenableBuilder<MediaItem?>(
          valueListenable: itemEmFoco,
          builder: (context, emFoco, _) {
            final item = emFoco ?? destaque;
            final caminho = item == null
                ? null
                : item.heroArtCandidates(containerAspectRatio: 16 / 9).firstOrNull ?? item.artPath;
            return AnimatedSwitcher(
              duration: Movimento.tempo(context, Movimento.troca),
              switchInCurve: Movimento.entra,
              switchOutCurve: Movimento.sai,
              // O Stack padrão do AnimatedSwitcher é solto: a arte carregada ficava no tamanho da imagem, num
              // retângulo no meio da tela. Expandido, ela sangra até as bordas, como na ficha do título.
              layoutBuilder: (atual, anteriores) => Stack(fit: StackFit.expand, children: [...anteriores, ?atual]),
              child: item == null || caminho == null
                  ? const SizedBox.expand(key: ValueKey('sem-arte'))
                  : OptimizedMediaImage(
                      key: ValueKey('arte:${item.globalKey}:$caminho'),
                      client: cgflixClientFor(context, item),
                      imagePath: caminho,
                      imageType: ImageType.art,
                      fit: BoxFit.cover,
                      alignment: const Alignment(0, -0.64),
                    ),
            );
          },
        ),
        // Esquerda: o texto da obra fica sobre o fundo, não sobre a arte.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [fundo.withValues(alpha: 0.88), fundo.withValues(alpha: 0.55), fundo.withValues(alpha: 0)],
              stops: const [0, 0.32, 0.58],
            ),
          ),
        ),
        // Embaixo: as fileiras ficam sobre o fundo.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [fundo.withValues(alpha: 0.96), fundo.withValues(alpha: 0.35), fundo.withValues(alpha: 0)],
              stops: const [0.26, 0.5, 0.68],
            ),
          ),
        ),
      ],
    );
  }
}

/// Selo e nome no alto à direita, como no app da Samsung.
class _Marca extends StatelessWidget {
  const _Marca({super.key, required this.tema});

  final TemaHeisuca tema;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const HeisucaLogo(height: 36, apenasSelo: true),
      const SizedBox(width: 14),
      ExcludeSemantics(
        child: Text(
          'HEISUCA',
          textScaler: TextScaler.noScaling,
          style: Tipo.titulo(tema).copyWith(
            fontFamily: HeisucaBase.fonteLogotipo,
            fontSize: 26,
            height: 36 / 26,
            fontWeight: FontWeight.w300,
            fontVariations: const [FontVariation.weight(300)],
            letterSpacing: 26 * 0.3,
          ),
        ),
      ),
    ],
  );
}

/// A obra em foco: logo (ou nome), ano, duração, classificação e gêneros, e duas linhas de sinopse.
class _Informacao extends StatelessWidget {
  const _Informacao({super.key, required this.item, required this.tema});

  final MediaItem item;
  final TemaHeisuca tema;

  @override
  Widget build(BuildContext context) {
    final dados = Tipo.pequeno(tema).copyWith(fontSize: 24, height: 34 / 24, color: tema.texto2);
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HeisucaTitleLogo(
          item: item,
          client: cgflixClientFor(context, item),
          width: 500,
          height: 140,
          fallbackWidth: 720,
          compactFallback: true,
          fallbackBuilder: (_) => Text(
            nomeDaObraTv(item),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Tipo.destaque(tema).copyWith(fontSize: 52, fontWeight: FontWeight.w700, height: 1.12),
          ),
        ),
        const SizedBox(height: Forma.espaco6),
        LinhaDeDadosTv(
          antes: [item.year?.toString(), if (item.kind != MediaKind.show) duracaoDe(item.durationMs)],
          idade: item.contentRating?.replaceFirst(RegExp('^BR-'), ''),
          depois: [item.genres?.take(2).join(', ')],
          estilo: dados,
        ),
        const SizedBox(height: 20),
        // Duas linhas sempre reservadas: trocar de cartão não faz o nome pular.
        SizedBox(
          height: max(68, 2 * medirLinhaTv(context, dados)),
          child: Text(item.summary ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: dados),
        ),
        const SizedBox(height: Forma.espaco4),
      ],
    );
  }
}

/// O que o OK faz no cartão em foco; ocupa o lugar dos botões enquanto a pessoa anda pelas fileiras.
class _Dica extends StatelessWidget {
  const _Dica({required this.continuar, required this.tema});

  final bool continuar;
  final TemaHeisuca tema;

  @override
  Widget build(BuildContext context) {
    final texto = Tipo.pequeno(tema).copyWith(fontSize: 24, height: 32 / 24);
    Widget passo(String antes, String depois) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (antes.isNotEmpty) Text('$antes ', style: texto),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: ShapeDecoration(
            shape: Forma.superelipse(Forma.raioPequeno),
            color: tema.texto.withValues(alpha: 0.14),
          ),
          child: Text(
            'OK',
            style: texto.copyWith(color: tema.texto, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: Forma.espaco3),
        Text(depois, style: texto),
      ],
    );
    return ExcludeSemantics(
      child: Row(
        children: [
          passo('', continuar ? 'Assistir' : 'Detalhes'),
          const SizedBox(width: 40),
          passo('Segure', continuar ? 'Detalhes' : 'Assistir'),
        ],
      ),
    );
  }
}

/// As fileiras abaixo da primeira tela, na mesma ordem do Início do celular.
///
/// No infantil, só as coleções da turma; fora dele, "Em alta no Brasil" e uma fileira por biblioteca de vídeo.
/// Fileira vazia não aparece.
class _Fileiras extends StatelessWidget {
  const _Fileiras({
    super.key,
    required this.repositorio,
    required this.kids,
    required this.registro,
    required this.aoAbrir,
    required this.aoAssistir,
    required this.aoFocar,
  });

  final HeisucaHomeRepository repositorio;
  final bool kids;
  final FileirasDoInicio registro;
  final ValueChanged<MediaItem> aoAbrir;
  final ValueChanged<MediaItem> aoAssistir;
  final ValueChanged<MediaItem> aoFocar;

  Widget _fileira(String titulo, CgflixRowData dados) {
    if (dados.items.isEmpty) return const SizedBox.shrink();
    return HeisucaTvMediaRow(
      title: titulo,
      items: dados.items,
      registro: registro,
      onItemTap: aoAbrir,
      onItemHold: aoAssistir,
      aoFocarItem: aoFocar,
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (kids)
        for (final nome in cgflixKidsCollections)
          _Trecho<CgflixRowData>(
            key: ValueKey('kids:$nome'),
            fonte: () => repositorio.watchCollection(nome),
            pronto: (dados) => _fileira(nome, dados),
          ),
      if (!kids)
        _Trecho<CgflixRowData>(
          key: const ValueKey('em-alta'),
          fonte: repositorio.watchTrending,
          pronto: (dados) => _fileira('Em alta no Brasil', dados),
        ),
      if (!kids)
        _Trecho<List<MediaLibrary>>(
          key: const ValueKey('bibliotecas'),
          fonte: () => repositorio.videoLibraries().asStream(),
          pronto: (bibliotecas) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final biblioteca in bibliotecas)
                _Trecho<CgflixRowData>(
                  key: ValueKey('biblioteca:${biblioteca.id}'),
                  fonte: () => repositorio.watchLibrary(biblioteca),
                  pronto: (dados) => _fileira(biblioteca.title, dados),
                ),
            ],
          ),
        ),
    ],
  );
}

/// Um trecho da tela alimentado por um fluxo do acervo; o fluxo abre uma vez e vive enquanto a chave não mudar.
/// Erro ou espera não desenham nada: a fileira só entra quando tem o que mostrar.
class _Trecho<T> extends StatefulWidget {
  const _Trecho({super.key, required this.fonte, required this.pronto});

  final Stream<T> Function() fonte;
  final Widget Function(T dados) pronto;

  @override
  State<_Trecho<T>> createState() => _TrechoState<T>();
}

class _TrechoState<T> extends State<_Trecho<T>> {
  late final Stream<T> _fluxo = widget.fonte();

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    stream: _fluxo,
    builder: (context, retrato) {
      if (retrato.hasError || !retrato.hasData) return const SizedBox.shrink();
      return widget.pronto(retrato.data as T);
    },
  );
}
