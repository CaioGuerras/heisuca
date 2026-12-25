import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/heisuca/teste_completo/dedo.dart';

void main() {
  Widget app(Widget filho) => MaterialApp(home: Scaffold(body: filho));
  bool alvo(Widget w) => w.key == const ValueKey('alvo');

  testWidgets('toca no que está à vista, como um dedo', (tester) async {
    var toques = 0;
    await tester.pumpWidget(
      app(
        Center(
          child: TextButton(key: const ValueKey('alvo'), onPressed: () => toques++, child: const Text('A')),
        ),
      ),
    );
    final dedo = Dedo();

    expect(dedo.tocar(dedo.achar(alvo).single), isTrue);
    await tester.pump(const Duration(seconds: 1));

    expect(toques, 1);
  });

  testWidgets('o que está coberto não recebe o toque, e o dedo avisa', (tester) async {
    var toques = 0;
    await tester.pumpWidget(
      app(
        Stack(
          children: [
            Center(
              child: TextButton(key: const ValueKey('alvo'), onPressed: () => toques++, child: const Text('A')),
            ),
            const Positioned.fill(child: ColoredBox(color: Colors.black)),
          ],
        ),
      ),
    );
    final dedo = Dedo();

    expect(dedo.alcanca(dedo.achar(alvo).single), isFalse);
    expect(dedo.tocar(dedo.achar(alvo).single), isFalse);
    await tester.pump(const Duration(seconds: 1));

    expect(toques, 0);
  });

  testWidgets('acha a fileira abaixo da dobra, mas sabe que o dedo ainda não chega nela', (tester) async {
    await tester.pumpWidget(
      app(
        const CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: 3000)),
            SliverToBoxAdapter(
              child: SizedBox(key: ValueKey('alvo'), height: 100, child: Text('A')),
            ),
          ],
        ),
      ),
    );
    final dedo = Dedo();

    expect(dedo.alcanca(dedo.achar(alvo).single), isFalse);
  });

  testWidgets('procura só dentro do que foi pedido', (tester) async {
    await tester.pumpWidget(
      app(
        const Column(
          children: [
            Card(child: Text('A')),
            Text('B'),
          ],
        ),
      ),
    );
    final dedo = Dedo();
    final cartao = dedo.achar((w) => w is Card).single;

    expect([for (final e in dedo.achar((w) => w is Text, dentroDe: cartao)) (e.widget as Text).data], ['A']);
  });

  testWidgets('não acha o que está fora de cena, como a aba escondida', (tester) async {
    await tester.pumpWidget(
      app(
        const IndexedStack(
          index: 1,
          children: [
            Text('A', key: ValueKey('alvo')),
            Text('B'),
          ],
        ),
      ),
    );

    expect(Dedo().achar(alvo), isEmpty);
  });

  testWidgets('arrastar rola a lista', (tester) async {
    final rolagem = ScrollController();
    addTearDown(rolagem.dispose);
    await tester.pumpWidget(
      app(ListView.builder(controller: rolagem, itemExtent: 100, itemCount: 100, itemBuilder: (_, i) => Text('$i'))),
    );

    final fim = Dedo().arrastar(const Offset(400, 500), const Offset(400, 100), const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await fim;

    expect(rolagem.offset, greaterThan(300));
  });

  testWidgets('o toque de verdade é percebido e não mexe no app; o do teste não conta', (tester) async {
    var toques = 0;
    var avisos = 0;
    await tester.pumpWidget(
      app(
        Center(
          child: TextButton(key: const ValueKey('alvo'), onPressed: () => toques++, child: const Text('A')),
        ),
      ),
    );
    final dedo = Dedo();
    final parar = dedo.aoToqueDeVerdade(() => avisos++);

    dedo.tocar(dedo.achar(alvo).single);
    await tester.pump(const Duration(seconds: 1));
    expect((toques, avisos), (1, 0));

    final real = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('alvo'))));
    await tester.pump(kPressTimeout);
    await real.up();
    await tester.pump(const Duration(seconds: 1));
    expect((toques, avisos), (1, 1));

    parar();
    await tester.tap(find.byKey(const ValueKey('alvo')));
    await tester.pump(const Duration(seconds: 1));
    expect((toques, avisos), (2, 1));
  });
}
