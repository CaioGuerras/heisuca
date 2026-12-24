import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/componentes/toque.dart';
import '../../design/forma.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../inicio/modelo.dart';
import 'cartao_baixado.dart';
import 'modelo.dart';

/// Os episódios baixados em fila. O anel mostra quanto falta e o ícone diz o que o toque faz.
class FitaDeEpisodios extends StatefulWidget {
  const FitaDeEpisodios({
    super.key,
    required this.itens,
    required this.largura,
    this.margem = EdgeInsets.zero,
    this.editando = false,
    this.reserva,
  });
  final List<ItemBaixado> itens;
  final double largura;
  final EdgeInsets margem;
  final bool editando;

  /// Imagem da série, para o episódio que não tem a sua.
  final FazArte? reserva;

  static const double _espaco = 10;

  @override
  State<FitaDeEpisodios> createState() => _FitaDeEpisodiosState();
}

class _FitaDeEpisodiosState extends State<FitaDeEpisodios> {
  ScrollController? _rolagem;

  /// Abre no primeiro episódio ainda não visto; os vistos ficam para trás, à esquerda.
  ScrollController _abrirNoProximo(double larguraDoItem) {
    final passo = larguraDoItem + FitaDeEpisodios._espaco;
    final proximo = math.max(0, widget.itens.indexWhere((i) => !i.visto));
    final total = passo * widget.itens.length - FitaDeEpisodios._espaco + widget.margem.horizontal;
    return ScrollController(initialScrollOffset: (proximo * passo).clamp(0, math.max(0, total - widget.largura)));
  }

  @override
  void dispose() {
    _rolagem?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final letra = MediaQuery.textScalerOf(context);
    final escala = (letra.scale(13) / 13).clamp(1.0, 1.6);
    final miniatura = Size(118 * escala, 66 * escala);
    final altura = miniatura.height + Forma.espaco2 + (letra.scale(13) * _Episodio.entrelinha * 2).ceilToDouble() + 4;
    return SizedBox(
      height: altura,
      child: ListView.separated(
        controller: _rolagem ??= _abrirNoProximo(miniatura.width),
        scrollDirection: Axis.horizontal,
        padding: widget.margem,
        itemCount: widget.itens.length,
        separatorBuilder: (_, _) => const SizedBox(width: FitaDeEpisodios._espaco),
        itemBuilder: (_, i) => _Episodio(
          key: ValueKey(widget.itens[i].chave),
          item: widget.itens[i],
          miniatura: miniatura,
          editando: widget.editando,
          reserva: widget.reserva,
        ),
      ),
    );
  }
}

class _Episodio extends StatelessWidget {
  const _Episodio({super.key, required this.item, required this.miniatura, required this.editando, this.reserva});
  final ItemBaixado item;
  final Size miniatura;
  final bool editando;
  final FazArte? reserva;

  static const double entrelinha = 18 / 13;

  ({IconData icone, String acao, VoidCallback? aoTocar}) get _toque {
    if (editando) return (icone: Symbols.delete_rounded, acao: 'apagar', aoTocar: item.aoApagar);
    return switch (item.estado) {
      EstadoDaBaixa.pronto => (icone: Symbols.play_arrow_rounded, acao: 'assistir', aoTocar: item.aoAssistir),
      EstadoDaBaixa.baixando => (icone: Symbols.pause_rounded, acao: 'pausar', aoTocar: item.aoPausar),
      EstadoDaBaixa.esperando => (icone: Symbols.schedule_rounded, acao: 'pausar', aoTocar: item.aoPausar),
      EstadoDaBaixa.pausado => (icone: Symbols.download_rounded, acao: 'retomar', aoTocar: item.aoRetomar),
      EstadoDaBaixa.interrompido => (icone: Symbols.refresh_rounded, acao: 'tentar de novo', aoTocar: item.aoRetomar),
    };
  }

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    const sobreArte = CartaoBaixado.sobreArte;
    final toque = _toque;
    final parou = item.estado == EstadoDaBaixa.interrompido;
    final arte = item.arte ?? reserva;
    final linha = Tipo.pequeno(tema).copyWith(fontSize: 13, height: entrelinha);
    return Toque(
      forma: Forma.superelipse(Forma.raioPequeno),
      rotulo: '${item.nome}, ${estadoEmTexto(item, completo: true)}, ${toque.acao}',
      excluirSemantica: true,
      aoTocar: toque.aoTocar,
      child: SizedBox(
        width: miniatura.width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipPath(
              clipper: ShapeBorderClipper(shape: Forma.superelipse(8)),
              child: SizedBox.fromSize(
                size: miniatura,
                child: ColoredBox(
                  color: sobreArte.superficie2,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (arte != null) Positioned.fill(child: arte(context, miniatura)),
                      _Anel(
                        icone: toque.icone,
                        cor: editando || parou ? sobreArte.erro : sobreArte.texto,
                        // Pronto não tem anel: não falta nada.
                        progresso: editando || item.pronto ? null : item.progresso.clamp(0, 100) / 100,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: Forma.espaco2),
            Text(
              item.nome,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: linha.copyWith(color: tema.texto),
            ),
            Text(
              estadoEmTexto(item),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: parou ? linha.copyWith(color: tema.erro) : linha,
            ),
          ],
        ),
      ),
    );
  }
}

class _Anel extends StatelessWidget {
  const _Anel({required this.icone, required this.cor, this.progresso});
  final IconData icone;
  final Color cor;
  final double? progresso;

  @override
  Widget build(BuildContext context) {
    const tema = CartaoBaixado.sobreArte;
    return SizedBox.square(
      dimension: 44,
      child: DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: tema.fundo.withValues(alpha: 0.72)),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (progresso case final valor?)
              SizedBox.square(
                dimension: 38,
                child: CircularProgressIndicator(
                  value: valor,
                  strokeWidth: 2,
                  color: tema.acento,
                  backgroundColor: tema.texto.withValues(alpha: 0.24),
                ),
              ),
            Icon(icone, size: 22, color: cor),
          ],
        ),
      ),
    );
  }
}
