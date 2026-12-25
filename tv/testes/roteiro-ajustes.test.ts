import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
import { Checagem } from '../src/nucleo/roteiro.ts';
import { BASICAS, EXTRAS } from '../src/nucleo/ferramentas.ts';

// Executa o passo real com a lista real da tela; DOM e teclas simulados, sem rede.
const ler = (n: string) => readFileSync(new URL('../src/' + n, import.meta.url), 'utf8');
const fonte = ler('roteiro.ts');
const ini = fonte.indexOf("{ nome: 'Ajustes: tema, histórico e Sobre'");
const fim = fonte.indexOf("  { nome: 'Autoteste da grade", ini);
const corpo = fonte.slice(ini, fim).split('async fazer(c) {')[1].replace(/\}\s*\},\s*$/, '');
const js = ts.transpileModule(`(async function(c: any) { ${corpo} })`, { compilerOptions: { target: ts.ScriptTarget.ES2020 } }).outputText;
const diagnostico = ler('telas/ajustes.tsx').match(/const DIAGNOSTICO: Linha\[\] = (.*);/)![1];
const lista = ler('telas/ajustes.tsx').match(/const LINHAS: Linha\[\] = (.*);/)![1];

for (const [canal, ligadas] of [['teste', true], ['estavel', true], ['estavel', false]] as const) test(`roteiro de Ajustes em ${canal}${ligadas ? '' : ' sem as ferramentas'}: Tema, Histórico e Sobre sem alterar Base/Efeitos`, async () => {
  const LINHAS: string[] = runInNewContext(ts.transpileModule(lista, {compilerOptions:{target:ts.ScriptTarget.ES2020}}).outputText, { __HS_TV_CANAL__: canal, TEMAS: [1,2] });
  const DIAGNOSTICO: string[] = runInNewContext(ts.transpileModule(diagnostico, {compilerOptions:{target:ts.ScriptTarget.ES2020}}).outputText, { BASICAS, EXTRAS, ferramentas: { ligadas } });
  assert.deepEqual([...DIAGNOSTICO], ligadas ? ['historico', 'medidas', 'roteiro', 'autoteste', 'player', 'fps'] : ['historico', 'medidas']);
  for (let inicial = 0; inicial < LINHAS.length; inicial++) {
    let diag = false;
    let i = inicial, aberto = false, painel = '', tema = 'glicinia';
    const alteradas: string[] = [], paineis: string[] = [];
    const c = new Checagem();
    await runInNewContext(js, {
      LINHAS, DIAGNOSTICO, RAPIDO: 200, acao: () => {}, menu: async () => { aberto = true; }, dorme: async () => {},
      esperar: async (cond: () => unknown) => !!cond(),
      document: { documentElement: { getAttribute: () => tema } },
      q: (s: string) => s === '.sobre-tv .tela-dica' ? false : s === '.sobre-tv' ? painel === 'sobre' : s === '.ajustes-painel' ? !!painel : aberto,
      tecla: async (t: string, n = 1) => {
        for (let k = 0; k < n; k++) {
          if (t === 'voltar') { if (painel) painel = ''; else if (diag) { diag = false; i = LINHAS.indexOf('diagnostico'); } else aberto = false; continue; }
          if (painel) continue;
          const linhas = diag ? DIAGNOSTICO : LINHAS;
          if (t === 'cima') i = Math.max(0, i - 1);
          else if (t === 'baixo') i = Math.min(linhas.length - 1, i + 1);
          else if (t === 'ok' && linhas[i] === 'diagnostico') { diag = true; i = 0; }
          else if (t === 'ok' && ['historico', 'sobre'].includes(linhas[i])) {
            painel = linhas[i]; paineis.push(painel);
          } else if (['direita', 'esquerda', 'ok'].includes(t)) {
            alteradas.push(LINHAS[i]);
            if (LINHAS[i] === 'tema') tema = t === 'esquerda' ? 'glicinia' : 'oled';
          }
        }
      },
    })(c);
    assert.deepEqual(c.falhas, [], `foco inicial: ${LINHAS[inicial]}`);
    assert.deepEqual(alteradas, ['tema', 'tema']);
    assert.deepEqual(paineis, ['historico', 'sobre']);
    assert.equal(tema, 'glicinia');
  }
});
