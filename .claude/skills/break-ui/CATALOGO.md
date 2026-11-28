# Catálogo de pior caso

Valores realistas que quebram interface, agrupados pelo tipo de valor que a tela mostra. Use as linhas que valem para os
campos da tabela da Fase 1. Cada valor é algo que um usuário ou um servidor real pode produzir; a nota diz o que
costuma quebrar.

Use domínios `example.com`, `example.org` ou `.test` em e-mail e URL, para o fixture nunca apontar para caixa de
correio ou site real.

---

## Acervo (próprio do Heisuca)

| Valor | Quebra |
| --- | --- |
| `Frieren e a Jornada para o Além: O Fim da Aventura do Herói (Edição Estendida)` | Título longo com subtítulo; empurra o botão da linha, quebra em 3 linhas no cartão |
| `Up` / `M` / `Pi` | Título de 1–2 letras; cartão parece vazio, alvo de toque mínimo se o título for o link |
| `葬送のフリーレン` (título original) | CJK sem espaço; quebra em qualquer ponto, fonte de reserva diferente, altura de linha |
| `Shingeki no Kyojin: The Final Season – Kanketsu-hen` | Romanização longa com travessão; corte esconde a parte que diferencia |
| Duas versões do mesmo filme com o mesmo título (1080p e 4K; dublado e legendado) | Lista em que o título é o único campo que distingue |
| Sinopse vazia, só espaços, ou de 2.000 caracteres | Bloco sem altura; "mostrar mais"; limite de linhas |
| Sinopse com HTML ou markdown do servidor (`<i>`, `&amp;`, `**`) | Escape; tem de aparecer como texto |
| Sem ano / ano `0` / ano futuro | `(0)`, `()` ou "—" órfão na linha de metadados |
| Sem pôster, sem fundo, sem logo do título | Reserva de cada um; cartão sem altura; fundo preto chapado |
| Pôster 2:3, fundo 16:9, pôster quadrado (música, especial), pôster panorâmico | Distorção sem `cover`/`AspectRatio`; fileira com alturas diferentes |
| Temporada 0 (especiais) e temporada 1 com 1.100 episódios | Ordem das temporadas; rolagem; "T0" estranho; número de episódio com 4 dígitos |
| Episódio sem nome (só "Episódio 12") ou com nome de 120 caracteres | Linha do episódio com altura variável |
| Episódio duplo (`S01E01-E02`) e episódio absoluto (anime) | Rótulo "E1–2"; numeração que não bate com a temporada |
| Duração ausente, 1 min (curta) e 4 h 20 (filme longo, show) | "0 min", "260 min" em vez de "4 h 20"; barra de progresso |
| Progresso 0 %, 1 %, 99 %, 100 % e marcado como visto | Barra invisível, barra cheia que ainda aparece em "Continuar assistindo" |
| Todos os selos ao mesmo tempo: 4K, HDR10, Dolby Vision, Atmos, DUAL, legendado, CC | Fileira de selos que quebra ou empurra o título |
| Classificação indicativa ausente ou de outro país (`TV-MA`, `FSK 16`) | Selo vazio; filtro infantil |
| Gênero com 6 itens; gênero vazio | Linha que vira parede; vírgula órfã |
| Elenco sem foto, nome longo, personagem vazio | Reserva de pessoa; grade de elenco torta |
| Item que existe no servidor mas sem arquivo (série vazia) | Cartão que abre tela sem episódio; "0 episódios" |
| Perfil infantil vendo o mesmo item | Selo, cor e texto do tema infantil; item bloqueado aparecendo |

## Pessoas e nomes (perfis, elenco)

| Valor | Quebra |
| --- | --- |
| `Aleksandra Wiśniewska-Kowalczyk` | Longo, com hífen e acento; quebra em duas linhas, e o hífen é ponto de quebra |
| `Christopher Alexander Montgomery III` | Longo com sufixo; iniciais ingênuas de primeiro + último dão `CI` |
| `Jo` / `J` | Curtíssimo; coluna do nome quase vazia, iniciais de uma letra |
| `Ólafur Darri Ólafsson` | Maiúscula acentuada no início; ordenação, iniciais `ÓÓ` |
| `Đặng Thị Ngọc Hân` | Acentos empilhados do vietnamita; cortado por `line-height` apertado com `overflow: hidden` |
| `王秀英` | CJK sem espaço; lógica de "primeira + última palavra" acha uma só |
| `María José de la Cruz y Fernández` | Partículas minúsculas; iniciais `Md` ou `MF`, ordenação pelo "sobrenome" |
| `joão` | Tudo minúsculo; iniciais devem sair maiúsculas |
| `🦊 Raposa` | Emoji no início; `.charAt(0)` devolve meio par de substitutos (`�`) |
| `\u{1F469}\u{1F3FD}\u{200D}\u{1F4BB} Priya` (mulher programadora com tom de pele: emoji de 4 pontos de código unidos por ZWJ; escreva o escape no fixture) | `.length` 7+, recorte parte o emoji |
| `  Sam   Lee ` | Espaços no início, no fim e repetidos; iniciais de palavra vazia |
| *(ausente)* | Sem nome, só o login; a tela precisa de uma reserva |

## E-mails, URLs, identificadores

Texto sem espaço: o navegador não tem onde quebrar.

| Valor | Quebra |
| --- | --- |
| `bartholomew.fitzgerald@northwind-industries-holdings.example.com` | O clássico; empurra tudo da linha sem `overflow-wrap: anywhere` |
| `a@b.test` | O mais curto realista; layout que contava com e-mail longo fica vazio |
| `primeiro.ultimo+avisos-da-conta@example.com` | Endereço com `+`; validação que recusa `+`, corte que esconde a parte útil |
| `https://media.example.test/web/index.html#/details?id=9f8e7d6c5b4a4c3d8e2f1a0b9c8d7e6f&serverId=…` | URL longa; corte no fim esconde o que difere |
| `9f8e7d6c-5b4a-4c3d-8e2f-1a0b9c8d7e6f` | UUID; largura, candidato a corte no meio |
| `Serie.Exemplo.S03E12.1080p.WEB-DL.DUAL.5.1.H.264-GRUPO.mkv` | Nome de release; corte no fim esconde qualidade e extensão |

## Rótulos e texto vindo de dado

| Valor | Quebra |
| --- | --- |
| `Disponível em 4K Dolby Vision com áudio original e dublado` | Rótulo longo num espaço secundário; três linhas |
| `Convite expirou há 12 dias` | Selo de estado longo; selo quebra ou aperta o nome |
| `Configurações de privacidade e segurança` | Português é ~30 % mais longo que o inglês; rótulo de botão vaza |
| Doze etiquetas num item | Fileira de etiquetas vira parede; precisa de `+8` |
| `Sem título` / texto vazio / `   ` | Título ausente; cabeçalho sem altura, linha de altura zero |
| `<script>alert(1)</script>` / `&amp;` / `**negrito**` | Escape; tem de aparecer literal |
| `Linha um` + quebra + `Linha dois` | Quebra de linha num campo de uma linha; dobra a altura ou some calada |

## Números

| Valor | Quebra |
| --- | --- |
| `0` | Estado zero: "0 episódios", barra vazia, divisão por zero no percentual |
| `1` | Plural: "1 episódios", "há 1 dias" |
| `1284` | Precisa de separador de milhar: `1.284` (pt-BR) |
| `1000000` | Largura do contador; forma compacta `1 mi` onde a precisão não importa |
| `0.1 + 0.2` | `0,30000000000000004` cru |
| `142 %` / `-3 %` | Barra de progresso fora do limite |
| `null` / `undefined` / `NaN` | Aparece literal |
| Valor que muda ao vivo (`99` → `100`, tempo do player) | Salto de largura e tremor sem algarismos tabulares |

## Coleções

| Valor | Quebra |
| --- | --- |
| 0 itens | A tela vazia, e se ela existe |
| 1 item | Grade que parece quebrada com um cartão só; fileira com um pôster |
| Exatamente o tamanho da página, e página + 1 | Erro de um em "40 de 40", página 2 vazia |
| 1.000+ itens sem paginação | Rolagem, tempo de desenho, memória (crítico na TV e no aparelho fraco) |
| Um item 10× maior que os outros | Grade e fileira esticando para o maior |
| Itens com nome idêntico | Lista em que o nome é o único campo que distingue |

## Tempo

| Valor | Quebra |
| --- | --- |
| Agora | "há 0 segundos" em vez de "agora" |
| há 12 dias, há 11 meses, há 3 anos | Limites do tempo relativo; data absoluta depois de 7 dias |
| Data futura (estreia) | "em 3 dias" vs "há -3 dias" |
| `1970-01-01` | Carimbo zero mostrado como data real |
| `2025-12-31T23:30:00-08:00` | Dia diferente em UTC e no fuso de quem usa |
| Duração muito longa (`1.284 horas` assistidas) | Formatação que nunca sobe para dias |

Use `Intl.RelativeTimeFormat`/`Intl.DateTimeFormat` na web e `DateFormat` do pacote `intl` no Flutter, com `pt-BR`;
não monte texto à mão.

## Imagens

| Valor | Quebra |
| --- | --- |
| URL de imagem que dá 404 ou demora 10 s | Ícone de imagem quebrada; salto de layout sem tamanho fixo ou proporção |
| Nenhuma imagem | A própria reserva: cor, iniciais, tamanho igual ao da imagem real |
| Imagem 4000×200 ou 200×4000 | Distorção sem `cover`; cartão que estoura a altura |
| Logo transparente escuro sobre tema escuro | Logo invisível |

## Estados

| Valor | Quebra |
| --- | --- |
| Carregando | Esqueleto diferente do layout final, indicador que empurra o conteúdo |
| Erro da API ou servidor fora | Sem estado de erro, ou erro cru na tela (`SocketException…`, `TypeError…`) |
| Dado parcial | Alguns campos opcionais preenchidos, outros não, na mesma lista; linhas desalinhadas |
| Todos os estados juntos | Todos os valores do enum numa lista (disponível, pedido, baixando, falhou); selos de largura variável |
| Sem permissão / perfil infantil | Ações desabilitadas; a linha mantém o layout? |
| O próprio usuário na lista | Rótulo "Você", ação que não vale para si mesmo |

## Ambiente

Não é dado, mas se confere igual: ligue o pior caso e mude isto.

| Condição | Quebra |
| --- | --- |
| Contêiner de 320 px | Todos os vazamentos acima ao mesmo tempo |
| Coluna estreita (barra lateral, 280 px) | Componente feito para largura total reaproveitado ali |
| 2560 px de largura | Linha comprida demais para ler, conteúdo largado de um lado |
| Zoom 200 % / escala de texto 2,0 | Altura fixa que corta o texto que cresce |
| Tema claro e temas infantis | Cor fixa no código, borda e logo invisíveis |
| TV 1920×1080 a 3 m de distância | Texto abaixo de 24 px, foco invisível, item fora da margem de 48 px |
| Só teclado ou controle remoto | Ação que só aparece no hover (o ••• do hover) fica inalcançável |
| Toque | Mesmo problema do hover; alvo de toque menor que 44–48 px |
