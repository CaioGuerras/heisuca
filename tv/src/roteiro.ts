/* Teste completo: a amarela no Início percorre o app sozinha, como o controle (despachar), com pausas para dar para
   filmar. É a sonda da bancada (bancada/sonda-c85.cjs) dentro do app. Cada passo confere a tela pelo DOM, aparece no
   quadro do canto (comp/roteiro.tsx) e sai na telemetria; o resultado fica guardado e aparece em Medidas.
   Durante o teste o player não avisa o servidor (modo-teste.ts). Qualquer tecla do controle para o teste. */
import { despachar, interceptar } from './teclado.ts';
import type { Tecla } from './nucleo/teclas.ts';
import { pode, sessaoGuardada } from './jf.ts';
import { modoTeste } from './modo-teste.ts';
import { comecar, terminar, enviar, estado } from './medidas.ts';
import { mudarPreferencia, preferencias } from './preferencias.ts';
import { LINHAS, DIAGNOSTICO } from './telas/ajustes.tsx';
import { ferramentas } from './ferramentas.ts';
import { Checagem, fecharPasso, posCartao, resumoRoteiro, segundosDe, telemetriaDoPasso, type ResultadoPasso } from './nucleo/roteiro.ts';

const CHAVE = 'heisuca.tv.roteiro';
const PAUSA = 450;   // entre teclas: dá para ver no vídeo
const RAPIDO = 200;  // andar em sequência

export interface EstadoRoteiro {
  ativo: boolean; final: boolean; atual: number; total: number; nome: string; acao: string;
  passos: ResultadoPasso[]; parado: boolean;
}
export const roteiro: EstadoRoteiro = { ativo: false, final: false, atual: 0, total: 0, nome: '', acao: '', passos: [], parado: false };
const ouvintes = new Set<() => void>();
export function aoMudarRoteiro(fn: () => void): () => void { ouvintes.add(fn); return () => { ouvintes.delete(fn); }; }
const avisar = () => ouvintes.forEach(f => f());

class Parado extends Error {}
let cancelado = false;
let encerrando = false;      // fechando o que o teste deixou aberto: outro teste só depois
let autotesteLigado = false; // passo 10 com o autoteste da grade rodando

const esperaCrua = (ms: number) => new Promise<void>(r => setTimeout(r, ms));
/** Espera que o controle interrompe (de 200 em 200 ms). */
async function dorme(ms: number) {
  const fim = Date.now() + ms;
  do {
    if (cancelado) throw new Parado('parado');
    await esperaCrua(Math.min(200, Math.max(0, fim - Date.now())));
  } while (Date.now() < fim);
  if (cancelado) throw new Parado('parado');
}
async function tecla(t: Tecla, n = 1, pausa = PAUSA) {
  for (let i = 0; i < n; i++) { if (cancelado) throw new Parado('parado'); despachar(t); await dorme(pausa); }
}
async function esperar(cond: () => unknown, ms = 8000): Promise<boolean> {
  const fim = Date.now() + ms;
  while (Date.now() < fim) { if (cond()) return true; await dorme(150); }
  return !!cond();
}
const q = (s: string) => document.querySelector(s);
const tx = (s: string) => { const e = q(s); return e ? (e.textContent || '').trim() : ''; };
const acao = (t: string) => { roteiro.acao = t; avisar(); };

const TITULO = '.tela.titulo:not(.oculto)';
/** Ações horizontais, localizadas pelo nome acessível. */
async function focarAcaoTitulo(nome: string): Promise<boolean> {
  for (let n = 0; n < 60; n++) {
    const botoes = Array.from(document.querySelectorAll(TITULO + ' .titulo-botoes .botao'));
    const destino = botoes.findIndex(b => (b.getAttribute('aria-label') || b.textContent || '').trim() === nome);
    const atual = botoes.findIndex(b => b.classList.contains('foco'));
    if (destino < 0) return false;
    if (atual === destino) return true;
    if (atual >= 0) {
      await tecla(destino > atual ? 'direita' : 'esquerda');
    } else await tecla('cima');
  }
  return false;
}
const cartao = () => posCartao((q('.inicio:not(.oculto) .cartao.foco') || { getAttribute: () => null }).getAttribute('data-k'));
const relogio = () => segundosDe(tx('.player .osd-linha span'));
const algoAberto = () => !!q('.player, .medidas, .tela:not(.oculto), .popup');

/** Fecha o que estiver aberto (Voltar, no máximo 8 vezes) até sobrar só o Início. */
async function voltarAoInicio() {
  for (let i = 0; i < 8 && algoAberto(); i++) { despachar('voltar'); await dorme(700); }
}

/** Foco no 1º cartão da 1ª fileira, pelas setas (Voltar no começo abriria o popup de sair). */
async function irAoCartao00() {
  await voltarAoInicio();
  if (q('.menu.aberto')) await tecla('direita');
  for (let i = 0; i < 12; i++) {
    const p = cartao();
    // sem cartão em foco: do destaque (botões) desce às filas; do menu, volta à direita
    if (!p) { await tecla(q('.inicio .bt.foco') ? 'baixo' : 'direita'); continue; }
    if (p[0] > 0) { await tecla('cima', 1, RAPIDO); continue; }
    if (p[1] > 0) { await tecla('esquerda', p[1], RAPIDO); continue; }
    return true;
  }
  return false;
}

/** Item por identidade. Índices legados do roteiro são traduzidos para não mudar com Canais condicional. */
async function menu(alvo: number | string) {
  await voltarAoInicio();
  for (let k = 0; k < 40 && !q('.menu.aberto'); k++) await tecla('esquerda', 1, 80);
  const itens = Array.from(document.querySelectorAll('.inicio .menu-item'));
  const legado = ['inicio','busca','perfis','ajustes','player','autoteste','medidas','roteiro','sair'];
  const id = typeof alvo === 'number' ? legado[alvo] : alvo;
  if (id === 'player' || id === 'autoteste' || id === 'roteiro') {
    await menu('ajustes');
    await tecla('cima', LINHAS.length, 80);
    await tecla('baixo', LINHAS.indexOf('diagnostico'), RAPIDO);
    await tecla('ok');
    await tecla('baixo', DIAGNOSTICO.indexOf(id as typeof DIAGNOSTICO[number]), RAPIDO);
    await tecla('ok');
    return;
  }
  const i = itens.findIndex(e => e.getAttribute('data-menu') === id);
  if (i < 0) throw new Error('Item de menu indisponível: ' + id);
  await tecla('cima', itens.length, 80);
  await tecla('baixo', i, RAPIDO);
  await dorme(300);
  await tecla('ok');
}

/** Player tocando: o relógio do OSD passa de `min` segundos. */
const tocando = (min = 1, ms = 25000) => esperar(() => relogio() >= min, ms);

type Passo = { nome: string; fazer(c: Checagem): Promise<void> };

const PASSOS: Passo[] = [
  { nome: 'Grade: andar e Voltar ao começo', async fazer(c) {
    c.confere(await irAoCartao00(), 'foco no 1º cartão');
    acao('cima volta ao Assistir; baixo devolve ao cartão lembrado');
    await tecla('direita', 2, RAPIDO);
    const lembrado = cartao();
    c.confere(q('.inicio.nos-cards'), 'filas mostram a dica');
    await tecla('cima');
    c.confere(q('.inicio .bt.cheio.foco'), 'cima na 1ª fila focou Assistir');
    c.confere(!q('.inicio.nos-cards'), 'destaque mostra os botões');
    await tecla('direita', 2);
    c.confere(tx('.inicio .bt.foco') === 'Detalhes', 'Detalhes alcançável');
    await tecla('baixo');
    const devolvido = cartao();
    c.confere(lembrado && devolvido && lembrado.join() === devolvido.join(), 'baixo devolveu ao cartão lembrado');
    c.confere(q('.inicio.nos-cards'), 'dica voltou nas filas');
    await irAoCartao00();
    acao('direita 5×, baixo 2×, direita 3×');
    await tecla('direita', 5, RAPIDO); await tecla('baixo', 2); await tecla('direita', 3, RAPIDO);
    const p = cartao();
    c.confere(p && p[0] > 0, 'desceu de fileira');
    c.confere(p && p[1] > 0, 'andou na fileira');
    c.confere(tx('.topo-titulo'), 'nome do cartão no topo');
    acao('Voltar: começo da fileira, depois 1ª fileira');
    await tecla('voltar', 1, 700);
    const a = cartao(); c.confere(a && p && a[0] === p[0] && a[1] === 0, 'Voltar foi ao 1º cartão da fileira');
    await tecla('voltar', 1, 700);
    const b = cartao(); c.confere(b && b[0] === 0, 'Voltar subiu à 1ª fileira');
  } },
  { nome: 'Título abre e Voltar devolve ao cartão', async fazer(c) {
    await irAoCartao00();
    await tecla('direita', 2, RAPIDO); await tecla('baixo', 1);
    const antes = cartao();
    acao('OK abre o Título');
    await tecla('ok');
    c.confere(await esperar(() => q(TITULO + ' .titulo-botoes'), 10000), 'Título abriu com botões');
    c.nota(`${document.querySelectorAll(TITULO + ' .titulo-botoes .botao').length} botões`);
    await dorme(1500);
    acao('Voltar');
    await tecla('voltar', 1, 900);
    c.confere(!q('.tela.titulo'), 'Título fechou');
    const depois = cartao();
    c.confere(antes && depois && antes.join() === depois.join(), 'foco voltou ao mesmo cartão');
  } },
  { nome: 'Teclas coloridas no Início', async fazer(c) {
    await irAoCartao00();
    const testes: [Tecla, string, string][] = [['vermelha', '.tela.busca:not(.oculto)', 'Busca'], ['verde', '.tela.perfis:not(.oculto)', 'Perfis'], ['azul', '.medidas', 'Medidas']];
    for (const [t, sel, nome] of testes) {
      acao(`${t} abre ${nome}`);
      await tecla(t);
      c.confere(await esperar(() => q(sel), 5000), `${t} abriu ${nome}`);
      await dorme(1000);
      await tecla('voltar', 1, 700);
      c.confere(await esperar(() => !q(sel), 3000), `Voltar fechou ${nome}`);
    }
  } },
  { nome: 'Série: episódios e temporadas', async fazer(c) {
    await irAoCartao00();
    let achou = false;
    for (let i = 0; i < 12 && !achou; i++) {
      acao(`procurando série com 2 temporadas (${i + 1} de 12)`);
      await tecla('ok');
      await esperar(() => q(TITULO + ' .titulo-botoes'), 10000);
      await dorme(1200);
      if (q('.tela.titulo.com-episodios:not(.oculto) .titulo-temps')) { achou = true; break; }
      await tecla('voltar', 1, 700);
      await tecla(i % 6 === 5 ? 'baixo' : 'direita', 1, 300);
    }
    if (!achou) { c.nota('não testado: nenhuma série com 2+ temporadas nos 12 primeiros cartões'); return; }
    // Na TV os episódios chegam depois dos botões: sem eles, ↓↓ cai no Elenco (14/12, 0.7.0 no QN85).
    acao('espera os episódios');
    const t0 = Date.now();
    if (!await esperar(() => q(TITULO + ' .ep'), 10000)) { c.confere(false, 'episódios carregaram'); return; }
    c.nota(`episódios em ${Date.now() - t0} ms`);
    async function focar(alvo: 'episodios' | 'temporadas'): Promise<boolean> {
      for (let i = 0; i <= 8; i++) {
        if (q(TITULO + (alvo === 'episodios' ? ' .ep.foco' : ' .temp.foco'))) return true;
        if (i === 8) break;
        const acima = q(TITULO + ' .titulo-botoes .foco') || (alvo === 'episodios' && q(TITULO + ' .temp.foco'));
        await tecla(acima ? 'baixo' : 'cima');
      }
      return false;
    }
    acao('desce aos episódios');
    if (!c.confere(await focar('episodios'), 'foco num episódio')) return;
    // Anda só se o vizinho existe na janela do DOM; uma temporada curta pode ter um único episódio.
    for (let i = 0; i < 3; i++) {
      const ep = Number(q(TITULO + ' .ep.foco')?.getAttribute('data-ep'));
      const frente = !!q(TITULO + ` .ep[data-ep="${ep + 1}"]`);
      if (!frente && !q(TITULO + ` .ep[data-ep="${ep - 1}"]`)) break;
      await tecla(frente ? 'direita' : 'esquerda');
    }
    await dorme(800);
    const lembrado = q(TITULO + ' .ep.foco')?.getAttribute('data-ep');
    if (!c.confere(lembrado != null, 'foco após andar nos episódios')) return;
    const t1 = tx(TITULO + ' .temp.escolhida');
    // a série abre na temporada do próximo episódio, que pode ser a última: troca para o lado que existe
    // As temporadas também são virtualizadas: o último nó montado pode não ser a última temporada.
    const total = Number(q(TITULO + ' .titulo-temps')?.getAttribute('data-total'));
    const escolhida = Number(q(TITULO + ' .temp.escolhida')?.getAttribute('data-temp'));
    const naUltima = total > 0 && escolhida === total - 1;
    const ida: Tecla = naUltima ? 'esquerda' : 'direita';
    const volta: Tecla = naUltima ? 'direita' : 'esquerda';
    if (naUltima) c.nota('abriu na última temporada');
    acao(`troca de temporada (${ida})`);
    if (!c.confere(await focar('temporadas'), 'foco na temporada')) return;
    await tecla(ida); await dorme(2500);
    const t2 = tx(TITULO + ' .temp.escolhida');
    c.confere(t2 && t2 !== t1, 'trocou de temporada');
    c.confere(q(TITULO + ' .ep'), 'episódios da outra temporada');
    await tecla(volta); await dorme(1500);
    c.confere(tx(TITULO + ' .temp.escolhida') === t1, 'voltou à temporada de antes');
    await esperar(() => q(TITULO + ' .ep'), 10000);
    const voltou = await focar('episodios');
    c.confere(voltou && q(TITULO + ' .ep.foco')?.getAttribute('data-ep') === lembrado, 'episódio lembrado');
  } },
  { nome: 'Busca pelo teclado da tela', async fazer(c) {
    await irAoCartao00();
    acao('vermelha abre a Busca');
    await tecla('vermelha');
    c.confere(await esperar(() => q('.tela.busca:not(.oculto)'), 5000), 'Busca abriu');
    await dorme(500);
    // volta à tecla "a" (a Busca lembra o foco e o texto), Limpar, e digita "ma"
    acao('Limpar e digitar "ma"');
    await tecla('esquerda', 6, 120); await tecla('cima', 7, 120); await tecla('esquerda', 7, 120);
    await tecla('baixo', 5, RAPIDO); await tecla('direita', 4, RAPIDO); await tecla('ok');
    c.confere(tx('.busca-texto') === '', 'Limpar apagou o texto');
    await tecla('cima', 5, RAPIDO); await tecla('esquerda', 5, RAPIDO);
    await tecla('baixo', 1); await tecla('direita', 5, RAPIDO); await tecla('ok');
    await tecla('cima', 1); await tecla('esquerda', 5, RAPIDO); await tecla('ok');
    c.confere(tx('.busca-texto') === 'ma', 'digitou "ma"');
    const veio = await esperar(() => q('.busca-trilho .cartao'), 8000);
    c.confere(veio, 'resultados apareceram');
    c.nota(`${document.querySelectorAll('.busca-trilho .cartao').length} resultados`);
    if (!veio) return;
    acao('abre um resultado');
    await tecla('direita', 7, RAPIDO); await dorme(500);
    await tecla('ok');
    c.confere(await esperar(() => q(TITULO + ' .titulo-botoes'), 10000), 'resultado abriu o Título');
    await dorme(1000);
    await tecla('voltar', 1, 800);
    c.confere(q('.tela.busca:not(.oculto)') && q('.busca-trilho .cartao.foco'), 'Voltar devolveu à Busca no mesmo resultado');
  } },
  { nome: 'Player: avançar, painel, legenda, áudio, info, pausa', async fazer(c) {
    const fimPasso = Date.now() + 68000;
    acao('Diagnóstico → Player de prova');
    await menu(4);
    c.confere(await esperar(() => q('.player'), 5000), 'player abriu');
    const tocou = await tocando(2);
    c.confere(tocou, 'vídeo começou (relógio andou)');
    if (!tocou) return;
    // O alvo do HUD muda antes do seekTo terminar: conferir sempre o tempo efetivo do AVPlay.
    const tempoReal = () => Number(q('.osd-linha span')?.getAttribute('data-tempo') ?? -1);
    const andando = () => q('.osd-linha span')?.getAttribute('data-estado') === 'tocando';
    // Cada espera reserva tempo para o restante; lentidão vira falha, sem prolongar o passo.
    const aguardar = (cond: () => unknown, ms: number, reserva = 16000) => esperar(cond, Math.max(0, Math.min(ms, fimPasso - Date.now() - reserva)));
    acao('conferir e pular a abertura');
    await aguardar(() => q('.player-pulo[data-tipo="abertura"]'), 800);
    const pulo = q('.player-pulo[data-tipo="abertura"]');
    if (pulo) {
      const ate = Number(pulo.getAttribute('data-ate'));
      const r = pulo.getBoundingClientRect();
      c.confere(r.width > 0 && r.height > 0 && getComputedStyle(pulo).visibility !== 'hidden', 'botão Pular abertura visível');
      await tecla('ok', 1, 200);
      const pulou = Number.isFinite(ate) && await aguardar(() => andando() && tempoReal() >= ate, 4500);
      c.confere(pulou, 'Pular abertura levou ao fim da abertura');
      if (!pulou) { await tecla('voltar'); return; }
    } else c.nota('sem abertura neste episódio');
    const t0 = tempoReal();
    acao('direita 3× = +30 s');
    await tecla('direita', 3, 150);
    c.confere(await aguardar(() => andando() && tempoReal() >= t0 + 29, 8000), 'avançou 30 s');   // TV mais lenta leva até ~4 s
    acao('cima abre Áudio e legendas');
    await tecla('cima', 1, 250);
    c.confere(q('.painel-faixas'), 'painel abriu');
    const cols = document.querySelectorAll('.painel-coluna');
    c.nota(`${cols[0] ? cols[0].querySelectorAll('.painel-op').length : 0} áudios, ${cols[1] ? cols[1].querySelectorAll('.painel-op').length : 0} legendas`);
    acao('legenda: Desligada e de volta');
    await tecla('direita', 1, 150); await tecla('cima', 8, 80); await tecla('ok', 1, 200);
    await tecla('baixo', 1, 150); await tecla('ok', 1, 200);
    const idiomaLegenda = tx('.col-legenda .painel-op.escolhido .painel-nome') || 'desconhecida';
    await tecla('voltar', 1, 200);
    const fala = () => tx('.player-fala') || (q('.player-legenda-casa canvas') && q('.player-legenda-casa')?.getAttribute('data-evento')) || '';
    acao('esperar uma fala da legenda (até 20 s)');
    const prazoLegenda = Date.now() + 20000;
    const apareceu = await aguardar(fala, 20000, 22000);
    c.confere(apareceu, 'legenda apareceu na tela');
    if (apareceu) c.nota(`legenda ${idiomaLegenda}: ${fala().slice(0, 40)}`);
    else c.nota(`legenda ${idiomaLegenda}: sem fala ativa no prazo`);
    acao('áudio: troca');
    await tecla('cima', 1, 200);
    const audioAntes = q('.col-audio .painel-op.escolhido')?.getAttribute('data-faixa');
    await tecla('baixo', 1, 150);
    // Na última faixa, sobe em vez de repetir a mesma escolha.
    if (q('.col-audio .painel-op.focado')?.getAttribute('data-faixa') === audioAntes) await tecla('cima', 1, 150);
    const audioAlvo = q('.col-audio .painel-op.focado')?.getAttribute('data-faixa');
    await tecla('ok', 1, 200);
    const trocou = await aguardar(() => andando() && q('.col-audio .painel-op.escolhido')?.getAttribute('data-faixa') === audioAlvo, 5000, 18000);
    const idiomaAudio = tx('.col-audio .painel-op.escolhido .painel-nome') || 'desconhecido';
    c.confere(trocou && audioAlvo != null && audioAlvo !== audioAntes, 'áudio trocou de faixa');
    c.nota(`áudio: ${idiomaAudio}`);
    const ta = tempoReal();
    await dorme(3000);
    c.confere(andando() && tempoReal() >= ta + 2.5, 'relógio continuou andando após trocar áudio (3 s)');
    acao('Voltar fecha só o painel');
    await tecla('voltar', 1, 200);
    c.confere(!q('.painel-faixas') && q('.player'), 'Voltar fechou só o painel');
    // A troca de áudio pode ter reaberto a legenda. Nunca usar a fala antiga como prova visual.
    await aguardar(fala, Math.max(0, prazoLegenda - Date.now()), 15000);
    const visivel = !!fala();
    c.confere(visivel, 'legenda visível para a conferência na TV');
    // Congela a fala para dar tempo de ler, sem esperar o relógio do OSD decidir quando continuar.
    const congelar = visivel && andando();
    if (congelar) {
      await tecla('tocarPausar', 1, 100);
      c.confere(await aguardar(() => tx('.osd-estado') === 'Pausado', 700, 14000) && !!fala(), 'fala permaneceu na pausa de conferência');
    }
    acao(`Confira: legenda ${idiomaLegenda} e áudio ${idiomaAudio}`);
    await dorme(4000);
    if (congelar) await tecla('tocarPausar', 1, 200);
    acao('azul abre e fecha o painel');
    await tecla('azul', 1, 250); c.confere(q('.painel-faixas'), 'azul abriu o painel');
    await tecla('azul', 1, 250); c.confere(!q('.painel-faixas'), 'azul fechou o painel');
    acao('verde 2× = atraso da legenda +200 ms');
    await tecla('verde', 2); c.confere(tx('.osd-aviso'), 'aviso do atraso');
    await dorme(250);
    await tecla('vermelha', 2); await dorme(250); // devolve o atraso a zero
    acao('baixo = informações; Voltar fecha só a ficha');
    await tecla('baixo', 1, 250); c.confere(q('.player-info'), 'baixo abriu a ficha');
    await tecla('voltar', 1, 250); c.confere(!q('.player-info') && q('.player'), 'Voltar fechou só a ficha');
    acao('amarela = informações');
    await tecla('amarela', 1, 250); c.confere(q('.player-info'), 'amarela abriu a informação');
    await dorme(1000);
    await tecla('amarela', 1, 250); c.confere(!q('.player-info'), 'amarela fechou a informação');
    acao('pausa e continua');
    await tecla('tocarPausar');
    c.confere(await esperar(() => tx('.osd-estado') === 'Pausado', 1000), 'pausou');
    await dorme(1500);
    await tecla('tocarPausar');
    c.confere(await esperar(() => tx('.osd-estado') !== 'Pausado', 1000), 'voltou a tocar');
    await dorme(1500);
    acao('Voltar sai do player');
    await tecla('voltar', 1, 900);
    c.confere(await esperar(() => !q('.player'), 1500), 'player fechou');
  } },
  { nome: '"Do início" no Continuar assistindo', async fazer(c) {
    await irAoCartao00();
    acao('1º cartão → Título');
    await tecla('ok');
    c.confere(await esperar(() => q(TITULO + ' .titulo-botoes'), 10000), 'Título abriu');
    await dorme(1500);
    acao('botão Do início do alvo de Assistir');
    const pronto = await focarAcaoTitulo('Do início');
    if (pronto) c.confere(tx(TITULO + ' .botao.foco .rotulo-foco') === 'Do início', 'nome do botão aparece');
    if (!pronto) { c.nota('não testado: o 1º cartão não está começado'); return; }
    acao('OK toca do zero');
    await tecla('ok');
    c.confere(await esperar(() => q('.player'), 5000), 'player abriu');
    const tocou = await tocando(1);
    c.confere(tocou, 'vídeo começou');
    c.confere(tocou && relogio() < 90, 'começou do zero');
    await dorme(2500);
    await tecla('voltar', 1, 1200);
    c.confere(await esperar(() => !q('.player'), 5000), 'player fechou');
  } },
  { nome: 'Player reaberto 2 vezes', async fazer(c) {
    const erros = estado.erros.length;
    for (let i = 1; i <= 2; i++) {
      acao(`abertura ${i} de 2`);
      await menu(4);
      c.confere(await esperar(() => q('.player'), 5000), `abertura ${i}: player abriu`);
      c.confere(await tocando(1), `abertura ${i}: tocou`);
      await dorme(2000);
      await tecla('voltar', 1, 1200);
      c.confere(await esperar(() => !q('.player'), 5000), `abertura ${i}: fechou`);
    }
    c.confere(estado.erros.length === erros, 'nenhum erro novo');
  } },
  { nome: 'Ajustes: tema, histórico e Sobre', async fazer(c) {
    acao('menu → Ajustes');
    await menu(3);
    c.confere(await esperar(() => q('.tela.ajustes:not(.oculto)'), 5000), 'Ajustes abriu');
    await tecla('cima', LINHAS.length, 120);
    await tecla('baixo', LINHAS.indexOf('tema'), RAPIDO);
    const tema = document.documentElement.getAttribute('data-tema');
    acao('troca o tema e desfaz');
    await tecla('direita', 1, 1800);
    c.confere(document.documentElement.getAttribute('data-tema') !== tema, 'tema trocou');
    await tecla('esquerda', 1, 1000);
    c.confere(document.documentElement.getAttribute('data-tema') === tema, 'tema voltou');
    acao('Últimas reproduções');
    await tecla('baixo', LINHAS.indexOf('diagnostico') - LINHAS.indexOf('tema'), RAPIDO); await tecla('ok');
    await tecla('baixo', DIAGNOSTICO.indexOf('historico'), RAPIDO); await tecla('ok', 1, 1800);
    c.confere(q('.ajustes-painel'), 'histórico abriu');
    await tecla('voltar', 1, 700);
    c.confere(!q('.ajustes-painel') && q('.tela.ajustes:not(.oculto)'), 'Voltar fechou só o painel');
    acao('Sobre');
    await tecla('voltar', 1, 700);
    await tecla('baixo', LINHAS.indexOf('sobre') - LINHAS.indexOf('diagnostico'), RAPIDO); await tecla('ok', 1, 1500);
    c.confere(q('.sobre-tv'), 'Sobre abriu');
    c.confere(!q('.sobre-tv .tela-dica'), 'Sobre sem rodapé de teclas');
    await tecla('baixo', 4, 400); await dorme(800);
    await tecla('voltar', 1, 700);
    await tecla('voltar', 1, 700);
    c.confere(!q('.tela.ajustes'), 'Ajustes fechou');
  } },
  { nome: 'Autoteste da grade (20 s)', async fazer(c) {
    const n0 = estado.resultados.length;
    acao('Diagnóstico → Autoteste da grade, 20 s');
    autotesteLigado = true;
    await menu(5);
    await dorme(20000);
    autotesteLigado = false;
    await tecla('voltar', 1, 1000); // Voltar para o autoteste e grava o resultado
    const r = estado.resultados.length > n0 ? estado.resultados[estado.resultados.length - 1] : null;
    c.confere(r, 'resultado gravado');
    if (r) {
      c.nota(`${r.fpsMedio} fps médio, mín ${r.fpsMin}, ${r.longos} quadros longos, tecla ${r.latMediaMs} ms`);
      c.confere(r.fpsMedio >= 40, 'média de 40 fps ou mais');
    }
  } },
  { nome: 'Popup de sair abre e fecha', async fazer(c) {
    await irAoCartao00();
    // Na Base v2 o 1º Voltar na 1ª fileira sobe ao destaque; só o Voltar no destaque abre o popup.
    acao('Voltar até o destaque');
    await tecla('voltar', 1, 800);
    c.confere(await esperar(() => q('.inicio .bt.foco'), 2000), 'Voltar subiu ao destaque');
    acao('Voltar no começo do Início');
    await tecla('voltar', 1, 1000);
    c.confere(await esperar(() => q('.popup'), 3000), 'popup apareceu');
    await dorme(1500);
    await tecla('voltar', 1, 800); // fecha sem passar por "Sair"
    c.confere(!q('.popup'), 'popup fechou');
  } },
  { nome: 'Canais: guia e troca de canal', async fazer(c) {
    const sessao = sessaoGuardada();
    if (!sessao || !pode(sessao, 'tvaovivo')) { c.pular('sem TV ao vivo nesta conta'); return; }
    await menu('canais');
    const abriu = await esperar(() => q('.canais:not(.oculto) .canal-linha'), 18000);
    c.confere(abriu, 'Canais abriu com guia');
    if (!abriu) return;
    acao('guia: baixo 3 canais, direita 2 programas');
    // A tela lembra a zona: sobe às categorias, desce à guia e usa o primeiro canal.
    for (let i = 0; i < 194 && !q('.canais[data-zona="categorias"]'); i++) await tecla('cima', 1, 30);
    await tecla('baixo');
    const antes = q('.canais')?.getAttribute('data-horario');
    const canalAntes = Number(q('.canais')?.getAttribute('data-canal'));
    comecar('canais');
    try {
      await tecla('baixo', 3, RAPIDO);
      c.confere(Number(q('.canais')?.getAttribute('data-canal')) === canalAntes + 3, 'desceu 3 canais');
      c.confere(q('.canais')?.getAttribute('data-horario') === antes, 'vertical manteve horário');
      await tecla('direita', 2, RAPIDO);
      await dorme(1800);
      c.confere(q('.canais .canal-programa.foco'), 'programa em foco');
    } finally {
      const r = terminar();
      if (r) { enviar('canais.fps', r); c.nota(`${r.fpsMedio} fps, mín ${r.fpsMin}`); c.confere(r.fpsMedio >= 47, 'guia: média de 47 fps ou mais'); }
    }
    await tecla('voltar');
    c.confere(!q('.canais:not(.oculto)'), 'Voltar fechou Canais');
  } },
];

/** Tecla do controle durante o teste: para o teste. Na tela final: fecha o quadro. A tecla é engolida. */
function teclaReal(_t: Tecla | null): boolean {
  if (roteiro.ativo) { cancelado = true; return true; }
  if (roteiro.final) { roteiro.final = false; interceptar(null); avisar(); return true; }
  return false;
}

function guardar() {
  try {
    localStorage.setItem(CHAVE, JSON.stringify({ quando: Date.now(), versao: __HS_TV_VERSAO__, parado: roteiro.parado, passos: roteiro.passos }));
  } catch { /* sem espaço: fica só na tela */ }
}

export function ultimoRoteiro(): { quando: number; versao: string; parado: boolean; passos: ResultadoPasso[] } | null {
  try { const r = JSON.parse(localStorage.getItem(CHAVE) || 'null'); return r && Array.isArray(r.passos) ? r : null; } catch { return null; }
}

/** Desfaz o que o teste deixou (autoteste rodando, telas abertas, tema trocado) e só desliga o modo teste com o
    player fechado: o fim da sessão do player também não vai ao servidor. Se o player não fechar, o modo teste fica
    ligado até alguém fechar o player. */
async function encerrarModoTeste(temaAntes: string) {
  if (autotesteLigado) { autotesteLigado = false; despachar('voltar'); await esperaCrua(900); } // para o autoteste
  for (let i = 0; i < 8 && algoAberto(); i++) { despachar('voltar'); await esperaCrua(900); }
  if (preferencias().tema !== temaAntes) mudarPreferencia('tema', temaAntes as never);
  while (q('.player')) await esperaCrua(500);
  await esperaCrua(1500);
  modoTeste.ativo = false;
}

export async function iniciarRoteiro() {
  if (!ferramentas.ligadas) return;
  if (roteiro.ativo || encerrando) return;
  cancelado = false;
  autotesteLigado = false;
  modoTeste.ativo = true;
  const temaAntes = preferencias().tema as string;
  Object.assign(roteiro, { ativo: true, final: false, atual: 0, total: PASSOS.length, nome: '', acao: '', passos: [], parado: false });
  interceptar(teclaReal);
  avisar();
  enviar('roteiro.inicio', { total: PASSOS.length });
  try {
    for (let i = 0; i < PASSOS.length; i++) {
      const p = PASSOS[i];
      roteiro.atual = i + 1; roteiro.nome = p.nome; roteiro.acao = ''; avisar();
      const c = new Checagem();
      const t0 = performance.now();
      let erro: string | undefined;
      try { await p.fazer(c); } catch (e) {
        if (e instanceof Parado) throw e;
        erro = String((e as Error).message || e).slice(0, 120);
      }
      const r = fecharPasso(p.nome, c, performance.now() - t0, erro);
      roteiro.passos.push(r); avisar();
      enviar('roteiro', telemetriaDoPasso(i, r));
      await voltarAoInicio();
      await dorme(600);
    }
  } catch (e) {
    if (!(e instanceof Parado)) throw e;
    roteiro.parado = true;
  } finally {
    roteiro.ativo = false;
    roteiro.final = true;
    roteiro.acao = '';
    guardar();
    enviar('roteiro.fim', { ...resumoRoteiro(roteiro.passos, PASSOS.length, roteiro.parado), erros: estado.erros.length });
    avisar();
    encerrando = true;
    encerrarModoTeste(temaAntes).then(() => { encerrando = false; }, () => {
      encerrando = false;
      if (!q('.player')) modoTeste.ativo = false;
    });
  }
}
