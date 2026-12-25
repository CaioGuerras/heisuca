import 'package:flutter/material.dart';

/// A cena atrás da prévia da legenda: um barqueiro na névoa, ao entardecer, em tons de tinta.
///
/// É desenho do app, e não quadro de filme: não depende de rede nem de arte de terceiros. O claro fica
/// de propósito onde a legenda cai, porque é ali que a sombra e a caixa mostram para que servem.
/// Igual em todos os temas: o vídeo também não muda com eles.
class CenaDaPrevia extends StatelessWidget {
  const CenaDaPrevia({super.key});

  static const imagem = AssetImage('assets/heisuca/cena_previa_legenda.webp');

  @override
  Widget build(BuildContext context) => const Image(
    image: imagem,
    fit: BoxFit.cover,
    width: double.infinity,
    height: double.infinity,
    excludeFromSemantics: true,
    gaplessPlayback: true,
  );
}
