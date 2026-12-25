import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cabeDireto, dvSemCompat, GuardaLegendas, lerDecisao, padraoPlex, parametrosHls, SEM_PLAY, type MetadadoPlex, type StreamPlex } from '../src/nucleo/plex.ts';
import { embaralhar } from '../src/nucleo/sorteio.ts';

const meta = (container: string, faixas: StreamPlex[], semKey = false): MetadadoPlex =>
  ({ ratingKey: '101', Media: [{ container, Part: [{ id: 501, key: semKey ? undefined : '/library/parts/501/1/file.mkv', container, Stream: faixas }] }] });
const V = (codec: string, extra: Partial<StreamPlex> = {}): StreamPlex => ({ id: 1, streamType: 1, codec, ...extra });
const A = (id: number, codec: string, extra: Partial<StreamPlex> = {}): StreamPlex => ({ id, streamType: 2, codec, ...extra });

test('plex: MKV H.264 com AAC vai direto (o AVPlay abre MKV)', () => {
  assert.equal(cabeDireto(meta('mkv', [V('h264'), A(2, 'aac', { default: true })])), true);
  assert.equal(cabeDireto(meta('matroska', [V('hevc'), A(2, 'eac3')])), true);
});

test('plex: DTS, Dolby Vision perfil 5 e parte sem key vão para o HLS', () => {
  assert.equal(cabeDireto(meta('mkv', [V('h264'), A(2, 'dts', { default: true })])), false);
  assert.equal(cabeDireto(meta('mp4', [V('hevc', { DOVIPresent: true, DOVIProfile: 5, DOVIBLCompatID: 0 }), A(2, 'aac')])), false);
  assert.equal(cabeDireto(meta('mp4', [V('hevc', { DOVIPresent: true, DOVIProfile: 8, DOVIBLCompatID: 1 }), A(2, 'aac')])), true);
  assert.equal(cabeDireto(meta('mkv', [V('h264'), A(2, 'aac')], true)), false);
});

test('plex: o áudio pedido decide o direto (AAC padrão, DTS escolhido = HLS)', () => {
  const m = meta('mkv', [V('h264'), A(2, 'aac', { default: true }), A(3, 'dts')]);
  assert.equal(cabeDireto(m), true);
  assert.equal(cabeDireto(m, 3), false);
});

test('plex: padrão é a faixa marcada; sem marca, a default do arquivo', () => {
  assert.equal(padraoPlex([A(2, 'aac', { default: true }), A(3, 'ac3', { selected: true })], 2), 3);
  assert.equal(padraoPlex([A(2, 'aac', { default: true }), A(3, 'ac3')], 2), 2);
  assert.equal(padraoPlex([A(2, 'aac'), A(3, 'ac3')], 2), undefined);
  assert.equal(padraoPlex([{ id: 9, streamType: 3, default: true }], 2), undefined);
});

test('plex: HLS grava a legenda só quando pedida', () => {
  const sem = parametrosHls('101', 'abc');
  assert.equal(sem.subtitles, 'none');
  assert.equal(sem.path, '/library/metadata/101');
  assert.equal(sem.session, 'abc');
  assert.equal(sem['X-Plex-Session-Identifier'], 'abc');
  assert.equal(parametrosHls('101', 'abc', 7).subtitles, 'burn');
  assert.equal(parametrosHls('101', 'abc', 0).subtitles, 'burn');
});

test('plex: Dolby Vision perfil 5 força conversão para H.264 no HLS', () => {
  assert.equal(dvSemCompat([V('hevc', { DOVIPresent: true, DOVIProfile: 5, DOVIBLCompatID: 0 })]), true);
  assert.equal(dvSemCompat([V('hevc', { DOVIPresent: true, DOVIProfile: 8, DOVIBLCompatID: 1 })]), false);
  assert.equal(dvSemCompat([V('hevc')]), false);
  const normal = parametrosHls('101', 'abc');
  assert.equal(normal.directStream, 1);
  assert.match(String(normal['X-Plex-Client-Profile-Extra']), /videoCodec=h264,hevc&/);
  const dv5 = parametrosHls('101', 'abc', undefined, true);
  assert.equal(dv5.directStream, 0);
  assert.match(String(dv5['X-Plex-Client-Profile-Extra']), /videoCodec=h264&/);
});

test('plex: decisão ≥ 2000 não toca; vídeo copiado remonta; gravar converte', () => {
  const d = (codigo: number, decision: string) => ({ MediaContainer: { generalDecisionCode: codigo,
    Metadata: [{ Media: [{ Part: [{ Stream: [{ streamType: 1, decision }] }] }] }] } });
  assert.throws(() => lerDecisao(d(2000, 'copy'), false), new RegExp(SEM_PLAY));
  assert.equal(lerDecisao(d(1001, 'copy'), false), 'DirectStream');
  assert.equal(lerDecisao(d(1001, 'copy'), true), 'Transcode');
  assert.equal(lerDecisao(d(1001, 'transcode'), false), 'Transcode');
  assert.equal(lerDecisao({}, false), 'Transcode');
});

test('sorteio: embaralhar mantém os itens e não mexe na lista original', () => {
  const l = [1, 2, 3, 4, 5];
  let k = 0; const sorte = () => [0.1, 0.9, 0.5, 0.3][k++ % 4];
  const r = embaralhar(l, sorte);
  assert.deepEqual([...r].sort(), l);
  assert.deepEqual(l, [1, 2, 3, 4, 5]);
});

test('GuardaLegendas: volta a uma legenda na hora, guarda as últimas e lembra o ASS vazio do servidor', () => {
  const g = new GuardaLegendas(2);
  const a = g.chave('srv', '10', 1, 'webvtt'), b = g.chave('srv', '10', 2, 'webvtt'), c = g.chave('srv', '10', 3, 'webvtt');
  assert.notEqual(g.chave('srv', '10', 1, 'ass'), a);
  assert.equal(g.pegar(a), undefined);
  g.guardar(a, 'WEBVTT\n\n1');
  g.guardar(b, 'WEBVTT\n\n2');
  assert.equal(g.pegar(a), 'WEBVTT\n\n1');   // a vira a mais recente
  g.guardar(c, 'WEBVTT\n\n3');                // passa do máximo: sai b, a mais antiga
  assert.equal(g.pegar(b), undefined);
  assert.equal(g.pegar(a), 'WEBVTT\n\n1');
  assert.equal(g.pegar(c), 'WEBVTT\n\n3');
  g.guardar(b, '  \n');                        // vazio não se guarda
  assert.equal(g.pegar(b), undefined);
  assert.equal(g.assVazio('srv'), false);
  g.marcarAssVazio('srv');
  assert.equal(g.assVazio('srv'), true);
  assert.equal(g.assVazio('outro'), false);
});
