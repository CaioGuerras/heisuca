import { test } from 'node:test';
import assert from 'node:assert/strict';
import { AUDIOS, LEGENDAS, TEMAS, audioPreferido, girar, legendaPreferida, lerPreferencias, nomeDe } from '../src/nucleo/ajustes.ts';
import { incluirNoHistorico, linhasDoHistorico, paraTelemetria, validarHistorico, type Reproducao } from '../src/nucleo/historico.ts';
import type { FluxoMin } from '../src/nucleo/player.ts';

const ANIME: FluxoMin[] = [
  { Index: 0, Type: 'Video', Codec: 'hevc' },
  { Index: 1, Type: 'Audio', Codec: 'aac', Language: 'jpn', IsDefault: true },
  { Index: 2, Type: 'Audio', Codec: 'eac3', Language: 'por' },
  { Index: 3, Type: 'Subtitle', Codec: 'ass', Language: 'por', DisplayTitle: 'Placas', IsDefault: true, IsForced: true },
  { Index: 4, Type: 'Subtitle', Codec: 'ass', Language: 'por', DisplayTitle: 'Full' },
  { Index: 5, Type: 'Subtitle', Codec: 'subrip', Language: 'eng', IsTextSubtitleStream: true },
  { Index: 6, Type: 'Subtitle', Codec: 'PGSSUB', Language: 'por', IsTextSubtitleStream: false },
  { Index: 7, Type: 'Audio', Codec: 'aac', Language: 'eng', IsExternal: true },
];
const FILME: FluxoMin[] = [
  { Index: 0, Type: 'Video', Codec: 'h264' },
  { Index: 1, Type: 'Audio', Codec: 'ac3', Language: 'por', IsDefault: true },
  { Index: 2, Type: 'Audio', Codec: 'ac3', Language: 'eng' },
  { Index: 3, Type: 'Subtitle', Codec: 'subrip', Language: 'por', IsTextSubtitleStream: true },
  { Index: 4, Type: 'Subtitle', Codec: 'PGSSUB', Language: 'por', IsTextSubtitleStream: false, IsForced: true },
];

test('preferências: padrão, valor estranho e erro de leitura', () => {
  assert.deepEqual(lerPreferencias(() => null), { envio: 'nao', fps: false, tema: 'glicinia', audio: 'servidor', legenda: 'servidor' });
  const g: Record<string, string> = { 'heisuca.tema': 'sumi', 'heisuca.tv.audio': 'jpn', 'heisuca.tv.legenda': 'xyz' };
  assert.deepEqual(lerPreferencias(k => g[k] ?? null), { envio: 'nao', fps: false, tema: 'oled', audio: 'jpn', legenda: 'servidor' });
  assert.equal(lerPreferencias(k => (k === 'heisuca.tema' ? 'hisui' : null)).tema, 'glicinia');
  assert.equal(lerPreferencias(k => (k === 'heisuca.tema' ? 'shikkoku' : null)).tema, 'glicinia');
  assert.equal(lerPreferencias(() => { throw new Error('sem storage'); }).audio, 'servidor');
});

test('girar e nome', () => {
  assert.deepEqual(TEMAS.map(t => t.valor), ['glicinia', 'oled']);
  assert.equal(girar(TEMAS, 'glicinia'), 'oled');
  assert.equal(girar(TEMAS, 'oled'), 'glicinia');
  assert.equal(girar(AUDIOS, 'servidor', -1), 'original');
  assert.equal(girar(LEGENDAS, 'nada' as never), 'por');
  assert.equal(nomeDe(AUDIOS, 'jpn'), 'Japonês');
});

test('áudio preferido', () => {
  assert.equal(audioPreferido(ANIME, 'servidor', 1), 1);
  assert.equal(audioPreferido(ANIME, 'por', 1), 2);
  assert.equal(audioPreferido(ANIME, 'jpn', 2), 1);
  assert.equal(audioPreferido(ANIME, 'original', 2), 1);   // externo em inglês não conta
  assert.equal(audioPreferido(FILME, 'jpn', 1), 1);         // sem japonês, o do servidor
  assert.equal(audioPreferido(FILME, 'original'), 2);
});

test('legenda preferida', () => {
  assert.equal(legendaPreferida(ANIME, 1, 'servidor', 3), 4);   // placas viram a completa (regra da etapa 3)
  assert.equal(legendaPreferida(ANIME, 2, 'por'), 4);
  assert.equal(legendaPreferida(ANIME, 2, 'forcadas'), 3);
  assert.equal(legendaPreferida(FILME, 1, 'por'), 3);
  assert.equal(legendaPreferida(FILME, 1, 'forcadas'), -1);      // forçada em PGS não entra sozinha
});

const R: Reproducao = {
  quando: 1_000_000, titulo: 'Episódio 3', tipo: 'Episode', como: 'direto', video: 'hevc · 1080p · SDR',
  audio: 'eac3 · 6 · por', legenda: 'ass', abriuMs: 2300, assistiuS: 1250, saltos: 2, trocasAudio: 1, reaberturas: 0,
  quadros: 1000, pulados: 12, erro: '',
};

test('histórico: novo primeiro, limite e lixo', () => {
  let l = incluirNoHistorico('lixo', R);
  assert.equal(l.length, 1);
  for (let i = 0; i < 12; i++) l = incluirNoHistorico(l, { ...R, quando: i });
  assert.equal(l.length, 10);
  assert.equal(l[0].quando, 11);
  assert.equal(incluirNoHistorico([null, 3, { a: 1 }], R).length, 1);
});

test('histórico: telemetria sem título e linhas', () => {
  const t = paraTelemetria(R) as Record<string, unknown>;
  assert.equal('titulo' in t, false);
  assert.equal(t.abriuMs, 2300);
  const [a, b] = linhasDoHistorico(R, R.quando + 5 * 60000);
  assert.equal(a, 'Episódio 3 · há 5 min');
  assert.match(b, /abriu em 2,3 s · viu 21 min · 2 saltos · 1 troca de áudio · JASSUB 12\/1000 pulados/);
});

test('histórico: item guardado com campo de tipo errado é normalizado, não quebra a tela', () => {
  const [r] = validarHistorico([{ quando: 1000, erro: 42, abriuMs: 'x', titulo: null }]);
  assert.equal(r.erro, '');
  assert.equal(r.abriuMs, -1);
  assert.equal(r.titulo, '');
  assert.equal(r.saltos, 0);
  assert.doesNotThrow(() => linhasDoHistorico(r, 2000));
  assert.equal(validarHistorico([{ quando: NaN }, { quando: '1' }]).length, 0);
});
