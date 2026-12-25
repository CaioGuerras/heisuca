import { nomeIdioma, rotuloResolucao } from './midia.ts';
import { canais } from './titulo.ts';

export interface FluxoInfo {
  Type: string; Index: number; Width?: number; Height?: number; Codec?: string; Profile?: string; BitDepth?: number;
  VideoRangeType?: string; VideoRange?: string; RealFrameRate?: number; AverageFrameRate?: number;
  Language?: string; Title?: string; DisplayTitle?: string; Channels?: number; BitRate?: number;
}
export interface FonteInfo { Id: string; Path?: string; Name?: string; Container?: string; Size?: number; Bitrate?: number; MediaStreams?: FluxoInfo[] }
/** PlaybackInfo pode devolver só a versão pedida; a lista do item mantém as demais. */
export function juntarFontes(versoes: { id: string; nome?: string; container?: string; tamanho?: number; bitrate?: number; fluxos: FluxoInfo[] }[], fontes: FonteInfo[]): FonteInfo[] {
  const todas: FonteInfo[] = versoes.map(v => ({Id:v.id, Name:v.nome, Container:v.container, Size:v.tamanho, Bitrate:v.bitrate, MediaStreams:v.fluxos}));
  for (const fonte of fontes) {
    const i = todas.findIndex(f => f.Id === fonte.Id);
    if (i >= 0) todas[i] = {...todas[i], ...fonte};
    else todas.push(fonte);
  }
  return todas;
}
export type LinhaInfo = [string, string];
export interface Informacoes {
  arquivo: LinhaInfo[]; video: LinhaInfo[]; audio: string; legenda: string; reproducao: string;
  versoes: { id: string; rotulo: string; atual: boolean }[];
}
const juntar = (partes: (string | undefined)[]) => partes.filter(Boolean).join(' · ');
const decimal = (n: number) => Number(n.toFixed(2)).toString().replace('.', ',');
export const tamanhoGB = (n?: number) => n && n > 0 ? `${decimal(n / 1e9)} GB` : '';
export const bitrate = (n?: number) => n && n > 0 ? n >= 1e6 ? `${decimal(n / 1e6)} Mb/s` : `${decimal(n / 1000)} kb/s` : '';
export function faixaVideo(v?: FluxoInfo): string {
  const f = [v?.VideoRangeType, v?.VideoRange].find(f => f && f !== 'Unknown') || '';
  return /dovi|dolby/i.test(f) ? 'Dolby Vision' : /hdr10plus|hdr10\+/i.test(f) ? 'HDR10+' : /hdr10/i.test(f) ? 'HDR10' : f && f !== 'Unknown' ? f : 'SDR';
}
export function montarInformacoes(p: {fontes: FonteInfo[]; fonteId: string; fluxos: FluxoInfo[]; audio: number; legenda: number; metodo: string; como: string}): Informacoes {
  const fonte = p.fontes.find(f => f.Id === p.fonteId);
  const v = p.fluxos.find(f => f.Type === 'Video');
  const a = p.fluxos.find(f => f.Type === 'Audio' && f.Index === p.audio);
  const l = p.fluxos.find(f => f.Type === 'Subtitle' && f.Index === p.legenda);
  const idioma = (f: FluxoInfo) => nomeIdioma(f.Language, juntar([f.Title, f.DisplayTitle]));
  const fontes = p.fontes.length ? p.fontes : [{Id:p.fonteId,MediaStreams:p.fluxos}];
  return {
    arquivo: [['Nome', (fonte?.Path || fonte?.Name || '').split(/[\\/]/).pop() || 'Não informado'], ['Contêiner',fonte?.Container?.toUpperCase() || 'Não informado'],['Tamanho',tamanhoGB(fonte?.Size) || 'Não informado'],['Bitrate total',bitrate(fonte?.Bitrate) || 'Não informado']],
    video: [['Resolução', juntar([rotuloResolucao(v?.Width,v?.Height),v?.Width && v.Height ? `${v.Width}×${v.Height}` : '']) || 'Não informada'], ['Codec e perfil',juntar([v?.Codec?.toUpperCase(),v?.Profile]) || 'Não informados'],['Profundidade',v?.BitDepth ? `${v.BitDepth} bits` : 'Não informada'],['Faixa',faixaVideo(v)],['Quadros por segundo',v?.RealFrameRate || v?.AverageFrameRate ? `${Number((v.RealFrameRate || v.AverageFrameRate!).toFixed(3)).toString().replace('.', ',')} fps` : 'Não informado']],
    audio: a ? juntar([idioma(a),a.Codec?.toUpperCase(),canais(a.Channels),bitrate(a.BitRate)]) : 'Idioma não informado',
    legenda: l ? idioma(l) : p.legenda < 0 ? 'Desligada' : 'Idioma não informado',
    reproducao: p.metodo === 'DirectPlay' ? 'Direto, sem conversão' : juntar([p.metodo === 'DirectStream' ? 'Sem conversão de vídeo' : 'Com conversão',p.como]),
    versoes: fontes.map(f => {const v = f.MediaStreams?.find(s => s.Type === 'Video'); return {id:f.Id,atual:f.Id === p.fonteId,rotulo:juntar([juntar([rotuloResolucao(v?.Width,v?.Height),v && faixaVideo(v) !== 'SDR' ? faixaVideo(v) : '']),tamanhoGB(f.Size)]) || 'Versão disponível'};}),
  };
}

export function moverInfo(foco: number, tecla: string, total: number): number {
  return Math.max(0,Math.min(Math.max(0,total-1),foco + (tecla === 'baixo' ? 1 : tecla === 'cima' ? -1 : 0)));
}

/** Linhas da apresentação; conserva os metadados originais para os demais consumidores. */
export function linhasInformacoes(f: Informacoes): LinhaInfo[] {
  return [
    ['Arquivo', f.arquivo[0][1]], ['Tamanho', f.arquivo[2][1]],
    ['Vídeo', [f.video[0][1].split(' · ')[0], f.video[1][1].replace(/H264/g, 'H.264').replace(/HEVC/g, 'H.265').split(' · ')[0], f.video[2][1], f.video[3][1], f.video[4][1]].join(' · ')],
    ['Bitrate', f.arquivo[3][1]], ['Áudio', f.audio], ['Legenda', f.legenda], ['Reprodução', f.reproducao],
  ];
}
export function versoesInformacoes(f: Informacoes | null) { return f && f.versoes.length > 1 ? f.versoes : []; }
export function focoInicialInformacoes(f: Informacoes) {
  return Math.max(0, versoesInformacoes(f).findIndex(v => v.atual));
}
