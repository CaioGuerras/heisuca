/** Intervalos Dialogue do ASS/SSA; respeita Format e não confunde estilos/comentários com falas. */
export interface EventoAss { ini: number; fim: number }
export function eventosAss(ass: string): EventoAss[] {
  const eventos: EventoAss[] = [];
  let secao = '', campos: string[] = [];
  const segundos = (s: string): number => {
    const m = /^(\d+):(\d{2}):(\d{2}(?:\.\d+)?)$/.exec(s.trim());
    return m ? Number(m[1]) * 3600 + Number(m[2]) * 60 + Number(m[3]) : NaN;
  };
  for (const linha of ass.split(/\r?\n/)) {
    const l = linha.trim();
    if (l.startsWith('[')) { secao = l.toLowerCase(); campos = []; continue; }
    if (secao !== '[events]') continue;
    if (/^Format:/i.test(l)) { campos = l.slice(l.indexOf(':') + 1).split(',').map(c => c.trim().toLowerCase()); continue; }
    if (!/^Dialogue:/i.test(l)) continue;
    const valores = l.slice(l.indexOf(':') + 1).split(',');
    const ini = segundos(valores[campos.indexOf('start')] || '');
    const fim = segundos(valores[campos.indexOf('end')] || '');
    const texto = valores.slice(campos.indexOf('text')).join(',').replace(/\{[^}]*\}/g, '').replace(/\\[Nnh]/g, ' ').trim();
    if (campos.indexOf('text') >= 0 && texto && Number.isFinite(ini) && fim > ini) eventos.push({ ini, fim });
  }
  return eventos;
}
