# Como contribuir

Leia `../../AGENTS.md` e, antes de alterar telas, `../../docs/PILARES_HEISUCA.md`.
O Heisuca é um fork independente do Plezy sob a GPL-3.0. Preserve os avisos de
autoria, as licenças e a compatibilidade das instalações existentes.

## Ambiente e validação

Use Flutter **3.47.1**. Na raiz, `bash scripts/codex-setup.sh` prepara o ambiente.
Dentro de `apps/app/`:

```bash
flutter pub get
bash scripts/codegen.sh
flutter run
```

Trabalhe em um item por vez. Para um defeito, escreva e execute primeiro um teste
que o reproduza, corrija a causa e confirme a regressão. Documente o que foi
validado e o que ainda depende de aparelho físico.

```bash
dart format .
bash scripts/format_native.sh --fix
bash scripts/codegen.sh --check
flutter analyze
bash scripts/run_tests.sh
bash scripts/heisuca-checar.sh
```

Os geradores mantêm modelos e traduções atualizados; não edite seus resultados
à mão. O portão deve passar antes da entrega. Não transforme erro de ferramenta
em aprovação. Descreva a mudança, os testes e como desfazê-la na contribuição.
Informe os modelos utilizados quando houver assistência de IA.

## Compatibilidade e privacidade

- Escreva documentação, comentários novos e entregas em português do Brasil.
- Não altere applicationIds, canais legados, preferências ou contratos nativos
  sem preservar a atualização e os dados de instalações existentes.
- Não inclua segredos, endereços de servidores ou telemetria. Use `example.com`
  em exemplos e fixtures e preserve o teste de neutralidade do servidor.
- Relate vulnerabilidades de forma privada conforme `../../SECURITY.md`.

## Testes de ponta a ponta

Os testes Maestro usam um Jellyfin descartável com dados de teste. Exigem Java,
Android SDK, emulador, Docker e Maestro CLI. Dentro de `apps/app/`:

```bash
python3 scripts/maestro/run_maestro.py basic
python3 scripts/maestro/run_maestro.py catalog
python3 scripts/maestro/run_maestro.py media
```

Use `--flow` para selecionar um fluxo, `--skip-build` para reutilizar o APK e
`--device` quando houver mais de um dispositivo. Aparelhos físicos exigem
`--adb-reverse`. As regressões que criam e removem perfis exigem uma instalação
descartável e a opção explícita:

```bash
python3 scripts/maestro/run_maestro_ci.py profile-regressions --disposable-emulator
```

Mantenha os fluxos de regressão registrados nos grupos do executor ou justifique
sua classificação manual. Um worktree não isola os dados do app instalado.

## Controle de desenvolvimento

O controle `ext.plezy.agent` só existe em builds debug/profile com adesão
explícita; builds release não o registram. Use instalação e perfil descartáveis,
faça login pela interface e mantenha privada a URI autenticada do serviço VM.

```bash
flutter run -d DEVICE --dart-define=PLEZY_AGENT_CONTROL=true
export PLEZY_VM_SERVICE_URI='URI_AUTENTICADA_DO_SERVICO_VM'
bun scripts/agent.mjs --help
bun scripts/agent.mjs app status
bun scripts/agent.mjs settings list
bun scripts/agent.mjs playback status
```

O controle não configura encaminhamento ADB nem seleciona aparelhos. Consulte
as opções e os escopos antes de escrever configurações. Valores são JSON; lotes
são validados antes de aplicar, mas não são transações. Após falha ou timeout,
confira o estado e a identidade da operação antes de repetir uma mutação.
Uma reprodução aceita precisa de confirmação pelo player nativo; lançamento
de player externo não comprova reprodução. Use também testes de interface para
validar toque, teclado, foco e controle remoto.

## Traduções

Adicione as chaves em `lib/i18n/en.i18n.json` e traduza os arquivos de idioma
correspondentes. Organize as chaves em camelCase e grupos coerentes, mantenha os
textos curtos e execute `dart run slang`. Não edite arquivos gerados manualmente.
