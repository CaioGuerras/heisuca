/* Quadro do Teste completo (roteiro.ts): durante o teste, embaixo à esquerda, com o passo e a ação do momento; no fim,
   a tela com o resultado de cada passo e os testes que ficam à mão. Fica por cima de tudo; no player, sobe para não tampar o relógio. */
import { useEffect, useState } from 'preact/hooks';
import { aoMudarRoteiro, roteiro } from '../roteiro.ts';
import { estadoDoPasso, linhaDoPasso, MAO, resumoRoteiro, tituloDoResumo } from '../nucleo/roteiro.ts';

export function RoteiroQuadro() {
  const [, setN] = useState(0);
  useEffect(() => aoMudarRoteiro(() => setN(n => n + 1)), []);
  if (roteiro.final) {
    const r = resumoRoteiro(roteiro.passos, roteiro.total, roteiro.parado);
    return (
      <div class="roteiro-fim">
        <h1 class={r.ok + (r.pulados || 0) === r.total ? 'bom' : 'ruim'}>Teste completo: {tituloDoResumo(r)}</h1>
        <ul>{roteiro.passos.map((p, i) => <li key={i} class={estadoDoPasso(p)}>{i + 1}. {linhaDoPasso(p)}</li>)}</ul>
        <h2>Falta testar à mão</h2>
        <ul class="mao">{MAO.map(t => <li key={t}>{t}</li>)}</ul>
        <p>{__HS_TV_VERSAO__} · {r.segundos} s · qualquer tecla fecha · o resultado fica em Medidas</p>
      </div>
    );
  }
  if (!roteiro.ativo) return null;
  const ultimos = roteiro.passos.slice(-3);
  return (
    <div class={'roteiro-barra' + (document.querySelector('.player') ? ' no-player' : '')}>
      <b>Teste completo · passo {roteiro.atual} de {roteiro.total}: {roteiro.nome}</b>
      {roteiro.acao && <div class="roteiro-acao">{roteiro.acao}</div>}
      {ultimos.map((p, i) => <div key={i} class={estadoDoPasso(p)}>{linhaDoPasso(p)}</div>)}
      <small>Qualquer tecla interrompe o teste</small>
    </div>
  );
}
