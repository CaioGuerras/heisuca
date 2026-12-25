/** Troca o conteúdo na hora; só a opacidade acompanha. */
export function aparecerTexto(el: HTMLElement | null) {
  if (!el || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  el.getAnimations().forEach(a => a.cancel());
  el.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 140 });
}
