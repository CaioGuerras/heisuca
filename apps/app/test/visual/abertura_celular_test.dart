import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/heisuca/abertura_celular/cena_da_abertura.dart';

import 'heisuca_snapshot.dart';

/// Fotos da abertura nos mesmos instantes da prova aprovada, para comparar lado a lado.
void main() {
  Future<void> fotografar(WidgetTester tester, String nome, Size tela, {required bool curta, required double t}) async {
    await heisucaLoadFonts();
    tester.view
      ..physicalSize = tela * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final cena = CenaDaAbertura(tela, 2, curta: curta);
    addTearDown(cena.dispose);
    await tester.pumpWidget(RepaintBoundary(child: CustomPaint(painter: _Quadro(cena, t))));
    await expectLater(find.byType(CustomPaint), matchesGoldenFile('out/abertura_$nome.png'));
  }

  const celular = Size(390, 844);
  for (final (curta, instantes) in [
    (true, [.1, .4, .8, 1.2, 9.0]),
    (false, [.3, 1.0, 1.6, 2.3, 3.0, 9.0]),
  ]) {
    for (final t in instantes) {
      final nome = '${curta ? 'curta' : 'longa'}-${t == 9 ? '9' : t}';
      testWidgets('abertura $nome', (tester) async {
        await fotografar(tester, nome, celular, curta: curta, t: t);
      }, skip: !heisucaSnapshotEnabled);
    }
  }
  for (final (nome, tela) in [
    ('deitado', const Size(844, 390)),
    ('tablet', const Size(800, 1280)),
    ('pequeno', const Size(360, 640)),
  ]) {
    testWidgets('abertura no $nome', (tester) async {
      await fotografar(tester, '$nome-porta', tela, curta: false, t: 1.6);
      await fotografar(tester, '$nome-fim', tela, curta: false, t: 9);
    }, skip: !heisucaSnapshotEnabled);
  }
}

class _Quadro extends CustomPainter {
  _Quadro(this.cena, this.t);
  final CenaDaAbertura cena;
  final double t;

  @override
  void paint(Canvas canvas, Size size) => cena.pintar(canvas, t, t);

  @override
  bool shouldRepaint(_Quadro antigo) => antigo.t != t || antigo.cena != cena;
}
