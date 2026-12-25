import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/componentes/botao.dart';
import '../../design/componentes/paginacao.dart';
import '../../design/componentes/toque.dart';
import '../../design/forma.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../../design/vibracao.dart';
import '../meta_do_titulo.dart';
import 'modelo.dart';

/// O destaque no topo do Início: a arte sobe até a barra de status e se desfaz no fundo.
///
/// A página troca **só pelo dedo** (não há troca sozinha). Tocar abre o título; quem
/// toca o vídeo é o botão "Assistir".
class Destaque extends StatefulWidget {
  const Destaque({super.key, required this.titulos, required this.altura, this.aoMudar, this.aoMedirTexto});

  final List<TituloEmDestaque> titulos;
  final double altura;

  /// Avisa qual título ficou à frente (a tela usa para tingir o fundo).
  final ValueChanged<int>? aoMudar;

  /// Avisa a altura do bloco de texto (título, dados, sinopse e botão) de cada título desenhado, pela chave.
  /// Chega durante o layout: quem recebe só guarda o número.
  final void Function(String chave, double altura)? aoMedirTexto;

  /// Faixa das bolinhas, embaixo do bloco de texto.
  static const double alturaDaPaginacao = Forma.espaco6;

  /// Fração da altura que a arte ocupa; o resto é o bloco de texto sobre o fundo.
  static const double fracaoDaArte = 0.82;

  /// Onde a arte começa a se desfazer, em fração da própria altura.
  static const double inicioDoEsmaecer = 0.52;

  @override
  State<Destaque> createState() => _DestaqueState();
}

class _DestaqueState extends State<Destaque> {
  final _paginas = PageController();
  int _atual = 0;

  @override
  void didUpdateWidget(Destaque antigo) {
    super.didUpdateWidget(antigo);
    // A lista pode encolher numa atualização: volta para o primeiro em vez de mostrar página vazia.
    if (_atual >= widget.titulos.length && widget.titulos.isNotEmpty) {
      _atual = 0;
      if (_paginas.hasClients) _paginas.jumpToPage(0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.aoMudar?.call(0);
      });
    }
  }

  @override
  void dispose() {
    _paginas.dispose();
    super.dispose();
  }

  void _mudou(int indice) {
    if (indice == _atual) return;
    setState(() => _atual = indice);
    Vibracao.alternar.tocar();
    widget.aoMudar?.call(indice);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.titulos.isEmpty) return SizedBox(height: widget.altura);
    return SizedBox(
      height: widget.altura,
      child: Column(
        children: [
          Expanded(
            child: ScrollConfiguration(
              behavior: const _RolagemDoDestaque(),
              child: PageView.builder(
                controller: _paginas,
                physics: const FisicaDoDestaque(),
                itemCount: widget.titulos.length,
                onPageChanged: _mudou,
                itemBuilder: (context, i) => _Pagina(
                  key: ValueKey(widget.titulos[i].chave),
                  titulo: widget.titulos[i],
                  aoMedirTexto: widget.aoMedirTexto,
                ),
              ),
            ),
          ),
          SizedBox(
            height: Destaque.alturaDaPaginacao,
            child: Center(
              child: Paginacao(total: widget.titulos.length, atual: _atual),
            ),
          ),
        ],
      ),
    );
  }
}

/// A rolagem do destaque não depende do tema.
///
/// O comportamento padrão do Material consulta o tema; a cada troca de página o fundo muda de cor por alguns
/// quadros, o tema muda junto e o Flutter refaz a posição da rolagem a cada quadro, recalculando o alvo com a
/// velocidade do momento. Com a mola do app, que passa um pouco do alvo, o alvo virava a página seguinte e o
/// destaque varria todas as páginas sem parar, indo e voltando.
class _RolagemDoDestaque extends ScrollBehavior {
  const _RolagemDoDestaque();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const BouncingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}

/// Página a página, com mola que não oscila em volta do alvo.
///
/// Segunda proteção do mesmo defeito (ver [_RolagemDoDestaque]): mesmo que a posição seja refeita no meio do
/// movimento, a página não fica indo e voltando.
class FisicaDoDestaque extends PageScrollPhysics {
  const FisicaDoDestaque({super.parent});

  @override
  FisicaDoDestaque applyTo(ScrollPhysics? ancestor) => FisicaDoDestaque(parent: buildParent(ancestor));

  @override
  SpringDescription get spring => SpringDescription.withDampingRatio(mass: 1, stiffness: 180);
}

class _Pagina extends StatelessWidget {
  const _Pagina({super.key, required this.titulo, this.aoMedirTexto});

  final TituloEmDestaque titulo;
  final void Function(String chave, double altura)? aoMedirTexto;

  static const double _alturaDoLogo = 64;
  static const double _larguraDoLogo = 0.58;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final rotulo = [
      titulo.titulo,
      ...MetaDoTitulo.rotulos(
        nota: titulo.nota,
        anos: titulo.anos,
        generos: titulo.generos,
        classificacao: titulo.classificacao,
      ),
    ].join(', ');

    return LayoutBuilder(
      builder: (context, limites) {
        final largura = limites.maxWidth;
        final alturaDaArte = limites.maxHeight * Destaque.fracaoDaArte;
        // Com a letra do aparelho aumentada, a caixa cresce junto para o título caber em duas linhas.
        final estilo = Tipo.titulo(tema);
        final letra = MediaQuery.textScalerOf(context).scale(estilo.fontSize!);
        final aumento = math.max(1.0, letra / estilo.fontSize!);
        final tamanhoDoLogo = Size(
          math.min(largura - 2 * Forma.espaco6, largura * _larguraDoLogo * aumento),
          math.max(_alturaDoLogo, 2 * letra * estilo.height!),
        );
        final semLogo = Text(
          titulo.titulo,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: estilo,
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            // Arte e textos são uma área só de toque: abrir o título.
            Toque(
              forma: const RoundedRectangleBorder(),
              escala: 1,
              rotulo: rotulo,
              excluirSemantica: true,
              aoTocar: titulo.aoAbrir,
              aoSegurar: titulo.aoSegurar,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (titulo.arte != null)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: alturaDaArte,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        // Só o alfa conta: a arte se desfaz no fundo tingido da tela.
                        shaderCallback: (area) => LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0, Destaque.inicioDoEsmaecer, 1],
                          colors: [tema.fundo, tema.fundo, tema.fundo.withValues(alpha: 0)],
                        ).createShader(area),
                        child: titulo.arte!(context, Size(largura, alturaDaArte)),
                      ),
                    ),
                  Positioned(
                    left: Forma.espaco6,
                    right: Forma.espaco6,
                    bottom: 0,
                    child: _Medido(
                      aoMedir: (altura) => aoMedirTexto?.call(titulo.chave, altura),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.fromSize(
                            size: tamanhoDoLogo,
                            child: titulo.logo == null
                                ? Align(alignment: Alignment.bottomCenter, child: semLogo)
                                : titulo.logo!(context, tamanhoDoLogo, Center(child: semLogo)),
                          ),
                          const SizedBox(height: Forma.espaco2),
                          MetaDoTitulo(
                            nota: titulo.nota,
                            anos: titulo.anos,
                            generos: titulo.generos,
                            classificacao: titulo.classificacao,
                          ),
                          if (titulo.sinopse != null) ...[
                            const SizedBox(height: Forma.espaco2),
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '「${titulo.titulo}」 ',
                                    style: TextStyle(color: tema.texto, fontWeight: FontWeight.w700),
                                  ),
                                  TextSpan(text: titulo.sinopse),
                                ],
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Tipo.pequeno(tema),
                            ),
                          ],
                          // Lugar do botão "Assistir", que fica por cima (irmão, não filho).
                          if (titulo.aoAssistir != null) const SizedBox(height: Forma.espaco3 + Botao.altura),
                          const SizedBox(height: Forma.espaco2),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (titulo.aoAssistir != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: Forma.espaco2,
                child: Center(
                  child: Semantics(
                    container: true,
                    button: true,
                    label: 'Assistir ${titulo.titulo}',
                    excludeSemantics: true,
                    onTap: titulo.aoAssistir,
                    child: Botao(
                      rotulo: 'Assistir',
                      icone: Symbols.play_arrow_rounded,
                      vibracao: Vibracao.confirmar,
                      aoTocar: titulo.aoAssistir,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Repassa a altura do filho a cada layout.
class _Medido extends SingleChildRenderObjectWidget {
  const _Medido({required this.aoMedir, required super.child});

  final ValueChanged<double> aoMedir;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMedido(aoMedir);

  @override
  void updateRenderObject(BuildContext context, _RenderMedido renderObject) => renderObject.aoMedir = aoMedir;
}

class _RenderMedido extends RenderProxyBox {
  _RenderMedido(this.aoMedir);

  ValueChanged<double> aoMedir;

  @override
  void performLayout() {
    super.performLayout();
    aoMedir(size.height);
  }
}
