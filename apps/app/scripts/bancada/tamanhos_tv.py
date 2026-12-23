#!/usr/bin/env python3
"""Prova de tamanho da TV: a mesma tela tem de ocupar a mesma fração da imagem em qualquer painel.

As TVs informam densidades diferentes ao Android. Este roteiro força, no emulador, as formas que já deixaram o
app enorme (640×360 dp) e pequeno demais, e compara Início e menu com a TV 1080p comum. Roda depois do `tv.py`,
com o app instalado e a conta já dentro. O relatório só leva rótulos fixos do menu e números."""

import argparse
import json
import re
import struct
import subprocess
import sys
import time

from capturas import APP_ID, adb
from tv import (
    DEFAULT_OUT,
    Path,
    abrir_app_tv,
    capturar_png,
    checar_saude,
    dpad_center,
    dpad_up,
    dump_tv,
    menu_tv_aberto,
    reconhecer_tela_tv,
)

# id, tamanho do painel, densidade, letra do sistema. A primeira é a referência.
FORMAS = (
    ('padrao', (1920, 1080), 320, 1.0),
    ('1080p-480', (1920, 1080), 480, 1.0),
    ('720p-320', (1280, 720), 320, 1.0),
    ('720p-213', (1280, 720), 213, 1.0),
    ('1080p-240', (1920, 1080), 240, 1.0),
    ('letra-130', (1920, 1080), 320, 1.3),
)
ITENS = ('Início', 'Filmes', 'Séries', 'Animes', 'Buscar', 'Trocar perfil', 'Ajustes')
TOLERANCIA = 0.015
# Item do menu da Samsung: 64 px em 1080. Acima disto a tela está "enorme" em qualquer painel.
ALTURA_MAXIMA_DO_ITEM = 0.09


def fracoes(nos, tamanho, rotulos=None):
    """Posição e tamanho de cada rótulo como fração da tela. Rótulo repetido fica de fora: não dá para parear."""
    largura, altura = tamanho
    vistos = {}
    for no in nos:
        b = no.get('bounds')
        rotulo = (no.get('text') or no.get('desc') or '').strip()
        if not rotulo or not b or b[2] <= b[0] or b[3] <= b[1]:
            continue
        if rotulos is not None and rotulo not in rotulos:
            continue
        vistos.setdefault(rotulo, []).append((b[0] / largura, b[1] / altura, b[2] / largura, b[3] / altura))
    return {r: v[0] for r, v in vistos.items() if len(v) == 1}


def desvios(referencia, medida):
    """Maior diferença de posição de cada rótulo presente nas duas medidas."""
    return {r: max(abs(a - b) for a, b in zip(referencia[r], medida[r])) for r in referencia.keys() & medida.keys()}


def avaliar_menu(referencia, medida, letra=1.0):
    """Lista de problemas do menu. Com a letra do sistema maior, só se exige que tudo continue à vista."""
    problemas = []
    faltam = [r for r in ITENS if r not in medida]
    if faltam:
        problemas.append('fora da tela: ' + ', '.join(faltam))
    for rotulo, (x1, y1, x2, y2) in sorted(medida.items()):
        if x1 < -0.001 or y1 < -0.001 or x2 > 1.001 or y2 > 1.001:
            problemas.append(f'{rotulo} passa da borda')
        if letra == 1.0 and y2 - y1 > ALTURA_MAXIMA_DO_ITEM:
            problemas.append(f'{rotulo} ocupa {100 * (y2 - y1):.1f} % da altura')
    if letra == 1.0:
        for rotulo, desvio in sorted(desvios(referencia, medida).items()):
            if desvio > TOLERANCIA:
                problemas.append(f'{rotulo} mudou {100 * desvio:.1f} % em relação à TV comum')
    return problemas


def avaliar_inicio(referencia, medida, letra=1.0):
    """O destaque troca sozinho, então compara só o que aparece nas duas e exige que a maioria esteja no lugar."""
    if letra != 1.0:
        return []
    d = desvios(referencia, medida)
    if len(d) < 3:
        return [f'só {len(d)} rótulos em comum com a TV comum; não deu para comparar']
    fora = sum(1 for v in d.values() if v > TOLERANCIA)
    return [f'{fora} de {len(d)} rótulos fora do lugar'] if fora * 4 > len(d) else []


def caixas_do_nome(nos, tamanho, tamanho_png):
    """Caixas, em pixels da imagem, dos rótulos acima de Início no menu: é onde fica o nome da conta."""
    inicio = next((n['bounds'] for n in nos if (n.get('text') or n.get('desc') or '').strip() == 'Início'
                   and n.get('bounds')), None)
    limite_x, limite_y = (inicio[2], inicio[1]) if inicio else (tamanho[0] // 3, tamanho[1])
    ex, ey = tamanho_png[0] / tamanho[0], tamanho_png[1] / tamanho[1]
    return [(int(a * ex), int(b * ey), int((c - a) * ex) + 1, int((d - b) * ey) + 1)
            for a, b, c, d in (n['bounds'] for n in nos if n.get('bounds') and (n.get('text') or n.get('desc')))
            if c > a and d > b and a < limite_x and d <= limite_y + 2]


def cobrir_nomes(png, nos, tamanho):
    """Pinta por cima do nome da conta antes de guardar a imagem; sem conseguir pintar, a imagem não fica."""
    cabecalho = png.read_bytes()[16:24] if png.exists() else b''
    if len(cabecalho) < 8:
        return False
    caixas = caixas_do_nome(nos, tamanho, struct.unpack('>II', cabecalho))
    if not caixas:
        return True
    filtro = ','.join(f'drawbox=x={x}:y={y}:w={w}:h={h}:color=gray:t=fill' for x, y, w, h in caixas)
    coberta = png.with_suffix('.tmp.png')
    try:
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', str(png), '-vf', filtro, str(coberta)],
                       stdin=subprocess.DEVNULL, check=True, timeout=30)
        coberta.replace(png)
        return True
    except (subprocess.SubprocessError, OSError):
        png.unlink(missing_ok=True)
        coberta.unlink(missing_ok=True)
        return False


def aplicar(tamanho, densidade, letra):
    adb('shell', 'wm', 'size', f'{tamanho[0]}x{tamanho[1]}')
    adb('shell', 'wm', 'density', str(densidade))
    adb('shell', 'settings', 'put', 'system', 'font_scale', str(letra))
    time.sleep(3)


def restaurar():
    adb('shell', 'wm', 'size', 'reset')
    adb('shell', 'wm', 'density', 'reset')
    adb('shell', 'settings', 'put', 'system', 'font_scale', '1.0')


def forma_atual():
    """O que o Android diz que está valendo (a última linha é a forçada)."""
    def ultimo(comando, padrao):
        saida = (adb('shell', 'wm', comando).stdout or b'').decode('utf-8', 'replace')
        achados = re.findall(padrao, saida)
        return achados[-1] if achados else ''
    return ultimo('size', r'(\d+x\d+)'), ultimo('density', r'(\d+)')


def esperar_inicio(limite=60):
    fim = time.monotonic() + limite
    nos = []
    while time.monotonic() < fim:
        nos = dump_tv()
        if reconhecer_tela_tv(nos) == 'inicio' and len(fracoes(nos, (1, 1))) >= 5:
            return nos
        time.sleep(2)
    return nos


def abrir_menu():
    for _ in range(3):
        for _ in range(6):
            dpad_up(espera=0.4)
        dpad_center(espera=2)
        nos = dump_tv()
        if menu_tv_aberto(nos):
            return nos
        abrir_app_tv()
        esperar_inicio()
    return []


def medir(forma, pasta):
    nome, tamanho, densidade, letra = forma
    adb('shell', 'am', 'force-stop', APP_ID)
    aplicar(tamanho, densidade, letra)
    abrir_app_tv()
    nos = esperar_inicio()
    time.sleep(3)
    nos = dump_tv() or nos
    capturar_png(pasta / f'{nome}_inicio.png')
    valendo = forma_atual()
    resultado = {'forma': nome, 'painel': valendo[0], 'densidade': valendo[1], 'letra': letra, 'problemas': []}
    if valendo != (f'{tamanho[0]}x{tamanho[1]}', str(densidade)):
        resultado['problemas'].append('o emulador não aceitou esta forma de tela')
    saude = checar_saude(nos, 'Início')
    if saude:
        resultado['problemas'].append(saude['detalhe'])
    inicio = fracoes(nos, tamanho)
    nos_menu = abrir_menu()
    menu = fracoes(nos_menu, tamanho, ITENS)
    if nos_menu:
        capturar_png(pasta / f'{nome}_menu.png')
        cobrir_nomes(pasta / f'{nome}_menu.png', nos_menu, tamanho)
    else:
        resultado['problemas'].append('o menu não abriu')
    resultado['menu'] = {r: [round(100 * v, 1) for v in m] for r, m in menu.items()}
    return resultado, inicio, menu


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--perfil', default='googletv-36')
    args = parser.parse_args()
    pasta = DEFAULT_OUT / args.perfil / 'tamanhos'
    pasta.mkdir(parents=True, exist_ok=True)
    resultados, referencia = [], None
    try:
        for forma in FORMAS:
            resultado, inicio, menu = medir(forma, pasta)
            referencia = referencia or (inicio, menu)
            resultado['problemas'] += [f'Início: {p}' for p in avaliar_inicio(referencia[0], inicio, forma[3])]
            resultado['problemas'] += [f'Menu: {p}' for p in avaliar_menu(referencia[1], menu, forma[3])]
            resultados.append(resultado)
            print(f"[tamanhos] {forma[0]}: {'; '.join(resultado['problemas']) or 'igual à TV comum'}", flush=True)
    finally:
        restaurar()
        Path(pasta / 'tamanhos.json').write_text(json.dumps(resultados, ensure_ascii=False, indent=2))
    ruins = [r['forma'] for r in resultados if r['problemas']]
    if ruins:
        print(f"::error::Tamanho errado na TV: {', '.join(ruins)}")
        sys.exit(1)


if __name__ == '__main__':
    main()
