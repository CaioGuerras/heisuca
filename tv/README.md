# Heisuca para TV

App do Heisuca para TV Samsung (Tizen 6.5 ou mais novo, modelos de 2022 em diante) e TV LG (webOS 22 ou mais novo).
Toca do seu próprio servidor Jellyfin ou Plex. O app não traz conteúdo nenhum: o endereço do servidor é a pessoa
que digita na primeira tela.

É feito em TypeScript com [Preact](https://preactjs.com/). É um código separado do app Android (`apps/app/`, que
vem do Plezy).

| TV | Situação |
|---|---|
| Samsung | em uso; testado na QN85B (Tizen 6.5) e em uma Samsung com Tizen 9 |
| LG | disponível; ainda não testado em uma TV LG de verdade |

Guia de instalação: [heisuca.docaio.com.br/tv](https://heisuca.docaio.com.br/tv). O pacote estável da Samsung fica
sempre em `https://heisuca.docaio.com.br/pacotes/tv/estavel/heisuca-tv.wgt`. Ele vai sem assinatura: quem instala
(o Apps2Samsung, por exemplo) assina com o certificado da própria TV.

O app não se atualiza sozinho. Em Ajustes › Sobre, ele avisa quando há versão nova.

## Compilar

Precisa de Node.js 22 ou mais novo e de Python 3. Para a LG, também de `ffmpeg` e do
[@webos-tools/cli](https://github.com/webos-tools/cli) (`ares-package`).

```sh
cd tv
npm ci
npm run teste                                   # testes (node --test)
python3 scripts/empacotar-tizen.py              # Samsung: heisuca-tv-<versão>.wgt
HS_ARES=/caminho/node_modules/.bin python3 scripts/empacotar-webos.py saida-lg   # LG: .ipk em saida-lg/
```

A versão sai de `HS_VERSAO_TV` (exemplo: `HS_VERSAO_TV=0.10.4`). O pacote da Samsung tem o mesmo id do pacote
publicado (`HeisucaApp.Heisuca`): ele instala por cima.

## Pastas

- `src/telas/`: as telas (Início, título, player, busca, TV ao vivo, Ajustes).
- `src/nucleo/`: as regras sem tela (foco do controle remoto, rolagem, versões, legendas). Os testes cobrem esta parte.
- `src/estilo/`: CSS, fontes e imagens.
- `comum/`: cópia dos arquivos do Heisuca Web que a TV usa (acesso ao Jellyfin e ao Plex, sessão e contas). O
  código do site não é público; esta pasta é atualizada junto com cada versão da TV.
- `servico/preview.js`: serviço em segundo plano da Samsung que mostra os cartões do Heisuca no Smart Hub.
- `testes/`: testes com `node --test`.
- `licencas/`: licenças das bibliotecas e das fontes.

## Diagnóstico

A versão 0.10.4 manda um diagnóstico técnico para `heisuca.docaio.com.br/__tvprova`, para achar defeitos de
aparelhos que não temos aqui. O código fica em `src/medidas.ts`. O que vai:

- ao abrir: versão do app, canal, modelo da TV (pelo user agent do navegador) e tamanho da tela;
- erros do app;
- a checagem de versão nova (deu certo ou falhou);
- tempo para carregar a tela inicial, e a troca de servidor (só o tipo, Jellyfin ou Plex, e o tempo);
- os cartões do Smart Hub (quantos e se deram erro);
- dados técnicos de cada reprodução: tipo (filme ou episódio), formato do vídeo, do áudio e da legenda, se precisou de
  conversão, tempo até começar, tempo assistido e falhas;
- ações no player: saltos, troca de áudio ou de legenda, pular abertura, abrir o próximo episódio e as teclas de
  mídia do controle;
- as medidas de velocidade do teste completo, quando as ferramentas de teste estão ligadas.

O que não vai: títulos do que você assiste, o texto das legendas, senhas e tokens (os tokens são trocados por `***`
antes do envio). O servidor guarda o endereço IP de quem envia, como em qualquer acesso a um site. Na 0.10.4, uma
mensagem de erro pode levar o endereço do seu servidor Jellyfin ou Plex.

Na próxima versão, o diagnóstico ganha uma chave em Ajustes para ligar ou desligar, e o endereço do servidor deixa
de aparecer nas mensagens de erro.

## Licenças

O Heisuca é [GPL-3.0](../LICENSE). Bibliotecas e fontes, com o texto de cada licença em `licencas/`:

- Preact (MIT), Phosphor Icons (MIT, em `public/licencas/`).
- JASSUB (MIT), para legendas ASS. Leva por dentro libass, FriBidi, FreeType e HarfBuzz, e a fonte Liberation Sans
  (OFL-1.1). O código delas fica em [github.com/ThaUnknown/jassub](https://github.com/ThaUnknown/jassub).
- Fontes Pretendard, Sora e Shippori Mincho B1 (OFL-1.1), em recortes menores para caber no pacote.
