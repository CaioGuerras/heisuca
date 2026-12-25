/* Ajustes da TV (etapa 4), sem DOM: tema (só dois, decisão do Caio de 22/12: Glicínia e OLED), áudio e legenda preferidos e a escolha
   das faixas ao abrir um vídeo a partir dessas preferências. "Do servidor" mantém o que já valia (preferências do
   usuário no Jellyfin, nucleo/player.ts). Guardado no localStorage do app; a leitura recebe o getItem para o teste. */
import { audioInicial, escolherAss, legendaInicial, tipoLegenda, type FluxoMin } from './player.ts';

import { CHAVE_ENVIO } from './diagnostico.ts';

export type PrefEnvio = 'nao' | 'sim';
export type TemaTv = 'glicinia' | 'oled';
export type PrefAudio = 'servidor' | 'por' | 'jpn' | 'original';
export type PrefLegenda = 'servidor' | 'por' | 'forcadas';
export interface Preferencias { envio: PrefEnvio; tema: TemaTv; fps: boolean; audio: PrefAudio; legenda: PrefLegenda }

export interface Opcao<T> { valor: T; nome: string; dica: string }

export const TEMAS: Opcao<TemaTv>[] = [
  { valor: 'glicinia', nome: 'Glicínia', dica: 'Escuro, com destaque lilás (padrão)' },
  { valor: 'oled', nome: 'OLED', dica: 'O mesmo visual com fundo preto total, para telas OLED' },
];
export const AUDIOS: Opcao<PrefAudio>[] = [
  { valor: 'servidor', nome: 'Do servidor', dica: 'O que estiver nas preferências da sua conta no Jellyfin' },
  { valor: 'por', nome: 'Português', dica: 'Dublado quando houver; senão, o do servidor' },
  { valor: 'jpn', nome: 'Japonês', dica: 'Bom para anime; sem japonês, o do servidor' },
  { valor: 'original', nome: 'Original', dica: 'O primeiro áudio que não é dublado em português' },
];
export const LEGENDAS: Opcao<PrefLegenda>[] = [
  { valor: 'servidor', nome: 'Automática', dica: 'Em português quando o áudio não é; com áudio em português, só as forçadas' },
  { valor: 'por', nome: 'Sempre em português', dica: 'Liga a legenda em português mesmo com áudio dublado' },
  { valor: 'forcadas', nome: 'Só as forçadas', dica: 'Desligada, a não ser as falas de placa e de outra língua' },
];

export const ENVIOS: Opcao<PrefEnvio>[] = [
  { valor: 'nao', nome: 'Desligado', dica: 'Nada sai desta TV (padrão)' },
  { valor: 'sim', nome: 'Ligado', dica: 'Erros e medidas vão ao Heisuca para achar defeitos, sem o endereço do servidor e sem senha' },
];

export const CHAVES = { envio: CHAVE_ENVIO, fps: 'heisuca.tv.fps', tema: 'heisuca.tema', audio: 'heisuca.tv.audio', legenda: 'heisuca.tv.legenda' } as const;

const valido = <T>(l: Opcao<T>[], v: string | null): T | undefined => l.find(o => o.valor === v)?.valor;

/** Lê o guardado; o que não for reconhecido vira o padrão (Shikkoku e outros que saíram
    viram Glicínia); o Sumi era o preto total e vira OLED. */
export function lerPreferencias(ler: (chave: string) => string | null): Preferencias {
  const pega = (k: string) => { try { return ler(k); } catch { return null; } };
  const tema = pega(CHAVES.tema);
  return {
    envio: valido(ENVIOS, pega(CHAVES.envio)) || 'nao',
    fps: pega(CHAVES.fps) === 'true',
    tema: tema === 'sumi' ? 'oled' : valido(TEMAS, tema) || 'glicinia',
    audio: valido(AUDIOS, pega(CHAVES.audio)) || 'servidor',
    legenda: valido(LEGENDAS, pega(CHAVES.legenda)) || 'servidor',
  };
}

/** Próximo valor da lista em ciclo (←/→ e OK trocam). */
export function girar<T>(l: Opcao<T>[], atual: T, passo: 1 | -1 = 1): T {
  const i = l.findIndex(o => o.valor === atual);
  return l[((i < 0 ? 0 : i) + passo + l.length) % l.length].valor;
}
export const nomeDe = <T>(l: Opcao<T>[], v: T): string => (l.find(o => o.valor === v) || l[0]).nome;

const PT = /^(por|pob|pt|pt-br|pt-pt)$/i;
const JA = /^(jpn|ja|jap)$/i;
const ehPt = (f: FluxoMin) => PT.test(f.Language || '');

/** Áudio ao abrir pela preferência. Sem a língua pedida no arquivo, fica o do servidor. */
export function audioPreferido(fluxos: FluxoMin[], pref: PrefAudio, padrao?: number): number {
  const a = fluxos.filter(f => f.Type === 'Audio' && !f.IsExternal);
  const doServidor = audioInicial(fluxos, padrao);
  const ordem = (l: FluxoMin[]) => l.find(f => f.Index === doServidor) || l.find(f => f.IsDefault) || l[0];
  let achado: FluxoMin | undefined;
  if (pref === 'por') achado = ordem(a.filter(ehPt));
  else if (pref === 'jpn') achado = ordem(a.filter(f => JA.test(f.Language || '')));
  else if (pref === 'original') achado = ordem(a.filter(f => !ehPt(f) && !!f.Language && !/^(und|unk|mul|zxx)$/i.test(f.Language)));
  return achado ? achado.Index : doServidor;
}

/** Legenda ao abrir pela preferência. Imagem (PGS) nunca entra sozinha: obrigaria o servidor a converter o vídeo. */
export function legendaPreferida(fluxos: FluxoMin[], audio: number, pref: PrefLegenda, padrao?: number): number {
  if (pref === 'servidor') return legendaInicial(fluxos, audio, padrao);
  const pt = fluxos.filter(f => f.Type === 'Subtitle' && tipoLegenda(f) !== 'imagem' && ehPt(f));
  const forcada = pt.find(f => f.IsForced);
  if (pref === 'forcadas') return forcada ? forcada.Index : -1;
  const ass = escolherAss(fluxos);
  if (ass && ehPt(ass) && !ass.IsForced) return ass.Index;
  const cheia = pt.find(f => !f.IsForced && f.IsDefault) || pt.find(f => !f.IsForced);
  return cheia ? cheia.Index : forcada ? forcada.Index : -1;
}
