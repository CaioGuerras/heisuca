import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/forma.dart';
import '../../design/movimento.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';

/// Aviso do player no celular: um painel encostado na borda, com a cena à vista ao lado.
///
/// Deitado, ocupa a direita de cima a baixo; em pé, sobe de baixo. As [acoes] ficam sempre à mão e o texto rola quando
/// a tela é baixa; numa janela em que nem os botões cabem (flutuante ou dividida), rola tudo junto. As cores são as do
/// escuro em qualquer tema, porque atrás há sempre vídeo.
class PainelDeAviso extends StatefulWidget {
  const PainelDeAviso({super.key, required this.titulo, required this.texto, this.detalhe, required this.acoes});

  final String titulo;
  final String texto;

  /// Dado técnico, menor e por último (o formato do arquivo, por exemplo).
  final String? detalhe;
  final List<Widget> acoes;

  static const double _parteDaTela = 0.46;
  static const double larguraMinima = 320;
  static const double larguraMaxima = 420;

  /// Em pé, o painel nunca passa desta parte da altura.
  static const double _alturaEmPe = 0.7;
  static const double _opacidade = 0.94;

  /// Menos que isto de texto à vista não vale a pena: melhor rolar o aviso inteiro.
  static const double _textoMinimo = 56;
  static const double _linhaDoBotao = 28;

  @override
  State<PainelDeAviso> createState() => _PainelDeAvisoState();
}

class _PainelDeAvisoState extends State<PainelDeAviso> {
  final _rolagem = ScrollController();

  @override
  void dispose() {
    _rolagem.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const tema = TemaHeisuca.shikkoku;
    final tela = MediaQuery.sizeOf(context);
    final deitada = tela.width > tela.height;
    final detalhe = widget.detalhe;

    final texto = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Forma.espaco6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.titulo, style: Tipo.subtitulo(tema)),
          const SizedBox(height: Forma.espaco2),
          Text(widget.texto, style: Tipo.texto(tema).copyWith(color: tema.texto2)),
          if (detalhe != null) ...[const SizedBox(height: Forma.espaco2), Text(detalhe, style: Tipo.pequeno(tema))],
        ],
      ),
    );
    final acoes = [
      const SizedBox(height: Forma.espaco4),
      for (final (indice, acao) in widget.acoes.indexed)
        Padding(
          padding: EdgeInsets.fromLTRB(Forma.espaco6, indice == 0 ? 0 : Forma.espaco2, Forma.espaco6, 0),
          child: acao,
        ),
    ];
    Widget rolavel(Widget filho) => Scrollbar(
      controller: _rolagem,
      thumbVisibility: true,
      child: SingleChildScrollView(controller: _rolagem, child: filho),
    );

    final letra = math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    // O botão só passa do toque mínimo quando a letra ampliada já não cabe nele.
    final alturaDoBotao = math.max(Forma.toqueMinimo, PainelDeAviso._linhaDoBotao * letra);
    final alturaDasAcoes = Forma.espaco4 + widget.acoes.length * (alturaDoBotao + Forma.espaco2);

    final painel = Material(
      color: tema.fundo.withValues(alpha: PainelDeAviso._opacidade),
      child: SafeArea(
        left: !deitada,
        top: deitada,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: deitada && tela.height < 400 ? Forma.espaco4 : Forma.espaco6),
          child: LayoutBuilder(
            builder: (context, limites) {
              if (limites.maxHeight < alturaDasAcoes + PainelDeAviso._textoMinimo * letra) {
                return rolavel(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [texto, ...acoes]));
              }
              return Column(
                mainAxisSize: deitada ? MainAxisSize.max : MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (deitada) Expanded(child: rolavel(texto)) else Flexible(child: rolavel(texto)),
                  ...acoes,
                ],
              );
            },
          ),
        ),
      ),
    );

    final largura = (tela.width * PainelDeAviso._parteDaTela).clamp(
      PainelDeAviso.larguraMinima,
      PainelDeAviso.larguraMaxima,
    );
    return Theme(
      data: tema.paraMaterial(),
      child: Align(
        alignment: deitada ? Alignment.centerRight : Alignment.bottomCenter,
        child: _Entrada(
          de: deitada ? const Offset(1, 0) : const Offset(0, 1),
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: widget.titulo,
            child: ConstrainedBox(
              constraints: deitada
                  ? BoxConstraints.tightFor(width: largura, height: tela.height)
                  : BoxConstraints(minWidth: tela.width, maxHeight: tela.height * PainelDeAviso._alturaEmPe),
              child: painel,
            ),
          ),
        ),
      ),
    );
  }
}

/// Desliza da borda junto com a rota; com movimento reduzido, só o esmaecer da própria rota.
class _Entrada extends StatelessWidget {
  const _Entrada({required this.de, required this.child});

  final Offset de;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final rota = ModalRoute.of(context)?.animation;
    if (rota == null || Movimento.reduzido(context)) return child;
    return SlideTransition(
      position: Tween(begin: de, end: Offset.zero).animate(CurvedAnimation(parent: rota, curve: Movimento.entra)),
      child: child,
    );
  }
}
