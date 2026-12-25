import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';

const fonte = readFileSync(new URL('../src/telas/titulo.tsx', import.meta.url),'utf8');
const trecho = fonte.slice(fonte.indexOf('  useTela({ ...p, oculto: p.oculto || !dados }, t => {'), fonte.indexOf('  useEffect(() => {\n    if (detalhes'));
const js = ts.transpileModule(trecho, {compilerOptions:{target:ts.ScriptTarget.ES2020}}).outputText;
function bancada(zona = 'episodios', detalhes = false) {
  let tecla: (t:string)=>void=()=>{};
  const ep={Id:'ep3',UserData:{PlaybackPositionTicks:123}};
  const alvo={Id:'ep1',UserData:{PlaybackPositionTicks:456}};
  const chamadas: string[]=[];
  runInNewContext(js, {
    useTela:(_:unknown,fn:typeof tecla)=>{tecla=fn;}, dados:{titulo:{Id:'serie'}}, detalhes, sinopse:{current:null},
    f:{zona,episodio:0,botao:0},eps:[ep],alvo,
    p:{aoTocar:(id:string,pos:number)=>chamadas.push(`play:${id}:${pos}`)},
    posicao:(it:typeof ep)=>it.UserData.PlaybackPositionTicks,
    parecidos:[],temps:[],botoes:['principal'],acionar:(a:string)=>chamadas.push('acao:'+a),
    setDetalhes:(v:boolean)=>chamadas.push('detalhes:'+v),
  });
  return {tecla:(t:string)=>tecla(t),chamadas};
}
test('episódio: OK, Play e Play/Pause tocam a prévia na posição salva',()=>{
  for(const t of ['ok','tocar','tocarPausar']) {
    const b=bancada(); b.tecla(t); assert.deepEqual(b.chamadas,['play:ep3:123']);
  }
});
test('fora dos episódios, Play toca o alvo do botão',()=>{
  const b=bancada('botoes'); b.tecla('tocar'); assert.deepEqual(b.chamadas,['play:ep1:456']);
});
test('Detalhes: OK fecha a camada sem tocar',()=>{
  const b=bancada('botoes',true); b.tecla('ok'); assert.deepEqual(b.chamadas,['detalhes:false']);
});
