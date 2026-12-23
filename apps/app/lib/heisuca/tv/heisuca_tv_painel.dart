import 'package:flutter/material.dart';

import '../../design/tema.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/overlay_sheet.dart';

/// Marca os painéis do player (áudio e legenda, qualidade, capítulos, ajustes) quando o aparelho é uma TV.
///
/// Dentro dele a linha de escolha segue o desenho do app da Samsung: em foco inverte (fundo branco, letra
/// escura), a escolhida fica num véu claro e a letra tem tamanho de sala. Fora dele nada muda: celular,
/// tablet e computador usam a mesma linha de sempre.
///
/// As medidas estão em pontos do player da TV, que desenha em 1600 de largura.
class PainelDoPlayerTv extends InheritedWidget {
  const PainelDoPlayerTv({super.key, required super.child});

  /// Verdadeiro quando a linha está num painel do player da TV.
  static bool em(BuildContext context) =>
      PlatformDetector.isTV() && context.dependOnInheritedWidgetOfExactType<PainelDoPlayerTv>() != null;

  /// Margem de cada linha para fora do fundo, e do fundo até a letra.
  static const double margem = 12;
  static const double recuo = 13;

  static const TextStyle titulo = TextStyle(fontSize: 30, height: 1.2, fontWeight: FontWeight.w600);

  static TextStyle coluna(BuildContext context) => TextStyle(
    fontSize: 20,
    height: 26 / 20,
    fontWeight: FontWeight.w600,
    color: TemaHeisuca.sobreVideo(context).texto2,
  );

  @override
  bool updateShouldNotify(PainelDoPlayerTv oldWidget) => false;
}

/// As cores e as medidas de uma linha do painel, conforme o foco e a escolha.
class LinhaDoPainelTv {
  const LinhaDoPainelTv(this.tema, {required this.foco, required this.escolhida});

  final TemaHeisuca tema;
  final bool foco;
  final bool escolhida;

  static const EdgeInsets recuo = EdgeInsets.symmetric(horizontal: PainelDoPlayerTv.recuo);
  static const double altura = 60;
  static const double respiro = 4;
  static const ShapeBorder forma = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10)));

  Color? get fundo => foco ? tema.botaoFundo : (escolhida ? tema.texto.withValues(alpha: 0.16) : null);

  /// Nula em repouso: a linha mantém a cor que trouxe.
  Color? get _nome => foco ? tema.botaoTexto : (escolhida ? tema.texto : null);
  Color? get _detalhe => foco ? tema.botaoTexto.withValues(alpha: 0.75) : (escolhida ? tema.texto2 : null);

  Widget? nome(Widget? filho) => _vestir(filho, _nome, espaco: -0.4);
  Widget? detalhe(Widget? filho) => _vestir(filho, _detalhe);

  /// Ícone de um lado da linha, ou valor e seta do outro.
  Widget? lado(Widget? filho) => _vestir(filho, _detalhe, icone: _nome);

  /// Refaz só texto e ícone, soltos ou numa fileira. O resto (miniatura, selo de número) fica como veio.
  static Widget? _vestir(Widget? filho, Color? cor, {Color? icone, double? espaco}) => switch (filho) {
    Text(data: final String texto) => Text(
      texto,
      key: filho.key,
      style: (filho.style ?? const TextStyle()).copyWith(
        fontSize: 20,
        height: 26 / 20,
        letterSpacing: espaco,
        color: cor,
      ),
      maxLines: filho.maxLines,
      overflow: filho.overflow,
      textAlign: filho.textAlign,
      softWrap: filho.softWrap,
      semanticsLabel: filho.semanticsLabel,
    ),
    AppIcon() => AppIcon(
      filho.icon,
      key: filho.key,
      size: filho.size,
      color: icone ?? cor ?? filho.color,
      fill: filho.fill,
      weight: filho.weight,
      grade: filho.grade,
      opticalSize: filho.opticalSize,
      shadows: filho.shadows,
      semanticLabel: filho.semanticLabel,
      textDirection: filho.textDirection,
    ),
    Flexible() => Flexible(
      key: filho.key,
      flex: filho.flex,
      fit: filho.fit,
      child: _vestir(filho.child, cor, icone: icone, espaco: espaco)!,
    ),
    Row() => Row(
      key: filho.key,
      mainAxisAlignment: filho.mainAxisAlignment,
      mainAxisSize: filho.mainAxisSize,
      crossAxisAlignment: filho.crossAxisAlignment,
      children: [for (final parte in filho.children) _vestir(parte, cor, icone: icone, espaco: espaco)!],
    ),
    _ => filho,
  };
}

/// O invólucro de uma linha: refaz a linha quando o foco muda e dá a ela a própria tinta.
///
/// O fundo da linha é pintado no `Material` mais próximo. Sem um por linha, ele vazaria da lista ao rolar.
class MolduraDaLinhaTv extends StatelessWidget {
  const MolduraDaLinhaTv({super.key, required this.focusNode, required this.escolhida, required this.construir});

  final FocusNode focusNode;
  final bool escolhida;
  final Widget Function(BuildContext context, LinhaDoPainelTv linha) construir;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: focusNode,
    builder: (context, _) {
      final linha = LinhaDoPainelTv(TemaHeisuca.sobreVideo(context), foco: focusNode.hasFocus, escolhida: escolhida);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: PainelDoPlayerTv.margem),
        child: Material(type: MaterialType.transparency, child: construir(context, linha)),
      );
    },
  );
}

/// Tira os controles do player de trás do painel da TV enquanto ele está aberto, e os devolve ao fechar.
///
/// O painel abre sem escurecer o vídeo; sem isto a barra e os botões apareceriam ao lado dele, disputando
/// a atenção. Só a aparência muda: foco, tempo de sumir e estado dos controles ficam como estavam.
class EscondidoPeloPainelDaTv extends StatelessWidget {
  const EscondidoPeloPainelDaTv({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!PlatformDetector.isTV()) return child;
    return ValueListenableBuilder<int>(
      valueListenable: OverlaySheetController.openSheetCount,
      builder: (context, abertos, child) =>
          AnimatedOpacity(opacity: abertos > 0 ? 0 : 1, duration: const Duration(milliseconds: 200), child: child),
      child: child,
    );
  }
}
