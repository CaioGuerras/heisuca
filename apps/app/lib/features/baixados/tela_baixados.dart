import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/componentes/botao.dart';
import '../../design/componentes/pilula_de_escolha.dart';
import '../../design/cor_poster/cor_poster_cache.dart';
import '../../design/forma.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../casca/casca.dart';
import '../fundo_tingido.dart';
import 'cartao_baixado.dart';
import 'fita_de_episodios.dart';
import 'modelo.dart';

/// Só desenha os dados recebidos; todas as operações pertencem à ligação.
///
/// No uso normal a tela serve para assistir. Apagar e a regra de limpeza ficam atrás de "Editar".
class TelaBaixados extends StatefulWidget {
  const TelaBaixados({
    super.key,
    required this.grupos,
    required this.totalBytes,
    required this.aoExplorar,
    this.livres,
    this.perfil,
    this.aoVoltar,
    this.carregando = false,
    this.aviso,
    this.cores,
    this.folgaInferior = Casca.reserva,
  });
  final List<GrupoBaixado> grupos;
  final Widget? perfil;

  /// Só quando a tela abre por cima de outra; como aba não há para onde voltar.
  final VoidCallback? aoVoltar;
  final int totalBytes;

  /// Espaço livre no aparelho; `null` quando o sistema não informa.
  final int? livres;
  final VoidCallback aoExplorar;
  final bool carregando;
  final String? aviso;
  final CorPosterCache? cores;
  final double folgaInferior;

  /// A partir desta largura cabem dois títulos lado a lado sem o cartão ocupar a tela deitada inteira.
  static const double duasColunas = 600;

  @override
  State<TelaBaixados> createState() => _TelaBaixadosState();
}

class _TelaBaixadosState extends State<TelaBaixados> {
  bool _editando = false;

  bool get _temGrupos => !widget.carregando && widget.grupos.isNotEmpty;

  @override
  void didUpdateWidget(TelaBaixados antiga) {
    super.didUpdateWidget(antiga);
    if (!_temGrupos) _editando = false;
  }

  @override
  Widget build(BuildContext context) => FundoTingido(
    hash: widget.grupos.firstOrNull?.hash,
    preparar: [for (final grupo in widget.grupos) ?grupo.hash],
    cores: widget.cores,
    child: LayoutBuilder(
      builder: (context, limites) {
        final tema = TemaHeisuca.de(context);
        final recuo = MediaQuery.paddingOf(context);
        final esquerda = recuo.left + Forma.espaco4;
        final direita = recuo.right + Forma.espaco4;
        final largura = limites.maxWidth - esquerda - direita;
        final lado = EdgeInsets.only(left: esquerda, right: direita);
        final colunas = largura >= TelaBaixados.duasColunas ? 2 : 1;
        final grupos = _temGrupos ? widget.grupos : const <GrupoBaixado>[];
        return ListView(
          padding: EdgeInsets.only(top: recuo.top + Forma.espaco6, bottom: recuo.bottom + widget.folgaInferior),
          children: [
            Padding(padding: lado, child: _topo(context, tema)),
            if (widget.aviso != null)
              Padding(
                padding: lado.copyWith(top: Forma.espaco3),
                child: Text(widget.aviso!, style: Tipo.texto(tema)),
              ),
            if (widget.carregando)
              Padding(
                padding: lado.copyWith(top: Forma.espaco6),
                child: Text('Carregando seus baixados…', style: Tipo.texto(tema)),
              )
            else if (grupos.isEmpty)
              Padding(
                padding: lado.copyWith(top: Forma.espaco6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Nada baixado ainda', style: Tipo.subtitulo(tema)),
                    const SizedBox(height: Forma.espaco1),
                    Text('Guarde um filme ou uma série para assistir sem conexão.', style: Tipo.texto(tema)),
                    const SizedBox(height: Forma.espaco4),
                    Botao(rotulo: 'Explorar', aoTocar: widget.aoExplorar),
                  ],
                ),
              ),
            if (colunas == 1)
              for (final grupo in grupos)
                _Grupo(key: ValueKey(grupo.chave), dados: grupo, editando: _editando, largura: largura, lado: lado)
            else
              for (var i = 0; i < grupos.length; i += colunas)
                Padding(
                  key: ValueKey(grupos[i].chave),
                  padding: lado,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var c = 0; c < colunas; c++) ...[
                        if (c > 0) const SizedBox(width: Forma.espaco4),
                        Expanded(
                          child: i + c < grupos.length
                              ? _Grupo(
                                  key: ValueKey(grupos[i + c].chave),
                                  dados: grupos[i + c],
                                  editando: _editando,
                                  largura: (largura - Forma.espaco4 * (colunas - 1)) / colunas,
                                  lado: EdgeInsets.zero,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
          ],
        );
      },
    ),
  );

  /// O botão discreto não tem fundo: é a palavra, e não o espaço de toque, que encosta na margem.
  Widget _naMargem(Widget botao, int sentido) =>
      Transform.translate(offset: Offset(Forma.espaco3 * sentido, 0), child: botao);

  Widget _topo(BuildContext context, TemaHeisuca tema) {
    final letraGrande = MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3;
    final editar = _temGrupos
        ? Botao(
            rotulo: _editando ? 'Concluir' : 'Editar',
            tipo: TipoDeBotao.discreto,
            aoTocar: () => setState(() => _editando = !_editando),
          )
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          // O título fica na mesma altura com e sem o botão ao lado.
          constraints: const BoxConstraints(minHeight: Forma.toqueMinimo),
          child: Row(
            children: [
              if (widget.aoVoltar case final aoVoltar?) ...[
                BotaoDeIcone(icone: Symbols.arrow_back_rounded, rotulo: 'Voltar', aoTocar: aoVoltar),
                const SizedBox(width: Forma.espaco1),
              ],
              Expanded(
                child: Semantics(
                  header: true,
                  // Letra grande em tela estreita: diminui em vez de partir a palavra.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text('Baixados', style: Tipo.titulo(tema)),
                  ),
                ),
              ),
              if (!letraGrande && editar != null) widget.perfil == null ? _naMargem(editar, 1) : editar,
              ?widget.perfil,
            ],
          ),
        ),
        if (!widget.carregando && (widget.totalBytes > 0 || widget.livres != null))
          Text(
            widget.totalBytes > 0
                ? espacoDoAparelho(widget.totalBytes, widget.livres)
                : '${espacoEmTexto(widget.livres!)} livres',
            style: Tipo.pequeno(tema),
          ),
        if (letraGrande && editar != null) _naMargem(editar, -1),
      ],
    );
  }
}

class _Grupo extends StatelessWidget {
  const _Grupo({super.key, required this.dados, required this.editando, required this.largura, required this.lado});
  final GrupoBaixado dados;
  final bool editando;
  final double largura;

  /// Margem da tela: o cartão respeita; a fita rola por baixo dela, até a borda.
  final EdgeInsets lado;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Forma.espaco6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: lado,
          child: CartaoBaixado(dados: dados, largura: largura, editando: editando),
        ),
        if (dados.serie) ...[
          const SizedBox(height: Forma.espaco3),
          FitaDeEpisodios(
            itens: dados.itens,
            editando: editando,
            margem: lado,
            largura: largura + lado.horizontal,
            reserva: dados.arte,
          ),
          if (editando) Padding(padding: lado, child: _regra(TemaHeisuca.de(context))),
        ],
      ],
    ),
  );

  Widget _regra(TemaHeisuca tema) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: Forma.espaco2),
      Botao(rotulo: 'Apagar vistos', tipo: TipoDeBotao.secundario, aoTocar: dados.aoApagarVistos),
      const SizedBox(height: Forma.espaco4),
      Text('Manter os próximos episódios', style: Tipo.pequeno(tema)),
      Wrap(
        spacing: Forma.espaco2,
        children: [
          for (final n in <int?>[null, 1, 3, 5])
            PilulaDeEscolha(
              texto: n == null ? 'Não limpar' : 'Manter $n',
              selecionado: dados.manter == n,
              aoTocar: dados.aoManter == null ? null : () => dados.aoManter!(n),
            ),
        ],
      ),
    ],
  );
}
