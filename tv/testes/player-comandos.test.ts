import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
import { criarFocoPainel, moverPainel } from '../src/nucleo/player.ts';
import { PilhaVoltar } from '../src/nucleo/voltar.ts';
import { focoInicialInformacoes, versoesInformacoes, montarInformacoes, juntarFontes, moverInfo } from '../src/nucleo/informacoes.ts';
import { proximaVersao } from '../src/nucleo/player-hud.ts';

// Executa os manipuladores reais do player com AVPlay/DOM mínimos, como o teste do roteiro.
const fonte = readFileSync(new URL('../src/telas/player.tsx',import.meta.url),'utf8');
const comandos = fonte.slice(fonte.indexOf('    /* ---------- OSD, painel e informação'),fonte.indexOf('    /* ---------- relógios'));
const reabrir = fonte.slice(fonte.indexOf('    function reabrir('),fonte.indexOf('    /* ---------- escolhas do painel'));
const js = ts.transpileModule(`(function() {
  let fonteEscolhida = 'a', escolhido = true, audioSel = 2, legendaSel = 3;
  let tirarPainel = null, tirarInfo = null, ultimaAtividade = 0, atrasoMs = 0, leg = null, falas = null;
  let reaberturas = 0, geracaoLegenda = 0;
  ${reabrir}
  ${comandos}
})()`,{compilerOptions:{target:ts.ScriptTarget.ES2020}}).outputText;

function bancada(estado = 'tocando', pausaInfo = false, proximo = '', aoVivo = false) {
  let tecla: (t:string) => void = () => {};
  let saiu = 0, tocou = 0, pausou = 0, prox = 0;
  const reabriu: {pedido: {fonteId:string}; desde:number; pausado:boolean}[] = [];
  const vr = {current:{estado,pausaInfo,visivel:true,painel:false,info:false,infoFoco:0,ficha:null as ReturnType<typeof montarInformacoes> | null,alvo:-1,prox:proximo,
    foco:criarFocoPainel(0,0),audios:[{jf:1,nome:'Inglês'},{jf:2,nome:'Português (Brasil)'}],legendas:[{jf:-1,nome:'Desligada'},{jf:3,nome:'Português (Brasil)'}],versoes:['a','b'],pulo:null}};
  const fontes = ['a','b'].map(Id => ({Id,Path:`/srv/${Id}.mkv`,MediaStreams:[{Type:'Video',Index:0,Width:1920,Height:1040}]}));
  const plano = {fontesMidia:fontes,fonteId:'a',fluxos:fontes[0].MediaStreams,item:{},metodo:'DirectPlay',como:'direto, sem conversão'};
  const pilha = new PilhaVoltar();
  const vazio = () => {};
  const acoes = {current: (_acao: string) => {}};
  const rolagens: number[] = [];
  const canais: string[] = [];
  runInNewContext(js, {
    mudar:(p: Partial<typeof vr.current>) => {vr.current = {...vr.current,...p};},
    aoVivo:aoVivo ? {lista:[{Id:'a'},{Id:'b'},{Id:'c'}]} : undefined,
    canalAtual:{Id:'a'},alvoId:'a',setCanalVivo:(c:{Id:string})=>canais.push(c.Id),setProgramacaoViva:vazio,vr,plano,criarFocoPainel,moverPainel,montarInformacoes,juntarFontes,moverInfo,focoInicialInformacoes,versoesInformacoes,proximaVersao,
    vivo:true,performance:{now:() => 1000},window:{setTimeout:() => 1},clearTimeout:vazio,
    document:{addEventListener:vazio,querySelector:() => ({scrollBy:({top}:{top:number}) => rolagens.push(top)})},pilhaVoltar:pilha,acoes,
    cancelarPrevia:vazio,pararReligar:vazio,anotar:vazio,avisar:vazio,escolherAudio:vazio,escolherLegenda:vazio,
    estadoAv:() => estado === 'pausado' ? 'PAUSED' : 'PLAYING',
    av:{play:() => {tocou++;},pause:() => {pausou++;}},
    aoSair:() => {saiu++;},ouvir:(fn:typeof tecla) => {tecla=fn;return vazio;},
    irProximo:() => {prox++;},prox:proximo,aoProximo:vazio,retomarEm:0,ultimoPedido:{},
    relogio:{segundos:() => 123},saltar:vazio,fazerPulo:vazio,teclaDe:() => null,
    pararContagem:vazio,cancelarSalto:vazio,soltarLegenda:vazio,fecharPlano:vazio,fechar:vazio,
    iniciar:(pedido:{fonteId:string},desde:number,pausado:boolean) => {reabriu.push({pedido,desde,pausado});},
  });
  return {vr,reabriu,canais,acao:(a:string) => acoes.current(a),rolagens,tecla:(t:string) => {if (t !== 'voltar' || !pilha.voltar()) tecla(t);},conta:() => ({saiu,tocou,pausou,prox})};
}
for (const estado of ['tocando','pausado']) {
  for (const t of ['cima','azul']) test(`${estado}: ${t} abre faixas com foco na atual; Voltar fecha só painel`, () => {
    const b = bancada(estado);
    b.tecla(t);
    assert.equal(b.vr.current.painel,true);
    assert.equal(b.vr.current.foco.coluna,0);
    assert.equal(b.vr.current.foco.linha[0],1);
    b.tecla('voltar');
    assert.equal(b.vr.current.painel,false);
    assert.deepEqual(b.conta(),{saiu:0,tocou:0,pausou:0,prox:0});
  });
  for (const t of ['baixo','amarela']) test(`${estado}: ${t} abre ficha navegável; troca versão no mesmo ponto e estado`, () => {
    const b = bancada(estado);
    b.tecla(t);
    assert.equal(b.vr.current.info,true);
    assert.equal(b.vr.current.ficha?.versoes.length,2);
    b.tecla('ok'); // versão atual não reabre
    assert.equal(b.reabriu.length,0);
    b.tecla('baixo');
    assert.equal(b.vr.current.info,true);
    assert.equal(b.vr.current.infoFoco,1);
    b.tecla('ok');
    assert.equal(b.vr.current.info,false);
    assert.deepEqual(JSON.parse(JSON.stringify(b.reabriu)),[{pedido:{fonteId:'b'},desde:123,pausado:estado === 'pausado'}]);
  });
}
test('pausa informativa não engole ↑/↓; ficha fecha por Voltar sem retomar vídeo', () => {
  const b = bancada('pausado',true);
  b.tecla('baixo');
  assert.equal(b.vr.current.info,true);
  b.tecla('voltar');
  assert.equal(b.vr.current.info,false);
  assert.deepEqual(b.conta(),{saiu:0,tocou:0,pausou:0,prox:0});
});
test('ficha: foco chega a Próximo episódio depois das versões', () => {
  const b = bancada('tocando',false,'T1:E2');
  b.tecla('baixo'); b.tecla('baixo'); b.tecla('baixo');
  assert.equal(b.vr.current.infoFoco,2);
  b.tecla('ok');
  assert.equal(b.conta().prox,1);
});

test('Cinema: Informações na pausa abre por ação sem retomar vídeo', () => {
  const b=bancada('pausado',true);
  b.acao('info');
  assert.equal(b.vr.current.info,true);
  assert.equal(b.vr.current.pausaInfo,false);
  assert.equal(b.conta().tocou,0);
});
test('Cinema: ficha permite ler todos os dados por lados sem trocar versão ou posição', () => {
  const b=bancada('tocando'); b.tecla('baixo');
  b.tecla('direita'); b.tecla('esquerda');
  assert.deepEqual(b.rolagens,[160,-160]);
  assert.equal(b.vr.current.infoFoco,0);
  assert.equal(b.reabriu.length,0);
});

test('ao vivo: CH+/CH− trocam na lista e reabrem no zero, com retorno circular', () => {
  const b = bancada('tocando', false, '', true);
  b.tecla('canalMais'); b.tecla('canalMais'); b.tecla('canalMenos'); b.tecla('canalMenos'); b.tecla('canalMenos');
  assert.deepEqual(b.canais, ['b','c','b','a','c']);
  assert.equal(b.reabriu.length,5);
  assert.ok(b.reabriu.every(r => r.desde === 0));
  b.tecla('cima');
  assert.equal(b.vr.current.painel,true);
  b.tecla('canalMais');
  assert.equal(b.canais.length,5);
  b.tecla('voltar'); b.tecla('baixo');
  assert.equal(b.vr.current.info,true);
});
test('ao vivo: enquanto abre, CH+ não empilha uma segunda abertura', () => {
  const b = bancada('carregando', false, '', true);
  b.tecla('canalMais');
  assert.equal(b.reabriu.length,0);
  assert.equal(b.canais.length,0);
});
