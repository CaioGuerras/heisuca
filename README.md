<p align="center">
  <img src="docs/marca/banner.svg" alt="Heisuca" width="640">
</p>

# Heisuca

**Nada entre você e o filme.**

O Heisuca é um aplicativo Flutter para bibliotecas de filmes, séries e animes
em servidores Jellyfin ou Plex. O endereço é informado pela pessoa usuária;
o aplicativo não inclui um servidor pré-configurado.

É um fork independente do [Plezy](https://github.com/edde746/plezy), criado
por edde746 e colaboradores, distribuído sob a [GPL-3.0](LICENSE).
Os avisos de autoria e as licenças das dependências são preservados.

## Desenvolvimento

O aplicativo está em `apps/app/`. Use Flutter **3.47.1**.

```bash
bash scripts/codex-setup.sh
cd apps/app
flutter pub get
flutter run
```

Antes de entregar uma contribuição, execute a partir da raiz:

```bash
bash apps/app/scripts/heisuca-checar.sh
```

Consulte as instruções para agentes em `AGENTS.md`, o guia de contribuição
em `apps/app/CONTRIBUTING.md` e os princípios de interface em
`docs/PILARES_HEISUCA.md`.

## Segurança

Não publique credenciais nem dados privados. Para relatar uma vulnerabilidade,
use o procedimento privado descrito em `SECURITY.md`.
