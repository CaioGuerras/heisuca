import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../forma.dart';
import '../tema.dart';
import '../tipo.dart';

/// Um assunto das Configurações do celular: o nome dele e as linhas, todas em uma superfície só.
///
/// O fio fica entre duas linhas que aparecem. A linha que se esconde (altura zero) não deixa fio.
class GrupoDeLinhas extends StatelessWidget {
  const GrupoDeLinhas({super.key, this.titulo, required this.linhas});

  final String? titulo;
  final List<Widget> linhas;

  static const double margem = Forma.espaco4;
  static const double alturaDaLinha = 50;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (titulo case final titulo?) TituloDoGrupo(titulo),
        Padding(
          padding: const EdgeInsets.fromLTRB(margem, 0, margem, Forma.espaco3),
          child: Material(
            color: tema.superficie,
            shape: Forma.superelipse(Forma.raioMedio),
            clipBehavior: Clip.antiAlias,
            child: _LinhasComFio(fio: tema.borda, recuo: margem, children: linhas),
          ),
        ),
      ],
    );
  }
}

/// O nome do assunto, acima do grupo. O leitor de tela pula de um para o outro.
class TituloDoGrupo extends StatelessWidget {
  const TituloDoGrupo(this.titulo, {super.key});

  final String titulo;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(GrupoDeLinhas.margem + 2, Forma.espaco3, GrupoDeLinhas.margem + 2, 8),
      child: Semantics(
        header: true,
        child: Text(
          titulo,
          style: Tipo.texto(tema).copyWith(fontWeight: FontWeight.w600, color: tema.texto2),
        ),
      ),
    );
  }
}

/// Linha que leva a outro lugar ou abre uma escolha: o nome à esquerda, o valor de agora à direita.
class LinhaQueAbre extends StatelessWidget {
  const LinhaQueAbre({super.key, required this.titulo, this.detalhe, this.valor, this.seta = true, this.aoTocar});

  final String titulo;
  final String? detalhe;
  final String? valor;

  /// Falso na linha que faz algo ali mesmo, sem sair da tela.
  final bool seta;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return Semantics(
      button: true,
      enabled: aoTocar != null,
      label: titulo,
      value: valor,
      hint: detalhe,
      excludeSemantics: true,
      onTap: aoTocar,
      child: InkWell(
        onTap: aoTocar,
        child: _Corpo(
          titulo: titulo,
          detalhe: detalhe,
          fim: [
            if (valor case final valor?) ValorDaLinha(valor),
            if (seta) Icon(Symbols.chevron_right_rounded, size: 18, color: corDaSeta(tema)),
          ],
        ),
      ),
    );
  }

  static Color corDaSeta(TemaHeisuca tema) => Color.lerp(tema.texto2, tema.superficie, 0.35)!;
}

/// O valor de agora, à direita da linha. Uma linha só, no máximo 45 % da largura da tela.
class ValorDaLinha extends StatelessWidget {
  const ValorDaLinha(this.valor, {super.key});

  final String valor;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.45),
    child: Text(
      valor,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.end,
      style: Tipo.texto(TemaHeisuca.de(context)).copyWith(color: TemaHeisuca.de(context).texto2),
    ),
  );
}

/// Linha de ligar e desligar. O toque vale na linha inteira.
class LinhaDeChave extends StatelessWidget {
  const LinhaDeChave({super.key, required this.titulo, this.detalhe, required this.ligado, required this.aoMudar});

  final String titulo;
  final String? detalhe;
  final bool ligado;
  final ValueChanged<bool>? aoMudar;

  @override
  Widget build(BuildContext context) {
    final aoMudar = this.aoMudar;
    return MergeSemantics(
      child: InkWell(
        onTap: aoMudar == null ? null : () => aoMudar(!ligado),
        child: _Corpo(
          titulo: titulo,
          detalhe: detalhe,
          fim: [Switch(value: ligado, onChanged: aoMudar, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap)],
        ),
      ),
    );
  }
}

class _Corpo extends StatelessWidget {
  const _Corpo({required this.titulo, required this.detalhe, required this.fim});

  final String titulo;
  final String? detalhe;
  final List<Widget> fim;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: GrupoDeLinhas.alturaDaLinha),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(GrupoDeLinhas.margem, 8, 14, 8),
        child: Row(
          spacing: 10,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(titulo, style: Tipo.texto(tema)),
                  if (detalhe case final detalhe?)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(detalhe, style: Tipo.pequeno(tema).copyWith(fontSize: 13)),
                    ),
                ],
              ),
            ),
            ...fim,
          ],
        ),
      ),
    );
  }
}

/// A chave de ligar e desligar do celular: ligada, trilho lilás com a bola escura; desligada, trilho
/// apagado com a bola clara. Sem contorno e sem o sinal de certo, com a bola do mesmo tamanho nas duas.
SwitchThemeData temaDaChave(TemaHeisuca tema) {
  final apagado = Color.alphaBlend(tema.texto2.withValues(alpha: 0.24), tema.superficie);
  Color meia(Color cor, Set<WidgetState> estados) =>
      estados.contains(WidgetState.disabled) ? Color.lerp(cor, tema.superficie, 0.55)! : cor;
  return SwitchThemeData(
    thumbColor: WidgetStateProperty.resolveWith(
      (e) => meia(e.contains(WidgetState.selected) ? tema.sobre(tema.acento) : tema.texto2, e),
    ),
    trackColor: WidgetStateProperty.resolveWith(
      (e) => meia(e.contains(WidgetState.selected) ? tema.acento : apagado, e),
    ),
    trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    // Um ícone vazio segura a bola no mesmo tamanho: sem ele, a do Material encolhe ao desligar.
    thumbIcon: const WidgetStatePropertyAll(Icon(null)),
  );
}

/// Coluna que risca um fio entre os filhos que têm altura.
class _LinhasComFio extends Flex {
  const _LinhasComFio({required this.fio, required this.recuo, required super.children})
    : super(direction: Axis.vertical, mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch);

  final Color fio;
  final double recuo;

  @override
  RenderFlex createRenderObject(BuildContext context) =>
      _RenderLinhasComFio(fio: fio, recuo: recuo, textDirection: getEffectiveTextDirection(context));

  @override
  void updateRenderObject(BuildContext context, covariant _RenderLinhasComFio renderObject) {
    super.updateRenderObject(context, renderObject);
    renderObject
      ..fio = fio
      ..recuo = recuo;
  }
}

class _RenderLinhasComFio extends RenderFlex {
  _RenderLinhasComFio({required this._fio, required this._recuo, super.textDirection})
    : super(direction: Axis.vertical, mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch);

  Color _fio;
  set fio(Color valor) {
    if (valor == _fio) return;
    _fio = valor;
    markNeedsPaint();
  }

  double _recuo;
  set recuo(double valor) {
    if (valor == _recuo) return;
    _recuo = valor;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final tinta = Paint()..color = _fio;
    var jaHouveLinha = false;
    for (var filho = firstChild; filho != null; filho = childAfter(filho)) {
      if (filho.size.height <= 0) continue;
      if (jaHouveLinha) {
        final y = offset.dy + (filho.parentData! as FlexParentData).offset.dy;
        context.canvas.drawRect(Rect.fromLTWH(offset.dx + _recuo, y - 0.5, size.width - _recuo, 1), tinta);
      }
      jaHouveLinha = true;
    }
  }
}
