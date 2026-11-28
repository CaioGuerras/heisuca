---
name: flutter-add-widget-test
description: Escreve teste de widget no app Flutter do Heisuca (apps/app) com WidgetTester, para conferir o que a tela mostra e como responde a toque, rolagem e texto digitado. Usar quando pedirem "teste de widget", "testar a tela", "escreve um teste para esse bug", "reproduz em teste", ou antes de consertar bug de interface (o bug vira teste primeiro).
---
# Testes de widget no Flutter

Vale para o app em `apps/app`. Todo caminho abaixo é relativo a essa pasta.

## Regra do projeto

- **Bug vira teste antes do conserto.** Primeiro um teste que falha pelo motivo do bug; depois a correção; depois o
  teste passa. Teste que nunca falhou não prova nada.
- Teste novo do Heisuca fica em `test/heisuca/`. Se ele precisa entrar no portão, confira se
  `scripts/heisuca-checar.sh` já cobre a pasta (cobre `test/heisuca` inteira) antes de editar o script.
- Rode `flutter test` com o SDK Flutter local da máquina. Não instale SDK nem pacote novo para isso.

## Preparação

1. `flutter_test` já está em `dev_dependencies` do `pubspec.yaml`. Não adicione de novo.
2. Arquivo de teste fica em `test/` e termina em `_test.dart`.
3. Importe o app pelo nome do pacote (`package:heisuca/...`), não por caminho relativo.

## Peças principais

- **`WidgetTester`**: monta e mexe nos widgets no ambiente de teste. Vem pronto do `testWidgets()`.
- **`Finder`**: acha widgets (`find.text('Entrar')`, `find.byType(TextField)`, `find.byKey(const Key('entrar'))`).
- **`Matcher`**: confere o que o `Finder` achou (`findsOneWidget`, `findsNothing`, `findsNWidgets(2)`,
  `matchesGoldenFile`).

## Passo a passo

Copie a lista e marque conforme avança:

- [ ] **1. Definir o teste.** `testWidgets('descrição', (WidgetTester tester) async { ... })`.
- [ ] **2. Montar o widget.** `await tester.pumpWidget(...)`. Envolva em `MaterialApp` (ou `Directionality`) quando o
      widget precisa de tema ou direção do texto. Use o tema real do Heisuca quando a cor ou o tamanho importam.
- [ ] **3. Achar os elementos.** Crie os `Finder` dos alvos.
- [ ] **4. Conferir o estado inicial.** `expect(finder, matcher)`.
- [ ] **5. Simular a ação.** Toque, arrasto ou texto (`await tester.tap(botao)`).
- [ ] **6. Reconstruir a árvore.** `await tester.pump()` ou `await tester.pumpAndSettle()`.
- [ ] **7. Conferir o estado novo.** `expect()` depois da ação.
- [ ] **8. Rodar.** `flutter test test/heisuca/<arquivo>_test.dart`.
- [ ] **9. Repetir.** Leia a saída → ache o matcher que falhou → ajuste o widget ou a asserção → rode de novo até
      passar. Se mudou o widget, rode também o portão (`scripts/heisuca-checar.sh`) antes de entregar.

## Qual chamada usar

- **Tela estática:** um `pumpWidget()` e logo os `expect()`.
- **Mudança de estado comum (toque):** `await tester.tap(finder)` e depois `await tester.pump()` (um quadro).
- **Animação, transição ou atualização assíncrona:** dispare a ação (por exemplo
  `await tester.drag(finder, const Offset(500, 0))`) e chame `await tester.pumpAndSettle()`, que repete quadros até não
  haver mais nenhum agendado. Animação infinita (carregando, brilho) nunca assenta: use `pump(Duration(...))`.
- **Texto digitado:** `await tester.enterText(campo, 'texto')`.
- **Item em lista longa ou dinâmica:** `await tester.scrollUntilVisible(item, 500.0, scrollable: lista)` antes de
  interagir, para o item existir na árvore.
- **Controle remoto (TV):** `await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown)` e confira quem tem o foco
  (`FocusManager.instance.primaryFocus`).

## Casos que o Heisuca sempre testa

- **Letra 200 %:** envolva em `MediaQuery` com `textScaler: TextScaler.linear(2)` e confira que nada estoura
  (`expect(tester.takeException(), isNull)`).
- **Tela pequena:** `tester.view.physicalSize = const Size(360, 640)` e `tester.view.devicePixelRatio = 1`, com
  `addTearDown(tester.view.reset)`.
- **Estado vazio, erro e carregando**, além do caso feliz.

## Exemplo

Widget (`lib/exemplo/lista_tarefas.dart`):

```dart
import 'package:flutter/material.dart';

class ListaTarefas extends StatefulWidget {
  const ListaTarefas({super.key});

  @override
  State<ListaTarefas> createState() => _ListaTarefasState();
}

class _ListaTarefasState extends State<ListaTarefas> {
  final tarefas = <String>[];
  final controller = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            TextField(controller: controller),
            Expanded(
              child: ListView.builder(
                itemCount: tarefas.length,
                itemBuilder: (context, index) {
                  final tarefa = tarefas[index];
                  return Dismissible(
                    key: Key('$tarefa$index'),
                    onDismissed: (_) => setState(() => tarefas.removeAt(index)),
                    child: ListTile(title: Text(tarefa)),
                  );
                },
              ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () {
            setState(() {
              tarefas.add(controller.text);
              controller.clear();
            });
          },
          child: const Icon(Icons.add),
        ),
      ),
    );
  }
}
```

Teste (`test/heisuca/lista_tarefas_test.dart`):

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/exemplo/lista_tarefas.dart';

void main() {
  testWidgets('Adiciona e remove uma tarefa', (WidgetTester tester) async {
    // 1. Monta o widget
    await tester.pumpWidget(const ListaTarefas());

    // 2. Estado inicial
    expect(find.byType(ListTile), findsNothing);

    // 3. Digita no campo
    await tester.enterText(find.byType(TextField), 'Comprar pipoca');

    // 4. Toca no botão de adicionar
    await tester.tap(find.byType(FloatingActionButton));

    // 5. Reconstrói com o estado novo
    await tester.pump();

    // 6. A tarefa apareceu
    expect(find.text('Comprar pipoca'), findsOneWidget);

    // 7. Arrasta para dispensar
    await tester.drag(find.byType(Dismissible), const Offset(500, 0));

    // 8. Espera a animação de saída terminar
    await tester.pumpAndSettle();

    // 9. A tarefa sumiu
    expect(find.text('Comprar pipoca'), findsNothing);
  });
}
```
