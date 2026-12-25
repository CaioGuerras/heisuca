import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/componentes/botao.dart';
import '../../design/componentes/cartao.dart';
import '../../design/cor_poster/cor_poster_cache.dart';
import '../../design/forma.dart';
import '../../design/tema.dart';
import '../fundo_tingido.dart';
import '../veu_do_topo.dart';
import 'destaque.dart';
import 'fileira.dart';
import 'modelo.dart';

/// A tela Início da V2: destaque no topo, fileiras embaixo e o fundo tingido pelo destaque.
///
/// Não conhece servidor nem player: recebe os títulos prontos e as fileiras já montadas.
class TelaInicio extends StatefulWidget {
  const TelaInicio({
    super.key,
    required this.destaques,
    required this.fileiras,
    this.destaqueCarregando = false,
    this.noLugarDoDestaque,
    this.aoBuscar,
    this.perfil,
    this.aoAtualizar,
    this.controle,
    this.chaveDeRolagem,
    this.cores,
    this.folgaInferior = 96,
  });

  final List<TituloEmDestaque> destaques;

  /// As fileiras, de cima para baixo. Ficam todas montadas: fileira que some e volta ao rolar
  /// muda de altura e faz a lista pular. A lista de cartões de cada uma é que monta sob demanda.
  final List<Widget> fileiras;

  /// Os destaques ainda não chegaram: guarda o lugar deles em vez de subir as fileiras.
  final bool destaqueCarregando;

  /// O que ocupa o topo quando não há destaque para mostrar (um aviso de falha, por exemplo).
  final Widget? noLugarDoDestaque;

  final VoidCallback? aoBuscar;

  /// O que fica no canto de cima, do lado oposto à busca: a pílula de quem está usando o app.
  final Widget? perfil;

  /// Puxar para atualizar; sem isto o gesto não existe.
  final Future<void> Function()? aoAtualizar;

  final ScrollController? controle;
  final Key? chaveDeRolagem;

  /// De onde sai a cor do pôster; por padrão, o cache do app.
  final CorPosterCache? cores;

  /// Espaço no fim da lista para a barra flutuante não cobrir a última fileira.
  final double folgaInferior;

  /// Fração da altura da tela que o destaque ocupa no máximo, e os limites em telas muito baixas ou altas.
  static const double fracaoDoDestaque = 0.74;
  static const double destaqueMinimo = 420;
  static const double destaqueMaximo = 780;

  /// Altura do topo quando não há destaque: só o lugar do botão de busca.
  static const double topoSemDestaque = 72;

  @override
  State<TelaInicio> createState() => _TelaInicioState();
}

class _TelaInicioState extends State<TelaInicio> {
  int _atual = 0;
  List<String> _hashes = const [];

  /// Altura do bloco de texto de cada destaque já desenhado, pela chave do título.
  final _alturasDoTexto = <String, double>{};

  @override
  void initState() {
    super.initState();
    _juntarHashes();
  }

  @override
  void didUpdateWidget(TelaInicio antiga) {
    super.didUpdateWidget(antiga);
    if (_atual >= widget.destaques.length) _atual = 0;
    if (!identical(antiga.destaques, widget.destaques)) _juntarHashes();
  }

  void _juntarHashes() => _hashes = [for (final titulo in widget.destaques) ?titulo.hash];

  /// O destaque cede altura para a primeira fileira aparecer inteira acima da barra de baixo.
  double _alturaDoDestaque(BuildContext context) {
    final media = MediaQuery.of(context);
    final fileira = MedidaDaFileira.de(context, FormatoDoCartao.paisagem, comSubtitulo: true).altura;
    final sobra =
        media.size.height - media.padding.bottom - widget.folgaInferior - fileira - Forma.toqueMinimo - Forma.espaco2;
    return math
        .min(media.size.height * TelaInicio.fracaoDoDestaque, sobra)
        .clamp(TelaInicio.destaqueMinimo, TelaInicio.destaqueMaximo);
  }

  /// Quanto a lista rola até o texto do destaque encostar nos botões do topo.
  double _ateOTexto(double alturaDoDestaque, double alturaDaBarra) {
    final titulo = widget.destaques.elementAtOrNull(_atual);
    final texto = titulo == null ? 0 : _alturasDoTexto[titulo.chave] ?? 0;
    return math.max(0, alturaDoDestaque - Destaque.alturaDaPaginacao - texto - alturaDaBarra);
  }

  @override
  Widget build(BuildContext context) {
    final base = TemaHeisuca.de(context);
    final destaques = widget.destaques;
    final hash = destaques.isEmpty ? null : destaques[_atual.clamp(0, destaques.length - 1)].hash;

    final media = MediaQuery.of(context);
    final alturaDoDestaque = _alturaDoDestaque(context);
    final alturaDaBarra = VeuDoTopo.alturaDaBarra(context);
    final temDestaque = destaques.isNotEmpty || widget.destaqueCarregando;

    final lista = CustomScrollView(
      key: widget.chaveDeRolagem,
      controller: widget.controle,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: temDestaque
              ? Destaque(
                  titulos: destaques,
                  altura: alturaDoDestaque,
                  aoMudar: (indice) => setState(() => _atual = indice),
                  aoMedirTexto: (chave, altura) => _alturasDoTexto[chave] = altura,
                )
              : Padding(
                  padding: EdgeInsets.only(top: media.padding.top + TelaInicio.topoSemDestaque),
                  child: widget.noLugarDoDestaque,
                ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: Forma.espaco2)),
        SliverToBoxAdapter(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.fileiras),
        ),
        SliverToBoxAdapter(child: SizedBox(height: media.padding.bottom + widget.folgaInferior)),
      ],
    );

    return FundoTingido(
      hash: hash,
      preparar: _hashes,
      cores: widget.cores,
      // Os botões do topo ficam sobre a arte do destaque; quando o texto dele chega, o véu vira barra.
      child: AreaDoVeu(
        limiteAoRolar: temDestaque ? () => _ateOTexto(alturaDoDestaque, alturaDaBarra) : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (widget.aoAtualizar == null)
              lista
            else
              // Dentro do fundo tingido: o indicador usa a superfície já com a cor do pôster.
              Builder(
                builder: (context) => RefreshIndicator(
                  color: base.texto,
                  backgroundColor: TemaHeisuca.de(context).superficie2,
                  edgeOffset: media.padding.top + Forma.espaco2,
                  onRefresh: widget.aoAtualizar!,
                  child: lista,
                ),
              ),
            const VeuDoTopo(),
            if (widget.perfil != null)
              PositionedDirectional(
                top: media.padding.top + Forma.espaco2,
                start: Forma.espaco4,
                // A busca fica do outro lado: a pílula não passa por baixo dela.
                end: Forma.espaco4 + Forma.toqueMinimo + Forma.espaco2,
                child: Align(alignment: AlignmentDirectional.centerStart, child: widget.perfil),
              ),
            if (widget.aoBuscar != null)
              PositionedDirectional(
                top: media.padding.top + Forma.espaco2,
                end: Forma.espaco4,
                child: BotaoDeIcone(
                  icone: Symbols.search_rounded,
                  rotulo: 'Buscar',
                  sobreArte: true,
                  aoTocar: widget.aoBuscar,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
