import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  audioInicial, criarFocoPainel, faixaTextoAv, limparFalaAv, escolherAss, extensao, falasEm, formatoLegenda, legendaInicial, lerVtt, moverPainel, opcoesAudio,
  opcoesLegenda, perfilTv, motivoConversao, audioDireto, Ritmo, ticks, tipoLegenda, hms, type FluxoMin,
} from '../src/nucleo/player.ts';

const rot = (f: FluxoMin) => ({ nome: f.DisplayTitle || String(f.Index), detalhe: f.Codec || '' });

const ANIME: FluxoMin[] = [
  { Index: 0, Type: 'Video', Codec: 'hevc' },
  { Index: 1, Type: 'Audio', Codec: 'aac', Language: 'jpn', IsDefault: true },
  { Index: 2, Type: 'Audio', Codec: 'eac3', Language: 'por' },
  { Index: 3, Type: 'Subtitle', Codec: 'ass', Language: 'por', DisplayTitle: 'Placas', IsDefault: true },
  { Index: 4, Type: 'Subtitle', Codec: 'ass', Language: 'por', DisplayTitle: 'Full' },
  { Index: 5, Type: 'Subtitle', Codec: 'subrip', Language: 'eng', IsTextSubtitleStream: true },
  { Index: 6, Type: 'Subtitle', Codec: 'PGSSUB', Language: 'por', IsTextSubtitleStream: false },
  { Index: 7, Type: 'Audio', Codec: 'aac', Language: 'eng', IsExternal: true },
];

test('perfil: sem DTS, TrueHD nem Dolby Vision puro; PGS é gravado pelo servidor', () => {
  const p = perfilTv() as { DirectPlayProfiles: { AudioCodec?: string }[]; CodecProfiles: { Conditions: { Value: string }[] }[]; SubtitleProfiles: { Format: string; Method: string }[] };
  const a = p.DirectPlayProfiles[0].AudioCodec || '';
  assert.ok(!/dts|truehd/.test(a));
  assert.ok(a.includes('eac3'));
  assert.ok(!/\bDOVI\b/.test(p.CodecProfiles[0].Conditions[0].Value.replace(/DOVIWith\w+/g, '')));
  assert.equal(p.SubtitleProfiles.find(s => s.Format === 'pgssub')?.Method, 'Encode');
  assert.equal(p.SubtitleProfiles.find(s => s.Format === 'ass')?.Method, 'External');
});

test('extensão do endereço a partir do Container', () => {
  assert.equal(extensao('mkv'), 'mkv');
  assert.equal(extensao('mov,mp4,m4a,3gp,3g2,mj2'), 'mp4');
  assert.equal(extensao('matroska,webm'), 'mkv');
  assert.equal(extensao('webm'), 'webm');
  assert.equal(extensao(undefined), 'mkv');
});

test('tipo de legenda', () => {
  assert.equal(tipoLegenda(ANIME[3]), 'ass');
  assert.equal(tipoLegenda(ANIME[5]), 'texto');
  assert.equal(tipoLegenda(ANIME[6]), 'imagem');
});

test('áudio do painel casa o n-ésimo áudio do Jellyfin com o n-ésimo do AVPlay e ignora o externo', () => {
  const l = opcoesAudio(ANIME, [1, 2], rot);
  assert.deepEqual(l.map(o => [o.jf, o.av]), [[1, 1], [2, 2]]);
  const curto = opcoesAudio(ANIME, [1], rot);
  assert.equal(curto[1].av, -1);
});

test('legendas do painel: Desligada primeiro; imagem avisa que o servidor grava', () => {
  const l = opcoesLegenda(ANIME, rot);
  assert.equal(l[0].nome, 'Desligada');
  assert.equal(l.length, 5);
  assert.match(l.find(o => o.jf === 6)!.detalhe, /grava/);
});

test('escolha inicial: ASS completa no lugar da de placas; anime sem padrão pede legenda PT', () => {
  assert.equal(escolherAss(ANIME)?.Index, 4);
  assert.equal(audioInicial(ANIME, 1), 1);
  assert.equal(audioInicial(ANIME, 99), 1);
  assert.equal(audioInicial(ANIME, undefined), 1);
  assert.equal(legendaInicial(ANIME, 1, 3), 4);           // padrão = placas → troca pela Full
  assert.equal(legendaInicial(ANIME, 1, 5), 5);           // padrão em inglês fica
  assert.equal(legendaInicial(ANIME, 1, undefined), 4);   // jpn sem padrão → ASS PT Full
  assert.equal(legendaInicial(ANIME, 2, undefined), -1);  // áudio PT sem forçada → desligada
  assert.equal(legendaInicial(ANIME, 1, 6), 4);           // PGS nunca entra sozinha
  const forc: FluxoMin[] = [...ANIME, { Index: 8, Type: 'Subtitle', Codec: 'subrip', Language: 'por', IsForced: true }];
  assert.equal(legendaInicial(forc, 2, -1), 8);
});

test('VTT e SRT: tempos, tags, entidades, sobreposição', () => {
  const vtt = 'WEBVTT\n\n1\n00:00:01.000 --> 00:00:03.500 align:start\n<i>Olá</i> &amp; tchau\n\n00:02.000 --> 00:04.000\nSegunda\n\nlixo\n\n00:00:10,5 --> 00:00:09,0\ninvertida';
  const f = lerVtt(vtt);
  assert.equal(f.length, 2);
  assert.deepEqual(f[0], { ini: 1, fim: 3.5, texto: 'Olá & tchau' });
  assert.equal(falasEm(f, 0.5), '');
  assert.equal(falasEm(f, 1.2), 'Olá & tchau');
  assert.equal(falasEm(f, 2.5), 'Olá & tchau\nSegunda');
  assert.equal(falasEm(f, 3.9), 'Segunda');
  assert.equal(falasEm(f, 4), '');
  const srt = '1\r\n00:00:05,250 --> 00:00:06,000\r\n{\\an8}Em cima\r\n';
  assert.deepEqual(lerVtt(srt), [{ ini: 5.25, fim: 6, texto: 'Em cima' }]);
});

test('painel: setas entre Áudio e Legendas, sem sair das bordas', () => {
  const f = criarFocoPainel(1, 2);
  assert.equal(f.coluna, 0);
  assert.equal(moverPainel(f, 'baixo', [2, 4]), false);
  assert.equal(moverPainel(f, 'cima', [2, 4]), true);
  assert.equal(moverPainel(f, 'direita', [2, 4]), true);
  assert.deepEqual([f.coluna, f.linha[1]], [1, 2]);
  assert.equal(moverPainel(f, 'direita', [2, 4]), false);
  const sem = criarFocoPainel(-1, 0);
  assert.equal(sem.coluna, 1);
  assert.equal(moverPainel(sem, 'esquerda', [0, 3]), false);
});

test('ritmo do relato: 10 s, ou já quando muda pausa ou faixa', () => {
  const r = new Ritmo(10_000);
  assert.equal(r.deve(0, 'a'), true);
  assert.equal(r.deve(5_000, 'a'), false);
  assert.equal(r.deve(6_000, 'b'), true);
  assert.equal(r.deve(7_000, 'b', true), true);
  assert.equal(r.deve(16_999, 'b'), false);
  assert.equal(r.deve(17_000, 'b'), true);
});

test('ticks, áudio direto, motivo da conversão e relógio', () => {
  assert.equal(ticks(1.5), 15_000_000);
  assert.equal(ticks(-3), 0);
  assert.equal(audioDireto('EAC3'), true);
  assert.equal(audioDireto('dts'), false);
  assert.equal(audioDireto('truehd'), false);
  assert.equal(motivoConversao('/videos/x/master.m3u8?a=1&TranscodeReasons=AudioCodecNotSupported'), 'áudio convertido');
  assert.equal(motivoConversao('/x?TranscodeReasons=SubtitleCodecNotSupported%2CVideoRangeTypeNotSupported'), 'legenda gravada no vídeo, vídeo convertido');
  assert.equal(motivoConversao(undefined), 'conversão');
  assert.equal(hms(65), '1:05');
  assert.equal(hms(3725), '1:02:05');
});

test('legenda pelo AVPlay: limpa o texto e casa a faixa embutida do Plex', () => {
  assert.equal(limparFalaAv('<i>Olá</i>\r\nmundo'), 'Olá\nmundo');
  assert.equal(limparFalaAv('12,0,Default,,0,0,0,,{\\an8}Linha um\\NLinha, dois'), 'Linha um\nLinha, dois');
  assert.equal(limparFalaAv(''), '');
  assert.equal(limparFalaAv(undefined as unknown as string), '');
  const faixasPlex = [
    { id: 10, streamType: 1, index: 0 }, { id: 11, streamType: 2, index: 1 },
    { id: 21, streamType: 3, index: 4 }, { id: 20, streamType: 3, index: 3 },
    { id: 30, streamType: 3, key: '/library/streams/30' },
  ];
  assert.equal(faixaTextoAv(faixasPlex, 21, [5, 6]), 6);   // ordem do arquivo, não da lista
  assert.equal(faixaTextoAv(faixasPlex, 20, [5, 6]), 5);
  assert.equal(faixaTextoAv(faixasPlex, 30, [5, 6]), -1);  // externa não passa pelo AVPlay
  assert.equal(faixaTextoAv(faixasPlex, 21, [5]), -1);     // contagem diferente
});

test('formatoLegenda: reconhece o que o servidor devolveu antes de ir ao JASSUB', () => {
  assert.equal(formatoLegenda('\uFEFF[Script Info]\r\nScriptType: v4.00+\r\n'), 'ass');
  assert.equal(formatoLegenda('\n[V4+ Styles]\nFormat: Name\n\n[Events]\n'), 'ass');
  assert.equal(formatoLegenda('WEBVTT\n\n00:01.000 --> 00:02.000\nOi'), 'webvtt');
  assert.equal(formatoLegenda('1\r\n00:00:05,250 --> 00:00:06,000\r\nEm cima'), 'srt');
  assert.equal(formatoLegenda('#EXTM3U\n#EXT-X-TARGETDURATION:6'), 'm3u8');
  assert.equal(formatoLegenda('<?xml version="1.0"?><MediaContainer/>'), 'xml');
  assert.equal(formatoLegenda('   '), 'vazio');
  assert.equal(formatoLegenda(''), 'vazio');
  assert.equal(formatoLegenda('{"erro":1}'), 'outro');
});

test('H.264 de 10 bits: a TV não decodifica e o perfil pede só 8 bits', async () => {
  const { videoSemDecodificador } = await import('../src/nucleo/player.ts');
  assert.equal(videoSemDecodificador([{ Index: 0, Type: 'Video', Codec: 'h264', BitDepth: 10, Profile: 'High 10' }]), 'H.264 de 10 bits');
  assert.equal(videoSemDecodificador([{ Index: 0, Type: 'Video', Codec: 'h264', Profile: 'High 4:2:2' }]), 'H.264 de 10 bits');
  assert.equal(videoSemDecodificador([{ Index: 0, Type: 'Video', Codec: 'h264', BitDepth: 8, Profile: 'High' }]), '');
  assert.equal(videoSemDecodificador([{ Index: 0, Type: 'Video', Codec: 'hevc', BitDepth: 10, Profile: 'Main 10' }]), '');
  assert.equal(videoSemDecodificador([]), '');
  const cp = perfilTv().CodecProfiles as { Codec: string; Conditions: { Property: string; Value: string }[] }[];
  const h = cp.find(c => c.Codec === 'h264');
  assert.ok(h && h.Conditions.some(c => c.Property === 'VideoBitDepth' && c.Value === '8'));
});
