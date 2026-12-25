import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// A caixa do logo de um título. Sem a imagem, o nome escrito ocupa o mesmo lugar, em até duas linhas de [estilo]:
/// com a letra do aparelho aumentada a caixa cresce junto, senão a segunda linha some.
///
/// [fracao] é a parte de [largura] que o logo ocupa com a letra normal; [margem] é o recuo de cada lado.
Size caixaDoLogo(
  BuildContext context, {
  required TextStyle estilo,
  required double largura,
  required double fracao,
  required double altura,
  required double margem,
}) {
  final letra = MediaQuery.textScalerOf(context).scale(estilo.fontSize!);
  final aumento = math.max(1.0, letra / estilo.fontSize!);
  // O motor de texto arredonda a altura de cada linha.
  final linha = (letra * estilo.height!).ceilToDouble();
  return Size(math.min(largura - 2 * margem, largura * fracao * aumento), math.max(altura, 2 * linha));
}
