/** Geometria e navegação do EPG, sem DOM, relógio ou transporte. Tempos em ms. */
export const MEIA_HORA = 30 * 60_000;
export const DUAS_HORAS = 4 * MEIA_HORA;
export interface Programa { ImageTags?: Record<string, string>; Id: string; ChannelId: string; Name: string; StartDate: string; EndDate: string; Overview?: string; Genres?: string[] }
export interface Canal { Id: string; Name: string; Type: string; Number?: string; ChannelNumber?: string; ImageTags?: Record<string, string>; Genres?: string[]; Tags?: string[]; UserData?: { IsFavorite?: boolean }; CurrentProgram?: Programa }
export const inicioPrograma = (p: Programa) => Date.parse(p.StartDate);
export const fimPrograma = (p: Programa) => Date.parse(p.EndDate);
export const meiaHora = (t: number) => Math.floor(t / MEIA_HORA) * MEIA_HORA;
export const podeTv = (s: { tipo: string }, policy?: { EnableLiveTvAccess?: boolean }) => s.tipo === 'jellyfin' && policy?.EnableLiveTvAccess === true;
export function celula(p: Programa, inicio: number, largura: number, duracao = DUAS_HORAS) {
  const a = Math.max(inicio, inicioPrograma(p)), b = Math.min(inicio + duracao, fimPrograma(p));
  return { x: Math.max(0, (a - inicio) / duracao * largura), largura: Math.max(0, (b - a) / duracao * largura) };
}
/** Mantém o instante âncora vertical; em lacunas escolhe o programa mais próximo sem mover a âncora. */
export function focoNoHorario(lista: readonly Programa[], horario: number): Programa | undefined {
  return lista.find(p => inicioPrograma(p) <= horario && fimPrograma(p) > horario)
    || [...lista].sort((a, b) => Math.abs(inicioPrograma(a) - horario) - Math.abs(inicioPrograma(b) - horario))[0];
}
/** Só visíveis + uma linha de folga ao fim. */
export function janelaCanais(total: number, foco: number, visiveis = 4) {
  const inicio = Math.max(0, Math.min(foco - 1, total - visiveis));
  return { inicio, fim: Math.min(total, inicio + visiveis + 1) };
}
export const hora = (t: number) => new Date(t).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
export const noAr = (p: Programa, agora: number) => inicioPrograma(p) <= agora && fimPrograma(p) > agora;
export function rotuloPrograma(p: Programa, agora: number, proximo?: Programa) {
  return noAr(p, agora) ? 'Ao vivo' : p.Id === proximo?.Id ? 'A seguir' : '';
}
export const terminaPrograma = (p?: Programa) => p ? `termina às ${hora(fimPrograma(p))}` : 'Ao vivo';
export const progressoPrograma = (p: Programa, agora: number) => Math.max(0, Math.min(1, (agora - inicioPrograma(p)) / (fimPrograma(p) - inicioPrograma(p)) || 0));
export const proximosIds = (ids: readonly string[], id: string) => [id, ...ids.filter(x => x !== id)].slice(0, 10);
