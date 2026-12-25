/* Lista pura: os perfis chegam na ordem do último uso; recursos das contas entram no fim. */
import type { Sessao } from '../../comum/api/tipos.ts';
import type { RecursoPlex } from '../../comum/api/plex-tv.ts';
import { mesmoServidor } from './perfis.ts';

export interface ServidorDaConta { contaId: string; recurso: RecursoPlex }
export interface ServidorTv {
  chave: string; nome: string; tipo: 'jellyfin' | 'plex'; emUso: boolean;
  perfil?: Sessao; contas: ServidorDaConta[];
}

export function listarServidores(perfis: readonly Sessao[], atual: Sessao, contas: readonly ServidorDaConta[]): ServidorTv[] {
  const lista: ServidorTv[] = [];
  for (const s of [atual, ...perfis]) {
    if (lista.some(x => x.perfil && mesmoServidor(x.perfil, s))) continue;
    lista.push({ chave: s.tipo + ':' + (s.servidorId || s.servidor), nome: s.nomeServidor || s.servidor,
      tipo: s.tipo, emUso: mesmoServidor(s, atual), perfil: s, contas: [] });
  }
  for (const c of contas) {
    // entradaPlex.entrar guarda clientIdentifier em servidorId, mesmo se o endereço mudar.
    const id = c.recurso.clientIdentifier;
    let item = lista.find(x => x.tipo === 'plex' && (x.perfil?.servidorId === id || x.chave === 'plex:' + id));
    if (!item) {
      item = { chave: 'plex:' + id, nome: c.recurso.name, tipo: 'plex', emUso: false, contas: [] };
      lista.push(item);
    }
    if (!item.contas.some(x => x.contaId === c.contaId)) item.contas.push(c);
  }
  return lista;
}

export function moverServidor(i: number, tecla: string, total: number): number {
  if (tecla === 'cima') return Math.max(0, i - 1);
  if (tecla === 'baixo') return Math.min(total - 1, i + 1);
  return i;
}

/** Seis linhas inteiras; a linha focada sempre fica dentro da janela. */
export const rolagemServidor = (i: number): number => Math.max(0, i - 5) * 76;
