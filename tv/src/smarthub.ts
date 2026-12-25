/* Smart Hub da Samsung (0.4.5): o app entrega os cartões ao serviço do pacote (servico/preview.js, id
   <package>.preview), que chama webapis.preview.setPreviewData. O mesmo caminho que um app instalado por fora da loja
   usa (conferido no Velox, Tizen 6.0+). Ao escolher um cartão, a TV abre o app com o app-control eden_resume e o
   PAYLOAD do cartão; aqui ele vira a rota do título. Fora da TV (bancada) tudo vira nada.
   Telemetria: só o estado e quantos cartões; nunca título nem endereço. */
import type { Sessao } from './jf.ts';
import { blocosSmartHub, blocosSmartHubPlex, type ContagemHubPlex } from './jf.ts';
import { lerPayload, montarPreview, type AlvoHub } from './nucleo/smarthub.ts';
import { enviar } from './medidas.ts';

const SERVICO = __HS_TV_PACOTE__ + '.preview';   // HeisucaTV1 no teste; o package final no Beta e no Estável
const ESPERA_MS = 20000;

interface DadoControle { key: string; value: string[] }
interface TizenApp {
  ApplicationControlData: new (k: string, v: string[]) => DadoControle;
  ApplicationControl: new (op: string, uri: null, mime: null, cat: null, dados: DadoControle[]) => unknown;
  application: {
    launchAppControl(c: unknown, id: string, ok: () => void, erro: (e: { name?: string; message?: string }) => void,
      resposta: { onsuccess(d: DadoControle[]): void; onfailure(): void }): void;
    getCurrentApplication(): { getRequestedAppControl(): { appControl: { operation?: string; data: DadoControle[] } } | null };
  };
}
const tizenApp = (): TizenApp | null => {
  const t = (window as unknown as { tizen?: TizenApp }).tizen;
  return t && t.application && t.ApplicationControl ? t : null;
};

let enviando = false;
let pendente: string | null = null;
let publicado = '';
// cada pedido de publicar ou limpar ganha um número: a busca que voltar depois de um mais novo (troca de perfil,
// saída da conta) é jogada fora e não sobrescreve os cartões de quem está usando agora
let geracao = 0;
const VAZIO = '{}';

function mandar(json: string, cartoes: number) {
  const t = tizenApp();
  if (!t) return;
  if (enviando) { pendente = json; return; }
  if (json === publicado) return;
  enviando = true;
  let fim = false;
  const terminar = (estado: string) => {
    if (fim) return;
    fim = true;
    clearTimeout(guarda);
    enviando = false;
    if (estado === 'ok') publicado = json;
    enviar('smarthub', { estado, cartoes });
    const prox = pendente;
    pendente = null;
    if (prox) mandar(prox, cartoes);
  };
  const guarda = setTimeout(() => terminar('sem resposta'), ESPERA_MS);
  try {
    const ctl = new t.ApplicationControl('http://tizen.org/appcontrol/operation/pick', null, null, null,
      [new t.ApplicationControlData('preview', [json])]);
    t.application.launchAppControl(ctl, SERVICO, () => { /* o serviço respondeu que abriu */ },
      (e) => terminar(`falhou ${e && e.name || ''} ${e && e.message || ''}`.trim()),
      {
        onsuccess: (d) => {
          const st = d.find(x => x.key === 'estado');
          terminar(st && st.value[0] ? st.value[0].slice(0, 120) : 'sem estado');
        },
        onfailure: () => terminar('serviço recusou'),
      });
  } catch (e) {
    terminar(`exceção ${(e as Error).message || e}`);
  }
}

/** Busca Continuar e Próximos e entrega ao Smart Hub. Chamado depois que o Início carregou (não disputa com a grade). */
export async function publicarSmartHub(s: Sessao): Promise<void> {
  if (!tizenApp()) return;
  const g = ++geracao;
  try {
    let contagem: ContagemHubPlex | undefined;
    let blocos;
    if (s.tipo === 'plex') ({ blocos, contagem } = await blocosSmartHubPlex(s));
    else blocos = await blocosSmartHub(s);
    if (g !== geracao) return;
    if (contagem) enviar('smarthub', { estado: 'plex', ...contagem });
    // lista vazia (nada a continuar, ou Plex sem imagem pública) limpa o Smart Hub: não fica o histórico de antes
    const json = montarPreview(blocos);
    if (!json) { mandar(VAZIO, 0); return; }
    const cartoes = (JSON.parse(json) as { sections: { tiles: unknown[] }[] }).sections.reduce((n, x) => n + x.tiles.length, 0);
    mandar(json, cartoes);
  } catch (e) {
    enviar('smarthub', { estado: `erro ${(e as Error).message || e}`.slice(0, 120) });
  }
}

/** Tira os cartões do Smart Hub (saída da conta ou sessão expirada) e descarta busca em andamento. */
export function limparSmartHub(): void {
  if (!tizenApp()) return;
  geracao++;
  mandar(VAZIO, 0);
}

/** O cartão do Smart Hub que abriu o app (ou que chegou com o app aberto). Chamar só na abertura e no evento
    'appcontrol': fora deles a TV devolve o mesmo pedido de antes. */
export function cartaoEscolhido(): AlvoHub | null {
  const t = tizenApp();
  if (!t) return null;
  try {
    const req = t.application.getCurrentApplication().getRequestedAppControl();
    if (!req) return null;
    const d = (req.appControl.data || []).find(x => x.key === 'PAYLOAD');
    const alvo = lerPayload(d && d.value[0]);
    if (alvo) enviar('smarthub', { estado: 'cartão escolhido', tipo: alvo.tipo });
    return alvo;
  } catch {
    return null;
  }
}
