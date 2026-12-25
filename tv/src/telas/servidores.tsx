/* Troca de servidor sem sair das contas; descoberta Plex em segundo plano. */
import { useEffect, useRef, useState } from 'preact/hooks';
import { conta, servidores } from '@site/api/plex-tv.ts';
import type { Sessao } from '../jf.ts';
import { esquecerPerfil, lerPerfis, perfilVale, restaurarSessao, sessaoGuardada } from '../jf.ts';
import { contasPlexGuardadas, tokenContaPlex } from '../plex-conta.ts';
import { conectarPlexTv } from '../plex-entrada.ts';
import { listarServidores, moverServidor, rolagemServidor, type ServidorDaConta, type ServidorTv } from '../nucleo/servidores.ts';
import { prepararTroca } from '../trocar-servidor.ts';
import { anotar } from '../medidas.ts';
import { Icone } from '../comp/icone.tsx';
import { Entrada } from './entrada.tsx';
import { useTela, type PropsTela } from './casca.tsx';

interface Props extends PropsTela { sessao: Sessao; aoTrocar(s: Sessao): void }

export function Servidores(p: Props) {
  const [perfis, setPerfis] = useState(lerPerfis);
  const [recursos, setRecursos] = useState<ServidorDaConta[]>([]);
  const [aviso, setAviso] = useState('');
  const [msg, setMsg] = useState('');
  const [chave, setChave] = useState<string | null>(null);
  const [adicionando, setAdicionando] = useState(false);
  const emCurso = useRef<AbortController | null>(null);
  const vivo = useRef(true);
  const novoDesde = useRef(0);
  const lista = listarServidores(perfis, p.sessao, recursos);
  // A descoberta acrescenta linhas antes do Adicionar; o foco acompanha a identidade, não o índice antigo.
  const i = chave === '+' ? lista.length : Math.max(0, lista.findIndex(s => s.chave === chave));

  useEffect(() => {
    for (const id of contasPlexGuardadas()) {
      void servidores(tokenContaPlex(id)).then(l => {
        if (vivo.current) setRecursos(antes => [...antes, ...l.map(recurso => ({ contaId: id, recurso }))]);
      }, () => {
        if (vivo.current) {
          setAviso('Não foi possível atualizar os servidores de uma conta Plex. Os guardados continuam disponíveis.');
          anotar('servidores.erro', { motivo: 'descoberta' });
        }
      });
    }
    return () => { vivo.current = false; emCurso.current?.abort(); };
  }, []);

  async function conectar(alvo: ServidorTv, sinal: AbortSignal): Promise<Sessao | null> {
    if (alvo.tipo !== 'plex') return null;
    const ids = alvo.contas.map(c => c.contaId);
    if (alvo.perfil && tokenContaPlex(alvo.perfil.usuarioId) && !ids.includes(alvo.perfil.usuarioId)) ids.unshift(alvo.perfil.usuarioId);
    for (const id of ids) {
      try {
        const tokenConta = tokenContaPlex(id);
        if (!tokenConta || sinal.aborted) continue;
        // Reconsulta: o token do recurso e seus endereços podem ter mudado desde a abertura.
        const [c, l] = await Promise.all([conta(tokenConta), servidores(tokenConta)]);
        if (sinal.aborted) return null;
        const r = l.find(x => 'plex:' + x.clientIdentifier === alvo.chave);
        if (!r) continue;
        return await conectarPlexTv(r, { conta: c, servidores: l, tokenConta }, sinal);
      } catch {
        if (sinal.aborted) return null;
        // Outra conta guardada pode ter acesso ao mesmo servidor.
      }
    }
    return null;
  }

  function restaurar(s: Sessao) {
    // conectarPlexTv grava antes de retornar; Voltar no último instante devolve a sessão anterior.
    const atual = sessaoGuardada();
    if (atual?.token === s.token && atual.servidorId === s.servidorId) restaurarSessao(p.sessao);
  }

  async function escolher(n: number) {
    if (emCurso.current) return;
    if (n === lista.length) {
      novoDesde.current = performance.now(); setMsg(''); setAdicionando(true); return;
    }
    const alvo = lista[n];
    if (alvo.emUso) { p.aoFechar(); return; }
    const ctl = new AbortController();
    emCurso.current = ctl;
    const inicio = performance.now();
    setMsg(`Conectando a ${alvo.nome}…`);
    try {
      const resultado = await prepararTroca(alvo, ctl.signal, { perfilVale, esquecerPerfil, conectar, restaurar });
      if (!vivo.current || ctl.signal.aborted) return;
      if (resultado) {
        anotar('servidores.troca', { tipo: resultado.sessao.tipo, origem: resultado.origem, ms: Math.round(performance.now() - inicio) });
        p.aoTrocar(resultado.sessao);
      } else {
        setPerfis(lerPerfis());
        setMsg(alvo.perfil ? `O acesso a ${alvo.nome} venceu. Entre de novo em Adicionar servidor.`
          : `Não foi possível conectar a ${alvo.nome}. Tente de novo ou use Adicionar servidor.`);
        anotar('servidores.erro', { motivo: alvo.perfil ? 'acesso-venceu' : 'conexao' });
      }
    } catch {
      if (vivo.current && !ctl.signal.aborted) {
        setMsg('Não foi possível conectar. Tente de novo.');
        anotar('servidores.erro', { motivo: 'conexao' });
      }
    } finally { if (emCurso.current === ctl) emCurso.current = null; }
  }

  useTela({ ...p, oculto: p.oculto || adicionando, aoFechar: () => {
    emCurso.current?.abort(); p.aoFechar();
  } }, t => {
    if (emCurso.current) return;
    if (t === 'ok') { void escolher(i); return; }
    const n = moverServidor(i, t, lista.length + 1);
    if (n !== i) { setChave(lista[n]?.chave || '+'); setMsg(''); }
  });

  return (
    <div class={'tela servidores' + (p.oculto ? ' oculto' : '')}>
      <h1 key="titulo">Servidores</h1>
      <div key="lista" class="servidores-janela">
        <div class="servidores-trilho" style={{ transform: `translateY(-${rolagemServidor(i)}px)` }}>
          {lista.map((s, n) => <div key={s.chave} class={'servidor-linha' + (n === i ? ' foco' : '')}>
            <Icone key="icone" nome="servidores" />
            <span key="nome" class="servidor-nome">{s.nome}</span>
            {s.tipo === 'plex' ? <span key="plex" class="servidor-selo">Plex</span> : null}
            {s.emUso ? <span key="uso" class="servidor-selo servidor-uso">em uso</span> : null}
          </div>)}
          <div key="adicionar" class={'servidor-linha' + (i === lista.length ? ' foco' : '')}>
            <Icone nome="mais" /><span class="servidor-nome">Adicionar servidor</span>
          </div>
        </div>
      </div>
      <p key="dica" class="servidores-status">{msg}</p>
      {aviso ? <p key="aviso" class="servidores-aviso">{aviso}</p> : null}
      {adicionando ? <div key="entrada" class="servidores-entrada">
        <Entrada titulo="Adicionar servidor" servidorVazio aoCancelar={() => setAdicionando(false)} aoEntrar={s => {
          anotar('servidores.troca', { tipo: s.tipo, origem: 'novo', ms: Math.round(performance.now() - novoDesde.current) });
          p.aoTrocar(s);
        }} />
      </div> : null}
    </div>
  );
}
