/* Estado do servidor por cima da abertura (DESIGN.md seção 6), no lugar do slogan: sem conexão (o app tenta de novo
   sozinho; a linha de carga pulsa) ou erro (botões "Tentar de novo", com o foco, e "Entrar de novo"). Voltar sai do app. */
import { useEffect, useRef, useState } from 'preact/hooks';
import { ouvir } from '../teclado.ts';
import { sairDoApp } from './popup-sair.tsx';

export function AberturaAviso({ tipo, aoTentar, aoEntrarDeNovo }:
  { tipo: 'offline' | 'erro'; aoTentar(): void; aoEntrarDeNovo(): void }) {
  const [i, setI] = useState(0);
  const iRef = useRef(0);
  const tipoRef = useRef(tipo);
  tipoRef.current = tipo;
  const ir = (n: number) => { iRef.current = n; setI(n); };
  useEffect(() => ouvir((t) => {
    if (t === 'voltar') { sairDoApp(); return; }
    if (tipoRef.current !== 'erro') return;
    if (t === 'esquerda') ir(0);
    else if (t === 'direita') ir(1);
    else if (t === 'ok') { if (iRef.current === 0) aoTentar(); else aoEntrarDeNovo(); }
  }), []);
  return (
    <div class="abertura-aviso" role="status">
      <p>{tipo === 'offline' ? 'Sem conexão. Tentando de novo…' : 'Não deu para entrar.'}</p>
      {tipo === 'erro' && <div class="abertura-botoes">
        <div class={'botao' + (i === 0 ? ' foco' : '')}>Tentar de novo</div>
        <div class={'botao secundario' + (i === 1 ? ' foco' : '')}>Entrar de novo</div>
      </div>}
    </div>
  );
}
