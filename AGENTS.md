# Contribuição no Heisuca

O Heisuca é um aplicativo Flutter para bibliotecas Jellyfin e Plex, derivado do
[Plezy](https://github.com/edde746/plezy) e distribuído sob a GPL-3.0.
O fork evolui de forma independente; preserve a licença e os avisos de autoria.

## Estrutura e ambiente

- O aplicativo está em `apps/app/`.
- Use Flutter **3.47.1**, a mesma versão do CI.
- Para preparar o ambiente: `bash scripts/codex-setup.sh`.
- Portão de validação, a partir da raiz: `bash apps/app/scripts/heisuca-checar.sh`.
- Leia `docs/PILARES_HEISUCA.md` antes de alterar qualquer tela.
- As skills do projeto ficam em `.claude/skills/`.

## Regras para agentes e contribuições

- Escreva documentação, comentários novos e entregas em português do Brasil.
- Trabalhe em um item por vez, investigue a causa e mantenha o escopo claro.
- Para corrigir um defeito, escreva primeiro um teste que o reproduza.
- Execute os testes pertinentes e o portão antes de entregar; relate limitações.
- Nunca inclua segredos, tokens, chaves ou endereços de servidores no código,
  nos registros, nas fixtures ou na documentação. Exemplos usam `example.com`.
- O endereço do servidor é informado pela pessoa usuária, sem valor embutido.
- Preserve a guarda `apps/app/test/heisuca/heisuca_neutral_server_test.dart`.
- Não altere os applicationIds existentes: isso quebra a atualização de quem
  já instalou. Preserve também os nomes legados de canal e pacote
  `br.com.*.cgflix` e os contratos nativos associados.
- Preserve preferências, cache e contratos de mídia e banco ao atualizar.
- Não introduza telemetria, coleta automática de diagnósticos ou destinos do
  upstream. Diagnósticos locais só são compartilhados por ação da pessoa.
- A marca do produto é Heisuca; os créditos e a GPL-3.0 do Plezy permanecem.
- Resuma os arquivos alterados, a validação realizada e como desfazer a mudança.
