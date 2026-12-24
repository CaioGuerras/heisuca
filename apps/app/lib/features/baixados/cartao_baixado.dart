import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/componentes/botao.dart';
import '../../design/forma.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../tema_da_v2.dart';
import 'modelo.dart';

/// Um título baixado: a imagem larga, o nome, quanto já dá para assistir e um botão.
class CartaoBaixado extends StatelessWidget {
  const CartaoBaixado({super.key, required this.dados, required this.largura, this.editando = false});
  final GrupoBaixado dados;
  final double largura;
  final bool editando;

  /// Texto e botão sobre a imagem usam sempre o tema escuro, também no aparelho em tema claro.
  static const sobreArte = TemaHeisuca.shikkoku;

  @override
  Widget build(BuildContext context) {
    final tamanho = Size(largura, largura * 9 / 16);
    final item = dados.serie ? null : dados.itens.first;
    final assistir = editando ? null : dados.paraAssistir;
    final baixando = item != null && (item.estado == EstadoDaBaixa.baixando || (!item.pronto && item.progresso > 0));
    return Theme(
      data: temaDaV2(Theme.of(context), sobreArte),
      child: Material(
        color: sobreArte.superficie2,
        shape: Forma.superelipse(Forma.raioMedio),
        clipBehavior: Clip.antiAlias,
        // A imagem inteira também abre o vídeo; para o leitor de tela, o caminho é o botão.
        child: GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTap: assistir?.aoAssistir,
          child: Stack(
            children: [
              Positioned.fill(
                child: ExcludeSemantics(
                  child:
                      dados.arte?.call(context, tamanho) ??
                      Icon(
                        dados.serie ? Symbols.tv_rounded : Symbols.movie_rounded,
                        size: 40,
                        weight: 300,
                        color: sobreArte.texto2,
                      ),
                ),
              ),
              Container(
                constraints: BoxConstraints(minHeight: tamanho.height, minWidth: largura),
                alignment: Alignment.bottomLeft,
                child: CustomPaint(painter: const _Veu(), child: _rodape(context, item, assistir)),
              ),
              if (baixando)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: LinearProgressIndicator(
                    value: item.progresso.clamp(0, 100) / 100,
                    minHeight: 3,
                    color: sobreArte.acento,
                    backgroundColor: sobreArte.texto.withValues(alpha: 0.24),
                    semanticsLabel: 'Progresso de ${dados.titulo}',
                    semanticsValue: '${item.progresso}%',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rodape(BuildContext context, ItemBaixado? item, ItemBaixado? assistir) {
    final botao = _botao(item, assistir);
    final resumo = Text(dados.resumo, style: Tipo.pequeno(sobreArte).copyWith(color: const Color(0xFFDCD8E4)));
    // Com letra muito grande ou cartão muito estreito, o resumo não divide a linha com o botão.
    final empilhado = largura < 260 || MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Forma.espaco4, _Veu.subida, Forma.espaco3, Forma.espaco3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Semantics(
              header: true,
              child: Text(dados.titulo, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tipo.subtitulo(sobreArte)),
            ),
          ),
          if (empilhado) ...[
            resumo,
            if (botao != null) ...[const SizedBox(height: Forma.espaco3), botao],
          ] else
            Row(
              children: [
                Expanded(child: resumo),
                if (botao != null) ...[const SizedBox(width: Forma.espaco3), botao],
              ],
            ),
        ],
      ),
    );
  }

  Widget? _botao(ItemBaixado? filme, ItemBaixado? assistir) {
    if (editando) {
      if (filme == null) return null;
      return Botao(
        rotulo: 'Apagar',
        icone: Symbols.delete_rounded,
        tipo: TipoDeBotao.secundario,
        aoTocar: filme.aoApagar,
      );
    }
    if (assistir != null) {
      return Botao(rotulo: 'Assistir', icone: Symbols.play_arrow_rounded, aoTocar: assistir.aoAssistir);
    }
    return switch (filme?.estado) {
      null || EstadoDaBaixa.pronto => null,
      EstadoDaBaixa.baixando ||
      EstadoDaBaixa.esperando => Botao(rotulo: 'Pausar', tipo: TipoDeBotao.secundario, aoTocar: filme!.aoPausar),
      EstadoDaBaixa.pausado => Botao(rotulo: 'Retomar', aoTocar: filme!.aoRetomar),
      EstadoDaBaixa.interrompido => Botao(rotulo: 'Tentar de novo', aoTocar: filme!.aoRetomar),
    };
  }
}

/// Véu preso ao texto: escurece por inteiro onde há letra, mesmo com o título em duas linhas ou a letra grande.
class _Veu extends CustomPainter {
  const _Veu();

  /// Altura em que o véu vai de nada até escuro, acima da primeira linha.
  static const double subida = 56;

  @override
  void paint(Canvas canvas, Size size) {
    final cor = CartaoBaixado.sobreArte.fundo;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [cor.withValues(alpha: 0), cor.withValues(alpha: 0.72), cor.withValues(alpha: 0.9)],
          [0, (subida / size.height).clamp(0, 1), 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_Veu antigo) => false;
}
