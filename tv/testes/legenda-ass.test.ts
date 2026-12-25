import { test } from 'node:test';
import assert from 'node:assert/strict';
import { eventosAss } from '../src/nucleo/legenda-ass.ts';

test('ASS: só Dialogue com texto e intervalo válido, incluindo vírgulas e sobreposição', () => {
  assert.deepEqual(eventosAss(`[Script Info]
Dialogue: 0,0:00:01.00,0:00:02.00,ignorar
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:01:02.50,0:01:05.00,Default,,0,0,0,,{\\i1}Olá, mundo
Dialogue: 0,0:01:03.00,0:01:06.00,Default,,0,0,0,,Outra fala
Comment: 0,0:00:00.00,0:00:10.00,Default,,0,0,0,,comentário
Dialogue: 0,0:00:03.00,0:00:03.00,Default,,0,0,0,,duração zero
Dialogue: 0,inválido,0:00:10.00,Default,,0,0,0,,inválido
Dialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,{\\i1}\\N
`), [{ ini: 62.5, fim: 65 }, { ini: 63, fim: 66 }]);
});

test('SSA: usa a ordem do Format; ausência de Events/Format não inventa evento', () => {
  assert.deepEqual(eventosAss('[Events]\r\nFormat: Marked, End, Start, Text\r\nDialogue: Marked=0,1:02:04.05,1:02:03.00,fala'), [{ ini: 3723, fim: 3724.05 }]);
  assert.deepEqual(eventosAss('Dialogue: 0,0:00:01,0:00:02,fala'), []);
  assert.deepEqual(eventosAss('[Events]\nDialogue: 0,0:00:01,0:00:02,fala'), []);
});
