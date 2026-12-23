import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/forma.dart';
import '../../design/movimento.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../../heisuca/tv/heisuca_tv_area_segura.dart';
import '../../heisuca/tv/heisuca_tv_canvas.dart';
import '../../heisuca/tv/heisuca_tv_pecas.dart';
import '../inicio/modelo.dart' show ItemDaFileira;
import '../navegacao_tv/trilho_da_tv.dart';
import '../tema_da_v2.dart';
import 'cartao_da_ficha_tv.dart';
import 'detalhes_do_titulo_tv.dart';
import 'fileira_da_ficha_tv.dart';
import 'modelo.dart';

/// A ficha do título na TV, com o desenho do app da Samsung, no canvas de 1920.
///
/// Filme: a cabeça ocupa a primeira tela e o elenco já aponta embaixo. Série: a cabeça encolhe para o alto e os
/// episódios ficam à vista; ela acompanha o episódio em foco. O segundo plano traz elenco e parecidos juntos.
///
/// ← e → andam dentro da linha; ↑ e ↓ trocam de linha e voltam à peça em que a pessoa estava.
class TelaTituloTv extends StatefulWidget {
  const TelaTituloTv({
    super.key,
    required this.pagina,
    this.temporadas,
    this.carregandoEpisodios = false,
    this.aberta = 0,
    this.aoMudarTemporada,
    this.elenco = const [],
    this.parecidos = const [],
    this.falhou = false,
    this.aoTentar,
    this.aoFocarAssistir,
  });

  final PaginaDoTitulo pagina;

  /// Nulo em filme e enquanto a série carrega.
  final List<TemporadaDoTitulo>? temporadas;

  /// Série que ainda não sabe as temporadas: a cabeça já nasce no lugar em que vai ficar.
  final bool carregandoEpisodios;
  final int aberta;
  final ValueChanged<int>? aoMudarTemporada;
  final List<PessoaDoTitulo> elenco;
  final List<ItemDaFileira> parecidos;
  final bool falhou;
  final VoidCallback? aoTentar;

  /// Adianta a abertura do vídeo enquanto o foco está no botão.
  final VoidCallback? aoFocarAssistir;

  @override
  State<TelaTituloTv> createState() => _TelaTituloTvState();
}

/// Distância do alto da tela até o título do segundo plano.
const double _respiroDoAlto = 72;

/// Do título do Elenco ao de "Mais como este": os dois dividem a mesma tela.
const double _passoDasSecoes = 398;
const double _vaoDasSecoes = Forma.espaco6 * 2;

typedef _Linha = GlobalKey<LinhaDeFocoTvState>;

class _TelaTituloTvState extends State<TelaTituloTv> {
  final _rolagem = ScrollController();
  final _segundoPlano = GlobalKey();
  final _Linha _botoes = GlobalKey();
  final _Linha _temporadas = GlobalKey();
  final _Linha _falha = GlobalKey();
  final _Linha _elenco = GlobalKey();
  final _Linha _parecidos = GlobalKey();

  /// Uma linha por temporada: ao trocar, a fileira abre no episódio dela, não na posição da anterior.
  final _episodios = <String, _Linha>{};

  /// Chave do episódio em foco. Nula nos botões e nas temporadas: a cabeça volta a falar da obra.
  final _episodioEmFoco = ValueNotifier<String?>(null);

  /// Com o foco acima, o segundo plano só mostra os títulos; as fotos surgem quando ele chega lá.
  final _noSegundo = ValueNotifier<bool>(false);
  late int _aberta = widget.aberta;

  TemporadaDoTitulo? get _temporada {
    final temporadas = widget.temporadas ?? const <TemporadaDoTitulo>[];
    return temporadas.isEmpty ? null : temporadas[_aberta.clamp(0, temporadas.length - 1)];
  }

  @override
  void didUpdateWidget(TelaTituloTv oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.aberta != oldWidget.aberta) _aberta = widget.aberta;
  }

  @override
  void dispose() {
    _rolagem.dispose();
    _episodioEmFoco.dispose();
    _noSegundo.dispose();
    super.dispose();
  }

  void _abrirTemporada(int i) {
    if (i == _aberta) return;
    setState(() => _aberta = i);
    widget.aoMudarTemporada?.call(i);
  }

  _Linha _linhaDosEpisodios(TemporadaDoTitulo temporada) => _episodios.putIfAbsent(temporada.chave, GlobalKey.new);

  /// As linhas da página, de cima para baixo.
  List<_Linha> get _linhas {
    final temporada = _temporada;
    return [_botoes, _temporadas, if (temporada != null) _linhaDosEpisodios(temporada), _falha, _elenco, _parecidos];
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent evento) {
    final passo = switch (evento.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    if (passo == 0) return KeyEventResult.ignored;
    if (evento is KeyUpEvent) return KeyEventResult.handled;
    final linhas = _linhas;
    final atual = linhas.indexWhere((linha) => linha.currentState?.temFoco ?? false);
    // Linha ausente ou sem peças (episódios ainda carregando) é pulada.
    for (var i = atual < 0 ? 0 : atual + passo; i >= 0 && i < linhas.length; i += passo) {
      if (linhas[i].currentState?.entrar() ?? false) break;
    }
    return KeyEventResult.handled;
  }

  /// Rola o mínimo para a linha inteira ficar à vista. O segundo plano nunca para no meio: elenco e parecidos
  /// dividem a mesma tela.
  void _mostrar(_Linha linha) {
    final caixa = linha.currentContext?.findRenderObject();
    if (caixa == null || !_rolagem.hasClients) return;
    final janela = RenderAbstractViewport.maybeOf(caixa);
    if (janela == null) return;
    final plano = _segundoPlano.currentContext?.findRenderObject();
    final noSegundo = linha == _falha || linha == _elenco || linha == _parecidos;
    final inicio = noSegundo && plano != null ? janela.getOffsetToReveal(plano, 0).offset - _respiroDoAlto : 0.0;
    final peloTopo = janela.getOffsetToReveal(caixa, 0).offset - _respiroDoAlto;
    final peloPe = janela.getOffsetToReveal(caixa, 1).offset + Forma.espaco6 * 2;
    final alvo = max(inicio, min(peloTopo, peloPe)).clamp(0.0, _rolagem.position.maxScrollExtent);
    final duracao = Movimento.tempo(context, Movimento.tela);
    if (duracao == Duration.zero) {
      _rolagem.jumpTo(alvo);
    } else {
      _rolagem.animateTo(alvo, duration: duracao, curve: Movimento.entra);
    }
  }

  void _focouNaObra(_Linha linha) {
    _episodioEmFoco.value = null;
    _mostrar(linha);
  }

  EpisodioDoTitulo? _episodio(String? chave) =>
      chave == null ? null : _temporada?.episodios?.where((e) => e.chave == chave).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final tema = TrilhoDaTv.escuroDaTv(TemaHeisuca.de(context));
    final pagina = widget.pagina;
    return Theme(
      data: temaDaV2(Theme.of(context), tema),
      child: Scaffold(
        backgroundColor: tema.fundo,
        body: HeisucaTvCanvas(
          child: Builder(
            builder: (context) {
              final tela = MediaQuery.sizeOf(context);
              final margem = HeisucaTvAreaSegura.margem(tela);
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (pagina.arte != null) pagina.arte!(context, tela),
                  _Degrades(tema: tema),
                  // Ao descer para o segundo plano, a arte recua e as fotos ficam sobre o fundo.
                  AnimatedBuilder(
                    animation: _rolagem,
                    builder: (context, _) {
                      final offset = _rolagem.hasClients ? _rolagem.offset : 0.0;
                      final alfa = (offset / (tela.height * .5)).clamp(0.0, .9);
                      return IgnorePointer(
                        child: ColoredBox(color: tema.fundo.withValues(alpha: alfa)),
                      );
                    },
                  ),
                  Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onKeyEvent: _tecla,
                    child: SingleChildScrollView(
                      controller: _rolagem,
                      padding: EdgeInsets.only(bottom: margem.bottom),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [..._primeiroPlano(margem), ..._segundo(tema, tela, margem)],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _primeiroPlano(EdgeInsets margem) {
    final temporadas = widget.temporadas ?? const <TemporadaDoTitulo>[];
    final temporada = _temporada;
    final serie = temporada != null || widget.carregandoEpisodios;
    final botoes = _Botoes(
      linha: _botoes,
      pagina: widget.pagina,
      aoFocar: () => _focouNaObra(_botoes),
      aoFocarAssistir: widget.aoFocarAssistir,
    );
    if (!serie) return [_Cabeca(pagina: widget.pagina, margem: margem, botoes: botoes)];
    return [
      ValueListenableBuilder(
        valueListenable: _episodioEmFoco,
        builder: (context, chave, _) => _Cabeca(
          pagina: widget.pagina,
          margem: margem,
          botoes: botoes,
          compacta: true,
          temporada: temporada?.nome,
          episodio: _episodio(chave),
        ),
      ),
      const SizedBox(height: 46),
      if (temporadas.length > 1) ...[
        _Temporadas(
          linha: _temporadas,
          temporadas: temporadas,
          aberta: _aberta.clamp(0, temporadas.length - 1),
          margem: margem,
          aoAbrir: _abrirTemporada,
          aoFocar: () => _focouNaObra(_temporadas),
        ),
        const SizedBox(height: Forma.espaco4),
      ],
      _Episodios(
        linha: temporada == null ? null : _linhaDosEpisodios(temporada),
        temporada: temporada,
        margem: margem,
        aoFocar: (episodio) {
          _episodioEmFoco.value = episodio.chave;
          _mostrar(_linhaDosEpisodios(temporada!));
        },
      ),
    ];
  }

  List<Widget> _segundo(TemaHeisuca tema, Size tela, EdgeInsets margem) {
    final elenco = widget.elenco.take(15).toList();
    final parecidos = widget.parecidos.take(12).toList();
    final temFileiras = elenco.isNotEmpty || parecidos.isNotEmpty;
    if (!temFileiras && !widget.falhou) return const [];
    return [
      const SizedBox(height: _respiroDoAlto),
      ConstrainedBox(
        key: _segundoPlano,
        // Cheio, para o título da primeira seção poder parar no alto da tela.
        constraints: BoxConstraints(minHeight: temFileiras ? tela.height - _respiroDoAlto : 0),
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (dentro) => _noSegundo.value = dentro,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _vaoDasSecoes,
            children: [
              if (widget.falhou)
                _Falha(linha: _falha, margem: margem, aoTentar: widget.aoTentar, aoFocar: () => _mostrar(_falha)),
              if (elenco.isNotEmpty)
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: parecidos.isEmpty ? 0 : _passoDasSecoes - _vaoDasSecoes),
                  child: FileiraDaFichaTv(
                    linha: _elenco,
                    aVista: _noSegundo,
                    titulo: 'Elenco',
                    quantos: elenco.length,
                    largura: 232,
                    vao: 16,
                    altura: CartaoDaFichaTv.altura(context, tema, 160, linhas: 2),
                    margem: margem,
                    aoFocar: (_) => _mostrar(_elenco),
                    cartao: (context, i, no) => CartaoDaFichaTv(
                      largura: 232,
                      arteEm: const Size.square(160),
                      redondo: true,
                      nome: elenco[i].nome,
                      estado: elenco[i].papel?.replaceAll('(voice)', '(voz)'),
                      arte: elenco[i].foto,
                      no: no,
                      aoTocar: elenco[i].aoTocar,
                    ),
                  ),
                ),
              if (parecidos.isNotEmpty)
                FileiraDaFichaTv(
                  linha: _parecidos,
                  aVista: _noSegundo,
                  titulo: 'Mais como este',
                  quantos: parecidos.length,
                  largura: 240,
                  vao: 32,
                  altura: CartaoDaFichaTv.altura(context, tema, 360),
                  margem: margem,
                  aoFocar: (_) => _mostrar(_parecidos),
                  cartao: (context, i, no) => CartaoDaFichaTv(
                    key: ValueKey('heisuca-tv-title-parecido-${parecidos[i].chave}'),
                    largura: 240,
                    arteEm: const Size(240, 360),
                    nome: parecidos[i].titulo,
                    nomeSoNoFoco: true,
                    arte: parecidos[i].arte,
                    progresso: parecidos[i].progresso,
                    visto: parecidos[i].visto,
                    no: no,
                    aoTocar: parecidos[i].aoTocar,
                    aoSegurar: parecidos[i].aoSegurar,
                  ),
                ),
            ],
          ),
        ),
      ),
    ];
  }
}

/// Escurece o lado do texto e o pé da tela, onde a arte encontra os episódios e o elenco.
class _Degrades extends StatelessWidget {
  const _Degrades({required this.tema});

  final TemaHeisuca tema;

  @override
  Widget build(BuildContext context) {
    final fundo = tema.fundo;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [fundo.withValues(alpha: 0.92), fundo.withValues(alpha: 0.55), fundo.withValues(alpha: 0)],
                stops: const [0, 0.42, 0.75],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [fundo.withValues(alpha: 0), fundo.withValues(alpha: 0.7), fundo],
                stops: const [0.35, 0.7, 1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle _corpo(TemaHeisuca tema) => Tipo.texto(tema).copyWith(fontSize: 24, height: 34 / 24, color: tema.texto2);

/// Logo, dados, sinopse, linha curta e botões. No filme, presos ao pé da primeira tela; [compacta], no alto dela.
class _Cabeca extends StatelessWidget {
  const _Cabeca({
    required this.pagina,
    required this.margem,
    required this.botoes,
    this.compacta = false,
    this.temporada,
    this.episodio,
  });

  final PaginaDoTitulo pagina;
  final EdgeInsets margem;
  final Widget botoes;
  final bool compacta;
  final String? temporada;

  /// Com um episódio em foco, o texto fala dele em vez da obra.
  final EpisodioDoTitulo? episodio;

  /// Altura da cabeça do filme: sobra o bastante embaixo para o título da próxima seção.
  static const double _alturaDoFilme = 912;
  static const double _larguraDoTexto = 720;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final corpo = _corpo(tema);
    final nomeDoEpisodio = corpo.copyWith(
      fontSize: 28,
      height: 36 / 28,
      fontWeight: FontWeight.w600,
      color: tema.texto,
    );
    final foco = episodio;
    final sinopse = (foco == null ? pagina.sinopse : foco.sinopse) ?? '';
    final texto = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (foco != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Forma.espaco2),
            child: Text(
              [?temporada, foco.rotulo].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: nomeDoEpisodio,
            ),
          ),
        if (sinopse.isNotEmpty) _Sinopse(texto: sinopse, estilo: corpo),
      ],
    );
    // O que falta ver é do que o botão toca: com outro episódio em foco, a linha some e o lugar dela fica.
    final curta = foco == null || foco.atual ? _LinhaCurta(pagina: pagina) : null;
    final alturaDaLinha = medirLinhaTv(context, corpo);
    return ConstrainedBox(
      // Com letra ampliada, a cabeça cresce dentro da rolagem em vez de estourar.
      constraints: BoxConstraints(minHeight: compacta ? 0 : _alturaDoFilme),
      child: Padding(
        padding: compacta
            ? EdgeInsets.fromLTRB(margem.left, 56, margem.right, 0)
            : EdgeInsets.fromLTRB(margem.left, margem.top, margem.right, Forma.espaco6 + Forma.espaco2),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Logo(pagina: pagina, caixa: compacta ? const Size(460, 140) : const Size(720, 240)),
            const SizedBox(height: Forma.espaco6),
            _Dados(pagina: pagina),
            const SizedBox(height: Forma.espaco4),
            if (compacta) ...[
              // Lugar fixo: os botões e os episódios não pulam quando o foco troca de episódio.
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: medirLinhaTv(context, nomeDoEpisodio) + Forma.espaco2 + alturaDaLinha * 3,
                  minWidth: _larguraDoTexto,
                  maxWidth: _larguraDoTexto,
                ),
                child: texto,
              ),
              Container(
                constraints: BoxConstraints(minHeight: _LinhaCurta.alturaDaBarra + alturaDaLinha),
                alignment: Alignment.bottomLeft,
                child: curta,
              ),
            ] else ...[
              SizedBox(width: _larguraDoTexto, child: texto),
              const SizedBox(height: Forma.espaco4),
              ?curta,
            ],
            const SizedBox(height: Forma.espaco6 + Forma.espaco1),
            botoes,
          ],
        ),
      ),
    );
  }
}

/// O logo da obra; sem ele, o nome em letra grande no mesmo lugar.
class _Logo extends StatelessWidget {
  const _Logo({required this.pagina, required this.caixa});

  final PaginaDoTitulo pagina;
  final Size caixa;

  /// O nome escrito pode passar da caixa do logo: nome comprido não cabe em 460.
  static const double _larguraDoNome = 900;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final semLogo = OverflowBox(
      alignment: Alignment.bottomLeft,
      minWidth: 0,
      maxWidth: _larguraDoNome,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.bottomLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _larguraDoNome),
          child: Text(
            pagina.titulo,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Tipo.destaque(
              tema,
            ).copyWith(fontSize: 52, height: 1.12, letterSpacing: -1.3, color: tema.texto, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
    final logo = pagina.logo;
    return Semantics(
      header: true,
      label: pagina.titulo,
      excludeSemantics: true,
      child: SizedBox.fromSize(size: caixa, child: logo == null ? semLogo : logo(context, caixa, semLogo)),
    );
  }
}

/// "2011 · 1h 44min · 12 · Comédia · ★ 7,1".
class _Dados extends StatelessWidget {
  const _Dados({required this.pagina});

  final PaginaDoTitulo pagina;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final nota = pagina.nota;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1100),
      child: LinhaDeDadosTv(
        antes: [?pagina.anos, ...pagina.detalhes],
        idade: pagina.classificacao,
        depois: [?pagina.generos, if (nota != null) '★ $nota'],
        estilo: _corpo(tema).copyWith(height: 32 / 24, fontWeight: FontWeight.w500, color: tema.texto),
      ),
    );
  }
}

/// Quanto falta para acabar; ou, no que ainda não começou, a imagem e o som da versão que vai tocar.
class _LinhaCurta extends StatelessWidget {
  const _LinhaCurta({required this.pagina});

  final PaginaDoTitulo pagina;

  /// A barra de 4 e o vão até o texto.
  static const double alturaDaBarra = 4 + Forma.espaco2;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final progresso = pagina.progresso;
    final texto = pagina.restam ?? pagina.linhaCurta ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (progresso != null && progresso > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: Forma.espaco2),
            child: Semantics(
              label: 'Visto ${(progresso * 100).round()} %',
              child: SizedBox(width: 320, height: 4, child: BarraDeVistoTv(progresso)),
            ),
          ),
        if (texto.isNotEmpty)
          Text(
            texto,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _corpo(tema).copyWith(color: tema.texto),
          ),
      ],
    );
  }
}

/// A sinopse termina numa palavra inteira: o corte padrão do Text pode mostrar só a primeira
/// letra da palavra seguinte. A medição usa a largura, a escala e o estilo herdado da tela, como o Text.
/// O texto completo está em "Detalhes".
class _Sinopse extends StatelessWidget {
  const _Sinopse({required this.texto, required this.estilo});

  final String texto;
  final TextStyle estilo;

  static const int _linhas = 3;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, espaco) {
      final herdado = DefaultTextStyle.of(context);
      final medido = herdado.style.merge(estilo);
      final pintor = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        textHeightBehavior: herdado.textHeightBehavior,
        maxLines: _linhas,
      );
      bool cabe(String trecho) {
        pintor
          ..text = TextSpan(text: trecho, style: medido)
          ..layout(maxWidth: espaco.maxWidth);
        return !pintor.didExceedMaxLines;
      }

      var visivel = texto;
      if (!cabe(texto)) {
        // Sem a pontuação do fim: ponto seguido de reticências parece erro.
        final cortes = [
          for (final palavra in RegExp(r'\S+').allMatches(texto))
            '${texto.substring(0, palavra.end).replaceFirst(RegExp(r'[.,;:…]+$'), '')}…',
        ];
        var menor = 0;
        var maior = cortes.length;
        while (menor < maior) {
          final meio = (menor + maior + 1) ~/ 2;
          if (cabe(cortes[meio - 1])) {
            menor = meio;
          } else {
            maior = meio - 1;
          }
        }
        visivel = menor == 0 ? '…' : cortes[menor - 1];
      }
      pintor.dispose();
      return Semantics(
        label: texto,
        excludeSemantics: true,
        child: Text(visivel, maxLines: _linhas, overflow: TextOverflow.clip, style: estilo),
      );
    },
  );
}

/// Assistir com o nome escrito; os outros são redondos e dizem o nome quando recebem o foco.
class _Botoes extends StatelessWidget {
  const _Botoes({required this.linha, required this.pagina, required this.aoFocar, this.aoFocarAssistir});

  final _Linha linha;
  final PaginaDoTitulo pagina;
  final VoidCallback aoFocar;
  final VoidCallback? aoFocarAssistir;

  @override
  Widget build(BuildContext context) {
    final redondos = <(String, String, IconData, bool, VoidCallback)>[
      if (pagina.aoDoInicio != null) ('inicio', 'Do início', Symbols.replay_rounded, false, pagina.aoDoInicio!),
      if (pagina.aoAlternarLista != null)
        (
          'lista',
          pagina.listaDaConta ? 'Minha lista' : (pagina.naLista ? 'Favorito' : 'Favoritar'),
          pagina.listaDaConta ? Symbols.bookmark_rounded : Symbols.favorite_rounded,
          pagina.naLista,
          pagina.aoAlternarLista!,
        ),
      if (pagina.aoAlternarVisto != null)
        ('visto', 'Já vi', Symbols.check_circle_rounded, pagina.visto, pagina.aoAlternarVisto!),
      if (DetalhesDoTituloTv.temConteudo(pagina))
        ('detalhes', 'Detalhes', Symbols.info_rounded, false, () => DetalhesDoTituloTv.abrir(context, pagina)),
    ];
    return LinhaDeFocoTv(
      key: linha,
      chaves: ['play', for (final (chave, _, _, _, _) in redondos) chave],
      aoFocar: (i) {
        aoFocar();
        if (i == 0) aoFocarAssistir?.call();
      },
      construir: (context, no) => Wrap(
        spacing: 14,
        // Cabe o nome do botão em foco entre uma linha e outra.
        runSpacing: 44,
        children: [
          BotaoTv(
            key: const Key('heisuca-tv-title-play'),
            focusNode: no('play'),
            rotulo: pagina.rotuloDeAssistir,
            icone: Symbols.play_arrow_rounded,
            principal: true,
            autofocus: true,
            aoTocar: pagina.aoAssistir,
          ),
          for (final (chave, rotulo, icone, selecionado, aoTocar) in redondos)
            BotaoRedondoTv(
              key: Key('heisuca-tv-title-$chave'),
              focusNode: no(chave),
              rotulo: rotulo,
              icone: icone,
              selecionado: selecionado,
              aoTocar: aoTocar,
            ),
        ],
      ),
    );
  }
}

/// A escolha de temporada. O trilho anda para a temporada aberta e para a que está em foco.
class _Temporadas extends StatefulWidget {
  const _Temporadas({
    required this.linha,
    required this.temporadas,
    required this.aberta,
    required this.margem,
    required this.aoAbrir,
    required this.aoFocar,
  });

  final _Linha linha;
  final List<TemporadaDoTitulo> temporadas;
  final int aberta;
  final EdgeInsets margem;
  final ValueChanged<int> aoAbrir;
  final VoidCallback aoFocar;

  @override
  State<_Temporadas> createState() => _TemporadasState();
}

class _TemporadasState extends State<_Temporadas> {
  final _trilho = ScrollController();
  final _pecas = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _centrar(widget.aberta, Duration.zero);
    });
  }

  @override
  void dispose() {
    _trilho.dispose();
    super.dispose();
  }

  void _centrar(int i, Duration duracao) {
    final caixa = _pecas[widget.temporadas[i].chave]?.currentContext?.findRenderObject();
    if (caixa == null || !_trilho.hasClients) return;
    _trilho.position.ensureVisible(caixa, alignment: .5, duration: duracao, curve: Movimento.entra);
  }

  @override
  Widget build(BuildContext context) => LinhaDeFocoTv(
    key: widget.linha,
    chaves: [for (final temporada in widget.temporadas) temporada.chave],
    inicial: widget.temporadas[widget.aberta].chave,
    aoFocar: (i) {
      widget.aoFocar();
      _centrar(i, Movimento.tempo(context, Movimento.tela));
    },
    construir: (context, no) => SingleChildScrollView(
      controller: _trilho,
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: EdgeInsets.only(left: widget.margem.left, right: widget.margem.right),
      child: Row(
        spacing: Forma.espaco4,
        children: [
          for (final (i, temporada) in widget.temporadas.indexed)
            KeyedSubtree(
              key: _pecas.putIfAbsent(temporada.chave, GlobalKey.new),
              child: BotaoTv(
                focusNode: no(temporada.chave),
                rotulo: temporada.nome,
                compacto: true,
                selecionado: i == widget.aberta,
                aoTocar: () => widget.aoAbrir(i),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Os episódios da temporada aberta. [temporada] nula: a série ainda carrega.
class _Episodios extends StatelessWidget {
  const _Episodios({required this.linha, required this.temporada, required this.margem, required this.aoFocar});

  final _Linha? linha;
  final TemporadaDoTitulo? temporada;
  final EdgeInsets margem;
  final ValueChanged<EpisodioDoTitulo> aoFocar;

  static const Size _arte = Size(368, 207);

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final altura = CartaoDaFichaTv.altura(context, tema, _arte.height, linhas: 2);
    final episodios = temporada?.episodios;
    if (episodios == null) {
      return SizedBox(
        height: altura,
        child: Center(
          child: Semantics(
            label: 'Carregando os episódios',
            child: CircularProgressIndicator(color: tema.acento),
          ),
        ),
      );
    }
    if (episodios.isEmpty) {
      return Container(
        constraints: BoxConstraints(minHeight: altura),
        padding: EdgeInsets.symmetric(horizontal: margem.left),
        child: Text('Nenhum episódio nesta temporada.', style: _corpo(tema)),
      );
    }
    return FileiraDaFichaTv(
      key: ValueKey('episodios-${temporada!.chave}'),
      linha: linha,
      quantos: episodios.length,
      largura: _arte.width,
      vao: 32,
      altura: altura,
      margem: margem,
      inicial: max(0, episodios.indexWhere((e) => e.atual)),
      aoFocar: (i) => aoFocar(episodios[i]),
      cartao: (context, i, no) {
        final episodio = episodios[i];
        return CartaoDaFichaTv(
          key: Key('heisuca-tv-title-episodio-${episodio.chave}'),
          largura: _arte.width,
          arteEm: _arte,
          nome: episodio.rotulo,
          estado: episodio.duracao,
          arte: episodio.arte,
          progresso: episodio.progresso,
          visto: episodio.visto,
          no: no,
          aoTocar: episodio.aoTocar,
          aoSegurar: episodio.aoSegurar,
        );
      },
    );
  }
}

class _Falha extends StatelessWidget {
  const _Falha({required this.linha, required this.margem, required this.aoFocar, this.aoTentar});

  final _Linha linha;
  final EdgeInsets margem;
  final VoidCallback aoFocar;
  final VoidCallback? aoTentar;

  @override
  Widget build(BuildContext context) => LinhaDeFocoTv(
    key: linha,
    chaves: const ['tentar'],
    aoFocar: (_) => aoFocar(),
    construir: (context, no) => Padding(
      padding: EdgeInsets.symmetric(horizontal: margem.left),
      child: Wrap(
        spacing: Forma.espaco6,
        runSpacing: Forma.espaco4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('Não deu para carregar tudo deste título.', style: _corpo(TemaHeisuca.de(context))),
          BotaoTv(focusNode: no('tentar'), rotulo: 'Tentar de novo', icone: Symbols.refresh_rounded, aoTocar: aoTentar),
        ],
      ),
    ),
  );
}
