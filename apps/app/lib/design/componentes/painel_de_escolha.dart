import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../forma.dart';
import '../movimento.dart';
import '../tema.dart';
import '../tipo.dart';

/// Uma opção do [escolherEmPainel].
@immutable
class OpcaoDoPainel<T> {
  const OpcaoDoPainel({required this.valor, required this.titulo, this.detalhe, this.leitura, this.chave});

  final T valor;

  /// A chave da linha. Sem ela, vale o próprio [valor].
  final Key? chave;
  final String titulo;
  final String? detalhe;

  /// O que o leitor de tela fala, quando o texto da tela não basta.
  final String? leitura;
}

/// A escolha de um valor no celular: um painel que sobe de baixo, com a opção de agora marcada.
///
/// Devolve a opção (e não o valor) para que "nenhum" (valor nulo) seja diferente de fechar sem escolher.
Future<OpcaoDoPainel<T>?> escolherEmPainel<T>(
  BuildContext context, {
  required String titulo,
  required List<OpcaoDoPainel<T>> opcoes,
  required T atual,
}) {
  final tema = TemaHeisuca.de(context);
  return showModalBottomSheet<OpcaoDoPainel<T>>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: tema.superficie,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Forma.raioGrande))),
    clipBehavior: Clip.antiAlias,
    sheetAnimationStyle: Movimento.reduzido(context) ? AnimationStyle.noAnimation : null,
    builder: (_) => _Painel<T>(tema: tema, titulo: titulo, opcoes: opcoes, atual: atual),
  );
}

class _Painel<T> extends StatelessWidget {
  const _Painel({required this.tema, required this.titulo, required this.opcoes, required this.atual});

  /// O tema de quem abriu.
  final TemaHeisuca tema;
  final String titulo;
  final List<OpcaoDoPainel<T>> opcoes;
  final T atual;

  /// Acima disto a lista é longa (idiomas): o painel monta só o que aparece.
  static const _listaLonga = 14;

  @override
  Widget build(BuildContext context) {
    final folga = math.max(MediaQuery.viewPaddingOf(context).bottom, Forma.espaco3);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.82),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Forma.espaco4, Forma.espaco4, Forma.espaco4, Forma.espaco2),
            child: Semantics(header: true, child: Text(titulo, style: Tipo.subtitulo(tema))),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: opcoes.length <= _listaLonga,
              padding: EdgeInsets.only(bottom: folga),
              itemCount: opcoes.length,
              itemBuilder: (context, i) => _opcao(context, opcoes[i]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _opcao(BuildContext context, OpcaoDoPainel<T> opcao) {
    final marcada = opcao.valor == atual;
    void escolher() => Navigator.of(context).pop(opcao);
    return Semantics(
      key: opcao.chave ?? ValueKey(opcao.valor),
      button: true,
      checked: marcada,
      inMutuallyExclusiveGroup: true,
      label: opcao.leitura ?? [opcao.titulo, ?opcao.detalhe].join(', '),
      excludeSemantics: true,
      onTap: escolher,
      child: InkWell(
        onTap: escolher,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Forma.toqueMinimo),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Forma.espaco4, vertical: 10),
            child: Row(
              spacing: Forma.espaco3,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        opcao.titulo,
                        style: Tipo.texto(tema).copyWith(fontWeight: marcada ? FontWeight.w600 : null),
                      ),
                      if (opcao.detalhe case final detalhe?)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(detalhe, style: Tipo.pequeno(tema).copyWith(fontSize: 13)),
                        ),
                    ],
                  ),
                ),
                if (marcada) Icon(Symbols.check_rounded, size: 22, color: tema.acento),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
