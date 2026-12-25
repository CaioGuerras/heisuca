import { test } from 'node:test';
import assert from 'node:assert/strict';
import { celula, DUAS_HORAS, focoNoHorario, hora, janelaCanais, MEIA_HORA, meiaHora, noAr, podeTv, progressoPrograma, proximosIds, rotuloPrograma, terminaPrograma, type Programa } from '../src/nucleo/canais.ts';
const base = Date.parse('2026-12-14T12:00:00Z');
const programa = (id: string, ini: number, fim: number): Programa => ({ Id: id, ChannelId: 'canal', Name: id, StartDate: new Date(base + ini * 60000).toISOString(), EndDate: new Date(base + fim * 60000).toISOString() });
test('guia: posição e largura proporcionais em duas horas', () => {
  assert.deepEqual(celula(programa('a',30,60), base,1200), { x:300, largura:300 });
  assert.deepEqual(celula(programa('b',0,120), base,1200), { x:0, largura:1200 });
});
test('guia: recorta programas que atravessam ambas as bordas', () => {
  assert.deepEqual(celula(programa('a',-30,15),base,1200), { x:0, largura:150 });
  assert.deepEqual(celula(programa('b',90,150),base,1200), { x:900, largura:300 });
  assert.equal(celula(programa('c',-90,-30),base,1200).largura,0);
  assert.equal(celula(programa('d',130,150),base,1200).largura,0);
});
test('foco vertical preserva horário entre canais de grades diferentes', () => {
  const horario = base + 45*60000;
  assert.equal(focoNoHorario([programa('a',0,30),programa('b',30,60)],horario)?.Id,'b');
  assert.equal(focoNoHorario([programa('c',0,90),programa('d',90,120)],horario)?.Id,'c');
  assert.equal(focoNoHorario([programa('e',0,45),programa('f',45,120)],horario)?.Id,'f');
  assert.equal(horario,base+45*60000);
});
test('foco vertical: lacuna e canal sem EPG não lançam erro', () => {
  assert.equal(focoNoHorario([],base),undefined);
  assert.equal(focoNoHorario([programa('a',0,10),programa('b',30,60)],base+25*60000)?.Id,'b');
});
test('janela dos 190 canais: só quatro visíveis e uma folga, inclusive nas pontas', () => {
  for (let foco=0;foco<190;foco++) {
    const j=janelaCanais(190,foco);
    assert.ok(j.fim-j.inicio<=5);
    assert.ok(foco>=j.inicio && foco<j.inicio+4);
    assert.ok(j.fim<=190);
  }
  assert.deepEqual(janelaCanais(0,0),{inicio:0,fim:0});
  assert.deepEqual(janelaCanais(2,1),{inicio:0,fim:2});
  assert.deepEqual(janelaCanais(190,189),{inicio:186,fim:190});
});
test('rótulos respeitam início inclusivo, fim exclusivo e só o próximo é A seguir', () => {
  const a=programa('a',0,30),b=programa('b',30,60),c=programa('c',60,90);
  assert.equal(rotuloPrograma(a,base,b),'Ao vivo');
  assert.equal(rotuloPrograma(a,base+30*60000,b),'');
  assert.equal(rotuloPrograma(b,base,b),'A seguir');
  assert.equal(rotuloPrograma(c,base,b),'');
  assert.equal(noAr(a,base-1),false);
  assert.equal(terminaPrograma(a),`termina às ${hora(base+30*60000)}`);
  assert.equal(terminaPrograma(), 'Ao vivo');
});
test('progresso do programa é limitado a 0–1', () => {
  const a=programa('a',0,60);
  assert.equal(progressoPrograma(a,base-1),0);
  assert.equal(progressoPrograma(a,base+30*60000),.5);
  assert.equal(progressoPrograma(a,base+120*60000),1);
});
test('pode TV: Jellyfin exige policy explícita; infantil, Plex e indeterminado ficam sem acesso', () => {
  assert.equal(podeTv({tipo:'jellyfin'},{EnableLiveTvAccess:true}),true);
  assert.equal(podeTv({tipo:'jellyfin'},{EnableLiveTvAccess:false}),false);
  assert.equal(podeTv({tipo:'jellyfin'}),false);
  assert.equal(podeTv({tipo:'plex'},{EnableLiveTvAccess:true}),false);
});
test('cache arredonda janela por meia hora; últimas dez não repetem canal', () => {
  assert.equal(meiaHora(base+MEIA_HORA-1),base);
  assert.equal(meiaHora(base+MEIA_HORA),base+MEIA_HORA);
  assert.equal(DUAS_HORAS,120*60000);
  assert.deepEqual(proximosIds(['a','b','c'],'b'),['b','a','c']);
  assert.equal(proximosIds(Array.from({length:12},(_,i)=>String(i)),'novo').length,10);
});
