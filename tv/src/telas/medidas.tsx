/* Tela de Medidas: resultados gravados (autoteste da grade, player), anotações do player, memória e erros. */
import { useEffect, useRef, useState } from 'preact/hooks';
import { aoMudar, estado, memoria, type Resumo } from '../medidas.ts';
import { ouvir, pilhaVoltar } from '../teclado.ts';
import { ultimoRoteiro } from '../roteiro.ts';
import { linhaDoPasso, resumoRoteiro, tituloDoResumo } from '../nucleo/roteiro.ts';
import { ferramentas } from '../ferramentas.ts';

const mem = (m: Resumo['memIni']) => [m.heapMB != null ? `heap ${m.heapMB} MB` : '', m.livreMB != null ? `livre ${m.livreMB}/${m.totalMB} MB` : ''].filter(Boolean).join(' · ') || '—';

export function Medidas({ aoSair }: { aoSair(): void }) {
  const [, setN] = useState(0);
  const leitura = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const tirar = pilhaVoltar.empilhar(aoSair);
    const parar = ouvir((t) => {
      if (leitura.current && (t === 'baixo' || t === 'cima')) leitura.current.scrollTop += t === 'baixo' ? 120 : -120;
    });
    const off = aoMudar(() => setN(n => n + 1));
    return () => { tirar(); parar(); off(); };
  }, []);
  const agora = memoria();
  const rot = ultimoRoteiro();
  const rotRes = rot ? resumoRoteiro(rot.passos, rot.passos.length, rot.parado) : null;
  return (
    <div class="medidas" ref={leitura} data-rolavel="true">
      <h1>Medidas · {__HS_TV_VERSAO__} · {__HS_TV_COMPILACAO__}</h1>
      <p>Agora: {estado.fps} fps · {mem(agora)} · {estado.longosTotal} quadros longos desde a abertura</p>
      <table>
        <thead><tr><th>Teste</th><th>s</th><th>fps médio</th><th>mín</th><th>p5</th><th>longos</th><th>pior ms</th><th>teclas</th><th>tecla→quadro</th><th>memória início → fim</th></tr></thead>
        <tbody>
          {estado.resultados.length === 0 && <tr><td colSpan={10}>Nada gravado.{ferramentas.ligadas ? ' Em Ajustes › Diagnóstico, "Autoteste da grade" roda 2 min de rolagem.' : ''}</td></tr>}
          {estado.resultados.map((r, i) => (
            <tr key={i}><td>{r.nome}</td><td>{r.segundos}</td><td>{r.fpsMedio}</td><td>{r.fpsMin}</td><td>{r.fpsP5}</td><td>{r.longos}</td>
              <td>{r.piorQuadroMs}</td><td>{r.teclas}</td><td>{r.latMediaMs} (p95 {r.latP95Ms}) ms</td><td>{mem(r.memIni)} → {mem(r.memFim)}</td></tr>
          ))}
        </tbody>
      </table>
      <h2>Teste completo{rot && rotRes ? ` · ${rot.versao} · ${new Date(rot.quando).toLocaleString('pt-BR')} · ${tituloDoResumo(rotRes)}` : ''}</h2>
      {rot ? <ul>{rot.passos.map((p, i) => <li key={i}>{linhaDoPasso(p)}</li>)}</ul> : <p>Nunca rodou nesta TV.{ferramentas.ligadas ? ' No Início, a amarela roda o teste.' : ''}</p>}
      <h2>Player</h2>
      <ul>{Object.keys(estado.extra).map(k => <li key={k}><b>{k}</b>: {JSON.stringify(estado.extra[k])}</li>)}</ul>
      <h2>Erros ({estado.erros.length})</h2>
      <ul class="erros">{estado.erros.map((e, i) => <li key={i}>{e}</li>)}</ul>
    </div>
  );
}
