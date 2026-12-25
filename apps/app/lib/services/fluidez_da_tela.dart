import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Conta como a tela do app se comportou desde que abriu: quantos quadros passaram do tempo e quantas travadas a
/// pessoa viu.
///
/// Fica só na memória, sem guardar quadro por quadro. Só sai do aparelho dentro do diagnóstico que a pessoa manda.
/// Para medir um trecho com percentis, use `HeisucaFrameMeasurement`.
class FluidezDaTela {
  FluidezDaTela();

  static final instance = FluidezDaTela();

  /// A partir daqui a parada é vista por qualquer pessoa.
  static const travada = Duration(milliseconds: 100);

  int _quadros = 0;
  int _atrasados = 0;
  int _travadas = 0;
  Duration _pior = Duration.zero;
  num _hz = 0;
  bool _ligada = false;

  int get quadros => _quadros;
  int get atrasados => _atrasados;
  int get travadas => _travadas;

  /// Passa a ouvir os quadros do Flutter. Chamar de novo não conta em dobro.
  void ligar() {
    if (_ligada) return;
    _ligada = true;
    SchedulerBinding.instance.addTimingsCallback(_aoMedir);
  }

  /// Para de ouvir. O que já foi contado continua aqui.
  void desligar() {
    if (!_ligada) return;
    _ligada = false;
    SchedulerBinding.instance.removeTimingsCallback(_aoMedir);
  }

  void _aoMedir(List<FrameTiming> tempos) {
    final hz = PlatformDispatcher.instance.implicitView?.display.refreshRate ?? 0;
    for (final t in tempos) {
      // Montar e desenhar correm em paralelo: atrasa quem demora mais, não a soma.
      somar(t.buildDuration > t.rasterDuration ? t.buildDuration : t.rasterDuration, hz: hz);
    }
  }

  /// [hz] é a taxa da tela; sem uma taxa válida, vale 60.
  void somar(Duration tempo, {required num hz}) {
    _hz = hz.isFinite && hz > 0 ? hz : 60;
    _quadros++;
    if (tempo.inMicroseconds > 1000000 / _hz) _atrasados++;
    if (tempo > travada) _travadas++;
    _pior = Duration(microseconds: math.max(_pior.inMicroseconds, tempo.inMicroseconds));
  }

  String descrever() {
    if (_quadros == 0) return 'Fluidez da tela: sem medição';
    final parte = (100 * _atrasados / _quadros).toStringAsFixed(1).replaceAll('.', ',');
    return 'Fluidez da tela: $_quadros quadros a ${_hz.round()} Hz, $parte % atrasados, '
        '$_travadas travadas (mais de ${travada.inMilliseconds} ms), pior ${_pior.inMilliseconds} ms';
  }
}
