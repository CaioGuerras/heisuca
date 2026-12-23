import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/forma.dart';
import '../../design/movimento.dart';
import '../../design/tema.dart';
import '../../heisuca/theme/heisuca_base.dart';
import '../../heisuca/tv/heisuca_tv_inicio_fileiras.dart' show HeisucaTvMediaRow;
import '../../heisuca/tv/heisuca_tv_pecas.dart';
import '../../heisuca/tv/heisuca_tv_segurar.dart';
import 'modelo.dart' show FazArte;

/// Um cartão da ficha na TV: episódio, pôster ou pessoa. O anel e a ampliação ficam só na imagem.
class CartaoDaFichaTv extends StatefulWidget {
  const CartaoDaFichaTv({
    super.key,
    required this.largura,
    required this.arteEm,
    required this.nome,
    required this.no,
    this.arte,
    this.estado,
    this.progresso,
    this.visto = false,
    this.redondo = false,
    this.nomeSoNoFoco = false,
    this.aoTocar,
    this.aoSegurar,
  });

  /// Largura da coluna, que pode passar da imagem (pessoa).
  final double largura;

  /// O tamanho da imagem.
  final Size arteEm;
  final String nome;
  final FocusNode no;
  final FazArte? arte;

  /// A segunda linha: duração do episódio, papel da pessoa.
  final String? estado;

  /// De 0 a 1; nulo = sem barra.
  final double? progresso;
  final bool visto;
  final bool redondo;

  /// Pôster já traz o nome desenhado: a letra só aparece quando a pessoa chega nele.
  final bool nomeSoNoFoco;
  final VoidCallback? aoTocar;
  final VoidCallback? aoSegurar;

  static const double _entreArteENome = 12;

  static TextStyle _estilo(TemaHeisuca tema) => HeisucaTvMediaRow.estiloDaLegenda(tema);

  /// A altura do cartão inteiro, com a letra do aparelho.
  static double altura(BuildContext context, TemaHeisuca tema, double daArte, {int linhas = 1}) =>
      daArte + _entreArteENome + linhas * medirLinhaTv(context, _estilo(tema));

  @override
  State<CartaoDaFichaTv> createState() => _CartaoDaFichaTvState();
}

class _CartaoDaFichaTvState extends State<CartaoDaFichaTv> {
  bool _foco = false;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final estilo = CartaoDaFichaTv._estilo(tema);
    final estado = widget.estado;
    return SizedBox(
      width: widget.largura,
      child: Semantics(
        button: widget.aoTocar != null,
        container: true,
        label: [widget.nome, ?estado, if (widget.visto) 'Já visto'].join(', '),
        onTap: widget.aoTocar,
        onLongPress: widget.aoSegurar,
        child: SegurarOkTv(
          aoTocar: widget.aoTocar,
          aoSegurar: widget.aoSegurar,
          child: FocusableActionDetector(
            focusNode: widget.no,
            // O foco de verdade, e não o realce: na TV ele é sempre visível.
            onFocusChange: (foco) => setState(() => _foco = foco),
            actions: {
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  widget.aoTocar?.call();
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
                      child: _imagem(context, tema),
                    ),
                    const SizedBox(height: CartaoDaFichaTv._entreArteENome),
                    if (_foco || !widget.nomeSoNoFoco)
                      Text(
                        widget.nome,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: estilo.copyWith(fontWeight: FontWeight.w600),
                      ),
                    if (estado != null && !widget.nomeSoNoFoco)
                      Text(
                        estado,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: estilo.copyWith(color: tema.texto2),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  ShapeBorder _contorno(BorderSide lado) =>
      widget.redondo ? CircleBorder(side: lado) : Forma.superelipse(12, lado: lado);

  Widget _imagem(BuildContext context, TemaHeisuca tema) {
    final progresso = widget.progresso;
    return Container(
      width: widget.arteEm.width,
      height: widget.arteEm.height,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(color: tema.superficie, shape: _contorno(BorderSide.none)),
      // O anel vai por cima da arte, senão a imagem o cobre.
      foregroundDecoration: _foco
          ? ShapeDecoration(
              shape: _contorno(BorderSide(color: tema.foco, width: Forma.anelDeFoco)),
            )
          : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.arte != null) widget.arte!(context, widget.arteEm) else _semArte(tema),
          if (widget.visto)
            Positioned(
              top: 12,
              right: 12,
              child: DecoratedBox(
                decoration: ShapeDecoration(color: tema.fundo.withValues(alpha: .72), shape: const CircleBorder()),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Symbols.check_rounded, size: 24, color: tema.texto),
                ),
              ),
            ),
          if (progresso != null)
            Positioned(left: 12, right: 12, bottom: 12, height: 4, child: BarraDeVistoTv(progresso)),
        ],
      ),
    );
  }

  Widget _semArte(TemaHeisuca tema) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Forma.espaco4),
      child: Text(
        // Com o nome escrito embaixo, repeti-lo na imagem vazia seria ruído.
        widget.redondo ? _iniciais(widget.nome) : (widget.nomeSoNoFoco ? widget.nome : ''),
        maxLines: widget.redondo ? 1 : 3,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: widget.redondo
            ? HeisucaTvMediaRow.estiloDoTitulo(tema).copyWith(color: tema.texto2)
            : CartaoDaFichaTv._estilo(tema).copyWith(color: tema.texto2),
      ),
    ),
  );
}

/// "Ana Maria Prado" → "AP".
String _iniciais(String nome) {
  final partes = nome.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (partes.isEmpty) return '';
  final letras = [partes.first, if (partes.length > 1) partes.last].map((p) => p.characters.first);
  return letras.join().toUpperCase();
}

/// Quanto já foi visto, numa barra que ocupa o espaço que recebe.
class BarraDeVistoTv extends StatelessWidget {
  const BarraDeVistoTv(this.valor, {super.key});

  final double valor;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return DecoratedBox(
      decoration: ShapeDecoration(color: tema.texto.withValues(alpha: .24), shape: const StadiumBorder()),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: valor.clamp(0.0, 1.0),
        child: DecoratedBox(
          decoration: ShapeDecoration(color: tema.acento, shape: const StadiumBorder()),
        ),
      ),
    );
  }
}
