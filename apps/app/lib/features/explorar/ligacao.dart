import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../cgflix/cgflix_navigation.dart';
import '../../cgflix/home/cgflix_actions.dart';
import '../../cgflix/you/cgflix_favorites_screen.dart';
import '../../design/componentes/botao.dart';
import '../../heisuca/heisuca_context_menu.dart';
import '../../heisuca/heisuca_state_store.dart';
import '../titulo/menu_do_titulo_tv.dart';
import '../busca/ligacao.dart';
import '../../heisuca/heisuca_home_style.dart';
import '../../heisuca/heisuca_source_scope.dart';
import '../../heisuca/tv/heisuca_tv_pecas.dart';
import '../../media/library_query.dart';
import '../../media/media_filter.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_library.dart';
import '../../media/media_server_client.dart';
import '../../mixins/refreshable.dart';
import '../../models/livetv_channel.dart';
import '../../models/livetv_program.dart';
import '../../navigation/main_screen_scope.dart';
import '../../providers/download_provider.dart';
import '../../providers/hidden_libraries_provider.dart';
import '../../providers/multi_server_provider.dart';
import '../../screens/livetv/live_tv_screen.dart';
import '../../services/plex_client.dart';
import '../../utils/download_utils.dart';
import '../../utils/live_tv_matching.dart';
import '../../utils/live_tv_player_navigation.dart';
import '../../widgets/optimized_media_image.dart';
import '../casca/pilula_do_perfil_ativo.dart';
import '../inicio/aviso.dart';
import '../inicio/ligacao.dart' show notaDe;
import '../tema_da_v2.dart';
import '../titulo/ligacao.dart' show LigacaoDoTitulo;
import 'modelo.dart';
import 'tela_explorar.dart';
import 'tela_explorar_tv.dart';

/// O nome do campo sem o tipo na frente: o Plex manda `show.genre` quando o campo é de outro tipo.
@visibleForTesting
String campoSemTipo(String campo) => campo.contains('.') ? campo.substring(campo.lastIndexOf('.') + 1) : campo;

/// O filtro de gênero que a biblioteca declara, se houver.
@visibleForTesting
MediaFilter? filtroDeGenero(List<MediaFilter> filtros) =>
    filtros.where((filtro) => campoSemTipo(filtro.filter) == MediaFilterField.genre).firstOrNull;

/// O filtro de "não vistos": em biblioteca de série do Plex ele se chama `unwatchedLeaves`.
@visibleForTesting
MediaFilter? filtroDeNaoVistos(List<MediaFilter> filtros) {
  MediaFilter? com(String nome) => filtros.where((filtro) => campoSemTipo(filtro.filter) == nome).firstOrNull;
  return com(MediaFilterField.unwatched) ?? com('unwatchedLeaves');
}

/// Como cada ordem da tela vira ordem do servidor: nome de A a Z; o resto, do maior para o menor.
@visibleForTesting
LibrarySort ordemDoServidor(OrdemDoExplorar ordem) => switch (ordem) {
  OrdemDoExplorar.titulo => const LibrarySort(field: 'title', direction: LibrarySortDirection.ascending),
  OrdemDoExplorar.recentes => const LibrarySort(field: 'addedAt', direction: LibrarySortDirection.descending),
  OrdemDoExplorar.lancamento => const LibrarySort(
    field: 'originallyAvailableAt',
    direction: LibrarySortDirection.descending,
  ),
  OrdemDoExplorar.nota => const LibrarySort(field: 'rating', direction: LibrarySortDirection.descending),
};

/// Uma biblioteca e o servidor de onde ela vem.
class _Fonte {
  const _Fonte(this.cliente, this.biblioteca);

  final MediaServerClient cliente;
  final MediaLibrary biblioteca;

  String get chave => '${cliente.serverId.value}:${biblioteca.id}';
  bool atende(String? pedido) => pedido != null && (biblioteca.globalKey == pedido || chave == pedido);
}

/// Liga a [TelaExplorar] ao acervo: bibliotecas da fonte ativa, páginas, gêneros, ordem e "não vistos".
class LigacaoDoExplorar extends StatefulWidget {
  const LigacaoDoExplorar({super.key, this.bibliotecaInicial, this.aoEscolherBiblioteca, this.naTv = false});

  /// Monta a biblioteca no desenho da TV ([TelaExplorarTv]); os dados e as ações são os mesmos do celular.
  final bool naTv;

  /// Chave global da biblioteca que abre primeiro; sem ela, a primeira da fonte.
  final String? bibliotecaInicial;
  final ValueChanged<String>? aoEscolherBiblioteca;

  /// Quantos títulos cada página traz.
  static const int pagina = 60;

  @override
  State<LigacaoDoExplorar> createState() => _LigacaoDoExplorarState();
}

class _LigacaoDoExplorarState extends State<LigacaoDoExplorar> with Refreshable, LibraryLoadable, FocusableTab {
  final _rolagem = ScrollController();

  /// TV: o 1º pôster, que recebe o foco quando a biblioteca abre pelo trilho.
  final FocusNode _primeiroCartao = FocusNode(debugLabel: 'ExplorarTv.primeiro');

  /// TV: o foco foi pedido antes de os títulos chegarem; vai para o 1º pôster quando a página chegar.
  bool _focarAoChegar = false;
  late final MultiServerProvider _servidores = context.read<MultiServerProvider>();

  List<_Fonte> _fontes = const [];
  List<BibliotecaDoExplorar> _bibliotecas = const [];
  _Fonte? _atual;
  String? _pendente;
  String _assinatura = '';

  List<MediaItem> _itens = const [];
  List<ItemDoExplorar> _cartoes = const [];

  /// TV ao vivo aberta: os canais da fonte (os cartões saem deles, não de [_itens]).
  List<LiveTvChannel> _canais = const [];
  bool _carregando = true;
  bool _mais = false;
  bool _temMais = false;
  bool _falhouNasBibliotecas = false;
  bool _falhouNosTitulos = false;

  MediaFilter? _filtroDeGenero;
  MediaFilter? _filtroDeNaoVistos;
  List<GeneroDoExplorar> _generos = const [];
  String? _genero;
  bool _soNaoVistos = false;

  /// Os filtros da biblioteca aberta não chegaram (erro, ou resposta sem os gêneros): "atualizar" pede de novo.
  bool _filtrosFalharam = false;
  OrdemDoExplorar _ordem = OrdemDoExplorar.titulo;

  // Cada resposta só vale se ninguém pediu outra coisa enquanto ela vinha.
  int _geracaoDasFontes = 0;
  int _geracaoDosFiltros = 0;
  int _geracao = 0;

  @override
  void initState() {
    super.initState();
    _pendente = widget.bibliotecaInicial;
    _servidores.addListener(_servidoresMudaram);
    if (widget.naTv) HeisucaStateStore.instance.addListener(_marcasMudaram);
    unawaited(_carregarFontes());
  }

  @override
  void dispose() {
    _servidores.removeListener(_servidoresMudaram);
    HeisucaStateStore.instance.removeListener(_marcasMudaram);
    _rolagem.dispose();
    _primeiroCartao.dispose();
    super.dispose();
  }

  bool get _naTvAoVivo => _atual?.biblioteca.isLiveTv ?? false;

  void _marcasMudaram() {
    if (mounted && !_naTvAoVivo) setState(() => _cartoes = [for (final item in _itens) _emCartao(item)]);
  }

  @override
  void focusActiveTabIfReady() {
    if (!widget.naTv) return;
    _focarAoChegar = true;
    if (!_carregando && _cartoes.isNotEmpty) _focarPrimeiro();
  }

  void _focarPrimeiro() {
    if (!_focarAoChegar) return;
    _focarAoChegar = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _primeiroCartao.context != null) _primeiroCartao.requestFocus();
    });
  }

  @override
  void refresh() => unawaited(_atualizar());

  @override
  void loadLibraryByKey(String libraryGlobalKey) {
    _pendente = libraryGlobalKey;
    final achada = _fontes.where((fonte) => fonte.atende(_pendente)).firstOrNull;
    if (achada == null) return;
    _pendente = null;
    if (achada.chave != _atual?.chave) _escolher(achada, avisar: false);
  }

  String get _assinaturaAgora => _servidores.serverManager.navigationOnlineClients.keys.join('|');

  void _servidoresMudaram() {
    if (!mounted) return;
    if (_assinaturaAgora != _assinatura) {
      unawaited(_carregarFontes());
    } else {
      setState(() {});
    }
  }

  // --- Bibliotecas ---------------------------------------------------------------

  Future<void> _carregarFontes() async {
    final geracao = ++_geracaoDasFontes;
    ++_geracao;
    ++_geracaoDosFiltros;
    final clientes = _servidores.serverManager.navigationOnlineClients.values.toList();
    _assinatura = _assinaturaAgora;
    setState(() {
      _fontes = const [];
      _bibliotecas = const [];
      _atual = null;
      _guardar(const []);
      _carregando = true;
      _mais = false;
      _falhouNasBibliotecas = false;
      _falhouNosTitulos = false;
      _limparFiltrosDaBiblioteca();
    });
    try {
      final ocultas = context.read<HiddenLibrariesProvider?>();
      await ocultas?.ensureInitialized();
      if (!mounted || geracao != _geracaoDasFontes) return;
      bool oculta(MediaLibrary b) => ocultas?.hiddenLibraryKeys.contains(b.globalKey) ?? false;
      bool serve(MediaLibrary b) =>
          !b.hidden &&
          (!oculta(b) || b.globalKey == _pendente) &&
          (b.kind == MediaKind.movie || b.kind == MediaKind.show || b.kind == MediaKind.unknown);
      final listas = await Future.wait(
        clientes.map(
          (cliente) async => [
            for (final biblioteca in await cliente.fetchLibraries())
              if (serve(biblioteca)) _Fonte(cliente, biblioteca),
          ],
        ),
      );
      if (!mounted || geracao != _geracaoDasFontes) return;
      final fontes = listas.expand((lista) => lista).toList();
      final atual = fontes.where((fonte) => fonte.atende(_pendente)).firstOrNull ?? fontes.firstOrNull;
      _pendente = null;
      setState(() {
        _fontes = fontes;
        _bibliotecas = [for (final f in fontes) BibliotecaDoExplorar(chave: f.chave, titulo: f.biblioteca.title)];
        _atual = atual;
        _carregando = atual != null;
      });
      if (atual != null) await _abrirBiblioteca(atual);
    } catch (_) {
      if (!mounted || geracao != _geracaoDasFontes) return;
      setState(() {
        _carregando = false;
        _falhouNasBibliotecas = true;
      });
    }
  }

  void _escolher(_Fonte fonte, {bool avisar = true}) {
    if (avisar) widget.aoEscolherBiblioteca?.call(fonte.biblioteca.globalKey);
    if (_rolagem.hasClients) _rolagem.jumpTo(0);
    setState(() {
      _atual = fonte;
      _limparFiltrosDaBiblioteca();
    });
    unawaited(_abrirBiblioteca(fonte));
  }

  /// O gênero é de cada biblioteca; "não vistos" e a ordem seguem de uma para a outra.
  void _limparFiltrosDaBiblioteca() {
    _filtroDeGenero = null;
    _filtroDeNaoVistos = null;
    _generos = const [];
    _genero = null;
    _filtrosFalharam = false;
  }

  Future<void> _abrirBiblioteca(_Fonte fonte) async {
    if (fonte.biblioteca.isLiveTv) return _carregarCanais(fonte);
    final filtros = _carregarFiltros(fonte);
    final geracao = _geracaoDosFiltros;
    // Com "não vistos" ligado, a página precisa saber o nome do filtro nesta biblioteca antes de sair.
    if (_soNaoVistos) {
      ++_geracao;
      setState(() {
        _guardar(const []);
        _carregando = true;
        _falhouNosTitulos = false;
      });
      await filtros;
      // Outra abertura veio depois desta (até da mesma biblioteca, num ir e voltar): a lista é dela.
      if (!mounted || geracao != _geracaoDosFiltros || fonte.chave != _atual?.chave) return;
    }
    await _recarregar();
  }

  /// "Puxar para atualizar" e "Tentar novamente": os filtros que não chegaram são pedidos de novo antes da lista.
  Future<void> _atualizar() async {
    final fonte = _atual;
    if (fonte != null && _filtrosFalharam) return _abrirBiblioteca(fonte);
    await _recarregar();
  }

  // --- Filtros -------------------------------------------------------------------

  Future<void> _carregarFiltros(_Fonte fonte) async {
    final geracao = ++_geracaoDosFiltros;
    try {
      final resultado = await fonte.cliente.fetchLibraryFiltersWithValues(
        fonte.biblioteca.id,
        libraryKind: fonte.biblioteca.kind,
      );
      final genero = filtroDeGenero(resultado.filters);
      final naoVistos = filtroDeNaoVistos(resultado.filters);
      var valores = genero == null ? const <MediaFilterValue>[] : (resultado.cachedValues[genero.filter] ?? const []);
      final cliente = fonte.cliente;
      if (genero != null && valores.isEmpty && genero.key.isNotEmpty && cliente is PlexClient) {
        valores = await cliente.getFilterValues(genero.key);
      }
      if (!mounted || geracao != _geracaoDosFiltros) return;
      setState(() {
        // O Jellyfin responde sem os gêneros, e sem erro, quando a consulta dos filtros estoura o tempo:
        // resposta sem gênero conta como filtro que não chegou.
        _filtrosFalharam = genero == null || valores.isEmpty;
        _filtroDeGenero = genero;
        _filtroDeNaoVistos = naoVistos;
        _generos = [
          if (genero != null)
            for (final valor in valores)
              if (valor.title.trim().isNotEmpty)
                GeneroDoExplorar(chave: libraryFilterValueId(valor.key, genero.filter), nome: valor.title.trim()),
        ];
      });
    } catch (_) {
      // Sem filtros a biblioteca continua navegável: as faixas de gênero e "não vistos" só não aparecem.
      // O "atualizar" seguinte pede os filtros outra vez.
      if (mounted && geracao == _geracaoDosFiltros) _filtrosFalharam = true;
    }
  }

  List<LibraryFilter> get _filtros => [
    if (_genero != null && _filtroDeGenero != null) LibraryFilter(field: _filtroDeGenero!.filter, values: [_genero!]),
    if (_soNaoVistos && _filtroDeNaoVistos != null)
      LibraryFilter(field: _filtroDeNaoVistos!.filter, values: const ['1']),
  ];

  void _escolherGenero(String? genero) {
    if (genero == _genero) return;
    setState(() => _genero = genero);
    _voltarAoTopoERecarregar();
  }

  void _mudarSoNaoVistos(bool ligado) {
    if (ligado == _soNaoVistos) return;
    setState(() => _soNaoVistos = ligado);
    _voltarAoTopoERecarregar();
  }

  void _ordenar(OrdemDoExplorar ordem) {
    if (ordem == _ordem) return;
    setState(() => _ordem = ordem);
    _voltarAoTopoERecarregar();
  }

  void _voltarAoTopoERecarregar() {
    if (_rolagem.hasClients) _rolagem.jumpTo(0);
    unawaited(_recarregar());
  }

  // --- Páginas -------------------------------------------------------------------

  void _guardar(List<MediaItem> itens) {
    _itens = itens;
    _canais = const [];
    _cartoes = [for (final item in itens) _emCartao(item)];
  }

  Future<void> _recarregar() async {
    final atual = _atual;
    if (atual == null) return _carregarFontes();
    if (atual.biblioteca.isLiveTv) return _carregarCanais(atual);
    ++_geracao;
    setState(() {
      _guardar(const []);
      _carregando = true;
      _mais = false;
      _temMais = true;
      _falhouNosTitulos = false;
    });
    await _pagina();
  }

  void _pertoDoFim() {
    if (!_carregando && !_mais && _temMais && !_falhouNosTitulos) unawaited(_pagina());
  }

  /// A página seguinte falhou e os títulos já carregados seguem na tela: tenta só ela de novo.
  void _tentarMais() {
    if (_mais) return;
    setState(() => _falhouNosTitulos = false);
    unawaited(_pagina());
  }

  Future<void> _pagina() async {
    final fonte = _atual;
    if (fonte == null || _mais) return;
    final geracao = _geracao;
    setState(() => _mais = true);
    try {
      final pagina = await fonte.cliente.fetchLibraryPagedContent(
        fonte.biblioteca.id,
        libraryKind: fonte.biblioteca.kind,
        query: LibraryQuery(
          offset: _itens.length,
          limit: LigacaoDoExplorar.pagina,
          sort: ordemDoServidor(_ordem),
          includeKinds: fonte.biblioteca.defaultBrowseKinds,
          filters: _filtros,
        ),
      );
      if (!mounted || geracao != _geracao) return;
      setState(() {
        _guardar([..._itens, ...pagina.items]);
        _temMais = pagina.items.isNotEmpty && _itens.length < pagina.totalCount;
        _carregando = false;
        _mais = false;
      });
      if (widget.naTv && _cartoes.isNotEmpty) _focarPrimeiro();
    } catch (_) {
      if (!mounted || geracao != _geracao) return;
      setState(() {
        _falhouNosTitulos = true;
        _carregando = false;
        _mais = false;
      });
    }
  }

  // --- TV ao vivo ----------------------------------------------------------------

  /// A TV ao vivo do servidor é uma biblioteca sem títulos: a lista são os canais, e um toque já abre o canal.
  Future<void> _carregarCanais(_Fonte fonte) async {
    final geracao = ++_geracao;
    setState(() {
      _guardar(const []);
      _carregando = true;
      _mais = false;
      _temMais = false;
      _falhouNosTitulos = false;
    });
    try {
      final servidor = fonte.cliente.serverId.value;
      // O player só abre canal de servidor que já passou pela checagem da TV ao vivo.
      final info = await ensureLiveTvServerInfo(_servidores, servidor);
      final canais = await fonte.cliente.liveTv.fetchChannels(lineup: info?.lineup);
      if (!mounted || geracao != _geracao) return;
      final escopados = [for (final canal in canais) canal.copyWith(serverId: servidor, liveDvrKey: info?.dvrKey)];
      setState(() {
        _canais = escopados;
        _cartoes = [for (final canal in escopados) _canalEmCartao(fonte.cliente, canal)];
        _carregando = false;
      });
      if (widget.naTv && _cartoes.isNotEmpty) _focarPrimeiro();
      unawaited(_programasNoAr(fonte.cliente, escopados, geracao));
    } catch (_) {
      if (!mounted || geracao != _geracao) return;
      setState(() {
        _falhouNosTitulos = true;
        _carregando = false;
      });
    }
  }

  /// O programa no ar entra embaixo do nome de cada canal. Chega depois dos canais: o guia não segura a lista,
  /// e sem guia (ou com erro) os cartões ficam só com o nome.
  Future<void> _programasNoAr(MediaServerClient cliente, List<LiveTvChannel> canais, int geracao) async {
    try {
      final agora = DateTime.now();
      final programas = await cliente.liveTv.fetchSchedule(from: agora, to: agora);
      if (!mounted || geracao != _geracao) return;
      final noAr = programaNoArPorCanal(programas, canais, agora: agora);
      if (noAr.isEmpty) return;
      setState(() {
        _cartoes = [
          for (final canal in canais) _canalEmCartao(cliente, canal, noAr: noAr[liveTvChannelScopeKey(canal)]),
        ];
      });
    } catch (_) {
      // Sem guia: os canais seguem só com o nome.
    }
  }

  void _abrirGuia() {
    if (!mounted) return;
    unawaited(Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const LiveTvScreen())));
  }

  ItemDoExplorar _canalEmCartao(MediaServerClient cliente, LiveTvChannel canal, {String? noAr}) => ItemDoExplorar(
    chave: liveTvChannelScopeKey(canal),
    titulo: canal.displayName,
    anos: noAr,
    arte: canal.thumb == null
        ? null
        : (context, tamanho) => OptimizedMediaImage(
            client: cliente,
            imagePath: canal.thumb,
            width: tamanho.width,
            height: tamanho.height,
          ),
    aoTocar: () => _sintonizar(canal),
    aoSegurar: () => _sintonizar(canal),
  );

  void _sintonizar(LiveTvChannel canal) {
    if (!mounted) return;
    unawaited(navigateToLiveTv(context, multiServer: _servidores, channel: canal, channels: _canais));
  }

  // --- O que cada toque faz ------------------------------------------------------
  // As folhas abrem com o contexto desta ligação, acima do tema da V2: seguem com o tema atual do app.

  void _abrir(MediaItem item) {
    if (mounted) unawaited(LigacaoDoTitulo.abrir(context, item, naTv: widget.naTv));
  }

  void _assistir(MediaItem item) {
    if (mounted) unawaited(cgflixPlay(context, item));
  }

  void _baixar(MediaItem item) {
    if (!mounted) return;
    final cliente = cgflixClientFor(context, item);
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

  void _menu(MediaItem item) {
    if (!mounted) return;
    if (widget.naTv) {
      unawaited(HeisucaStateStore.instance.conferirLista(context, item));
      unawaited(
        showDialog<void>(
          context: context,
          builder: (_) => ListenableBuilder(
            listenable: HeisucaStateStore.instance,
            builder: (_, _) => MenuDoTituloTv(
              titulo: item.displayTitle,
              aoAssistir: () => _assistir(item),
              aoAbrir: () => _abrir(item),
              aoMudarVisto: () => unawaited(HeisucaStateStore.instance.toggleWatched(context, item)),
              aoMudarLista: () => unawaited(HeisucaStateStore.instance.toggleFavorite(context, item)),
              visto: HeisucaStateStore.instance.isWatched(item),
              naLista: HeisucaStateStore.instance.isFavorite(item),
            ),
          ),
        ),
      );
      return;
    }
    unawaited(
      HeisucaContextMenu.show(
        context,
        item: item,
        onPlay: () => _assistir(item),
        onOpenDetails: () => _abrir(item),
        onDownload: () => _baixar(item),
      ),
    );
  }

  ItemDoExplorar _emCartao(MediaItem item) => ItemDoExplorar(
    chave: item.globalKey,
    titulo: item.displayTitle,
    anos: item.year?.toString(),
    arte: (context, tamanho) => OptimizedMediaImage(
      client: cgflixClientFor(context, item),
      imagePath: cgflixPosterPath(item),
      width: tamanho.width,
      height: tamanho.height,
    ),
    hash: heisucaArtworkHash(item),
    nota: notaDe(item.rating),
    visto: widget.naTv ? HeisucaStateStore.instance.isWatched(item) : item.isWatched,
    selo: seloDe(item.kind, item.childCount),
    aoTocar: () => _abrir(item),
    aoSegurar: () => _menu(item),
  );

  // --- Tela ----------------------------------------------------------------------

  /// Os avisos da TV: os mesmos casos, com [BotaoTv] (o botão pega o foco se nada mais tiver).
  Widget? _avisoDaTv(bool foraDoAr) {
    AvisoTv falha(String titulo, String texto, VoidCallback tentar) => AvisoTv(
      icone: Symbols.cloud_off_rounded,
      titulo: titulo,
      texto: texto,
      acoes: [BotaoTv(rotulo: 'Tentar novamente', icone: Symbols.refresh_rounded, autofocus: true, aoTocar: tentar)],
    );
    if (foraDoAr) {
      return falha(
        'Esta fonte está indisponível',
        'Tente reconectar em instantes.',
        () => unawaited(_servidores.serverManager.reconnectOfflineServers(forceRediscovery: true)),
      );
    }
    if (_falhouNasBibliotecas) {
      return falha(
        'Não foi possível carregar as bibliotecas',
        'Verifique a conexão e tente de novo.',
        () => unawaited(_carregarFontes()),
      );
    }
    if (_falhouNosTitulos && _cartoes.isEmpty) {
      return falha(
        'Não foi possível carregar os títulos',
        'Verifique a conexão e tente de novo.',
        () => unawaited(_atualizar()),
      );
    }
    if (!_carregando && _fontes.isEmpty) {
      return const AvisoTv(icone: Symbols.video_library_rounded, titulo: 'Nenhuma biblioteca nesta fonte');
    }
    if (!_carregando && !_mais && _cartoes.isEmpty && _atual != null) {
      if (_naTvAoVivo) return const AvisoTv(icone: Symbols.live_tv_rounded, titulo: 'Nenhum canal no ar');
      final filtrado = _genero != null || _soNaoVistos;
      return AvisoTv(
        icone: filtrado ? Symbols.filter_alt_off_rounded : Symbols.video_library_rounded,
        titulo: filtrado ? 'Nenhum título com estes filtros' : 'Nenhum título nesta biblioteca',
      );
    }
    return null;
  }

  Widget? _aviso(bool foraDoAr) {
    if (widget.naTv) return _avisoDaTv(foraDoAr);
    if (foraDoAr) {
      return Aviso(
        icone: Symbols.cloud_off_rounded,
        titulo: 'Esta fonte está indisponível',
        texto: 'Tente reconectar ou escolha outro servidor.',
        acoes: [
          const HeisucaSourceTile(),
          Botao(
            rotulo: 'Tentar novamente',
            aoTocar: () => unawaited(_servidores.serverManager.reconnectOfflineServers(forceRediscovery: true)),
          ),
        ],
      );
    }
    if (_falhouNasBibliotecas) {
      return Aviso(
        icone: Symbols.cloud_off_rounded,
        titulo: 'Não foi possível carregar as bibliotecas',
        texto: 'Verifique a conexão e tente de novo.',
        acoes: [Botao(rotulo: 'Tentar novamente', aoTocar: () => unawaited(_carregarFontes()))],
      );
    }
    if (_falhouNosTitulos && _cartoes.isEmpty) {
      return Aviso(
        icone: Symbols.cloud_off_rounded,
        titulo: 'Não foi possível carregar os títulos',
        texto: 'Verifique a conexão e tente de novo.',
        acoes: [Botao(rotulo: 'Tentar novamente', aoTocar: () => unawaited(_atualizar()))],
      );
    }
    if (!_carregando && _fontes.isEmpty) {
      return const Aviso(
        icone: Symbols.video_library_rounded,
        titulo: 'Nenhuma biblioteca nesta fonte',
        texto: 'Escolha outro servidor ou puxe para atualizar.',
        acoes: [HeisucaSourceTile()],
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final gerente = _servidores.serverManager;
    final foraDoAr = gerente.navigationServerId != null && gerente.navigationOnlineClients.isEmpty;
    if (widget.naTv) {
      return TelaExplorarTv(
        bibliotecas: foraDoAr ? const [] : _bibliotecas,
        bibliotecaAtual: _atual?.chave,
        aoEscolherBiblioteca: (chave) {
          final fonte = _fontes.where((fonte) => fonte.chave == chave).firstOrNull;
          if (fonte != null) _escolher(fonte);
        },
        generos: _generos,
        generoAtual: _genero,
        aoEscolherGenero: _escolherGenero,
        soNaoVistos: _filtroDeNaoVistos == null ? null : _soNaoVistos,
        aoMudarSoNaoVistos: _mudarSoNaoVistos,
        ordem: _ordem,
        aoOrdenar: _ordenar,
        itens: foraDoAr ? const [] : _cartoes,
        carregando: !foraDoAr && _carregando,
        carregandoMais: _mais && _itens.isNotEmpty,
        aoChegarPertoDoFim: _pertoDoFim,
        aoTentarMais: _falhouNosTitulos && _itens.isNotEmpty && !_naTvAoVivo ? _tentarMais : null,
        aviso: _aviso(foraDoAr),
        aoAbrirMenu: MainScreenFocusScope.of(context, listen: false) == null
            ? null
            : () => MainScreenFocusScope.focusSidebarOf(context),
        aoPedir: () => unawaited(
          Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const LigacaoDaBusca(naTv: true))),
        ),
        primeiroCartao: _primeiroCartao,
        controle: _rolagem,
      );
    }
    final favoritos = CgflixFavoritesSource.of(context);
    return SobOTemaDaV2(
      child: TelaExplorar(
        bibliotecas: foraDoAr ? const [] : _bibliotecas,
        bibliotecaAtual: _atual?.chave,
        aoEscolherBiblioteca: (chave) {
          final fonte = _fontes.where((fonte) => fonte.chave == chave).firstOrNull;
          if (fonte != null) _escolher(fonte);
        },
        aoAbrirFavoritos: favoritos == null ? null : () => unawaited(cgflixOpenFavorites(context, favoritos)),
        aoAbrirGuia: _naTvAoVivo && !foraDoAr ? _abrirGuia : null,
        generos: _generos,
        generoAtual: _genero,
        aoEscolherGenero: _escolherGenero,
        // Biblioteca que não sabe filtrar por visto não mostra a pílula.
        soNaoVistos: _filtroDeNaoVistos == null ? null : _soNaoVistos,
        aoMudarSoNaoVistos: _mudarSoNaoVistos,
        ordem: _ordem,
        aoOrdenar: _ordenar,
        itens: foraDoAr ? const [] : _cartoes,
        carregando: !foraDoAr && _carregando,
        carregandoMais: _mais && _itens.isNotEmpty,
        aoChegarPertoDoFim: _pertoDoFim,
        aoTentarMais: _falhouNosTitulos && _itens.isNotEmpty && !_naTvAoVivo ? _tentarMais : null,
        aviso: _aviso(foraDoAr),
        aoBuscar: () => unawaited(cgflixOpenSearch(context)),
        perfil: const PilulaDoPerfilAtivo(sobreArte: true),
        aoAtualizar: _atualizar,
        controle: _rolagem,
      ),
    );
  }
}

/// Título do que está no ar [agora] em cada canal, pela chave de [liveTvChannelScopeKey]. Episódio mostra o nome
/// da série (cabe no cartão); canal sem programa no ar fica de fora.
Map<String, String> programaNoArPorCanal(List<LiveTvProgram> programas, List<LiveTvChannel> canais, {DateTime? agora}) {
  final instante = (agora ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
  final noAr = <String, String>{};
  for (final canal in canais) {
    for (final programa in programas) {
      final inicio = programa.beginsAt;
      final fim = programa.endsAt;
      if (inicio == null || fim == null || instante < inicio || instante >= fim) continue;
      if (!liveTvProgramMatchesChannel(programa, canal)) continue;
      final serie = programa.grandparentTitle?.trim();
      final titulo = (serie != null && serie.isNotEmpty) ? serie : programa.title.trim();
      if (titulo.isNotEmpty) noAr[liveTvChannelScopeKey(canal)] = titulo;
      break;
    }
  }
  return noAr;
}

/// Selo do tipo no cartão do Explorar: série mostra as temporadas, coleção os filmes; o resto fica sem selo.
String? seloDe(MediaKind tipo, int? filhos) {
  if (filhos == null || filhos <= 0) return null;
  return switch (tipo) {
    MediaKind.show => '$filhos temp.',
    MediaKind.collection => filhos == 1 ? '1 filme' : '$filhos filmes',
    _ => null,
  };
}
