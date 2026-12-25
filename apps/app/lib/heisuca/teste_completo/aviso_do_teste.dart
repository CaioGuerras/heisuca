import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/componentes/barra_flutuante.dart';
import '../../design/forma.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import 'roteiro.dart';

/// "5 de 10 · Busca", por cima do app enquanto o teste completo roda.
///
/// Não recebe toque, para o dedo do teste chegar ao que está embaixo, e não tem movimento: desenhar quadros sem parar
/// mudaria a medida da fluidez.
class AvisoDoTeste extends StatelessWidget {
  const AvisoDoTeste({super.key, required this.roteiro});

  final Roteiro roteiro;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final segura = MediaQuery.viewPaddingOf(context);
    final teclado = MediaQuery.viewInsetsOf(context).bottom;
    // Deitado é o vídeo: em cima, o aviso não cobre a legenda.
    final deitado = MediaQuery.orientationOf(context) == Orientation.landscape;
    return IgnorePointer(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Forma.espaco4,
          segura.top + Forma.espaco3,
          Forma.espaco4,
          math.max(teclado, segura.bottom + BarraFlutuante.altura + Forma.espaco4) + Forma.espaco4,
        ),
        child: Align(
          alignment: deitado ? Alignment.topCenter : Alignment.bottomCenter,
          child: Material(
            color: tema.superficie2,
            elevation: 8,
            shape: StadiumBorder(side: BorderSide(color: tema.borda)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Forma.espaco4, Forma.espaco3, Forma.espaco4 + 4, Forma.espaco3),
              child: ListenableBuilder(
                listenable: roteiro,
                builder: (context, _) {
                  final total = roteiro.passos.length;
                  final passo = roteiro.atual + 1;
                  final texto = roteiro.fase == FaseDoRoteiro.encerrando
                      ? 'Voltando ao Início'
                      : '$passo de $total · ${roteiro.passos[roteiro.atual].nome}';
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: Forma.espaco3,
                    children: [
                      ExcludeSemantics(
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            value: passo / total,
                            strokeWidth: 2.5,
                            color: tema.acento,
                            backgroundColor: tema.borda,
                          ),
                        ),
                      ),
                      Flexible(
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            texto,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Tipo.texto(tema).copyWith(fontWeight: FontWeight.w600, height: 1.2),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
