import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// O dedo do teste completo: acha o que está na tela e toca de verdade, pelo mesmo caminho de um toque da pessoa.
///
/// Se algo cobre o botão, o toque não chega, e o teste percebe o defeito que a pessoa perceberia.
class Dedo {
  /// Número que separa o toque do teste do toque da pessoa.
  static const _aparelho = 0x4845;

  static int _proximo = 1 << 30;

  /// Tudo o que está em cena e passa em [serve], na ordem da árvore. Abas e páginas escondidas ficam de fora; o que
  /// só está abaixo da dobra entra, porque a pessoa chega nele rolando. Com [dentroDe], procura só ali.
  List<Element> achar(bool Function(Widget w) serve, {Element? dentroDe}) {
    final achados = <Element>[];
    void visitar(Element e) {
      if (serve(e.widget)) achados.add(e);
      // A área de rolagem diz que o que está abaixo da dobra "não está em cena".
      e.widget is Viewport ? e.visitChildren(visitar) : e.debugVisitOnstageChildren(visitar);
    }

    (dentroDe ?? WidgetsBinding.instance.rootElement)?.debugVisitOnstageChildren(visitar);
    return achados;
  }

  /// Um toque no meio de [e] chega até ele agora.
  bool alcanca(Element e) => _ponto(e) != null;

  /// Toca no meio de [e]. Devolve `false`, sem tocar, quando algo o cobre ou ele está fora da tela.
  bool tocar(Element e) {
    final ponto = _ponto(e);
    if (ponto == null) return false;
    final vista = View.of(e).viewId;
    final toque = _proximo++;
    _mandar(PointerDownEvent(viewId: vista, pointer: toque, device: _aparelho, position: ponto));
    _mandar(PointerUpEvent(viewId: vista, pointer: toque, device: _aparelho, position: ponto));
    return true;
  }

  /// Arrasta de [de] até [ate], um passo por quadro, durante [tempo].
  Future<void> arrastar(Offset de, Offset ate, Duration tempo) async {
    final vista = WidgetsBinding.instance.platformDispatcher.implicitView!.viewId;
    final toque = _proximo++;
    var ultimo = de;
    Duration? inicio;
    var agora = Duration.zero;
    _mandar(PointerDownEvent(viewId: vista, pointer: toque, device: _aparelho, position: de));
    while (agora < tempo) {
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
      final quadro = WidgetsBinding.instance.currentSystemFrameTimeStamp;
      inicio ??= quadro;
      agora = quadro - inicio;
      final parte = (agora.inMicroseconds / tempo.inMicroseconds).clamp(0.0, 1.0);
      final ponto = Offset.lerp(de, ate, parte)!;
      if (ponto == ultimo) continue;
      _mandar(
        PointerMoveEvent(
          viewId: vista,
          timeStamp: agora,
          pointer: toque,
          device: _aparelho,
          position: ponto,
          delta: ponto - ultimo,
        ),
      );
      ultimo = ponto;
    }
    _mandar(PointerUpEvent(viewId: vista, timeStamp: agora, pointer: toque, device: _aparelho, position: ultimo));
  }

  /// Chama [avisar] quando a pessoa toca na tela e cancela esse toque, para ele não abrir nada por engano.
  /// Devolve como parar de ouvir.
  VoidCallback aoToqueDeVerdade(VoidCallback avisar) {
    void ouvir(PointerEvent evento) {
      if (evento is! PointerDownEvent || evento.device == _aparelho) return;
      GestureBinding.instance.cancelPointer(evento.pointer);
      avisar();
    }

    GestureBinding.instance.pointerRouter.addGlobalRoute(ouvir);
    return () => GestureBinding.instance.pointerRouter.removeGlobalRoute(ouvir);
  }

  void _mandar(PointerEvent evento) => GestureBinding.instance.handlePointerEvent(evento);

  Offset? _ponto(Element e) {
    if (!e.mounted) return null;
    final caixa = e.renderObject;
    if (caixa is! RenderBox || !caixa.attached || !caixa.hasSize || caixa.size.isEmpty) return null;
    final meio = caixa.localToGlobal(caixa.size.center(Offset.zero));
    final resultado = HitTestResult();
    WidgetsBinding.instance.hitTestInView(resultado, meio, View.of(e).viewId);
    return resultado.path.any((p) => p.target == caixa) ? meio : null;
  }
}
