/* Popup de saída do app (Voltar no começo do Início). Recebe as teclas enquanto está aberto; Voltar fecha. */
import { useEffect, useRef, useState } from 'preact/hooks';
import { LG } from '../nucleo/lg.ts';
import { ouvir, pilhaVoltar } from '../teclado.ts';

type App = { exit(): void };
type Tizen = { application?: { getCurrentApplication(): App } };

export function sairDoApp(): boolean {
  if (LG) { window.close(); return true; }
  try {
    const t = (window as unknown as { tizen?: Tizen }).tizen;
    if (t && t.application) { t.application.getCurrentApplication().exit(); return true; }
  } catch { /* bancada */ }
  return false;
}

export function PopupSair({ aoFechar }: { aoFechar(): void }) {
  const [i, setI] = useState(0); // 0 = Ficar (padrão seguro), 1 = Sair
  const iRef = useRef(0);
  const escolher = (n: number) => { iRef.current = n; setI(n); };
  const [aviso, setAviso] = useState('');
  useEffect(() => {
    const tirar = pilhaVoltar.empilhar(aoFechar);
    const parar = ouvir((t) => {
      if (t === 'esquerda' || t === 'cima') escolher(0);
      else if (t === 'direita' || t === 'baixo') escolher(1);
      else if (t === 'ok') {
        if (iRef.current === 0) { tirar(); aoFechar(); } else if (!sairDoApp()) setAviso('Na bancada não há como fechar o app.');
      }
    });
    return () => { parar(); tirar(); };
  }, []);
  return (
    <div class="popup-fundo">
      <div class="popup" role="dialog">
        <h2>Sair do Heisuca?</h2>
        <div class="popup-botoes">
          <div class={'botao' + (i === 0 ? ' foco' : '')}>Ficar</div>
          <div class={'botao' + (i === 1 ? ' foco' : '')}>Sair</div>
        </div>
        {aviso && <p class="popup-aviso">{aviso}</p>}
      </div>
    </div>
  );
}
