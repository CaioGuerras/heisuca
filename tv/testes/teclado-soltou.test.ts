import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
import { PilhaVoltar } from '../src/nucleo/voltar.ts';
import { Repetidor } from '../src/nucleo/repeticao.ts';

test('keyup chega só à tela ativa, preserva ouvintes da grade e desmontagem', () => {
  const eventos: Record<string, (e: any) => void> = {};
  const mod = { exports: {} as any };
  const fonte = readFileSync(new URL('../src/teclado.ts', import.meta.url), 'utf8');
  const js = ts.transpileModule(fonte, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText;
  runInNewContext(js, {
    exports: mod.exports, module: mod,
    require: (id: string) => {
      if (id.includes('/teclas')) return { registrarTeclas() {}, teclaDe: (e: any) => e.tecla };
      if (id.includes('/voltar')) return { PilhaVoltar };
      if (id.includes('/repeticao')) return { Repetidor };
      if (id.includes('/medidas')) return { marcarTecla() {} };
      if (id.includes('/abertura')) return { aberturaCobre: () => false };
      throw new Error(id);
    },
    performance: { now: () => 100 },
    document: { activeElement: null, addEventListener: (t: string, fn: any) => { eventos[t] = fn; } },
    window: { addEventListener() {} },
  });
  const t = mod.exports;
  const recebeu: string[] = [], soltou: string[] = [];
  const tirarGrade = t.ouvir((tecla: string) => recebeu.push(`grade:${tecla}`));
  const tirarPlayer = t.ouvir((tecla: string) => recebeu.push(`player:${tecla}`), (tecla: string) => soltou.push(tecla));
  t.iniciarTeclado();
  const e = { tecla: 'direita', keyCode: 39, timeStamp: 100, preventDefault() {} };
  eventos.keydown(e);
  eventos.keyup(e);
  assert.deepEqual(recebeu, ['player:direita']);
  assert.deepEqual(soltou, ['direita']);
  tirarPlayer();
  eventos.keyup(e);
  eventos.keydown(e);
  assert.deepEqual(recebeu, ['player:direita', 'grade:direita']);
  assert.deepEqual(soltou, ['direita']);
  tirarGrade();
});
