import { test } from 'node:test';
import assert from 'node:assert/strict';
import { nomeIdioma, rotuloResolucao } from '../src/nucleo/midia.ts';
import { linhasInformacoes, versoesInformacoes, focoInicialInformacoes, montarInformacoes, moverInfo, faixaVideo, juntarFontes } from '../src/nucleo/informacoes.ts';
import { alvoParaAssistir } from '../src/nucleo/assistir.ts';
import { resumoMidia } from '../src/nucleo/titulo.ts';

for (const [w,h,r] of [[3840,1608,'4K'],[3200,1200,'4K'],[1920,1040,'1080p'],[1800,800,'1080p'],[1280,536,'720p'],[1200,500,'720p'],[960,576,'576p'],[960,480,'480p'],[640,360,'360p']] as const) {
  test(`resolução ${w}×${h}: ${r} na função e nos detalhes`, () => {
    assert.equal(rotuloResolucao(w,h), r);
    assert.match(resumoMidia([{Type:'Video',Width:w,Height:h}]), new RegExp(r));
  });
}
test('resolução ausente não inventa dados', () => assert.equal(rotuloResolucao(),''));
for (const l of ['por','pob','pt-BR','pt_br','Brazilian']) test(`idioma ${l}`, () => assert.equal(nomeIdioma(l), 'Português (Brasil)'));
for (const t of ['Portugal','European','pt-PT']) test(`idioma português com título ${t}`, () => assert.equal(nomeIdioma('por',t), 'Português (Portugal)'));
for (const t of ['Latin','LatAm','es-419']) test(`espanhol com título ${t}`, () => assert.equal(nomeIdioma('spa',t), 'Espanhol (América Latina)'));
for (const [l,n] of Object.entries({eng:'Inglês',jpn:'Japonês',spa:'Espanhol',fra:'Francês',ita:'Italiano',deu:'Alemão',ger:'Alemão',kor:'Coreano',chi:'Chinês',zho:'Chinês',rus:'Russo',und:'Idioma não informado','':'Idioma não informado','pt-PT':'Português (Portugal)','es-419':'Espanhol (América Latina)'})) test(`idioma ${l || 'vazio'} por extenso`, () => assert.equal(nomeIdioma(l),n));

const fluxos = [{Type:'Video',Index:0,Width:1920,Height:1040,Codec:'h264',Profile:'High',BitDepth:8,VideoRangeType:'SDR',RealFrameRate:23.976},
  {Type:'Audio',Index:2,Language:'eng',Codec:'aac',Channels:6,BitRate:640000}, {Type:'Subtitle',Index:3,Language:'por'}];
const plano = {fontes:[{Id:'a',Path:'/srv/privado/filme.mkv',Container:'mkv',Size:12e9,Bitrate:20e6,MediaStreams:fluxos}],fonteId:'a',fluxos,audio:2,legenda:3,metodo:'DirectPlay',como:'direto, sem conversão'};
test('ficha: arquivo sem diretórios, metadados e versão atual', () => {
  const f = montarInformacoes(plano);
  assert.equal(f.arquivo[0][1], 'filme.mkv');
  assert.ok(!JSON.stringify(f).includes('/srv'));
  assert.match(JSON.stringify(f.video), /1080p.*1920×1040/);
  assert.match(f.audio, /Inglês.*AAC.*5.1.*640 kb\/s/);
  assert.equal(f.legenda,'Português (Brasil)');
  assert.equal(f.versoes[0].atual,true);
  assert.match(f.versoes[0].rotulo,/1080p.*12 GB/);
  assert.equal(f.reproducao,'Direto, sem conversão');
  assert.match(JSON.stringify(f.video),/23,976 fps/);
});
test('ficha: caminho Windows e dados ausentes', () => {
  const f = montarInformacoes({...plano,fontes:[{Id:'a',Path:'C:\\privado\\filme.mkv'}],fluxos:[],audio:-1,legenda:-1,metodo:'Transcode',como:'áudio AAC'});
  assert.equal(f.arquivo[0][1], 'filme.mkv');
  assert.equal(f.legenda,'Desligada');
  assert.equal(f.audio,'Idioma não informado');
  assert.match(f.reproducao,/Com conversão/);
  assert.match(JSON.stringify(f.video),/Não informad/);
});
test('ficha: versões distintas, profundidade e faixa dinâmica', () => {
  const v = {...fluxos[0],Width:3840,Height:1608,BitDepth:10,VideoRangeType:'HDR10Plus'};
  const f = montarInformacoes({...plano,fontes:[...plano.fontes,{Id:'b',Size:58e9,MediaStreams:[v]}],fonteId:'b',fluxos:[v]});
  assert.deepEqual(f.versoes.map(v => v.atual),[false,true]);
  assert.equal(f.versoes[1].rotulo,'4K · HDR10+ · 58 GB');
  assert.match(JSON.stringify(f.video),/10 bits/);
  assert.equal(faixaVideo({Type:'Video',Index:0,VideoRangeType:'DOVIWithHDR10'}),'Dolby Vision');
});
test('foco da ficha anda entre versões e botão sem sair dos limites', () => {
  assert.equal(moverInfo(0,'cima',3),0);
  assert.equal(moverInfo(0,'baixo',3),1);
  assert.equal(moverInfo(1,'baixo',3),2);
  assert.equal(moverInfo(2,'baixo',3),2);
  assert.equal(moverInfo(2,'cima',3),1);
  assert.equal(moverInfo(0,'baixo',0),0);
});

test('Play: série NextUp, fallback primeira temporada regular e temporada primeiro não visto', async () => {
  const ep = {Id:'e2',Type:'Episode',UserData:{PlaybackPositionTicks:123}};
  const api = {proximo:async (_:string) => ep, temporadas:async (_:string) => [{Id:'especial',Type:'Season',IndexNumber:0},{Id:'t1',Type:'Season',IndexNumber:1}],episodios:async (_:string,t:string) => [{Id:t+'e1',Type:'Episode',UserData:{Played:true}},ep]};
  assert.equal(await alvoParaAssistir({Id:'s',Type:'Series'},api),ep);
  assert.equal(await alvoParaAssistir({Id:'t1',Type:'Season',SeriesId:'s'},api),ep);
  const fallback = await alvoParaAssistir({Id:'s',Type:'Series'},{...api,proximo:async () => null});
  assert.equal(fallback?.Id,'t1e1');
  assert.equal((await alvoParaAssistir({Id:'s',Type:'Series'},api))?.UserData?.PlaybackPositionTicks,123);
});
test('Play: série vazia e temporada toda vista não enviam contêiner ao player', async () => {
  const api = {proximo:async () => null,temporadas:async () => [],episodios:async () => [{Id:'e',Type:'Episode',UserData:{Played:true}}]};
  assert.equal(await alvoParaAssistir({Id:'s',Type:'Series'},api),null);
  assert.equal(await alvoParaAssistir({Id:'t',Type:'Season',SeriesId:'s'},api),null);
  assert.equal(await alvoParaAssistir({Id:'t',Type:'Season'},api),null);
  const filme = {Id:'m',Type:'Movie',UserData:{PlaybackPositionTicks:456}};
  assert.equal(await alvoParaAssistir(filme,api),filme);
});

test('PlaybackInfo de uma versão não esconde as demais MediaSources', () => {
  const versoes = ['a','b'].map(id => ({id,fluxos,tamanho:12e9}));
  const fontes = juntarFontes(versoes,[{Id:'b',Path:'/srv/outra.mkv',Size:58e9,MediaStreams:fluxos}]);
  const f = montarInformacoes({...plano,fontes,fonteId:'b'});
  assert.equal(f.versoes.length,2);
  assert.deepEqual(f.versoes.map(v => v.atual),[false,true]);
  assert.equal(f.arquivo[0][1],'outra.mkv');
  assert.match(f.versoes[1].rotulo,/58 GB/);
});

test('Play: ordena temporadas e episódios sem alterar a resposta do servidor', async () => {
  const eps = [{Id:'e3',Type:'Episode',IndexNumber:3},{Id:'e1',Type:'Episode',IndexNumber:1}];
  const api = {proximo:async () => null,temporadas:async () => [{Id:'t2',Type:'Season',IndexNumber:2},{Id:'t1',Type:'Season',IndexNumber:1}],episodios:async (_:string,t:string) => {assert.equal(t,'t1');return eps;}};
  assert.equal((await alvoParaAssistir({Id:'s',Type:'Series'},api))?.Id,'e1');
  assert.equal((await alvoParaAssistir({Id:'t1',Type:'Season',SeriesId:'s'},api))?.Id,'e1');
  assert.equal(eps[0].Id,'e3');
});

for (const [l,t,n] of [['spa','European Spanish','Espanhol (Espanha)'],['es-ES','Castilian Spanish','Espanhol (Espanha)'],['es-MX','','Espanhol (América Latina)'],['eng','European','Inglês'],['','Português Portugal','Português (Portugal)'],['ar','العربية [Full]','Árabe'],['zh-Hans','','Chinês'],['en-US','','Inglês'],['xx','portuguese','Idioma não informado']] as const)
  test(`idioma regional ${l} ${t}`, () => assert.equal(nomeIdioma(l,t),n));
const idiomasC = [['ara ar','Árabe'],['pol pl','Polonês'],['nld dut nl','Holandês'],['swe sv','Sueco'],['nor nob nno no nb nn','Norueguês'],['dan da','Dinamarquês'],['fin fi','Finlandês'],['tur tr','Turco'],['tha th','Tailandês'],['vie vi','Vietnamita'],['ind id','Indonésio'],['msa may ms','Malaio'],['hin hi','Hindi'],['heb he','Hebraico'],['ell gre el','Grego'],['ces cze cs','Tcheco'],['hun hu','Húngaro'],['ron rum ro','Romeno'],['ukr uk','Ucraniano'],['bul bg','Búlgaro'],['hrv hr','Croata'],['slk slo sk','Eslovaco'],['cat ca','Catalão'],['fil tgl tl','Filipino'],['tam ta','Tâmil'],['tel te','Télugo']];
for (const [codigos,nome] of idiomasC) for (const codigo of codigos.split(' ')) test(`idioma ampliado ${codigo}`, () => {assert.equal(nomeIdioma(codigo),nome);assert.equal(nomeIdioma(codigo+'-XX'),nome);});

test('Informações: sete linhas, vídeo único, versões só com alternativas e foco na atual', () => {
  const f = montarInformacoes(plano), linhas = linhasInformacoes(f);
  assert.deepEqual(linhas.map(l => l[0]), ['Arquivo','Tamanho','Vídeo','Bitrate','Áudio','Legenda','Reprodução']);
  assert.equal(linhas[2][1], '1080p · H.264 · 8 bits · SDR · 23,976 fps');
  assert.deepEqual(versoesInformacoes(f), []); assert.equal(focoInicialInformacoes(f),0);
  f.versoes.push({id:'b',atual:true,rotulo:'4K'}); f.versoes[0].atual=false;
  assert.equal(versoesInformacoes(f).length,2); assert.equal(focoInicialInformacoes(f),1);
});

for (const [l,n] of [['spa-ES','Espanhol (Espanha)'],['spa-MX','Espanhol (América Latina)'],['por-PT','Português (Portugal)'],['European Spanish','Espanhol (Espanha)'],['Castilian Spanish','Espanhol (Espanha)'],['Latin American Spanish','Espanhol (América Latina)']]) test(`variante textual ${l}`, () => assert.equal(nomeIdioma(l),n));
