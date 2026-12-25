/* Tela de Perfis (etapa 2): os perfis que já entraram nesta TV no servidor em uso, o atual primeiro, e o cartão
   "Outro perfil", que abre a Entrada por cima (Voltar cancela). Trocar não desloga o perfil anterior: ele fica
   guardado para voltar depois. Antes de trocar, o token do perfil é conferido; se morreu, o perfil sai da lista. */
import { useEffect, useRef, useState } from 'preact/hooks';
import type { Sessao } from '../jf.ts';
import { esquecerPerfil, fotoPerfil, perfilVale, perfisDe } from '../jf.ts';
import { COLS_PERFIS, inicial, mesmoPerfil, moverPerfil } from '../nucleo/perfis.ts';
import { Entrada } from './entrada.tsx';
import { useTela, type PropsTela } from './casca.tsx';

const FOTO = 200;   // px reais do avatar (igual ao CSS)

interface Props extends PropsTela { sessao: Sessao; aoTrocar(s: Sessao): void }

export function Perfis(p: Props) {
  const { sessao } = p;
  const [lista, setLista] = useState(() => perfisDe(sessao));
  const foco = useRef({ i: 0 });   // abre sempre no perfil em uso (o 1º da lista)
  const [i, setI] = useState(() => Math.min(foco.current.i, lista.length));
  const [adicionando, setAdicionando] = useState(false);
  const [conferindo, setConferindo] = useState(false);
  const [msg, setMsg] = useState('');
  const vivo = useRef(true);
  useEffect(() => () => { vivo.current = false; }, []);
  const total = lista.length + 1;   // + "Outro perfil"

  const ir = (n: number) => { foco.current.i = n; setI(n); };

  async function escolher(n: number) {
    if (n === lista.length) { setMsg(''); setAdicionando(true); return; }
    const alvo = lista[n];
    if (mesmoPerfil(alvo, sessao)) { p.aoFechar(); return; }
    setConferindo(true); setMsg(`Entrando como ${alvo.nome}…`);
    const vale = await perfilVale(alvo);
    if (!vivo.current) return;   // Voltar fechou a tela enquanto conferia: não troca
    setConferindo(false);
    if (vale) { p.aoTrocar(alvo); return; }
    esquecerPerfil(alvo);
    const nova = lista.filter(x => x !== alvo);
    setLista(nova);
    ir(Math.min(n, nova.length));
    setMsg(`O acesso de ${alvo.nome} venceu. Entre de novo em “Outro perfil”.`);
  }

  useTela(p, (t) => {
    if (adicionando || conferindo) return;
    if (t === 'ok') { void escolher(i); return; }
    const n = moverPerfil(i, t, total);
    if (n !== i) { ir(n); setMsg(''); }
  });

  const cartoes = lista.map((s, n) => {
    const foto = fotoPerfil(s, FOTO);
    const atual = mesmoPerfil(s, sessao);
    return (
      <div key={s.servidor + s.usuarioId} class={'perfil' + (n === i ? ' foco' : '')}
        style={{ left: (n % COLS_PERFIS) * 280 + 'px', top: Math.floor(n / COLS_PERFIS) * 340 + 'px' }}>
        <div class="perfil-foto">{foto ? <img src={foto} alt="" /> : <span>{inicial(s.nome)}</span>}</div>
        <div class="perfil-nome">{s.nome}</div>
        {atual && <div class="perfil-uso">em uso</div>}
      </div>
    );
  });
  const n = lista.length;
  cartoes.push(
    <div key="+" class={'perfil outro' + (n === i ? ' foco' : '')}
      style={{ left: (n % COLS_PERFIS) * 280 + 'px', top: Math.floor(n / COLS_PERFIS) * 340 + 'px' }}>
      <div class="perfil-foto"><span>+</span></div>
      <div class="perfil-nome">Outro perfil</div>
    </div>,
  );
  const linhas = Math.ceil(total / COLS_PERFIS);
  const largura = Math.min(total, COLS_PERFIS) * 280 - 80;

  return (
    <div class={'tela perfis' + (p.oculto ? ' oculto' : '')}>
      <h1>Quem está assistindo?</h1>
      <div class="perfis-grade" style={{ width: largura + 'px', height: linhas * 340 + 'px' }}>{cartoes}</div>
      <p class="perfis-dica">
        {msg}
      </p>
      {adicionando && (
        <div class="perfis-entrada">
          <Entrada titulo="Outro perfil" aoEntrar={p.aoTrocar} aoCancelar={() => setAdicionando(false)} />
        </div>
      )}
    </div>
  );
}
