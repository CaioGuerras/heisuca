import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/componentes/botao.dart';
import '../../design/componentes/topo_de_tela.dart';
import '../../design/forma.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import 'roteiro.dart';

/// O resultado do teste completo. Nada sai do aparelho sozinho: a pessoa copia e manda a quem quiser.
///
/// Fecha com `true` quando ela pede outro teste.
class ResultadoDoTeste extends StatefulWidget {
  const ResultadoDoTeste({super.key, required this.roteiro, required this.descrever});

  final Roteiro roteiro;
  final Future<String> Function() descrever;

  @override
  State<ResultadoDoTeste> createState() => _ResultadoDoTesteState();
}

class _ResultadoDoTesteState extends State<ResultadoDoTeste> {
  bool _copiado = false;

  Future<void> _copiar() async {
    String aparelho;
    try {
      aparelho = (await widget.descrever()).trim();
    } catch (_) {
      aparelho = 'Aparelho: não foi possível ler';
    }
    await Clipboard.setData(ClipboardData(text: '$aparelho\n\n${widget.roteiro.relatorio()}'));
    if (mounted) setState(() => _copiado = true);
  }

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final roteiro = widget.roteiro;
    final botoes = Padding(
      padding: const EdgeInsets.fromLTRB(Forma.espaco6, Forma.espaco3, Forma.espaco6, Forma.espaco4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Forma.espaco3,
        children: [
          Botao(rotulo: _copiado ? 'Resultado copiado' : 'Copiar resultado', expandido: true, aoTocar: _copiar),
          Botao(
            rotulo: 'Testar de novo',
            tipo: TipoDeBotao.secundario,
            expandido: true,
            aoTocar: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    // Deitado sobra pouca altura: os botões rolam com a lista em vez de tomar o lugar dela.
    final baixa = MediaQuery.sizeOf(context).height < 480;
    return Scaffold(
      backgroundColor: tema.fundo,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TopoDeTela(aoVoltar: () => Navigator.of(context).pop()),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(Forma.espaco6, Forma.espaco2, Forma.espaco6, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(header: true, child: Text(roteiro.resumo, style: Tipo.titulo(tema))),
                              const SizedBox(height: Forma.espaco1),
                              Text('Levou ${_tempo(roteiro.duracao)}', style: Tipo.pequeno(tema)),
                              if (!roteiro.encerrouBem) ...[
                                const SizedBox(height: Forma.espaco3),
                                Text(
                                  'O app não voltou ao normal sozinho. Feche o Heisuca e abra de novo.',
                                  style: Tipo.texto(tema).copyWith(color: tema.aviso),
                                ),
                              ],
                              const SizedBox(height: Forma.espaco4),
                              for (final r in roteiro.resultados) _Linha(r),
                            ],
                          ),
                        ),
                        if (baixa) botoes,
                      ],
                    ),
                  ),
                ),
                if (!baixa) botoes,
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _tempo(Duration d) {
    final minutos = d.inMinutes;
    final segundos = d.inSeconds % 60;
    return [if (minutos > 0) '$minutos min', if (segundos > 0 || minutos == 0) '$segundos s'].join(' ');
  }
}

class _Linha extends StatelessWidget {
  const _Linha(this.resultado);

  final ResultadoDoPasso resultado;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final (icone, cor, estado) = switch (resultado.estado) {
      EstadoDoPasso.passou => (Symbols.check_rounded, tema.sucesso, 'Deu certo'),
      EstadoDoPasso.falhou => (Symbols.close_rounded, tema.erro, 'Falhou'),
      EstadoDoPasso.pulado => (Symbols.remove_rounded, tema.texto2, 'Pulado'),
      EstadoDoPasso.naoRodou || EstadoDoPasso.rodando => (Symbols.remove_rounded, tema.texto2, 'Não rodou'),
    };
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Forma.espaco2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Forma.espaco3,
          children: [
            Icon(icone, size: 22, color: cor, semanticLabel: estado),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(resultado.nome, style: Tipo.texto(tema)),
                  for (final frase in [
                    ?resultado.motivo,
                    if (resultado.notas.isNotEmpty) resultado.notas.join(', '),
                    ...resultado.soNaTela,
                  ])
                    Text('${frase[0].toUpperCase()}${frase.substring(1)}', style: Tipo.pequeno(tema)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
