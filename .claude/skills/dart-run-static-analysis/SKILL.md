---
name: dart-run-static-analysis
description: Roda a análise estática do app Flutter do Heisuca (apps/app) com `flutter analyze`/`dart analyze` e aplica `dart fix` só depois de revisar o diff. Usar quando pedirem "rodar o analyze", "lint", "análise estática", "dart fix", "warnings do Dart", antes de commit em apps/app, ou quando o portão falhar na etapa de análise.
---
# Análise estática e correções no Dart

Vale para o app em `apps/app`. Todo caminho abaixo é relativo a essa pasta. Use o SDK Flutter local da máquina; não
instale SDK, plugin nem pacote para isso.

## Como o projeto está configurado

- `analysis_options.yaml` fica na raiz do app e inclui `package:flutter_lints/flutter.yaml`.
- Código gerado (`**/*.g.dart`, `**/*.freezed.dart`) e as pastas de plataforma (`android/`, `ios/`, `web/`…) estão
  fora da análise em `analyzer: exclude:`.
- `formatter: page_width: 120`.
- Há regras do `dart_code_linter` (DCL) no arquivo. O plugin dele quebra no Linux; o CI roda os comandos dele à parte.
  Não religue o plugin no analyzer.
- O portão (`scripts/heisuca-checar.sh`) roda:
  `flutter analyze --no-fatal-infos --no-fatal-warnings lib integration_test test_driver test`. Erro reprova; aviso e
  info não reprovam, mas código novo não deve trazer aviso novo.

Mudar `analysis_options.yaml` (ligar regra, ativar `strict-casts`, mudar `page_width`) mexe no app inteiro: é decisão do
mantenedor, não ajuste de passagem.

## Configuração (referência)

- **Base:** sempre um conjunto de regras pelo `include:` (`package:lints/recommended.yaml` ou
  `package:flutter_lints/flutter.yaml`).
- **Tipos estritos:** em `analyzer: language:`, `strict-casts: true`, `strict-inference: true` e
  `strict-raw-types: true` evitam downcast implícito e inferência `dynamic`.
- **Regras do linter:** em `linter: rules:`. Mapa (`regra: true/false`) para sobrescrever as incluídas, ou lista
  (`- regra`) para um conjunto novo. Não misture lista e mapa no mesmo bloco `rules`.
- **Formatador:** em `formatter:`, `page_width` (padrão 80) e `trailing_commas` (`automate` ou `preserve`).
- **Plugins do analyzer:** em `analyzer: plugins:`, com o pacote também em `dev_dependencies` do `pubspec.yaml`.

## Silenciar um diagnóstico

Só para falso positivo ou código gerado. Com a regra DCL `prefer-commenting-analyzer-ignores`, todo `ignore` leva um
comentário dizendo por quê.

- **Arquivo ou pasta inteira:** `analyzer: exclude:` com glob (`**/*.g.dart`).
- **Um arquivo:** `// ignore_for_file: <código>` no topo. `// ignore_for_file: type=lint` cala todas as regras do linter.
- **Uma linha:** `// ignore: <código>` na linha de cima ou no fim da linha.
- **pubspec.yaml:** `# ignore: <código>` acima da linha (por exemplo `# ignore: sort_pub_dependencies`).
- **Diagnóstico de plugin:** prefixe com o nome do plugin (`// ignore: algum_plugin/algum_codigo`).

## Passo a passo: análise

- [ ] 1. Confirmar que `analysis_options.yaml` existe na raiz do app.
- [ ] 2. Rodar `flutter analyze lib test` (ou `dart analyze <pasta>`). Para o mesmo resultado do portão, use a linha
      completa acima.
- [ ] 3. Ler a saída. Comece pelos erros; depois avisos que o seu diff criou.
- [ ] 4. Quando info também deve reprovar, acrescente `--fatal-infos`.
- [ ] 5. Corrigir à mão ou seguir para as correções automáticas.

## Passo a passo: correções automáticas

Para API obsoleta, quick fix e migração (por exemplo, Dart 3).

- [ ] 1. Prévia: `dart fix --dry-run`. Não aplique nada antes de ler a lista.
- [ ] 2. Revisar cada correção proposta. Ela combina com a arquitetura? Toca arquivo fora do que você está mexendo?
- [ ] 3. Se faltar correção, confira se a regra correspondente está ligada no `analysis_options.yaml`.
- [ ] 4. Aplicar: `dart fix --apply` (de preferência numa pasta só, `dart fix --apply lib/<pasta>`). Logo depois,
      `git diff` e leia o diff inteiro. Desfaça o que não foi revisado.
- [ ] 5. Formatar **só os arquivos alterados** (`dart format <arquivos>`). `dart format .` reformata o app inteiro e
      gera diff enorme sem motivo.
- [ ] 6. Rodar a análise de novo e, se o código mudou, os testes (`scripts/heisuca-checar.sh`).

## Exemplos

### `analysis_options.yaml` completo (ilustração, não é o do projeto)

```yaml
include: package:flutter_lints/recommended.yaml

analyzer:
  exclude:
    - "**/*.g.dart"
    - "lib/generated/**"
  language:
    strict-casts: true
    strict-inference: true
    strict-raw-types: true
  errors:
    todo: ignore
    invalid_assignment: warning
    missing_return: error

linter:
  rules:
    avoid_shadowing_type_parameters: false
    await_only_futures: true
    use_super_parameters: true

formatter:
  page_width: 100
  trailing_commas: preserve
```

### Silenciar no código

```dart
// Vale para o arquivo inteiro
// ignore_for_file: unused_local_variable, dead_code

void processData() {
  // Vale só para a linha de baixo
  // ignore: invalid_assignment
  int x = '';

  const y = 10; // ignore: constant_identifier_names
}
```
