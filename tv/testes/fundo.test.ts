import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
const fonte = readFileSync(new URL('../src/comp/fundo.tsx',import.meta.url),'utf8');
const js = ts.transpileModule(fonte,{compilerOptions:{target:ts.ScriptTarget.ES2020,jsx:ts.JsxEmit.ReactJSX,jsxImportSource:'preact'}}).outputText.replace(/^import .*;$/gm,'').replace('export function Fundo','function Fundo');
function bancada() {
  const timers = new Map<number,()=>void>(); let id=0, indice=0;
  const refs: {current:unknown}[]=[];
  const decodes: {ok():void; falha():void}[]=[];
  const imgs=Array.from({length:2},()=>({src:'',style:{opacity:'0'},removeAttribute(){this.src='';},getAttribute(){return this.src;},decode(){return new Promise<void>((ok,falha)=>decodes.push({ok,falha:()=>falha(Error('decode'))}));}}));
  const contexto = {
    clearTimeout:(i:number)=>timers.delete(i),
    _jsx:()=>null,_jsxs:()=>null,
    useState:()=>['',()=>{}],
    useRef:(v:unknown)=>refs[indice++] ||= {current:indice===1 ? {querySelectorAll:()=>imgs} : v},
    useLayoutEffect:(fn:()=>void | (()=>void))=>{limpar?.();limpar=fn() || undefined;},
    window:{setTimeout:(fn:()=>void)=>{timers.set(++id,fn);return id;},clearTimeout:(i:number)=>timers.delete(i)},
  };
  let limpar:(()=>void)|undefined;
  const Fundo = runInNewContext(js+'; Fundo',contexto);
  return {imgs,decodes,render:(url:string,suspenso=false)=>{indice=0;Fundo({url,suspenso});},timer:()=>{const jobs=[...timers.values()];timers.clear();jobs.forEach(f=>f());},desmontar:()=>limpar?.()};
}
const micro = async()=>{await Promise.resolve();await Promise.resolve();};
test('fundo real: decode antigo não troca e falha conserva a imagem anterior',async()=>{
  const b=bancada();
  b.render('a'); b.timer(); assert.equal(b.imgs[1].src,'a');
  b.render('b'); b.timer(); b.decodes[0].ok(); await micro();
  assert.equal(b.imgs[1].style.opacity,'0');
  b.decodes[1].ok(); await micro(); assert.equal(b.imgs[1].style.opacity,'1'); assert.equal(b.imgs[1].src,'b');
  b.render('falha');b.timer(); b.decodes[2].falha(); await micro();
  assert.equal(b.imgs[1].src,'b'); assert.equal(b.imgs[1].style.opacity,'1'); assert.equal(b.imgs[0].src,'');
});
test('fundo real: suspensão descarta as duas imagens e decode pendente não as ressuscita',async()=>{
  const b=bancada();b.render('a');b.timer();b.decodes[0].ok();await micro();
  b.render('b');b.timer();b.render('b',true);
  b.decodes[1].ok();await micro();
  assert.ok(b.imgs.every(i=>!i.src && i.style.opacity==='0'));
});
test('fundo real: desmontagem cancela o atraso antes de pedir a imagem',()=>{
  const b=bancada();b.render('a');b.desmontar();b.timer();
  assert.ok(b.imgs.every(i=>!i.src));assert.equal(b.decodes.length,0);
});
