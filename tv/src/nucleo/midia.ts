/** Rótulos compartilhados pela ficha, pausa e detalhes da TV. Sem DOM. */
export function rotuloResolucao(largura = 0, altura = 0): string {
  return largura >= 3200 ? '4K' : largura >= 1800 ? '1080p' : largura >= 1200 ? '720p'
    : largura >= 900 ? (altura >= 576 ? '576p' : '480p') : altura > 0 ? `${altura}p` : '';
}

export function nomeIdioma(lang?: string, title = ''): string {
  const l = (lang || '').trim().toLowerCase().replace(/_/g, '-');
  const b = l.split('-')[0], t = `${l} ${title}`.toLowerCase();
  if (/^(por|pob|pt|brazilian|portuguese)$/.test(b) || (!l && /portug|brazilian/.test(t)))
    return (/portugal|european|pt-pt/.test(t) || /-pt$/.test(l)) ? 'Português (Portugal)' : 'Português (Brasil)';
  if ((/^(spa|es|spanish|castilian)$/.test(b) || /spanish/.test(l)) || (!l && /spanish|castilian/.test(t))) {
    if (/latin|latam|(?:es|spa)-419/.test(t) || /^(es|spa)-(419|mx|ar|cl|co|pe|ve|us|bo|cr|cu|do|ec|sv|gt|hn|ni|pa|py|pr|uy)$/.test(l)) return 'Espanhol (América Latina)';
    return /european|castilian|españa/.test(t) || /^(es|spa)-es$/.test(l) ? 'Espanhol (Espanha)' : 'Espanhol';
  }
  const grupos: [string, string][] = [
    ['eng en','Inglês'],['jpn ja','Japonês'],['fra fre fr','Francês'],['ita it','Italiano'],['deu ger de','Alemão'],
    ['kor ko','Coreano'],['chi zho zh','Chinês'],['rus ru','Russo'],['ara ar','Árabe'],['pol pl','Polonês'],
    ['nld dut nl','Holandês'],['swe sv','Sueco'],['nor nob nno no nb nn','Norueguês'],['dan da','Dinamarquês'],
    ['fin fi','Finlandês'],['tur tr','Turco'],['tha th','Tailandês'],['vie vi','Vietnamita'],['ind id','Indonésio'],
    ['msa may ms','Malaio'],['hin hi','Hindi'],['heb he iw','Hebraico'],['ell gre el','Grego'],['ces cze cs','Tcheco'],
    ['hun hu','Húngaro'],['ron rum ro','Romeno'],['ukr uk','Ucraniano'],['bul bg','Búlgaro'],['hrv hr','Croata'],
    ['slk slo sk','Eslovaco'],['cat ca','Catalão'],['fil tgl tl','Filipino'],['tam ta','Tâmil'],['tel te','Télugo'],
  ];
  return grupos.find(([codigos]) => codigos.split(' ').includes(b))?.[1] || 'Idioma não informado';
}
