import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../design/forma.dart';
import '../design/tema.dart';

/// Área de uma tela com véu no topo: escuta a rolagem vertical da lista e avisa o [VeuDoTopo]
/// de dentro quando o conteúdo passa por baixo dos botões do topo.
///
/// Envolve o [Stack] da tela (a lista e o véu ficam dentro dele). [limite] é quantos pixels a lista
/// pode rolar antes de o conteúdo chegar aos botões: na Início, o destaque fica por baixo de propósito
/// (os botões são feitos para ficar sobre a arte), então o limite é onde o texto do destaque começa.
class AreaDoVeu extends StatefulWidget {
  const AreaDoVeu({super.key, this.limite = 0, this.limiteAoRolar, required this.child});

  final double limite;

  /// No lugar de [limite] quando ele depende do que está desenhado: é lido a cada aviso de rolagem.
  final double Function()? limiteAoRolar;
  final Widget child;

  @override
  State<AreaDoVeu> createState() => _AreaDoVeuState();
}

class _AreaDoVeuState extends State<AreaDoVeu> {
  final _forca = ValueNotifier(0.0);
  double _rolado = 0;

  @override
  void didUpdateWidget(AreaDoVeu antiga) {
    super.didUpdateWidget(antiga);
    // O limite pode ter mudado com a lista parada (outro destaque, letra maior). Ele depende do que
    // está desenhado, então só dá para ler depois do layout.
    _medirDepoisDoLayout();
  }

  void _medirDepoisDoLayout() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _medir();
  });

  @override
  void dispose() {
    _forca.dispose();
    super.dispose();
  }

  /// A barra acompanha o dedo: começa a surgir [VeuDoTopo.entrada] antes de o conteúdo chegar aos
  /// botões e está inteira quando ele chega. Por tempo, ela atrasava e o texto passava por baixo.
  void _medir() {
    final limite = math.max(0.0, widget.limiteAoRolar?.call() ?? widget.limite);
    final comeco = math.max(0.0, limite - VeuDoTopo.entrada);
    // Sem limite, o conteúdo já descansa embaixo dos botões: a barra surge no começo da rolagem.
    final fim = math.max(limite, comeco + VeuDoTopo.entradaMinima);
    _forca.value = ((_rolado - comeco) / (fim - comeco)).clamp(0.0, 1.0);
  }

  bool _rolou(int profundidade, ScrollMetrics lista) {
    // Só a lista principal: as fileiras horizontais e listas internas não contam.
    if (profundidade == 0 && lista.axis == Axis.vertical) {
      _rolado = lista.pixels;
      // Quando a lista muda de tamanho (a tela girou, o conteúdo chegou), a rolagem avisa no meio do
      // layout, e ali não dá para pedir outro desenho. No dedo, a barra responde no mesmo quadro.
      if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        _medirDepoisDoLayout();
      } else {
        _medir();
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(
    onNotification: (aviso) => _rolou(aviso.depth, aviso.metrics),
    // Lista parada que encolhe volta ao topo sem aviso de rolagem: só o tamanho dela avisa.
    child: NotificationListener<ScrollMetricsNotification>(
      onNotification: (aviso) => _rolou(aviso.depth, aviso.metrics),
      child: _ForcaDoVeu(notifier: _forca, child: widget.child),
    ),
  );
}

/// Quanto da barra aparece agora: 0 = nada, 1 = inteira.
class _ForcaDoVeu extends InheritedNotifier<ValueNotifier<double>> {
  const _ForcaDoVeu({required super.notifier, required super.child});
}

/// Véu no tom do papel atrás da barra de status, para as horas e os ícones se lerem sobre a arte.
///
/// Vai dentro de um [Stack], por cima da lista. Não recebe toque. Dentro de uma [AreaDoVeu], vira
/// barra (papel quase opaco com desfoque, cobrindo também a pílula do perfil e a busca) quando o
/// conteúdo rola por baixo do topo; sem ela, fica só o degradê da barra de status.
class VeuDoTopo extends StatelessWidget {
  const VeuDoTopo({super.key});

  static const double opacidade = 0.55;

  /// Opacidade do papel quando o véu vira barra: o texto que passa por baixo não compete com a pílula.
  static const double opacidadeDaBarra = 0.86;

  static const double desfoque = 24;

  /// Quantos pixels de rolagem a barra leva para surgir.
  static const double entrada = 32;
  static const double entradaMinima = 16;

  /// Faixa abaixo dos botões onde a barra se desfaz, para não terminar num corte seco.
  static const double borda = Forma.espaco6;

  /// Altura da barra: a barra de status mais a fileira da pílula e da busca.
  static double alturaDaBarra(BuildContext context) =>
      MediaQuery.paddingOf(context).top + Forma.espaco2 + Forma.toqueMinimo + Forma.espaco2;

  /// Quanto da barra está na tela, para os testes.
  @visibleForTesting
  static double forcaNaTela(BuildContext context) => _forca(context) ?? 0;

  static double? _forca(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ForcaDoVeu>()?.notifier?.value;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final degrade = IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              tema.fundo.withValues(alpha: opacidade),
              tema.fundo.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
    final alturaDoDegrade = MediaQuery.paddingOf(context).top + Forma.espaco6;
    final forca = _forca(context);
    if (forca == null) {
      return Positioned(top: 0, left: 0, right: 0, height: alturaDoDegrade, child: degrade);
    }
    final altura = alturaDaBarra(context);
    final papel = opacidadeDaBarra * forca;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: altura + borda,
      child: IgnorePointer(
        child: Stack(
          children: [
            Positioned(top: 0, left: 0, right: 0, height: alturaDoDegrade, child: degrade),
            // A força entra no desfoque e na cor, e não num Opacity em volta: dentro dele o
            // desfoque não enxerga a tela e só apareceria no último quadro.
            if (forca > 0) ...[
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: altura,
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: desfoque * forca, sigmaY: desfoque * forca),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0, altura / (altura + borda), (altura + borda / 2) / (altura + borda), 1],
                      colors: [
                        tema.fundo.withValues(alpha: papel),
                        tema.fundo.withValues(alpha: papel),
                        tema.fundo.withValues(alpha: papel * 0.4),
                        tema.fundo.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
