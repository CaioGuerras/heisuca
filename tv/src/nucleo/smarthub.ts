/* Smart Hub (barra de apps da TV): "Continuar assistindo" e "Próximos episódios" viram cartões acima do ícone do app.
   Aqui só a parte pura: montar o JSON que o webapis.preview aceita (sections → tiles) e ler o cartão escolhido, que
   volta ao app no PAYLOAD do app-control. O envio (serviço do pacote) fica em src/smarthub.ts. Sem DOM. */

/** O que o app precisa para abrir o título do cartão (mesmos campos da rota 'titulo'). */
export interface AlvoHub { id: string; nome: string; tipo: string }

export interface ItemHub {
  Id: string; Name: string; Type: string;
  SeriesName?: string; ParentIndexNumber?: number; IndexNumber?: number; ProductionYear?: number;
  imagem: string;
}
export interface BlocoHub { titulo: string; itens: ItemHub[] }

/** Cartões por fileira: o Smart Hub mostra poucos de cada vez; 12 dá folga sem pesar no download das imagens. */
export const CARTOES = 12;

export function subtitulo(i: ItemHub): string {
  if (i.Type === 'Episode') {
    const t = i.ParentIndexNumber, e = i.IndexNumber;
    const num = t !== undefined && e !== undefined ? `T${t} · E${e}` : e !== undefined ? `E${e}` : '';
    return num ? `${num}  ${i.Name}` : i.Name;
  }
  return i.ProductionYear ? String(i.ProductionYear) : '';
}

/** JSON do setPreviewData, ou null quando não há nada para mostrar (o app não chama o serviço à toa). */
export function montarPreview(blocos: BlocoHub[], max = CARTOES): string | null {
  const sections = blocos.map(b => ({
    title: b.titulo,
    tiles: b.itens.filter(i => i.Id && i.imagem).slice(0, max).map(i => {
      const alvo: AlvoHub = { id: i.Id, nome: i.SeriesName ? `${i.SeriesName} · ${i.Name}` : i.Name, tipo: i.Type };
      return {
        title: i.Type === 'Episode' && i.SeriesName ? i.SeriesName : i.Name,
        subtitle: subtitulo(i),
        image_url: i.imagem,
        image_ratio: '16by9',
        action_data: JSON.stringify(alvo),
        is_playable: false,
      };
    }),
  })).filter(s => s.tiles.length > 0);
  return sections.length ? JSON.stringify({ sections }) : null;
}

/** O PAYLOAD que a TV entrega ao abrir o app por um cartão: texto JSON com `values` = o action_data (texto de novo). */
export function lerPayload(payload: string | undefined | null): AlvoHub | null {
  if (!payload) return null;
  try {
    const fora = JSON.parse(payload) as { values?: unknown };
    const dentro = typeof fora.values === 'string' ? JSON.parse(fora.values) : fora.values;
    const a = dentro as Partial<AlvoHub> | null;
    if (!a || typeof a.id !== 'string' || !/^[0-9a-zA-Z-]{1,64}$/.test(a.id)) return null;
    return { id: a.id, nome: typeof a.nome === 'string' ? a.nome : '', tipo: typeof a.tipo === 'string' ? a.tipo : '' };
  } catch {
    return null;
  }
}

/* Plex (0.4.7): a imagem do PMS só sai com o token no endereço, e o endereço do cartão fica guardado no sistema da TV.
   Por isso o cartão do Plex usa a imagem pública do catálogo do Plex (metadata.provider.plex.tv, sem token, CORS
   aberto; conferido em 13/12) pelo guid plex://… do item, já redimensionada pelo images.plex.tv (900×507, ~57 KB).
   Item com agente antigo (guid com.plexapp.agents.…) não tem id no catálogo: fica sem cartão. */

/** Id do catálogo no guid do PMS (`plex://episode/5d9c…`), ou null. */
export function idCatalogo(guid: string | undefined | null): string | null {
  const m = /^plex:\/\/(?:movie|show|season|episode)\/([0-9a-f]{24})$/.exec(guid || '');
  return m ? m[1] : null;
}

/** Só imagem de origem pública conhecida passa (nada de endereço do servidor do usuário). */
const ORIGENS = /^https:\/\/(image\.tmdb\.org|metadata-static\.plex\.tv)\//;

/** Endereço do redimensionador do Plex com os parâmetros na ordem que ele mesmo usa (senão ele responde 301). */
export const fotoPlex = (url: string) =>
  `https://images.plex.tv/photo?height=507&minSize=1&upscale=1&url=${encodeURIComponent(url)}&width=900`;

export interface MetaCatalogo { type?: string; thumb?: string; art?: string; Image?: { type?: string; url?: string }[] }

/** Imagem 16:9 do item no catálogo: episódio usa a cena dele (thumb), o resto usa o fundo (art). Vazio se não houver. */
export function imagemCatalogo(m: MetaCatalogo | null | undefined): string {
  if (!m) return '';
  const fundo = m.art || (m.Image || []).find(i => i.type === 'background')?.url;
  const u = m.type === 'episode' ? m.thumb || fundo : fundo;
  return u && ORIGENS.test(u) ? fotoPlex(u) : '';
}
