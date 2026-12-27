#!/usr/bin/env python3
"""Vitrine da loja na TV: percorre o app pelo controle, no emulador, e guarda as capturas da ficha da Play.

Usa os mesmos passos da bancada da TV (scripts/bancada/tv.py) contra o servidor de demonstração que
scripts/montar_vitrine.py deixou em 127.0.0.1. Saída: .vitrine/capturas/tv-01-inicio.png e seguintes.
"""
import json
from pathlib import Path
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts/bancada'))

from capturas import adb  # noqa: E402
import tv  # noqa: E402

OUT = ROOT / '.vitrine/capturas'
OBRIGATORIAS = ('tv-01-inicio', 'tv-02-ficha', 'tv-04-player')


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    acesso = json.loads((ROOT / '.vitrine/servidor.json').read_text())
    porta = acesso['VITRINE_SERVIDOR'].rsplit(':', 1)[1]
    apk = tv.achar_apk()
    if not apk:
        raise SystemExit('APK não encontrado.')
    adb('install', '-r', '-g', str(apk), check=True)
    adb('reverse', f'tcp:{porta}', f'tcp:{porta}', check=True)
    adb('shell', 'settings', 'put', 'secure', 'immersive_mode_confirmations', 'confirmed')
    adb('shell', 'settings', 'put', 'global', 'hide_error_dialogs', '1')

    inicio, avisos = time.time(), []

    def rec(msg, nos=None):
        print(f'[{time.time() - inicio:5.0f}s] {msg}', flush=True)

    def foto(nome):
        rec(f'captura {nome}: {len(tv.capturar_png(OUT / f"{nome}.png"))} bytes')

    def passo(nome, acao):
        """Uma tela que falha vira aviso e não derruba as seguintes; as obrigatórias são cobradas no fim."""
        try:
            acao()
        except Exception as erro:  # noqa: BLE001
            avisos.append(f'{nome}: {type(erro).__name__}: {erro}')
            foto(f'falha-{nome}')

    tv.abrir_app_tv(registrar=rec)
    time.sleep(3)
    if not tv.fazer_login_tv(acesso['VITRINE_SERVIDOR'], conta=acesso['VITRINE_CONTA'], senha=acesso['VITRINE_SENHA'],
                             registrar=rec):
        foto('falha-login')
        raise SystemExit('O login na TV não foi concluído.')
    time.sleep(12)  # pôsteres e fundo do destaque

    def tela_inicial():
        if not tv.focar_destaque_tv('assistir', registrar=rec):
            raise RuntimeError('o foco não chegou ao destaque')
        time.sleep(2)
        foto('tv-01-inicio')
        for i in range(1, 4):  # fileiras de baixo, para escolher a melhor composição
            tv.dpad_down(espera=2.5)
            foto(f'tv-01-inicio-fileira{i}')

    def ficha():
        if not tv.focar_destaque_tv('detalhes', registrar=rec):
            raise RuntimeError('o foco não chegou a Detalhes')
        tv.dpad_center(espera=6)
        foto('tv-02-ficha')
        tv.back(espera=3)  # a ficha de filme é lida como Início por voltar_ao_inicio (27/12)

    def serie():
        tv.abrir_destino_tv('Séries', rec)
        time.sleep(4)
        foto('tv-03-series')
        tv.dpad_center(espera=6)
        foto('tv-03-serie')
        for i in range(1, 3):
            tv.dpad_down(espera=2.5)
            foto(f'tv-03-serie-episodios{i}')

    def player():
        if not tv.focar_destaque_tv('assistir', registrar=rec):
            raise RuntimeError('o foco não chegou ao destaque')
        tv.dpad_center(espera=5)
        # O Sintel continua de 5:02; a fala legendada vai de 5:04 a 5:07. Uma série cobre a espera do carregamento.
        for i in range(14):
            tv.dpad_down(espera=0.3)
            foto(f'tv-04-serie-{i:02d}')
        rec(f'player pausado: {tv.capturar_player_pausado_tv(OUT / "tv-04-player.png")}')
        rec(f'menu de faixas: {tv.capturar_menu_de_faixas_tv(OUT / "tv-05-faixas.png")}')

    for nome, acao in (('inicio', tela_inicial), ('ficha', ficha), ('serie', serie), ('player', player)):
        passo(nome, acao)
        if nome != 'player':
            passo(f'{nome}-volta', tv.voltar_ao_inicio)

    for aviso in avisos:
        print(f'::warning::{aviso}', flush=True)
    faltam = [n for n in OBRIGATORIAS if not (OUT / f'{n}.png').is_file()]
    if faltam:
        print(f'::error::faltam capturas: {", ".join(faltam)}', flush=True)
    sys.exit(1 if faltam else 0)


if __name__ == '__main__':
    main()
