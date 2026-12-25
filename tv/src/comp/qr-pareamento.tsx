import { useMemo } from 'preact/hooks';
import { caminhoQr } from '../nucleo/qr.ts';

export function QrPareamento({ endereco }: { endereco: string }) {
  const caminho = useMemo(() => caminhoQr(endereco), [endereco]);
  if (!caminho) return null;
  return <div class="entrada-qr"><svg viewBox="0 0 45 45" role="img" aria-label="Abra a página de pareamento no celular" shape-rendering="crispEdges"><path fill="#fff" d="M0 0h45v45H0z" /><path fill="#121016" d={caminho} /></svg><small>Leia com o celular<br />e autorize o código</small></div>;
}
