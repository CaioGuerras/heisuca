import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/movimento.dart';
import '../../design/tema.dart';
import '../../heisuca/tv/heisuca_tv_inicio_fileiras.dart' show HeisucaTvMediaRow;

/// Dá o nó de foco da peça [chave].
typedef NoDaPeca = FocusNode Function(Object chave);

/// Uma linha de peças que o controle percorre: ← e → andam nela, e quem monta a página decide ↑ e ↓ com [entrar].
///
/// Guarda a última peça em foco, para a volta cair no mesmo lugar.
class LinhaDeFocoTv extends StatefulWidget {
  const LinhaDeFocoTv({super.key, required this.chaves, required this.construir, this.inicial, this.aoFocar});

  /// As peças, da esquerda para a direita.
  final List<Object> chaves;
  final Widget Function(BuildContext context, NoDaPeca no) construir;

  /// Onde o foco entra na primeira vez; nulo = a primeira peça.
  final Object? inicial;

  /// Recebe a posição da peça que ganhou o foco.
  final ValueChanged<int>? aoFocar;

  @override
  State<LinhaDeFocoTv> createState() => LinhaDeFocoTvState();
}

class LinhaDeFocoTvState extends State<LinhaDeFocoTv> {
  final _nos = <Object, FocusNode>{};
  late Object? _lembrada = widget.inicial;

  bool temFoco = false;

  int get _posicao => max(0, widget.chaves.indexOf(_lembrada ?? 0));

  /// Leva o foco para a peça lembrada. Falso quando não há peça.
  bool entrar() => _focar(_posicao);

  bool _focar(int i) {
    if (i < 0 || i >= widget.chaves.length) return false;
    final no = _nos[widget.chaves[i]];
    // Peça fora da tela ainda não foi montada: a tecla seguinte a alcança quando o trilho chegar lá.
    if (no?.context == null) return false;
    no!.requestFocus();
    return true;
  }

  FocusNode _no(Object chave) => _nos.putIfAbsent(chave, () {
    final no = FocusNode(debugLabel: 'ficha $chave');
    no.addListener(() {
      if (!no.hasFocus) return;
      _lembrada = chave;
      final i = widget.chaves.indexOf(chave);
      if (i >= 0) widget.aoFocar?.call(i);
    });
    return no;
  });

  KeyEventResult _teclou(FocusNode _, KeyEvent tecla) {
    if (tecla is KeyUpEvent) return KeyEventResult.ignored;
    final passo = switch (tecla.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    if (passo == 0) return KeyEventResult.ignored;
    _focar(_posicao + passo);
    return KeyEventResult.handled;
  }

  @override
  void didUpdateWidget(LinhaDeFocoTv oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.chaves.contains(_lembrada) || !temFoco) return;
    // A peça em foco saiu da linha ("Do início" some quando não há mais posição): o foco fica na linha.
    _lembrada = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) entrar();
    });
  }

  @override
  void dispose() {
    for (final no in _nos.values) {
      no.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (dentro) => temFoco = dentro,
    onKeyEvent: _teclou,
    child: widget.construir(context, _no),
  );
}

/// O título de uma seção, no mesmo tamanho das fileiras do Início e sempre claro.
class TituloDaSecaoTv extends StatelessWidget {
  const TituloDaSecaoTv(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return Semantics(
      header: true,
      child: Text(
        texto,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: HeisucaTvMediaRow.estiloDoTitulo(tema).copyWith(color: tema.texto),
      ),
    );
  }
}

/// Uma fileira da ficha: título e cartões num trilho que anda por colunas inteiras, como no Início.
class FileiraDaFichaTv extends StatefulWidget {
  const FileiraDaFichaTv({
    super.key,
    this.linha,
    this.titulo,
    required this.quantos,
    required this.largura,
    required this.vao,
    required this.altura,
    required this.margem,
    required this.cartao,
    this.inicial = 0,
    this.aVista,
    this.aoFocar,
  });

  /// Por onde a página manda o foco entrar na fileira.
  final Key? linha;
  final String? titulo;
  final int quantos;
  final double largura;
  final double vao;

  /// Altura do cartão inteiro, com o texto de baixo.
  final double altura;
  final EdgeInsets margem;
  final Widget Function(BuildContext context, int i, FocusNode no) cartao;

  /// O cartão em que a fileira abre.
  final int inicial;

  /// Falso esconde os cartões e deixa só o título. Nulo: sempre à vista.
  final ValueListenable<bool>? aVista;
  final ValueChanged<int>? aoFocar;

  @override
  State<FileiraDaFichaTv> createState() => _FileiraDaFichaTvState();
}

class _FileiraDaFichaTvState extends State<FileiraDaFichaTv> {
  ScrollController? _trilho;

  double get _passo => widget.largura + widget.vao;

  /// As três primeiras colunas não rolam: o foco anda até a terceira e, daí em diante, quem anda é o trilho.
  double _deslocamento(int i, double maximo) => min(max(0, i - 2) * _passo, max(0, maximo));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final conteudo = widget.margem.horizontal + widget.quantos * _passo - widget.vao;
    _trilho ??= ScrollController(
      initialScrollOffset: _deslocamento(widget.inicial, conteudo - MediaQuery.sizeOf(context).width),
    );
  }

  @override
  void dispose() {
    _trilho?.dispose();
    super.dispose();
  }

  void _focou(int i) {
    final trilho = _trilho;
    if (trilho != null && trilho.hasClients) {
      final destino = _deslocamento(i, trilho.position.maxScrollExtent);
      final tempo = Movimento.tempo(context, Movimento.tela);
      if (tempo == Duration.zero) {
        trilho.jumpTo(destino);
      } else {
        trilho.animateTo(destino, duration: tempo, curve: Movimento.entra);
      }
    }
    widget.aoFocar?.call(i);
  }

  Widget _surgindo(Widget cartoes) {
    final aVista = widget.aVista;
    if (aVista == null) return cartoes;
    return ValueListenableBuilder(
      valueListenable: aVista,
      builder: (context, visivel, filho) => AnimatedOpacity(
        opacity: visivel ? 1 : 0,
        duration: Movimento.tempo(context, Movimento.troca),
        curve: Movimento.padrao,
        alwaysIncludeSemantics: true,
        child: filho,
      ),
      child: cartoes,
    );
  }

  @override
  Widget build(BuildContext context) => LinhaDeFocoTv(
    key: widget.linha,
    chaves: List.generate(widget.quantos, (i) => i),
    inicial: min(widget.inicial, max(0, widget.quantos - 1)),
    aoFocar: _focou,
    construir: (context, no) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.titulo != null)
          Padding(
            padding: EdgeInsets.only(left: widget.margem.left, right: widget.margem.right, bottom: 20),
            child: TituloDaSecaoTv(widget.titulo!),
          ),
        _surgindo(
          SizedBox(
            height: widget.altura,
            child: ListView.separated(
              controller: _trilho,
              scrollDirection: Axis.horizontal,
              // O anel e a ampliação do foco passam da caixa.
              clipBehavior: Clip.none,
              physics: const ClampingScrollPhysics(),
              padding: EdgeInsets.only(left: widget.margem.left, right: widget.margem.right),
              itemCount: widget.quantos,
              separatorBuilder: (_, _) => SizedBox(width: widget.vao),
              itemBuilder: (context, i) => widget.cartao(context, i, no(i)),
            ),
          ),
        ),
      ],
    ),
  );
}
