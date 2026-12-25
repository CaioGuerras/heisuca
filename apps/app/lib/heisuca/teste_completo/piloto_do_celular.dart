import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../cgflix/search/cgflix_search_extras.dart';
import '../../design/componentes/barra_flutuante.dart';
import '../../design/componentes/botao.dart';
import '../../design/componentes/cabecalho_de_fileira.dart';
import '../../design/componentes/cartao.dart';
import '../../design/componentes/toque.dart';
import '../../features/baixados/ligacao.dart';
import '../../features/busca/ligacao.dart';
import '../../features/casca/casca.dart';
import '../../features/inicio/fileira.dart';
import '../../features/inicio/ligacao.dart';
import '../../features/inicio/modelo.dart';
import '../../features/titulo/episodios.dart';
import '../../features/titulo/ligacao.dart';
import '../../i18n/strings.g.dart';
import '../../media/ids.dart';
import '../../media/library_query.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_server_client.dart';
import '../../mpv/mpv.dart';
import '../../providers/download_provider.dart';
import '../../providers/multi_server_provider.dart';
import '../../screens/video_player_screen.dart';
import '../../services/fluidez_da_tela.dart';
import '../../services/settings_service.dart';
import '../../utils/global_key_utils.dart';
import '../../utils/orientation_helper.dart';
import '../../widgets/video_controls/helpers/track_filter_helper.dart';
import '../../widgets/video_controls/mobile_video_controls.dart';
import '../../widgets/video_controls/sheets/track_sheet.dart';
import '../../widgets/video_controls/video_controls.dart';
import '../../widgets/video_controls/widgets/circular_control_button.dart';
import '../kids/heisuca_kids_flow.dart';
import '../player/heisuca_player_hud.dart';
import 'dedo.dart';
import 'piloto.dart';
import 'sem_rastro.dart';

/// O [PilotoDoApp] de verdade: olha as telas do celular que estão em cena e toca nelas com o [Dedo].
///
/// Recebe o que precisa em vez de ler de um `context`, porque a tela que inicia o teste se fecha logo no começo.
class PilotoDoCelular implements PilotoDoApp {
  PilotoDoCelular({required this.servidores, required this.baixados, Dedo? dedo}) : _dedo = dedo ?? Dedo();

  final MultiServerProvider servidores;
  final DownloadProvider baixados;
  final Dedo _dedo;

  /// Quantos títulos, no máximo, o teste pergunta ao servidor até achar um filme e uma série.
  static const _candidatosNoMaximo = 12;

  static const _prazoDoServidor = Duration(seconds: 10);
  static const _prazoDaProcura = Duration(seconds: 20);

  // --- achar na tela -------------------------------------------------------

  List<Element> _todos<T extends Widget>([bool Function(T w)? serve, Element? dentroDe]) =>
      _dedo.achar((w) => w is T && (serve == null || serve(w)), dentroDe: dentroDe);

  /// O que está mais à frente, quando há mais de um.
  Element? _um<T extends Widget>([bool Function(T w)? serve, Element? dentroDe]) =>
      _todos<T>(serve, dentroDe).lastOrNull;

  T? _widget<T extends Widget>() => _um<T>()?.widget as T?;

  /// Toca em [e]. Se o dedo não chega nele, rola a tela até ele e devolve `false`: a próxima tentativa toca.
  bool _tocar(Element? e) {
    if (e == null) return false;
    if (_dedo.tocar(e)) return true;
    if (e.mounted) unawaited(Scrollable.ensureVisible(e, alignment: 0.5));
    return false;
  }

  // --- começo e fim --------------------------------------------------------

  Future<List<String>>? _historico;
  final _erros = <String>[];
  FlutterExceptionHandler? _ganchoDeAntes;
  bool _preparado = false;
  bool _girou = false;

  @override
  void preparar() {
    if (_preparado) return;
    _preparado = true;
    SemRastro.ligar();
    _erros.clear();
    _ganchoDeAntes = FlutterError.onError;
    FlutterError.onError = _anotarErro;
  }

  void _anotarErro(FlutterErrorDetails detalhes) {
    // Capa que não carregou não é defeito do app. O texto do erro pode ter nome de título: fica só o tipo.
    if (!detalhes.silent && detalhes.library != 'image resource service') {
      _erros.add('${detalhes.exception.runtimeType}');
    }
    _ganchoDeAntes?.call(detalhes);
  }

  @override
  List<String> colherErros() {
    final colhidos = List.of(_erros);
    _erros.clear();
    return colhidos;
  }

  @override
  Future<void> encerrar() async {
    if (!_preparado) return;
    try {
      for (var vez = 0; vez < 15 && !noInicio; vez++) {
        voltar();
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      if (_girou) await OrientationHelper.restoreDefaultOrientations();
      // Só depois de fechar a busca: ela ainda pode guardar o que o teste procurou.
      if (_historico case final historico?) await cgflixWriteSearchHistory(await historico);
    } finally {
      _fluidez?.desligar();
      _girou = false;
      _historico = null;
      FlutterError.onError = _ganchoDeAntes;
      _ganchoDeAntes = null;
      SemRastro.desligar();
      _preparado = false;
    }
    if (noInicio) return;
    // Com o app escondido a tela não anda: só dá para saber quando a pessoa volta.
    await SchedulerBinding.instance.endOfFrame;
    if (!noInicio) throw StateError('o app não voltou ao Início');
  }

  @override
  Future<List<ServidorSondado>> sondarServidores() =>
      Future.wait([for (final id in servidores.expectedServerIds.map(ServerId.new)) _sondarServidor(id)]);

  Future<ServidorSondado> _sondarServidor(ServerId id) async => ServidorSondado(
    nome: servidores.serverManager.serverDisplayName(id),
    tempo: await _sondar(servidores.getClientForServer(id)),
    compartilhado: servidores.serverManager.isSharedPlexServer(id),
  );

  Future<Duration?> _sondar(MediaServerClient? servidor) async {
    if (servidor == null) return null;
    final tempo = Stopwatch()..start();
    try {
      final estado = await servidor.checkHealth().timeout(_prazoDoServidor);
      return estado == HealthStatus.online ? tempo.elapsed : null;
    } catch (_) {
      return null;
    }
  }

  // --- Início e abas -------------------------------------------------------

  /// O navegador com algo para fechar que está mais à frente. O que está atrás de uma janela não conta: quem fecha
  /// primeiro é a janela.
  NavigatorState? get _navegadorAFechar {
    for (final e in _todos<Navigator>().reversed) {
      final navegador = (e as StatefulElement).state as NavigatorState;
      if (navegador.canPop() && _aFrente(e)) return navegador;
    }
    return null;
  }

  bool _aFrente(Element e) {
    BuildContext onde = e;
    while (true) {
      final rota = ModalRoute.of(onde);
      if (rota == null) return true;
      if (!rota.isCurrent) return false;
      final fora = rota.navigator;
      if (fora == null) return true;
      onde = fora.context;
    }
  }

  @override
  bool get noInicio =>
      // A aba conta: na troca de aba o Início ainda aparece por alguns quadros.
      abaAberta == 0 && _navegadorAFechar == null && _um<LigacaoDoInicio>() != null;

  @override
  void voltar() {
    if (_navegadorAFechar case final navegador?) {
      unawaited(navegador.maybePop());
    } else if (abaAberta != 0) {
      tocarAba(0);
    }
  }

  @override
  int get abas => _widget<Casca>()?.destinos.length ?? 0;

  @override
  int get abaAberta => _widget<Casca>()?.indice ?? 0;

  @override
  bool tocarAba(int qual) {
    final barra = _um<BarraFlutuante>();
    if (barra == null) return false;
    if (abaAberta == qual) return true;
    return _tocar(_todos<Toque>(null, barra).elementAtOrNull(qual));
  }

  /// As fileiras em que um toque abre a página do título. "Continuar assistindo" toca o vídeo na hora, e "Em breve"
  /// pode abrir um pedido: o teste não encosta nelas.
  List<Element> get _fileiras => _todos<Fileira>((f) {
    final chave = f.dados.chave;
    final serve = chave == 'em-alta' || chave.startsWith('biblioteca-') || chave.startsWith('kids-');
    return serve && f.dados.itens.isNotEmpty;
  }, _um<LigacaoDoInicio>());

  bool get _inicioEmCena => _um<LigacaoDoInicio>() != null;

  /// Um de cada fileira por vez, para haver filme e série entre os primeiros.
  List<ItemDaFileira> get _candidatos {
    if (!_inicioEmCena) return const [];
    final fileiras = [for (final e in _fileiras) (e.widget as Fileira).dados.itens];
    final vistos = <String>{};
    final escolhidos = <ItemDaFileira>[];
    for (var i = 0; escolhidos.length < _candidatosNoMaximo; i++) {
      final volta = [
        for (final itens in fileiras)
          if (i < itens.length) itens[i],
      ];
      if (volta.isEmpty) break;
      escolhidos.addAll(volta.where((item) => vistos.add(item.chave)));
    }
    return escolhidos.take(_candidatosNoMaximo).toList();
  }

  @override
  bool get inicioComTitulos => _candidatos.isNotEmpty;

  @override
  bool tocarTituloDoInicio() {
    if (!_inicioEmCena) return false;
    final fileira = _fileiras.firstOrNull;
    return fileira != null && _tocar(_todos<Cartao>(null, fileira).firstOrNull);
  }

  // --- página do título ----------------------------------------------------

  final _titulos = <String, MediaItem>{};

  Future<MediaItem?> _acharTitulo(FutureOr<bool> Function(MediaItem titulo, MediaServerClient servidor) serve) async {
    for (final candidato in _candidatos) {
      final onde = parseGlobalKey(candidato.chave);
      final servidor = onde == null ? null : servidores.getClientForServer(onde.serverId);
      if (onde == null || servidor == null) continue;
      try {
        final titulo = _titulos[candidato.chave] ?? await servidor.fetchItem(onde.ratingKey).timeout(_prazoDoServidor);
        if (titulo == null) continue;
        _titulos[candidato.chave] = titulo;
        if (await serve(titulo, servidor)) return titulo;
      } catch (_) {
        // Este não respondeu: vale tentar o próximo. Servidor fora do ar já aparece no primeiro passo.
      }
    }
    return null;
  }

  @override
  Future<MediaItem?> acharFilme() => _acharTitulo((titulo, _) => titulo.kind == MediaKind.movie);

  @override
  Future<MediaItem?> acharSerie() async =>
      await _acharTitulo((t, servidor) async => t.kind == MediaKind.show && await _temTemporadas(t, servidor)) ??
      await _acharSerieNaBiblioteca();

  Future<bool> _temTemporadas(MediaItem serie, MediaServerClient servidor) async {
    final filhos = await servidor.fetchChildren(serie.id).timeout(_prazoDoServidor);
    return filhos.where((filho) => filho.kind == MediaKind.season).length > 1;
  }

  /// O Início pode mostrar só filmes, episódios soltos e séries de uma temporada. Aqui a procura vai às bibliotecas
  /// dos mesmos servidores, por no máximo [_prazoDaProcura]. No modo infantil não: lá o teste só abre o que já está na
  /// tela da criança.
  Future<MediaItem?> _acharSerieNaBiblioteca() async {
    final inicio = _um<LigacaoDoInicio>();
    if (inicio == null || heisucaKidsActive(inicio, listen: false)) return null;
    final onde = {for (final candidato in _candidatos) ?parseGlobalKey(candidato.chave)?.serverId};
    final relogio = clock.stopwatch()..start();

    // Pedido que falha, passa do prazo ou chega com o teste já encerrado vale como "sem resposta": a procura segue.
    Future<T?> pedir<T>(Future<T> Function() pedido) async {
      final resta = _prazoDaProcura - relogio.elapsed;
      if (!_preparado || resta <= Duration.zero) return null;
      try {
        return await pedido().timeout(resta < _prazoDoServidor ? resta : _prazoDoServidor);
      } catch (_) {
        return null;
      }
    }

    for (final servidor in onde.map(servidores.getClientForServer).nonNulls) {
      final bibliotecas = await pedir(servidor.fetchLibraries) ?? const [];
      for (final biblioteca in bibliotecas.where((b) => !b.hidden && b.kind == MediaKind.show)) {
        for (var vistos = 0; ;) {
          final pagina = await pedir(
            () => servidor.fetchLibraryPagedContent(
              biblioteca.id,
              query: LibraryQuery(offset: vistos),
              libraryKind: MediaKind.show,
            ),
          );
          if (pagina == null || pagina.items.isEmpty) break;
          for (final serie in pagina.items.where((s) => s.kind == MediaKind.show && (s.childCount ?? 2) > 1)) {
            if (await pedir(() => _temTemporadas(serie, servidor)) ?? false) return serie;
          }
          vistos += pagina.items.length;
          if (vistos >= pagina.totalCount) break;
        }
      }
    }
    return null;
  }

  @override
  void abrirTitulo(MediaItem titulo) {
    final inicio = _um<LigacaoDoInicio>();
    if (inicio != null) unawaited(LigacaoDoTitulo.abrir(inicio, titulo));
  }

  Element? get _assistir {
    final pagina = _um<LigacaoDoTitulo>();
    if (pagina == null) return null;
    return _todos<Botao>((b) {
      final serve = b.rotulo.startsWith('Continuar') || b.rotulo == 'Assistir' || b.rotulo.startsWith('Assistir ');
      return serve && b.aoTocar != null;
    }, pagina).firstOrNull;
  }

  @override
  bool get tituloPronto => _assistir != null;

  Element? get _nomeDaTemporada {
    final secao = _um<Episodios>();
    return secao == null ? null : _todos<CabecalhoDeFileira>(null, secao).firstOrNull;
  }

  @override
  int get temporadas => _widget<Episodios>()?.temporadas.length ?? 0;

  @override
  String? get temporadaAberta => (_nomeDaTemporada?.widget as CabecalhoDeFileira?)?.titulo;

  @override
  int? get episodios {
    final aberta = temporadaAberta;
    return _widget<Episodios>()?.temporadas.where((t) => t.nome == aberta).firstOrNull?.episodios?.length;
  }

  @override
  bool tocarNomeDaTemporada() {
    final cabecalho = _nomeDaTemporada;
    if (cabecalho == null) return false;
    final rotulo = (cabecalho.widget as CabecalhoDeFileira).rotuloDoTitulo;
    return rotulo != null && _tocar(_um<Toque>((t) => t.rotulo == rotulo, cabecalho));
  }

  @override
  bool tocarOutraTemporada() {
    final folha = _um<BottomSheet>();
    if (folha == null) return false;
    return _tocar(_todos<Toque>((t) => t.selecionado == false && t.aoTocar != null, folha).firstOrNull);
  }

  // --- busca ---------------------------------------------------------------

  ItemDaFileira? _procurado;

  @override
  bool tocarBuscar() {
    final procurado = _candidatos.firstOrNull;
    if (procurado == null) return false;
    if (!_tocar(_um<BotaoDeIcone>((b) => b.rotulo == 'Buscar'))) return false;
    _procurado = procurado;
    _historico ??= cgflixReadSearchHistory();
    return true;
  }

  @override
  bool escreverNaBusca() {
    final busca = _um<LigacaoDaBusca>();
    final campo = busca == null ? null : _um<TextField>(null, busca)?.widget as TextField?;
    final procurado = _procurado;
    if (campo?.controller == null || procurado == null) return false;
    campo!.controller!.text = procurado.titulo;
    campo.focusNode?.unfocus();
    return true;
  }

  @override
  bool tocarAchado() {
    final busca = _um<LigacaoDaBusca>();
    final procurado = _procurado;
    if (busca == null || procurado == null) return false;
    final mesmo = _todos<Cartao>((c) => c.key == ValueKey(procurado.chave), busca).firstOrNull;
    return _tocar(mesmo ?? _todos<Cartao>((c) => c.titulo == procurado.titulo, busca).firstOrNull);
  }

  // --- player --------------------------------------------------------------

  PlexVideoControls? get _video => _widget<PlexVideoControls>();

  @override
  bool get usaPlayerDeFora => SettingsService.instanceOrNull?.read(SettingsService.useExternalPlayer) ?? false;

  @override
  bool tocarAssistir() => _tocar(_assistir);

  @override
  bool get videoAberto => _um<VideoPlayerScreen>() != null;

  @override
  bool get quadroPronto => _video?.player.state.hasRenderedFrame ?? false;

  /// Os botões do centro só existem depois que o círculo sai, e isso vem um pouco depois do quadro pronto.
  @override
  bool get imagemNaTela => quadroPronto && (_video?.hasFirstFrame?.value ?? true);

  @override
  bool get pausado => !(_video?.player.state.playing ?? false);

  @override
  Duration get posicao => _video?.player.currentPosition ?? Duration.zero;

  @override
  Duration get avanco => Duration(seconds: _widget<MobileVideoControls>()?.seekTimeSmall ?? 10);

  @override
  bool get controlesAVista =>
      _widget<MobileVideoControls>() != null && (_video?.chromeController.controlsVisible ?? true);

  @override
  bool tocarNoVideo() => _tocar(_um<PlexVideoControls>());

  @override
  bool tocarNoPlayer(BotaoDoPlayer botao) {
    if (!controlesAVista) return false;
    final controles = _um<MobileVideoControls>();
    if (botao == BotaoDoPlayer.faixas) {
      final abas = _um<HeisucaPlayerTabs>(null, controles);
      return _tocar(
        _um<Semantics>((s) {
          final nome = s.properties.label ?? '';
          return nome.endsWith('Trocar faixas') || nome == 'Áudio e legendas';
        }, abas),
      );
    }
    return _tocar(
      _um<CircularControlButton>((b) {
        final nome = b.semanticLabel;
        return b.onPressed != null &&
            switch (botao) {
              BotaoDoPlayer.pausar => nome == t.videoControls.pauseButton,
              BotaoDoPlayer.tocar => nome == t.videoControls.playButton,
              _ => nome.startsWith('Avançar '),
            };
      }, controles),
    );
  }

  @override
  bool get temFaixas => audios + legendas > 0;

  @override
  bool get painelDeFaixas => _um<TrackSheet>() != null;

  /// Quando o servidor converte o vídeo, o painel mostra as faixas do arquivo, não as que chegam ao aparelho.
  @override
  int get audios {
    final video = _video;
    if (video == null) return 0;
    if (video.isTranscoding) return video.sourceAudioTracks.length;
    return TrackFilterHelper.extractAndFilterTracks<AudioTrack>(
      video.player.state.tracks,
      (faixas) => faixas?.audio ?? const [],
    ).length;
  }

  @override
  int get legendas {
    final video = _video;
    if (video == null) return 0;
    if (video.isTranscoding) return video.sourceSubtitleTracks.length;
    return TrackFilterHelper.extractAndFilterTracks<SubtitleTrack>(
      video.player.state.tracks,
      (faixas) => faixas?.subtitle ?? const [],
    ).length;
  }

  // --- baixados ------------------------------------------------------------

  int get _abaDosBaixados => _widget<Casca>()?.destinos.indexWhere((d) => d.rotulo == 'Baixados') ?? -1;

  @override
  bool get temBaixado =>
      _abaDosBaixados >= 0 && (baixados.downloadedMovies.isNotEmpty || baixados.downloadedEpisodes.isNotEmpty);

  @override
  bool tocarAbaDosBaixados() {
    final aba = _abaDosBaixados;
    return aba >= 0 && tocarAba(aba);
  }

  @override
  bool tocarBaixado() {
    final tela = _um<LigacaoDosBaixados>();
    if (tela == null) return false;
    final filme = _todos<Botao>((b) => b.rotulo == 'Assistir' && b.aoTocar != null, tela).firstOrNull;
    return _tocar(filme ?? _todos<Toque>((t) => t.rotulo?.endsWith(', assistir') ?? false, tela).firstOrNull);
  }

  @override
  bool get tocandoDoAparelho => _video?.isOfflinePlayback ?? false;

  // --- tela ----------------------------------------------------------------

  Size get _tela {
    final vista = WidgetsBinding.instance.platformDispatcher.implicitView!;
    return vista.physicalSize / vista.devicePixelRatio;
  }

  @override
  bool get podeGirar => _tela.shortestSide < 600;

  @override
  bool get deitada => _tela.width > _tela.height;

  @override
  void girar({required bool deitada}) {
    // Um passo largado pode chegar aqui depois do fim, e prenderia a tela da pessoa.
    if (!_preparado) return;
    _girou = true;
    unawaited(
      deitada
          ? OrientationHelper.lockLandscapeOrientation()
          : SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]),
    );
  }

  FluidezDaTela? _fluidez;

  @override
  void comecarMedida() {
    _fluidez?.desligar();
    _fluidez = FluidezDaTela()..ligar();
  }

  @override
  Future<void> rolarInicio({required bool paraBaixo}) {
    final tela = _tela;
    final embaixo = Offset(tela.width / 2, tela.height * 0.7);
    final emCima = Offset(tela.width / 2, tela.height * 0.3);
    return _dedo.arrastar(
      paraBaixo ? embaixo : emCima,
      paraBaixo ? emCima : embaixo,
      const Duration(milliseconds: 250),
    );
  }

  @override
  int get quadrosMedidos => _fluidez?.quadros ?? 0;

  @override
  String get medida => _fluidez?.descrever() ?? '';
}
