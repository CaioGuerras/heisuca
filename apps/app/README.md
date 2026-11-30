# Heisuca

Cliente Flutter para Jellyfin e Plex, em português do Brasil. Fork independente
do [Plezy](https://github.com/edde746/plezy), de edde746 e colaboradores,
sob a [GPL-3.0](LICENSE). Licenças e avisos de autoria permanecem no aplicativo.

O app oferece navegação por bibliotecas, busca, reprodução com mpv/ExoPlayer,
legendas ASS/SSA, downloads e pedidos via Seerr quando disponíveis na fonte.
A reprodução e os formatos suportados dependem do aparelho e do servidor.
Não há servidor pré-configurado nem telemetria.

## Preparar e executar

Use Flutter **3.47.1**. Para compilar Android, configure também JDK 21 e o
Android SDK/NDK exigido pelos arquivos de build.

Na raiz do repositório, `bash scripts/codex-setup.sh` prepara o Flutter e as
dependências. Dentro de `apps/app/`:

```bash
flutter pub get
bash scripts/codegen.sh
dart run slang
flutter run
```

Para gerar um APK por arquitetura:

```bash
flutter build apk --release --split-per-abi
```

Para validar análise e testes:

```bash
bash scripts/heisuca-checar.sh
```

Leia `../../AGENTS.md`, `CONTRIBUTING.md`, `../../docs/PILARES_HEISUCA.md` e
`docs/CONFIGURACOES.md` antes de contribuir. Preserve os applicationIds e os
contratos nativos e persistidos para manter a atualização das instalações.
