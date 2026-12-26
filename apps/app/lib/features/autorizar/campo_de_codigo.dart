import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/forma.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import 'autorizar.dart';

/// As seis casas do código, em dois grupos de três, como ele aparece na TV.
///
/// Quem recebe o teclado, o colar e o leitor de tela é um campo só, transparente, por cima do desenho.
class CampoDeCodigo extends StatelessWidget {
  const CampoDeCodigo({
    super.key,
    required this.controle,
    required this.foco,
    required this.rotulo,
    required this.aoMudar,
    this.ativo = true,
    this.focoInicial = false,
  });

  final TextEditingController controle;
  final FocusNode foco;
  final String rotulo;
  final VoidCallback aoMudar;

  /// Falso durante o envio: o teclado fica, mas os números não mudam.
  final bool ativo;
  final bool focoInicial;

  static const double _larguraMaxima = 420;
  static const double _altura = 64;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _larguraMaxima),
      child: SizedBox(
        height: _altura,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(
              child: ListenableBuilder(
                listenable: Listenable.merge([controle, foco]),
                builder: (context, _) => Row(
                  children: [
                    for (var i = 0; i < casasDoCodigo; i++) ...[
                      if (i > 0) SizedBox(width: i == casasDoCodigo ~/ 2 ? 20 : Forma.espaco2),
                      Expanded(
                        child: _Casa(
                          numero: i < controle.text.length ? controle.text[i] : '',
                          daVez: foco.hasFocus && i == controle.text.length,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            MergeSemantics(
              child: Semantics(
                label: rotulo,
                child: TextField(
                  controller: controle,
                  focusNode: foco,
                  autofocus: focoInicial,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autocorrect: false,
                  enableSuggestions: false,
                  showCursor: false,
                  expands: true,
                  maxLines: null,
                  inputFormatters: [TextInputFormatter.withFunction(_soOCodigo)],
                  onChanged: (_) => aoMudar(),
                  style: const TextStyle(color: Colors.transparent, fontSize: 20),
                  decoration: const InputDecoration(
                    filled: false,
                    isCollapsed: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  TextEditingValue _soOCodigo(TextEditingValue antes, TextEditingValue depois) {
    if (!ativo) return antes;
    var numeros = soNumeros(depois.text);
    // Um código inteiro colado depois do que já estava nas casas vale no lugar dele.
    if (depois.text.startsWith(antes.text)) {
      final colado = soNumeros(depois.text.substring(antes.text.length));
      if (colado.length >= casasDoCodigo) numeros = colado;
    }
    final codigo = numeros.length > casasDoCodigo ? numeros.substring(0, casasDoCodigo) : numeros;
    return TextEditingValue(
      text: codigo,
      selection: TextSelection.collapsed(offset: codigo.length),
    );
  }
}

class _Casa extends StatelessWidget {
  const _Casa({required this.numero, required this.daVez});

  final String numero;

  /// É aqui que entra o próximo número.
  final bool daVez;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: tema.superficie,
        shape: Forma.superelipse(12, lado: BorderSide(color: daVez ? tema.acento : tema.borda, width: 1.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: Forma.espaco1),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            numero,
            style: Tipo.titulo(
              tema,
            ).copyWith(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: 0, fontFeatures: Tipo.algarismos),
          ),
        ),
      ),
    );
  }
}
