import { useState } from 'preact/hooks';
import { useTela } from '../telas/casca.tsx';

/** Estado comum: as mesmas ações e o mesmo foco das outras telas. */
export function EstadoTela({ texto, acoes, oculto = false, aoVoltar }: { texto: string; oculto?: boolean; aoVoltar?(): void; acoes: { nome: string; fazer(): void }[] }) {
  const [i, setI] = useState(0);
  useTela({ oculto, aoFechar: aoVoltar || (() => acoes[acoes.length - 1]?.fazer()) }, t => {
    if (t === 'esquerda' || t === 'cima') setI(n => Math.max(0, n - 1));
    else if (t === 'direita' || t === 'baixo') setI(n => Math.min(acoes.length - 1, n + 1));
    else if (t === 'ok') acoes[i]?.fazer();
  });
  return <div class={'estado' + (oculto ? ' oculto' : '')} role="status"><p>{texto}</p><div class="estado-acoes">{acoes.map((a, n) => <div class={'botao' + (i === n ? ' foco' : '')} key={a.nome}>{a.nome}</div>)}</div></div>;
}
export function Esqueleto() {
  return <div class="esqueleto" role="status" aria-label="Carregando"><div class="esqueleto-logo" /><div class="esqueleto-dados" /><div class="esqueleto-sinopse" /><div class="esqueleto-botao" />{[0,1,2,3].map(i => <div class="esqueleto-fila" style={{left:96+i*424}} key={i} />)}</div>;
}
