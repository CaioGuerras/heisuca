---
name: flutter-fix-layout-issues
description: Corrige erro de layout no app Flutter do Heisuca (apps/app) - estouro, restrição sem limite, ParentData no lugar errado. Usar quando aparecer "RenderFlex overflowed", "Vertical viewport was given unbounded height", "InputDecorator cannot have an unbounded width", "RenderBox was not laid out", faixas amarelas e pretas na tela, ou quando a tela quebra com letra grande ou em tela pequena.
---
# Corrigir erro de layout no Flutter

Vale para o app em `apps/app`.

## Diagnóstico

A regra do layout do Flutter: **as restrições descem, os tamanhos sobem, o pai define a posição.** O erro aparece quando
essa negociação falha, quase sempre por restrição sem limite ou filho sem restrição.

Assinaturas de erro:

- **"Vertical viewport was given unbounded height"**: widget rolável (`ListView`, `GridView`) dentro de pai vertical
  sem limite (`Column`). O pai oferece altura infinita e o filho tenta crescer até o infinito.
- **"An InputDecorator...cannot have an unbounded width"**: `TextField` ou `TextFormField` dentro de pai horizontal sem
  limite (`Row`). O campo tenta medir a largura a partir de espaço infinito.
- **"RenderFlex overflowed"**: filho de `Row` ou `Column` pede mais espaço do que o pai deu. Na tela aparecem as faixas
  amarelas e pretas.
- **"Incorrect use of ParentData widget"**: um `ParentDataWidget` não é filho direto do ancestral exigido (`Expanded`
  fora de um `Flex`, `Positioned` fora de um `Stack`).
- **"RenderBox was not laid out"**: efeito em cascata. Ignore e suba no stack trace até a violação principal
  (normalmente altura ou largura sem limite).

## Passo a passo

Copie a lista e marque conforme avança:

- [ ] **Reproduzir em teste antes de mexer** (regra do projeto: bug vira teste). Um teste de widget que monta a tela e
      falha com `expect(tester.takeException(), isNull)` serve; veja a skill `flutter-add-widget-test`.
- [ ] Achar a mensagem principal (rodando em debug ou na saída do teste), ignorando os "RenderBox was not laid out".
- [ ] Aplicar a correção conforme o erro:
  - **"Vertical viewport was given unbounded height"**: envolva o rolável em `Expanded` para ocupar o espaço que sobra,
    ou em `SizedBox` para dar altura fixa.
  - **"An InputDecorator...cannot have an unbounded width"**: envolva o `TextField`/`TextFormField` em `Expanded` ou
    `Flexible`.
  - **"RenderFlex overflowed"**: restrinja o filho que estoura com `Expanded` (força a caber) ou `Flexible` (deixa ficar
    menor que o espaço dado). Texto dentro dele precisa de `maxLines` e `overflow` quando não pode quebrar linha.
  - **"Incorrect use of ParentData widget"**: mova o widget para ser filho direto do pai exigido. `Expanded`/`Flexible`
    direto em `Row`/`Column`/`Flex`; `Positioned` direto em `Stack`.
- [ ] Hot reload (ou rodar o teste de novo).
- [ ] Validar: a tela vermelha/cinza de erro ou as faixas sumiram? Se surgiu erro novo de layout, repita a lista.
- [ ] Rodar os casos fixos abaixo antes de entregar.

## Casos que toda correção de layout passa

Uma tela que só funciona no tamanho em que foi desenhada não está corrigida. Confira em teste:

- **Letra 200 %:** `MediaQuery` com `textScaler: TextScaler.linear(2)`.
- **Tela pequena:** `tester.view.physicalSize = const Size(360, 640)`, `tester.view.devicePixelRatio = 1` e
  `addTearDown(tester.view.reset)`.
- **Texto longo** (título com 80+ caracteres, nome de série comprido) e **texto vazio**.
- **TV:** tela larga (1920 × 1080) com o anel de foco visível; o anel não pode ser cortado pelo pai.

Não esconda o estouro com `ClipRect`, `SingleChildScrollView` em volta da tela inteira ou tamanho fixo pequeno: isso
é remendo. Corrija a restrição.

## Exemplos

### Altura sem limite (ListView dentro de Column)

Erro:
```dart
// Lança "Vertical viewport was given unbounded height"
Column(
  children: <Widget>[
    const Text('Cabeçalho'),
    ListView(
      children: const <Widget>[
        ListTile(title: Text('Item 1')),
        ListTile(title: Text('Item 2')),
      ],
    ),
  ],
)
```

Corrigido:
```dart
// Expanded limita a altura da ListView ao espaço que sobra na Column
Column(
  children: <Widget>[
    const Text('Cabeçalho'),
    Expanded(
      child: ListView(
        children: const <Widget>[
          ListTile(title: Text('Item 1')),
          ListTile(title: Text('Item 2')),
        ],
      ),
    ),
  ],
)
```

### Largura sem limite (TextField dentro de Row)

Erro:
```dart
// Lança "An InputDecorator...cannot have an unbounded width"
Row(
  children: [
    const Icon(Icons.search),
    TextField(),
  ],
)
```

Corrigido:
```dart
// Expanded limita a largura do TextField ao espaço que sobra na Row
Row(
  children: [
    const Icon(Icons.search),
    Expanded(
      child: TextField(),
    ),
  ],
)
```

### Estouro de RenderFlex

Erro:
```dart
// Lança "A RenderFlex overflowed by X pixels on the right"
Row(
  children: [
    const Icon(Icons.info),
    const Text('Um texto bem comprido que com certeza passa da largura da tela e causa o erro de RenderFlex.'),
  ],
)
```

Corrigido:
```dart
// Expanded força o Text a quebrar linha dentro do espaço disponível
Row(
  children: [
    const Icon(Icons.info),
    Expanded(
      child: const Text('Um texto bem comprido que com certeza passa da largura da tela e causa o erro de RenderFlex.'),
    ),
  ],
)
```
