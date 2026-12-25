/* Entrada: Quick Connect principal; servidor, usuário/senha e Plex secundários (código em plex.tv/link; conta com mais
   de um servidor ganha uma lista para escolher). O foco é um índice (não o foco do DOM): as setas andam
   pela lista e só o OK num campo põe o foco do DOM no input, o que abre o teclado da TV. Feito/Cancelar do teclado
   (ou OK/Voltar) devolve o foco ao índice; Feito já passa para o item seguinte. */
import { useEffect, useRef, useState } from 'preact/hooks';
import type { Servidor } from '@site/api/tipos.ts';
import type { Sessao } from '../jf.ts';
import { descobrir, entrarComSenha, ErroEntrada, esperarQuickConnect, iniciarQuickConnect, descartar, servidorLembrado, sessaoGuardada, restaurarSessao } from '../jf.ts';
import { QrPareamento } from '../comp/qr-pareamento.tsx';
import { enderecoPareamento } from '../nucleo/qr.ts';
import selo from '../estilo/img/selo_peq.svg';
import { textoPrazoQc, moverEntrada } from '../nucleo/entrada.ts';
import { mesmoPerfil } from '../nucleo/perfis.ts';
import { ouvir, pilhaVoltar } from '../teclado.ts';
import { mascarar } from '../medidas.ts';
import { guardarContaPlex } from '../plex-conta.ts';
import { autorizarPlexTv, cancelada, conectarPlexTv, ErroEntradaPlex, LINK_PLEX, proximoPassoPlex, type RecursoPlex } from '../plex-entrada.ts';

const ROTULO_CANAL = __HS_TV_CANAL__ === 'teste' ? 'TV teste' : 'TV';   // uma versão pública só: sem "Beta"
/** O intervalo escreve apenas neste nó; o pai só é avisado ao vencer. */
function PrazoQc({ chegou, aoExpirar }: { chegou: number; aoExpirar(): void }) {
  const texto = useRef<HTMLSpanElement>(null);
  const expirar = useRef(aoExpirar);
  expirar.current = aoExpirar;
  useEffect(() => {
    const atualizar = () => {
      if (texto.current) texto.current.textContent = textoPrazoQc(chegou, Date.now());
      if (Date.now() >= chegou + 600000) { clearInterval(timer); expirar.current(); }
    };
    const timer = setInterval(atualizar, 1000);
    atualizar();
    return () => clearInterval(timer);
  }, [chegou]);
  return <span ref={texto} />;
}

/** Sem `aoCancelar` é a entrada do app (sem sessão). Com ele, abre por cima dos Perfis para outro perfil, e Voltar
    cancela (o Quick Connect em espera empilha o próprio cancelar por cima). */
export function Entrada({ aoEntrar, aoCancelar, titulo, servidorVazio = false }: { aoEntrar(s: Sessao): void; aoCancelar?(): void; titulo?: string; servidorVazio?: boolean }) {
  const [i, setI] = useState(4);
  const iRef = useRef(4);
  const [ocupado, setOcupado] = useState(false);
  const [msg, setMsg] = useState('');
  const [codigo, setCodigo] = useState('');
  const [chegou, setChegou] = useState<number | null>(null);
  const [expirou, setExpirou] = useState(false);
  const [formulario, setFormulario] = useState(false);
  const formularioRef = useRef(false);
  const campos = useRef<(HTMLInputElement | null)[]>([]);
  const qc = useRef<{ cancelado: boolean; tirar(): void } | null>(null);
  const ir = (n: number) => { iRef.current = n; setI(n); };
  const plexEm = useRef<{ ctl: AbortController; tirar(): void } | null>(null);
  const senhaEm = useRef(false);   // entrada com senha em curso: o Plex espera ela acabar (uma tentativa por vez)
  const [escolha, setEscolha] = useState<RecursoPlex[] | null>(null);
  const [iEsc, setIEsc] = useState(0);
  const escolhaRef = useRef<{ lista: RecursoPlex[]; i: number; ok(r: RecursoPlex): void } | null>(null);
  const vivo = useRef(true);   // falso depois que a Entrada fecha (Voltar cancelou): o que chegar depois não troca nada

  const valores = () => ({
    servidor: (campos.current[0]?.value || '').trim(),
    usuario: (campos.current[1]?.value || '').trim(),
    senha: campos.current[2]?.value || '',
  });

  function pararQc() {
    if (!qc.current) return;
    qc.current.cancelado = true;
    qc.current.tirar();
    qc.current = null;
    setCodigo('');
    setChegou(null);
  }

  function fecharEscolha() { escolhaRef.current = null; setEscolha(null); }

  function pararPlex() {
    const em = plexEm.current;
    if (!em) return;
    plexEm.current = null;
    em.tirar();
    em.ctl.abort();
    fecharEscolha();
    setCodigo('');
  }

  /** Lista dos servidores da conta; OK escolhe. Voltar (pilha da entrada com Plex) aborta e a promessa cai. */
  function escolherServidor(lista: RecursoPlex[], sinal: AbortSignal): Promise<RecursoPlex> {
    return new Promise((ok, erro) => {
      escolhaRef.current = { lista, i: 0, ok: (r) => { fecharEscolha(); ok(r); } };
      setEscolha(lista); setIEsc(0);
      setMsg('Esta conta tem mais de um servidor Plex. Escolha um e aperte OK.');
      sinal.addEventListener('abort', () => { fecharEscolha(); erro(new DOMException('Entrada cancelada.', 'AbortError')); }, { once: true });
    });
  }

  /** Volta a sessão de antes só se a gravada ainda for a desta tentativa (outra entrada, feita no meio, fica). */
  function restaurarSe(s: Sessao, antes: Sessao | null) {
    if (sessaoGuardada()?.token === s.token) restaurarSessao(antes);
  }

  async function entrarPlex() {
    if (plexEm.current) return;   // já esperando
    if (senhaEm.current) { setMsg('Espere a entrada com senha terminar.'); return; }
    pararQc(); setExpirou(false);
    const antes = sessaoGuardada();
    const ctl = new AbortController();
    const tirar = pilhaVoltar.empilhar(() => { pararPlex(); setOcupado(false); setMsg('Entrada com Plex cancelada.'); });
    plexEm.current = { ctl, tirar };
    setOcupado(true); setMsg('Pedindo o código ao Plex…');
    try {
      const a = await autorizarPlexTv(ctl.signal, (c) => {
        setCodigo(c); setOcupado(false);
        setMsg(`No celular ou no computador, abra ${LINK_PLEX} e digite o código. Voltar cancela.`);
      });
      setCodigo(''); setMsg('Autorizado. Procurando o servidor…');
      const passo = proximoPassoPlex(a.servidores);
      const r = passo.tipo === 'conectar' ? passo.recurso : await escolherServidor(passo.lista, ctl.signal);
      setOcupado(true); setMsg(`Conectando a ${r.name}…`);
      const s = await conectarPlexTv(r, a, ctl.signal);   // já gravou s como a sessão em uso
      if (vivo.current && plexEm.current?.ctl === ctl) { pararPlex(); guardarContaPlex(s.usuarioId, a.tokenConta); aoEntrar(s); return; }
      restaurarSe(s, antes);   // cancelada no último instante: volta a sessão de antes
      // Plex não exige logout. O token pode ser o mesmo em dois servidores da conta; descartar apagaria a sessão restaurada.
    } catch (e) {
      if (cancelada(e) || plexEm.current?.ctl !== ctl) return;
      pararPlex();
      setMsg(e instanceof ErroEntradaPlex ? e.message : 'Plex: ' + mascarar(String((e as Error).message || e)));
    } finally { if (vivo.current && !plexEm.current && !senhaEm.current) setOcupado(false); }
  }

  async function entrar() {
    const v = valores();
    if (!v.servidor || !v.usuario) { setMsg('Preencha o servidor e o usuário.'); return; }
    if (senhaEm.current) return;   // já entrando
    pararPlex(); pararQc();   // uma tentativa por vez: a outra espera não grava sessão por cima desta
    senhaEm.current = true;
    setOcupado(true); setMsg('Entrando…');
    const antes = sessaoGuardada();
    try {
      const srv = await descobrir(v.servidor);
      if (!vivo.current) return;
      const s = await entrarComSenha(srv, v.usuario, v.senha);   // já gravou s como a sessão em uso
      if (vivo.current) { aoEntrar(s); return; }
      // Voltar cancelou durante o pedido. Mesmo perfil: o login novo já derrubou o token antigo (mesmo aparelho),
      // então segue com o novo. Outro perfil: volta a sessão de antes e encerra a nova no servidor.
      if (antes && mesmoPerfil(antes, s)) { aoEntrar(s); return; }
      restaurarSe(s, antes);
      descartar(s);
    }
    catch (e) { setMsg(e instanceof ErroEntrada ? e.message : 'Não entrou: ' + mascarar(String((e as Error).message || e))); }
    finally { senhaEm.current = false; setOcupado(false); }
  }

  async function quickConnect() {
    const { servidor } = valores();
    if (!servidor) { setMsg('Preencha o servidor.'); return; }
    if (senhaEm.current) { setMsg('Espere a entrada com senha terminar.'); return; }
    pararPlex(); pararQc();
    setExpirou(false);
    const estado = { cancelado: false, tirar: () => {} };
    qc.current = estado; // inclui o pedido em voo: regenerar/cancelar invalida também a resposta tardia
    estado.tirar = pilhaVoltar.empilhar(() => { pararQc(); setOcupado(false); setMsg('Quick Connect cancelado.'); });
    setOcupado(true); setMsg('Pedindo o código…');
    let srv: Servidor | null = null;
    try {
      srv = await descobrir(servidor);
      if (!vivo.current || qc.current !== estado) return;
      const pedido = await iniciarQuickConnect(srv);
      if (!vivo.current || qc.current !== estado) return;
      setChegou(Date.now());
      setCodigo(pedido.codigo);
      setMsg('');
      setOcupado(false);
      const s = await esperarQuickConnect(srv, pedido, () => estado.cancelado);
      // Voltar pode cancelar durante a última consulta: a sessão que chegar depois não entra e morre no servidor.
      // E só a espera em uso mexe no estado (uma antiga, já cancelada, não para a nova).
      if (estado.cancelado || qc.current !== estado) { if (s) descartar(s); return; }
      if (!s) return;
      pararQc();
      aoEntrar(s);
    } catch (e) {
      if (qc.current !== estado) return;   // espera antiga, já cancelada: não mexe na nova
      pararQc();
      const m = e instanceof ErroEntrada ? e.message : mascarar(String((e as Error).message || e));
      setMsg(srv ? 'Quick Connect falhou: ' + m : 'Quick Connect indisponível: ' + m);
    }
    finally { if (vivo.current && (!qc.current || qc.current === estado) && !plexEm.current && !senhaEm.current) setOcupado(false); }
  }

  useEffect(() => {
    if (campos.current[0]) campos.current[0].value = servidorVazio ? '' : servidorLembrado() || __HS_TV_SERVIDOR__;
    const tirarCancelar = aoCancelar ? pilhaVoltar.empilhar(() => aoCancelar()) : null;
    if (valores().servidor) void quickConnect();
    const parar = ouvir((t) => {
      const esc = escolhaRef.current;
      if (esc) {   // lista de servidores Plex: cima/baixo e OK
        if (t === 'cima' && esc.i > 0) setIEsc(--esc.i);
        else if (t === 'baixo' && esc.i < esc.lista.length - 1) setIEsc(++esc.i);
        else if (t === 'ok') esc.ok(esc.lista[esc.i]);
        return;
      }
      const n = iRef.current;
      const proximo = moverEntrada(n, t, formularioRef.current);
      if (proximo !== n) ir(proximo);
      else if (t === 'ok') {
        if (n <= 2) campos.current[n]?.focus();
        else if (n === 3) void entrar();
        else if (n === 4) void quickConnect();
        else if (n === 5) void entrarPlex();
        else { pararQc(); pararPlex(); setOcupado(false); setMsg(''); formularioRef.current = true; setFormulario(true); ir(1); }
      }
    });
    return () => { vivo.current = false; parar(); pararQc(); pararPlex(); tirarCancelar?.(); };
  }, []);

  useEffect(() => {
    if (!formulario) return;
    return pilhaVoltar.empilhar(() => { formularioRef.current = false; setFormulario(false); ir(6); });
  }, [formulario]);

  function expirarQc() {
    pararQc(); setExpirou(true); setOcupado(false);
    setMsg('O código expirou. Gere outro para continuar.');
    if (!formularioRef.current) ir(4);
  }

  const campo = (n: number, rotulo: string, tipo: string) => (
    <label class={'campo' + (i === n ? ' foco' : '')}>
      <span>{rotulo}</span>
      <input ref={(el) => { campos.current[n] = el; }} type={tipo} autocomplete="off" spellcheck={false} tabIndex={-1} />
    </label>
  );

  return (
    <div class={'entrada' + (formulario ? ' entrada-formulario' : '')}>
      <div class="entrada-topo">
        <img class="entrada-selo" src={selo} alt="" />
        {titulo ? <h1 class="entrada-titulo">{titulo}</h1> : <div class="marca grande">HEISUCA</div>}
        <h1 class="entrada-slogan">O mundo pode esperar.</h1>
        <p class="entrada-convite">Entre, escolha uma história e fique à vontade.</p>
      </div>
      <h2 class="entrada-boas-vindas">Bem-vindo ao seu cinema.</h2>
      <div class="entrada-modos"><span class={!formulario ? 'selecionado' : ''}>Código de entrada</span><span class={formulario ? 'selecionado' : ''}>Usuário e senha</span></div>
      <div class="entrada-pareamento">
        <p class="entrada-passo">No celular, abra o <b>{plexEm.current ? LINK_PLEX : 'Quick Connect'}</b> e digite:</p>
        <div class="qc-codigo">{codigo ? codigo.replace(/^(\d{3})(\d{3})$/, '$1 $2') : '— — —'}</div>
        <div class="qc-vale">{chegou !== null && <PrazoQc chegou={chegou} aoExpirar={expirarQc} />}</div>
        <p class="qc-espera">{codigo ? 'Esperando a confirmação no celular' : expirou ? 'O código expirou. Gere outro para continuar.' : 'Peça um código para entrar pelo celular'}</p>
        <div class={'bt botao' + (i === 4 && !escolha ? ' foco' : '') + (expirou ? ' cheio' : '')}>
          {ocupado && qc.current ? 'Pedindo o código…' : codigo || expirou ? 'Gerar outro código' : 'Gerar código'}
        </div>
      </div>
      {!formulario && codigo && <QrPareamento endereco={enderecoPareamento(valores().servidor, !!plexEm.current)} />}
      <div class="entrada-outros">
        <p>Outros jeitos de entrar</p>
        <div class="entrada-botoes">
          <div class={'bt botao' + (i === 6 ? ' foco' : '')}>Usuário e senha</div>
          <div class={'bt botao' + (i === 5 && !escolha ? ' foco' : '')}>Entrar com Plex</div>
        </div>
      </div>
      {/* Mantidos montados: abrir o formulário não perde servidor, usuário ou senha. */}
      <div class="entrada-caixa" hidden={!formulario}>
        {campo(0, 'Servidor', 'url')}
        {campo(1, 'Usuário', 'text')}
        {campo(2, 'Senha', 'password')}
        <div class="entrada-botoes">
          <div class={'bt botao cheio' + (i === 3 ? ' foco' : '') + (ocupado ? ' ocupado' : '')}>Entrar</div>
        </div>
        <p class="entrada-msg">{msg || 'Setas para andar; OK abre o teclado. Voltar retorna.'}</p>
      </div>
      {escolha && <div class="plex-lista">
        {escolha.map((r, k) => <div key={r.clientIdentifier} ref={el => { if (k === iEsc) el?.scrollIntoView({ block: 'nearest' }); }} class={'bt botao' + (k === iEsc ? ' foco' : '')}>{r.name}</div>)}
      </div>}
      {!escolha && !formulario && msg && <p class="entrada-msg entrada-aviso">{msg}</p>}
      {!titulo && <p class="entrada-versao">{ROTULO_CANAL} · {__HS_TV_VERSAO__}</p>}
    </div>
  );
}
