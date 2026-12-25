import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../forma.dart';
import '../tema.dart';
import '../tipo.dart';
import 'botao.dart';

/// O topo das subtelas do celular: o botão redondo de voltar e, ao lado, o nome da tela.
///
/// [titulo] nulo deixa só o botão, para a tela que já abre com uma pergunta grande.
class TopoDeTela extends StatelessWidget {
  const TopoDeTela({super.key, this.titulo, required this.aoVoltar});

  final String? titulo;
  final VoidCallback aoVoltar;

  static const double altura = Forma.toqueMinimo + Forma.espaco2 * 2;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Forma.espaco3, vertical: Forma.espaco2),
      child: Row(
        children: [
          BotaoDeIcone(icone: Symbols.arrow_back_rounded, rotulo: 'Voltar', aoTocar: aoVoltar),
          if (titulo case final titulo?) ...[
            const SizedBox(width: Forma.espaco3),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.subtitulo(tema)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
