import { useLayoutEffect, useRef, useState } from 'preact/hooks';

/** Só duas imagens; a nova precisa concluir decode. */
export function Fundo({ url, suspenso = false, apagado = false, marca = false, controle }: { url: string; suspenso?: boolean; apagado?: boolean; marca?: boolean; controle?: { current: ((url: string) => void) | null } }) {
  const [recebida, setRecebida] = useState('');
  if (controle) controle.current = setRecebida;
  const fonte = controle ? recebida : url;
  const raiz = useRef<HTMLDivElement>(null);
  const topo = useRef(0);
  useLayoutEffect(() => {
    const imgs = raiz.current?.querySelectorAll('img');
    if (!imgs) return;
    let vivo = true, descarte = 0;
    if (suspenso || !fonte) {
      imgs.forEach(i => { i.removeAttribute('src'); i.style.opacity = '0'; });
      return;
    }
    if (imgs[topo.current].getAttribute('src') === fonte) return;
    const nova = imgs[1 - topo.current];
    const timer = window.setTimeout(() => {
      nova.src = fonte;
      void nova.decode().then(() => {
        if (!vivo) return;
        const velha = imgs[topo.current];
        velha.style.opacity = '0';
        topo.current = 1 - topo.current;
        nova.style.opacity = '1';
        descarte = window.setTimeout(() => velha.removeAttribute('src'), 160);
      }, () => { if (vivo) nova.removeAttribute('src'); });
    }, 300);
    return () => {
      vivo = false; clearTimeout(timer); clearTimeout(descarte);
      const inativa = imgs[1 - topo.current];
      inativa.style.opacity = '0'; inativa.removeAttribute('src');
    };
  }, [fonte, suspenso]);
  return <div ref={raiz} class={'fundo-comum' + (apagado ? ' apagado' : '')} aria-hidden="true">
    <img alt="" /><img alt="" /><div class="fundo-geral" /><div class="fundo-lado" /><div class="fundo-pe" />{marca && <div class="fundo-marca" />}
  </div>;
}
