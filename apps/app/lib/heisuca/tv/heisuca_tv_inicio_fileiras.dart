import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../cgflix/home/cgflix_actions.dart';
import '../../design/forma.dart';
import '../../design/movimento.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../../features/inicio/ligacao.dart' show juntar, progressoDe, restam;
import '../../features/navegacao_tv/trilho_da_tv.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../utils/media_image_helper.dart';
import '../../widgets/optimized_media_image.dart';
import '../theme/heisuca_base.dart';
import 'heisuca_tv_area_segura.dart';
import 'heisuca_tv_pecas.dart' show medirLinhaTv;
import 'heisuca_tv_segurar.dart';

/// Nome da obra para ler de longe: no episódio, a série.
String nomeDaObraTv(MediaItem item) =>
    item.kind == MediaKind.episode ? item.grandparentTitle ?? item.displayTitle : item.displayTitle;

/// As fileiras montadas no Início, de cima para baixo, para o controle andar por fileira e não pela
/// posição do cartão na tela.
class FileirasDoInicio {
  final _vivas = <HeisucaTvMediaRowState>{};

  void entrar(HeisucaTvMediaRowState fileira) {
    _vivas.add(fileira);
    // Fileira que chega depois empurra as de baixo: a que está com o foco volta para o lugar.
    WidgetsBinding.instance.addPostFrameCallback((_) => comFoco?.alinhar(animado: false));
  }

  void sair(HeisucaTvMediaRowState fileira) => _vivas.remove(fileira);

  HeisucaTvMediaRowState? get comFoco => _vivas.where((fileira) => fileira.temFoco).firstOrNull;

  List<HeisucaTvMediaRowState> get emOrdem =>
      _vivas.where((fileira) => fileira.mounted && fileira.widget.items.isNotEmpty).toList()
        ..sort((a, b) => a.topo.compareTo(b.topo));

  /// A fileira a [passo] posições de [de]; nula quando acaba.
  HeisucaTvMediaRowState? vizinha(HeisucaTvMediaRowState de, int passo) {
    final lista = emOrdem;
    final indice = lista.indexOf(de) + passo;
    return indice < 0 || indice >= lista.length ? null : lista[indice];
  }
}

/// Fileira do Início na TV, com as medidas do app da Samsung: cartões deitados de 384 × 216, nome só no
/// cartão em foco e barra de progresso em quem já começou.
class HeisucaTvMediaRow extends StatefulWidget {
  const HeisucaTvMediaRow({
    super.key,
    required this.title,
    required this.items,
    required this.onItemTap,
    this.onItemHold,
    this.aoFocarItem,
    this.registro,
  });

  final String title;
  final List<MediaItem> items;
  final ValueChanged<MediaItem> onItemTap;

  /// Segurar OK no cartão. Nulo = só o toque curto.
  final ValueChanged<MediaItem>? onItemHold;
  final ValueChanged<MediaItem>? aoFocarItem;
  final FileirasDoInicio? registro;

  static const double larguraDoCartao = 384;
  static const double alturaDaArte = 216;
  static const double vao = 40;

  static const double _antes = 18;
  static const double _entreTituloEArte = 20;
  static const double _entreArteELegenda = 16;
  static const double _depois = 8;

  static TextStyle estiloDoTitulo(TemaHeisuca tema) =>
      Tipo.subtitulo(tema).copyWith(fontSize: 26, fontWeight: FontWeight.w600, height: 36 / 26);

  static TextStyle estiloDaLegenda(TemaHeisuca tema) =>
      Tipo.pequeno(tema).copyWith(fontSize: 24, height: 32 / 24, color: tema.texto);

  static double _alturaDoTitulo(BuildContext context, TemaHeisuca tema) =>
      max(36, medirLinhaTv(context, estiloDoTitulo(tema)));

  static double _alturaDaLegenda(BuildContext context, TemaHeisuca tema) =>
      max(64, 2 * medirLinhaTv(context, estiloDaLegenda(tema)));

  /// 378 px com a letra normal; cresce com a letra grande do aparelho.
  static double altura(BuildContext context, TemaHeisuca tema) =>
      _antes +
      _alturaDoTitulo(context, tema) +
      _entreTituloEArte +
      alturaDaArte +
      _entreArteELegenda +
      _alturaDaLegenda(context, tema) +
      _depois;

  @override
  State<HeisucaTvMediaRow> createState() => HeisucaTvMediaRowState();
}

class HeisucaTvMediaRowState extends State<HeisucaTvMediaRow> {
  static const double _passo = HeisucaTvMediaRow.larguraDoCartao + HeisucaTvMediaRow.vao;

  final _trilho = ScrollController();
  final _nos = <int, FocusNode>{};

  /// A coluna em que a pessoa parou: voltar à fileira volta a ela.
  int _indice = 0;

  bool get temFoco => _nos.values.any((no) => no.hasFocus);

  MediaItem? get itemEmFoco => _indice < widget.items.length ? widget.items[_indice] : null;

  double get topo {
    final caixa = context.findRenderObject();
    return caixa is RenderBox && caixa.attached ? caixa.localToGlobal(Offset.zero).dy : 0;
  }

  /// O foco está nesta fileira: só o título ouve.
  final _ativa = ValueNotifier(false);

  FocusNode _no(int indice) => _nos.putIfAbsent(
    indice,
    () => FocusNode(debugLabel: 'inicio:${widget.title}:$indice')..addListener(() => _ativa.value = temFoco),
  );

  @override
  void initState() {
    super.initState();
    widget.registro?.entrar(this);
  }

  @override
  void didUpdateWidget(HeisucaTvMediaRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.registro, widget.registro)) {
      oldWidget.registro?.sair(this);
      widget.registro?.entrar(this);
    }
    if (identical(oldWidget.items, widget.items)) return;
    final tinhaFoco = temFoco;
    // A lista nova pode ter mudado de ordem: o foco segue o título, não a posição.
    final chave = _indice < oldWidget.items.length ? oldWidget.items[_indice].globalKey : null;
    final mesmo = widget.items.indexWhere((item) => item.globalKey == chave);
    final int novo = mesmo >= 0 ? mesmo : min(_indice, max(0, widget.items.length - 1));
    if (novo == _indice) return;
    _indice = novo;
    if (!tinhaFoco) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focar();
    });
  }

  @override
  void dispose() {
    widget.registro?.sair(this);
    _trilho.dispose();
    for (final no in _nos.values) {
      no.dispose();
    }
    _ativa.dispose();
    super.dispose();
  }

  /// Dá o foco ao cartão [indice], ou ao último em que a pessoa parou.
  void focar([int? indice]) {
    if (widget.items.isEmpty) return;
    final alvo = (indice ?? _indice).clamp(0, widget.items.length - 1);
    _indice = alvo;
    final no = _nos[alvo];
    if (no?.context?.mounted ?? false) {
      no!.requestFocus();
      return;
    }
    // Cartão ainda não montado (fora da tela): traz a posição e pede o foco no quadro seguinte.
    if (_trilho.hasClients) _trilho.jumpTo(_deslocamento(alvo));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nos[alvo]?.requestFocus();
    });
  }

  /// Anda [passo] cartões. Falso quando a fileira acaba.
  bool mover(int passo) {
    final alvo = _indice + passo;
    if (alvo < 0 || alvo >= widget.items.length) return false;
    focar(alvo);
    return true;
  }

  /// As três primeiras colunas não rolam; daí em diante o cartão em foco fica na terceira posição.
  double _deslocamento(int indice) => min(max(0, indice - 2) * _passo, _trilho.position.maxScrollExtent);

  void _focou(int indice) {
    _indice = indice;
    if (_trilho.hasClients) {
      unawaited(_trilho.animateTo(_deslocamento(indice), duration: _duracao, curve: Movimento.entra));
    }
    alinhar();
    widget.aoFocarItem?.call(widget.items[indice]);
  }

  /// `animateTo` não aceita duração zero: sem movimento, um quadro.
  Duration get _duracao {
    final tempo = Movimento.tempo(context, Movimento.tela);
    return tempo == Duration.zero ? const Duration(milliseconds: 1) : tempo;
  }

  /// Põe esta fileira no topo da janela das fileiras.
  void alinhar({bool animado = true}) {
    final caixa = context.findRenderObject();
    if (caixa == null || !caixa.attached) return;
    final rolagem = Scrollable.maybeOf(context, axis: Axis.vertical);
    if (rolagem == null) return;
    unawaited(
      rolagem.position.ensureVisible(
        caixa,
        alignment: 0,
        duration: animado ? Movimento.tempo(context, Movimento.tela) : Duration.zero,
        curve: Movimento.entra,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = TrilhoDaTv.escuroDaTv(TemaHeisuca.de(context));
    final margem = HeisucaTvAreaSegura.margem(MediaQuery.sizeOf(context)).left;
    final legenda = HeisucaTvMediaRow._alturaDaLegenda(context, tema);
    return SizedBox(
      height: HeisucaTvMediaRow.altura(context, tema),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: HeisucaTvMediaRow._antes),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: margem),
            child: SizedBox(
              height: HeisucaTvMediaRow._alturaDoTitulo(context, tema),
              child: Semantics(
                header: true,
                // Só o título ouve o foco da fileira: os cartões não se redesenham por causa dele.
                child: ValueListenableBuilder<bool>(
                  valueListenable: _ativa,
                  builder: (context, ativa, _) => Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: HeisucaTvMediaRow.estiloDoTitulo(tema).copyWith(color: ativa ? tema.texto : tema.texto2),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: HeisucaTvMediaRow._entreTituloEArte),
          SizedBox(
            height: HeisucaTvMediaRow.alturaDaArte + HeisucaTvMediaRow._entreArteELegenda + legenda,
            child: ListView.separated(
              controller: _trilho,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: EdgeInsets.symmetric(horizontal: margem),
              itemCount: widget.items.length,
              separatorBuilder: (_, _) => const SizedBox(width: HeisucaTvMediaRow.vao),
              itemBuilder: (context, indice) {
                final item = widget.items[indice];
                final segurar = widget.onItemHold;
                return _CartaoDoInicio(
                  item: item,
                  tema: tema,
                  focusNode: _no(indice),
                  aoTocar: () => widget.onItemTap(item),
                  aoSegurar: segurar == null ? null : () => segurar(item),
                  aoFocar: () => _focou(indice),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CartaoDoInicio extends StatefulWidget {
  const _CartaoDoInicio({
    required this.item,
    required this.tema,
    required this.focusNode,
    required this.aoTocar,
    required this.aoSegurar,
    required this.aoFocar,
  });

  final MediaItem item;
  final TemaHeisuca tema;
  final FocusNode focusNode;
  final VoidCallback aoTocar;
  final VoidCallback? aoSegurar;
  final VoidCallback aoFocar;

  @override
  State<_CartaoDoInicio> createState() => _CartaoDoInicioState();
}

class _CartaoDoInicioState extends State<_CartaoDoInicio> {
  bool _foco = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final tema = widget.tema;
    final nome = nomeDaObraTv(item);
    final contexto = juntar([cgflixEpisodeLabel(item), restam(item.durationMs, item.viewOffsetMs)]) ?? '';
    final legenda = HeisucaTvMediaRow.estiloDaLegenda(tema);
    return SizedBox(
      width: HeisucaTvMediaRow.larguraDoCartao,
      child: Semantics(
        button: true,
        container: true,
        label: juntar([nome, contexto]),
        onTap: widget.aoTocar,
        onLongPress: widget.aoSegurar,
        child: SegurarOkTv(
          aoTocar: widget.aoTocar,
          aoSegurar: widget.aoSegurar,
          child: FocusableActionDetector(
            focusNode: widget.focusNode,
            // O foco de verdade, e não o realce: na TV ele é sempre visível.
            onFocusChange: (foco) {
              setState(() => _foco = foco);
              if (foco) widget.aoFocar();
            },
            actions: {
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  widget.aoTocar();
                  return null;
                },
              ),
            },
            child: ExcludeSemantics(
              child: GestureDetector(
                onTap: widget.aoTocar,
                onLongPress: widget.aoSegurar,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedScale(
                      scale: _foco ? HeisucaBase.focoEscalaTv : 1,
                      duration: Movimento.tempo(context, Movimento.toque),
                      curve: Movimento.entra,
                      child: _arte(context, nome),
                    ),
                    const SizedBox(height: HeisucaTvMediaRow._entreArteELegenda),
                    if (_foco) ...[
                      Text(nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: legenda),
                      if (contexto.isNotEmpty)
                        Text(
                          contexto,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: legenda.copyWith(color: tema.texto2),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _arte(BuildContext context, String nome) {
    final item = widget.item;
    final tema = widget.tema;
    final caminho = cgflixWidePath(item);
    final progresso = progressoDe(item.durationMs, item.viewOffsetMs);
    return Container(
      width: HeisucaTvMediaRow.larguraDoCartao,
      height: HeisucaTvMediaRow.alturaDaArte,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(color: tema.superficie, shape: Forma.superelipse(12)),
      // O anel vai por cima da arte, senão a imagem o cobre.
      foregroundDecoration: _foco
          ? ShapeDecoration(
              shape: Forma.superelipse(
                12,
                lado: BorderSide(color: tema.foco, width: Forma.anelDeFoco),
              ),
            )
          : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (caminho == null || caminho.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(Forma.espaco4),
                child: Text(
                  nome,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: HeisucaTvMediaRow.estiloDaLegenda(tema).copyWith(color: tema.texto2),
                ),
              ),
            )
          else
            OptimizedMediaImage(
              client: cgflixClientFor(context, item),
              imagePath: caminho,
              width: HeisucaTvMediaRow.larguraDoCartao,
              height: HeisucaTvMediaRow.alturaDaArte,
              imageType: ImageType.thumb,
              fit: BoxFit.cover,
            ),
          if (progresso != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 12,
              height: 4,
              child: DecoratedBox(
                decoration: ShapeDecoration(color: tema.texto.withValues(alpha: .14), shape: const StadiumBorder()),
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: progresso,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(color: tema.acento, shape: const StadiumBorder()),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
