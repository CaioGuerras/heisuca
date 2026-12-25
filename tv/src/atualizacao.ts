/* Aviso de versão nova (Beta e Estável): uma leitura do latest.json do canal, 15 s depois de abrir o app, para não
   disputar rede com a tela inicial. O canal vem do scripts/pacote-tv ou do pacote-webos (HS_CANAL_TV). No pacote de teste
   não lê nada. Falha (rede, CORS, JSON) = nenhum aviso; 404 = canal sem versão, sem telemetria. Relê a cada 6 h. Telemetria: só canal, versão nova e o tipo de falha. */
import { enviar } from './medidas.ts';
import { LG } from './nucleo/lg.ts';
import { compararVersao, escolherNovidade, feedsDoCanal, lerFeed, pastaDoCanal, type Canal, type Novidade } from './nucleo/versao.ts';

const BASE = 'https://heisuca.docaio.com.br/pacotes/tv';
const ESPERA_MS = 15000;
const LIMITE_MS = 10000;
const REPETIR_MS = 6 * 3600 * 1000;   // a TV costuma ficar dias com o app suspenso, sem fechar

let novidade: Novidade | null = null;
const ouvintes = new Set<(n: Novidade | null) => void>();

export const canalTv = (): Canal => {
  const c = __HS_TV_CANAL__;
  return c === 'beta' || c === 'estavel' ? c : 'teste';
};

export const novidadeAtual = () => novidade;

export function ouvirNovidade(f: (n: Novidade | null) => void): () => void {
  ouvintes.add(f);
  return () => { ouvintes.delete(f); };
}

async function lerCanal(c: Canal): Promise<Novidade | null> {
  const ctl = typeof AbortController === 'function' ? new AbortController() : null;
  const t = setTimeout(() => ctl && ctl.abort(), LIMITE_MS);
  try {
    const r = await fetch(`${BASE}/${pastaDoCanal(c, LG)}/latest.json?t=${Date.now()}`, { cache: 'no-store', signal: ctl ? ctl.signal : undefined });
    if (r.status === 404) return null;   // canal ainda sem versão (o Estável antes da 1ª): não é falha
    if (!r.ok) throw new Error('http ' + r.status);
    return lerFeed(await r.json(), c, LG);
  } finally {
    clearTimeout(t);
  }
}

const avisadas = new Set<string>();

function ler(feeds: Canal[]) {
  let falhou = false;
  void Promise.all(feeds.map(c => lerCanal(c).catch((e) => {
    falhou = true;
    const err = e as Error;
    enviar('versao.falha', { canal: c, erro: String(err && (err.message || err.name) || e).slice(0, 60) });
    return null;
  }))).then((lidas) => {
    const nova = escolherNovidade(__HS_TV_VERSAO__, lidas);
    // leitura incompleta: não troca o aviso que já estava na tela por nenhum nem por uma versão mais velha
    if (falhou && novidade && (!nova || compararVersao(nova.versao, novidade.versao) < 0)) return;
    novidade = nova;
    if (novidade && !avisadas.has(novidade.versao)) {
      avisadas.add(novidade.versao);
      enviar('versao.nova', { canal: canalTv(), nova: novidade.versao });
    }
    ouvintes.forEach(f => f(novidade));
  });
}

export function verificarAtualizacao() {
  const feeds = feedsDoCanal(canalTv());
  if (!feeds.length) return;
  setTimeout(() => {
    ler(feeds);
    setInterval(() => ler(feeds), REPETIR_MS);
  }, ESPERA_MS);
}
