#!/usr/bin/env python3
"""Bancada de TV (TV-0): navegação exclusiva por controle remoto (D-pad).

Mede como o Heisuca fica na TV nos perfis de emulador x86_64 da API 36 (googletv-36, androidtv-36).
Fire TV (API 28/30) só tem imagem x86 de 32 bits, que o Flutter 3.47 não compila: fica para aparelho real.
Navega apenas com teclas do controle (DPAD_UP/DOWN/LEFT/RIGHT, CENTER, BACK, HOME, MENU).
Mede e registra se o FOCO está visível e onde (via uiautomator), e se o BACK retorna.
Gera tv/relatorio.json e capturas PNG, sem dados sensíveis.
"""
import argparse
import io
import json
import os
import re
from pathlib import Path
import subprocess
import sys
import time
import uuid

from capturas import APP_ID, adb
import desastre
import sessoes
from desastre import (
    achar_texto,
    app_em_primeiro_plano,
    campo_abaixo_do_rotulo,
    campos_login,
    parse_uiautomator,
    reconhecer_anr,
)
from servidor import CONTA, SENHA, BancadaIndisponivel, abrir_conta, exigir_segredos, limpar_log
import ui
from ui import (
    abrir_app,
    apagar_campo,
    digitar,
    dump,
    fechar_teclado,
    texto,
    tocar,
)

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUT = ROOT / '.bancada/tv'
APK = ROOT / 'build/app/outputs/flutter-apk/app-debug.apk'

VERDE = 'verde'
ATENCAO = 'ATENÇÃO'
VERMELHO = 'vermelho'

KEY_HOME = 3
KEY_BACK = 4
KEY_UP = 19
KEY_DOWN = 20
KEY_LEFT = 21
KEY_RIGHT = 22
KEY_CENTER = 23
KEY_MENU = 82
KEY_SEARCH = 84
KEY_MEDIA_PLAY_PAUSE = 85
KEY_MEDIA_FAST_FORWARD = 90
KEY_MEDIA_PAUSE = 127


def tecla(codigo, espera=1.0):
    """Envia evento de tecla do controle remoto via adb."""
    adb('shell', 'input', 'keyevent', str(codigo))
    time.sleep(espera)


def dpad_up(espera=1.0):
    tecla(KEY_UP, espera)


def dpad_down(espera=1.0):
    tecla(KEY_DOWN, espera)


def dpad_left(espera=1.0):
    tecla(KEY_LEFT, espera)


def dpad_right(espera=1.0):
    tecla(KEY_RIGHT, espera)


def dpad_center(espera=1.5):
    tecla(KEY_CENTER, espera)


def tecla_pausar(espera=0.15):
    """Só pausa: se o vídeo já estiver parado, não volta a tocar."""
    tecla(KEY_MEDIA_PAUSE, espera)


def back(espera=1.5):
    tecla(KEY_BACK, espera)


def home(espera=1.5):
    tecla(KEY_HOME, espera)


def menu(espera=1.5):
    tecla(KEY_MENU, espera)


def capturar_png(destino):
    """Captura a tela nativa por adb screencap e salva em destino. Retorna bytes."""
    destino.parent.mkdir(parents=True, exist_ok=True)
    try:
        r = subprocess.run(['adb', 'exec-out', 'screencap', '-p'],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=20)
        if r.returncode == 0 and r.stdout.startswith(b'\x89PNG'):
            destino.write_bytes(r.stdout)
            return r.stdout
    except (subprocess.TimeoutExpired, OSError):
        pass

    remote = '/sdcard/tv_screenshot.png'
    adb('shell', 'screencap', '-p', remote)
    adb('pull', remote, str(destino))
    adb('shell', 'rm', '-f', remote)
    if destino.exists():
        return destino.read_bytes()
    return b''



def _rotulos_exatos_tv(nos):
    return {r.strip().casefold() for n in nos for campo in ('text', 'desc', 'hint')
            if (r := n.get(campo, '')).strip()}


def controles_do_player_tv_visiveis(nos):
    """A barra de transporte e as faixas precisam estar na hierarquia, não só o vídeo."""
    rotulos = _rotulos_exatos_tv(nos)
    return bool(rotulos & {'assistir', 'reproduzir', 'pausar', 'play', 'pause'}) and bool(
        rotulos & {'áudio', 'audio', 'legendas', 'subtitles'})


def _focar_controle_do_player_tv(nos, rotulos):
    """Percorre a fileira pelo foco real; nunca depende da quantidade de pílulas/episódios."""
    for mover in (dpad_right, dpad_left):
        anterior = None
        for _ in range(10):
            foco = inspecionar_foco(nos)
            atual = (foco.get('texto') or '').strip().casefold()
            if atual in rotulos:
                return True
            if atual == anterior:
                break
            anterior = atual
            mover(espera=0.15)
            nos = dump_tv()
    return False


def _salvar_rotulos_tv(destino, nos):
    """Evidência para o próximo diagnóstico: rótulos lidos da hierarquia na hora da captura."""
    try:
        destino.with_suffix('.rotulos.json').write_text(
            json.dumps(sorted(_rotulos_exatos_tv(nos)), ensure_ascii=False, indent=1), encoding='utf-8')
    except Exception:
        pass


def _acordar_controles_do_player_tv(tentativas, intervalo):
    """Seta para baixo até os controles aparecerem na hierarquia.

    Tocando, eles somem em 4 s, antes de o dump acabar no emulador lento; pausado, ficam. Por isso, se não
    aparecerem, pausar pela tecla de mídia: o OK anterior pode ter caído em "Pular abertura" e não na pausa.
    """
    nos = []
    for _ in range(tentativas):
        dpad_down(espera=0.15)
        nos = dump_tv()
        if controles_do_player_tv_visiveis(nos):
            break
        tecla_pausar()
        time.sleep(intervalo)
    return nos


def pintar_caixas(png, caixas):
    """Cobre de cinza as [caixas] (x, y, largura, altura) da imagem; sem conseguir pintar, a imagem não fica."""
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


def cobrir_conta(png, nos, conta=CONTA):
    """Cobre os rótulos com o nome da conta: o artefato é público. Sem leitura da tela, a imagem não fica."""
    if not nos:
        png.unlink(missing_ok=True)
        return False
    com_nome = [n.get('bounds') or (0, 0, 0, 0) for n in nos
                if conta and any(conta.lower() in (n.get(campo) or '').lower() for campo in ('text', 'desc'))]
    if any(c <= a or d <= b for a, b, c, d in com_nome):  # o nome está na tela, mas não se sabe onde
        png.unlink(missing_ok=True)
        return False
    return pintar_caixas(png, [(a, b, c - a, d - b) for a, b, c, d in com_nome])


def capturar_player_pausado_tv(destino, tentativas=6):
    """Acorda e verifica os controles antes de 06; se estiver tocando, pausa pelo botão real.

    Emuladores lentos ainda podem estar carregando o vídeo aqui: insistir algumas vezes antes de reprovar.
    """
    nos = _acordar_controles_do_player_tv(tentativas, 1.5)
    rotulos = _rotulos_exatos_tv(nos)
    if controles_do_player_tv_visiveis(nos) and rotulos & {'pausar', 'pause'}:
        if _focar_controle_do_player_tv(nos, {'pausar', 'pause'}):
            dpad_center(espera=0.15)
            nos = dump_tv()
    pausado = controles_do_player_tv_visiveis(nos) and bool(
        _rotulos_exatos_tv(nos) & {'assistir', 'reproduzir', 'play'})
    _salvar_rotulos_tv(destino, nos)
    # O dump pode demorar mais que o auto-hide do perfil androidtv. Acordar imediatamente antes do screencap.
    if pausado:
        dpad_down(espera=0.15)
    capturar_png(destino)
    return pausado


def menu_de_faixas_tv_aberto(nos):
    """A pílula Áudio no HUD não é prova do menu: exigir o título/ações da folha."""
    rotulos = _rotulos_exatos_tv(nos)
    titulos = ('áudio e legendas', 'audio & subtitles', 'buscar legendas', 'search subtitles')
    # O Flutter pode fundir o título com vizinhos num nó só ("Áudio e legendas\n…"): aceitar como trecho.
    if any(t in r for r in rotulos for t in titulos):
        return True
    # Fontes sem legendas têm uma folha só de áudio, sem o transporte do player.
    return bool(rotulos & {'áudio', 'audio', 'legendas', 'subtitles'}) and not (
        controles_do_player_tv_visiveis(nos)) and len(rotulos) > 1


def capturar_menu_de_faixas_tv(destino):
    """08 só é aprovada após D-pad até a pílula e OK, com confirmação da folha aberta."""
    nos = _acordar_controles_do_player_tv(4, 1.0)
    abriu = False
    if _focar_controle_do_player_tv(nos, {'áudio', 'audio', 'legendas', 'subtitles'}):
        dpad_center(espera=1.0)
        nos = dump_tv()
        abriu = menu_de_faixas_tv_aberto(nos)
    _salvar_rotulos_tv(destino, nos)
    capturar_png(destino)
    return abriu


def salvar_logcat(destino, base):
    """Salva dump do logcat em destino sem servidor, conta nem senha: o artefato é público."""
    destino.parent.mkdir(parents=True, exist_ok=True)
    try:
        r = subprocess.run(['adb', 'logcat', '-d'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=10)
        if r.returncode == 0 and r.stdout:
            destino.write_text(limpar_log(r.stdout.decode('utf-8', 'replace'), [CONTA, SENHA], base))
    except Exception:
        pass


def dump_tv():
    """Hierarquia atual da tela como lista de nós para TV, com fallback resiliente para arquivo."""
    # 1. Tenta exec-out com /dev/tty e /dev/stdout
    for dev in ('/dev/tty', '/dev/stdout'):
        try:
            r = subprocess.run(['adb', 'exec-out', 'uiautomator', 'dump', dev],
                               stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=6)
            bruto = r.stdout.decode('utf-8', 'replace')
            inicio, fim = bruto.find('<?xml'), bruto.rfind('</hierarchy>')
            if inicio >= 0 and fim > 0:
                xml = bruto[inicio:fim + len('</hierarchy>')]
                nos = parse_uiautomator(xml)
                if nos:
                    return nos
        except Exception:
            pass

    # 2. Fallback universal garantido: dump em arquivo no dispositivo
    try:
        remote = '/sdcard/tv_dump.xml'
        adb('shell', 'uiautomator', 'dump', remote)
        r = subprocess.run(['adb', 'exec-out', 'cat', remote],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=8)
        adb('shell', 'rm', '-f', remote)
        bruto = r.stdout.decode('utf-8', 'replace')
        inicio, fim = bruto.find('<?xml'), bruto.rfind('</hierarchy>')
        if inicio >= 0 and fim > 0:
            xml = bruto[inicio:fim + len('</hierarchy>')]
            nos = parse_uiautomator(xml)
            if nos:
                return nos
    except Exception:
        pass

    # 3. Fallback final via ui.dump()
    return dump()


def is_tela_inteira(bounds, largura=1920, altura=1080):
    """Retorna True se o bounds ocupa praticamente toda a tela (nó raiz)."""
    if not bounds or len(bounds) != 4:
        return True
    x1, y1, x2, y2 = bounds
    area = max(0, x2 - x1) * max(0, y2 - y1)
    tela_area = largura * altura
    return area >= (tela_area * 0.85) or (x1 <= 10 and y1 <= 10 and x2 >= (largura - 10) and y2 >= (altura - 10))


def bounds_area(bounds):
    """Calcula a área de um retângulo [x1, y1, x2, y2]."""
    if not bounds or len(bounds) != 4:
        return float('inf')
    return max(0, bounds[2] - bounds[0]) * max(0, bounds[3] - bounds[1])


def inspecionar_foco(nos, largura_tela=1920, altura_tela=1080):
    """Localiza o nó com focused=true mais interno (menor área, ignorando a raiz/tela inteira)."""
    focados = [n for n in nos if n.get('focused')]
    candidatos = [n for n in focados if not is_tela_inteira(n.get('bounds'), largura_tela, altura_tela)]
    if not candidatos:
        return {'visivel': False, 'elemento': None, 'bounds': None, 'texto': None, 'classe': None, 'raiz': bool(focados)}
    alvo = min(candidatos, key=lambda n: bounds_area(n.get('bounds')))
    txt = alvo.get('text') or alvo.get('desc') or alvo.get('hint') or ''
    return {
        'visivel': True,
        'elemento': txt or alvo.get('cls', ''),
        'bounds': list(alvo.get('bounds') or []),
        'texto': txt,
        'classe': alvo.get('cls', ''),
        'raiz': False,
    }


def diferenca_na_regiao(png_antes, png_depois, bounds):
    """Verifica se houve alteração visual na região do bounds entre duas capturas PNG."""
    if not png_antes or not png_depois or not bounds or len(bounds) != 4:
        return False
    try:
        from PIL import Image, ImageChops
        img_a = Image.open(io.BytesIO(png_antes))
        img_b = Image.open(io.BytesIO(png_depois))
        w, h = img_a.size
        box = (max(0, bounds[0]), max(0, bounds[1]), min(w, bounds[2]), min(h, bounds[3]))
        if box[2] <= box[0] or box[3] <= box[1]:
            return False
        crop_a = img_a.crop(box)
        crop_b = img_b.crop(box)
        diff = ImageChops.difference(crop_a, crop_b)
        return diff.getbbox() is not None
    except Exception:
        pass
    return False


def captura_mudou(png_a, png_b, limiar_diferenca=0.005):
    """Verifica se duas capturas de tela inteira são perceptivelmente diferentes."""
    if not png_a or not png_b:
        return False
    if png_a == png_b:
        return False
    try:
        from PIL import Image, ImageChops, ImageStat
        img_a = Image.open(io.BytesIO(png_a))
        img_b = Image.open(io.BytesIO(png_b))
        if img_a.size != img_b.size:
            return True
        diff = ImageChops.difference(img_a, img_b)
        stat = ImageStat.Stat(diff)
        media_diff = sum(stat.mean) / (len(stat.mean) * 255.0)
        return media_diff > limiar_diferenca
    except Exception:
        return png_a != png_b


def verificar_texto_pequeno(nos, altura_minima=18):
    """Detecta nós com texto legível com altura em pixels inferior ao aceitável em 1080p."""
    pequenos = []
    for n in nos:
        txt = (n.get('text') or n.get('desc') or '').strip()
        b = n.get('bounds')
        if txt and b:
            h = b[3] - b[1]
            if len(txt) > 2 and 0 < h < altura_minima:
                pequenos.append({'texto': txt[:40], 'altura': h, 'bounds': list(b)})
    return pequenos


def verificar_player_preto(png_bytes):
    """Verifica se a captura de vídeo é totalmente preta."""
    if len(png_bytes) < 24 or not png_bytes.startswith(b'\x89PNG\r\n\x1a\n'):
        return False
    try:
        r = subprocess.run(['ffmpeg', '-v', 'error', '-i', 'pipe:0',
                            '-threads', '1', '-filter_threads', '1',
                            '-frames:v', '1', '-f', 'rawvideo', '-pix_fmt', 'rgb24', 'pipe:1'],
                           input=png_bytes, capture_output=True, timeout=10)
        if r.returncode == 0 and r.stdout:
            return max(r.stdout[::32]) < 16
    except Exception:
        pass
    return False


def achar_apk(candidatos=None):
    """Encontra o caminho do APK de depuração entre os candidatos."""
    candidatos = candidatos if candidatos is not None else [
        APK,
        ROOT / 'build/app/outputs/flutter-apk/app-debug.apk',
        ROOT / 'build/app/outputs/apk/debug/app-debug.apk',
        Path('build/app/outputs/flutter-apk/app-debug.apk'),
        Path('app-debug.apk'),
    ]
    return next((Path(c) for c in candidatos if Path(c).exists()), None)


def classificar_tela(achados, cap_mudou=True, elementos_presentes=True):
    """Classifica a tela individual entre verde, ATENÇÃO e vermelho."""
    if any(a.get('gravidade') == VERMELHO for a in achados):
        return VERMELHO
    if not cap_mudou or not elementos_presentes or any(a.get('gravidade') == ATENCAO for a in achados):
        return ATENCAO
    return VERDE


def classificar_geral(telas, achados_globais):
    """Classifica o relatório geral baseado nas telas e achados globais."""
    todos = achados_globais + [a for t in telas for a in t.get('achados', [])]
    if any(t.get('estado') == VERMELHO for t in telas) or any(a.get('gravidade') == VERMELHO for a in todos):
        return VERMELHO
    if any(t.get('estado') == ATENCAO for t in telas) or any(a.get('gravidade') == ATENCAO for a in todos):
        return ATENCAO
    return VERDE


def tem_rotulo(nos, chaves):
    """True se algum rótulo da tela contém uma das chaves (o botão vem como "▶  Assistir", não "assistir")."""
    rotulos = [r.strip().lower() for n in nos for r in desastre._rotulos(n)]
    return any(c in r for r in rotulos for c in chaves)


def checar_saude(nos, rotulo):
    """Checa se o app travou (ANR) ou saiu de primeiro plano."""
    dialogos = reconhecer_anr(nos)
    if dialogos:
        return {'gravidade': VERMELHO, 'codigo': 'anr', 'detalhe': f'{rotulo}: diálogo de ANR visível na tela'}
    atividades = texto('shell', 'dumpsys', 'activity', 'activities')
    if not app_em_primeiro_plano(atividades, APP_ID):
        return {'gravidade': VERMELHO, 'codigo': 'crash', 'detalhe': f'{rotulo}: app fechou ou perdeu primeiro plano'}
    return None


def checar_leanback():
    """Confere se o emulador/dispositivo possui o recurso android.software.leanback."""
    try:
        out = texto('shell', 'pm', 'has-feature', 'android.software.leanback').strip().lower()
        return out == 'true'
    except Exception:
        return False


TERMOS_LOGIN = {
    'iniciar sessão', 'iniciar sessao', 'iniciar', 'iniciando sessão...', 'iniciando sessao...',
    'sign in', 'log in', 'login'
}
TERMOS_INICIO = {'início', 'inicio', 'home', 'descobrir', 'explore'}
DESTINOS_NAV_TV = {
    'bibliotecas', 'biblioteca', 'libraries', 'library',
    'buscar', 'pesquisar', 'search',
    'configurações', 'configuracoes', 'ajustes', 'settings',
    'live tv', 'ao vivo', 'live',
    'você', 'voce', 'you',
    'baixados', 'downloads', 'download',
    'filmes', 'séries', 'series', 'movies', 'shows'
}
# Modelo A da TV (Heisuca TV-1, 30/10): sem trilho lateral; a Início é o destaque com [Assistir]/[Detalhes]
# e o menu sai do avatar no topo (Início, Filmes, Séries, Animes, Buscar, Ajustes).
TERMOS_INICIO_MODELO_A = (
    'em alta no brasil',
    'continuar assistindo',
    'nenhum item em andamento',
    'em alta no heisuca',
)
# Campo da Busca (dica do SearchInputField). Na TV ele é readOnly e não vem como EditText; sem
# esta regra a Busca passava por Início e o voltar_ao_inicio não dava BACK nenhum (30/10).
TERMOS_BUSCA_TV = ('buscar filmes', 'search movies')
ITENS_MENU_TV = ('Início', 'Filmes', 'Séries', 'Animes', 'Buscar', 'Ajustes')
# Biblioteca da TV (25/11, Filmes/Séries/Animes pelo trilho): pílulas que só ela tem. Sem esta regra, as pílulas de
# biblioteca ("Filmes", "Séries") faziam a tela passar por Início e o voltar_ao_inicio não dava BACK.
TERMOS_BIBLIOTECA_TV = {'título a–z', 'adicionados recentemente', 'lançamento', 'nota', 'não vistos',
                        'todos os gêneros'}
TERMOS_VAZIO = (
    'nenhum item', 'sem conteúdo', 'sem conteudo', 'vazio', 'nada aqui',
    'nenhum conteúdo', 'nenhum conteudo', 'adicione filmes', 'adicione séries',
    'adicione series', 'no items', 'no content', 'empty'
)


def abrir_app_tv(registrar=None):
    """Abre o aplicativo Heisuca na TV com múltiplos mecanismos resilientes."""
    rec = registrar or (lambda msg: None)
    rec('Iniciando app Heisuca via am start direto na MainActivity...')
    adb('shell', 'am', 'force-stop', APP_ID)
    time.sleep(1)
    adb('shell', 'am', 'start', '-n', f'{APP_ID}/app.heisuca.MainActivity')
    time.sleep(3)
    atividades = texto('shell', 'dumpsys', 'activity', 'activities')
    if not app_em_primeiro_plano(atividades, APP_ID):
        rec('Tentando iniciar via alias Leanback (.IconeIsis)...')
        adb('shell', 'am', 'start', '-a', 'android.intent.action.MAIN',
            '-c', 'android.intent.category.LEANBACK_LAUNCHER', '-n', f'{APP_ID}/.IconeIsis')
        time.sleep(3)
    atividades = texto('shell', 'dumpsys', 'activity', 'activities')
    if not app_em_primeiro_plano(atividades, APP_ID):
        rec('Tentando iniciar via monkey...')
        abrir_app()
        time.sleep(3)


def reconhecer_tela_tv(nos):
    """Identifica se a tela atual de TV é 'inicio', 'login', 'busca', 'biblioteca' ou None."""
    if not nos:
        return None
    rotulos = {r.strip().lower() for n in nos for r in (n.get('text'), n.get('desc'), n.get('hint')) if r}
    tem_editores = any(n.get('cls', '').endswith('EditText') for n in nos)

    # 1. Login: campos de texto (EditText) presentes na tela ou termos inequívocos de login na TV
    tem_termos_login = (
        bool(rotulos & TERMOS_LOGIN) or
        any(any(tl in r for tl in TERMOS_LOGIN) for r in rotulos) or
        bool({'servidor', 'usuário'} <= rotulos) or bool({'servidor', 'usuario'} <= rotulos) or
        bool({'server', 'username'} <= rotulos)
    )
    if tem_editores or tem_termos_login:
        return 'login'

    # 1b. Busca: o campo com a dica de busca está na tela
    if any(r.startswith(t) for r in rotulos for t in TERMOS_BUSCA_TV):
        return 'busca'

    # 1c. Biblioteca da TV (Filmes, Séries, Animes)
    if rotulos & TERMOS_BIBLIOTECA_TV:
        return 'biblioteca'

    # 2. Início do modelo A: destaque com [Assistir] + [Detalhes] ou faixa "Em alta no Brasil"
    if any(t in r for r in rotulos for t in TERMOS_INICIO_MODELO_A):
        return 'inicio'
    if 'detalhes' in rotulos and any(e_play_do_destaque(r) for r in rotulos):
        return 'inicio'

    # 3. Início no trilho antigo: menu lateral com destinos ou termo de início
    tem_inicio = bool(rotulos & TERMOS_INICIO)
    tem_destinos = bool(rotulos & DESTINOS_NAV_TV)
    if tem_inicio and tem_destinos:
        return 'inicio'
    if len(rotulos & (TERMOS_INICIO | DESTINOS_NAV_TV)) >= 2:
        return 'inicio'
    if tem_inicio and len(nos) > 3:
        return 'inicio'
    if tem_destinos and len(nos) >= 2:
        return 'inicio'

    return None


def avaliar_retorno_da_busca(nos):
    """Achado quando o BACK não leva da Busca ao Início (campo de texto na tela conta como preso).

    Antes de 30/10 a bancada só conferia a saúde e dava verde com o app preso na Busca: o OK
    seguinte reabria o teclado e o passo das Configurações falhava sem apontar a causa.
    """
    if reconhecer_tela_tv(nos) != 'inicio':
        return {
            'gravidade': VERMELHO,
            'codigo': 'busca-presa',
            'detalhe': 'BACK na Busca não voltou ao Início',
        }
    return None


def voltar_ao_inicio(max_backs=4, espera=2.0):
    """Um BACK por vez até reconhecer o Início; nunca dá BACK no Início (fecha o app).

    O 1º BACK pode só fechar o teclado da Busca (o campo pede o teclado de novo) ou o painel
    de áudio/legenda do player (30/10). Devolve (nós da última leitura, BACKs dados)."""
    nos = dump_tv()
    backs = 0
    while backs < max_backs and reconhecer_tela_tv(nos) != 'inicio':
        if reconhecer_tela_tv(nos) is None:
            # Tela não reconhecida pode ser leitura no meio da transição: reler antes do BACK, que no
            # Início fecha o app (Google TV, 31/10: o 3º BACK da Busca caiu no Início e foi ao launcher).
            time.sleep(espera)
            nos = dump_tv()
            if reconhecer_tela_tv(nos) == 'inicio':
                break
        back(espera=espera)
        backs += 1
        nos = dump_tv()
    return nos, backs


def menu_tv_aberto(nos):
    """O menu da TV está na tela: o cartão antigo (Trocar perfil e os destinos) ou o trilho (25/11), em que Trocar
    perfil e Ajustes ficam abaixo da dobra e só os destinos aparecem de cara."""
    rotulos = {r.strip().lower() for n in nos for r in (n.get('text'), n.get('desc')) if r}
    cartao = any('trocar perfil' in r for r in rotulos) and 'ajustes' in rotulos and 'buscar' in rotulos
    trilho = {'início', 'buscar'} <= rotulos and bool(rotulos & {'filmes', 'séries', 'animes'})
    return cartao or trilho


def achado_menu_preso(nos, destino):
    """Depois do OK no item, o menu tem de fechar. Menu ainda aberto = o D-Pad não anda entre os itens (defeito do app:
    na TV, sem D-Pad no menu não há como chegar a Buscar nem a Ajustes)."""
    if not menu_tv_aberto(nos):
        return None
    return {
        'gravidade': VERMELHO,
        'codigo': 'menu-preso',
        'detalhe': f'{destino}: o menu do avatar ficou aberto depois do OK; o D-Pad não anda entre os itens',
    }


def tocar_avatar_tv():
    """Plano B: toca no centro do avatar anunciado pelo app, em pixels do próprio dump."""
    for no in dump_tv():
        if not any(str(no.get(campo) or '').strip().lower().startswith('abrir o menu')
                   for campo in ('text', 'desc')):
            continue
        bounds = no.get('bounds')
        if not bounds or len(bounds) != 4:
            continue
        x1, y1, x2, y2 = bounds
        if x1 < 0 or y1 < 0 or x2 <= x1 or y2 <= y1:
            continue
        adb('shell', 'input', 'tap', str((x1 + x2) // 2), str((y1 + y2) // 2))
        break
    else:
        raise RuntimeError('Avatar "Abrir o menu" não encontrado com bounds válidos; nenhum toque foi enviado.')
    time.sleep(1.5)


def pagina_sobre_tv(nos):
    """Exige marcas da página; o rótulo Sobre dentro dos Ajustes não basta."""
    textos = ' '.join(str(n.get(campo) or '').lower() for n in nos for campo in ('text', 'desc'))
    return 'nada entre você e o filme.' in textos and 'dicas do heisuca' in textos


def abrir_sobre_tv(max_passos=24):
    """Procura o foco de Sobre por D-Pad, independentemente das opções anteriores.
    Os Ajustes da TV são uma coluna só: aqui só se desce. Esquerda e direita trocam o valor da linha com foco."""
    anterior = None
    for passo in range(max_passos + 1):
        foco = inspecionar_foco(dump_tv())
        # A linha é lida como "título, valor, dica"; versões antigas separavam por quebra de linha.
        rotulo = re.split(r'[\n,]', foco.get('texto') or '')
        if foco['visivel'] and rotulo[0].strip().lower() == 'sobre':
            dpad_center(espera=2.0)
            return pagina_sobre_tv(dump_tv())
        atual = (foco.get('bounds'), rotulo[:1])
        if passo == max_passos or atual == anterior:
            break
        dpad_down(espera=0.5)
        anterior = atual
    return False


def resumo_foco_tv(nos):
    """Diagnóstico curto para o log da bancada: tela reconhecida e elemento focado."""
    foco = inspecionar_foco(nos)
    return f"tela={reconhecer_tela_tv(nos)} foco={foco['elemento']!r} {foco['bounds']}"


def abrir_destino_tv(destino, rec=None):
    """Abre um destino pelo menu do avatar só com D-Pad: sobe até o avatar, OK, desce até o item, OK.
    Devolve (abriu_por_dpad, menu_abriu). O menu abre sempre focado em Início."""
    rec = rec or (lambda msg: None)
    por_dpad = False
    rec(f'{destino}: antes dos UP: {resumo_foco_tv(dump_tv())}')
    for _ in range(6):
        dpad_up(espera=0.6)
    rec(f'{destino}: depois dos UP: {resumo_foco_tv(dump_tv())}')
    dpad_center(espera=1.5)
    nos = dump_tv()
    if menu_tv_aberto(nos):
        por_dpad = True
    else:
        rec(f'{destino}: depois do OK: {resumo_foco_tv(nos)}')
        rec(f'{destino}: menu do avatar não abriu por D-Pad; tentando pelo toque no avatar')
        tocar_avatar_tv()
        if not menu_tv_aberto(dump_tv()):
            return False, False
    # Trilho (25/11): além dos destinos há Modo infantil, Retrospectiva e Trocar perfil antes de Ajustes, e a lista
    # muda com a conta. Desce até o item com foco ter o rótulo do destino, em vez de contar teclas.
    for _ in range(14):
        if (inspecionar_foco(dump_tv()).get('texto') or '').strip().lower() == destino.lower():
            break
        dpad_down(espera=0.5)
    else:
        rec(f'{destino}: o foco não chegou ao item no menu; {resumo_foco_tv(dump_tv())}')
    dpad_center(espera=2.5)
    return por_dpad, True


# O botão da lista, entre tocar e Detalhes (Jellyfin: favorito; Plex: minha lista).
ROTULOS_DA_LISTA_TV = {'favoritar', 'favorito', 'minha lista', 'na minha lista'}


def e_play_do_destaque(rotulo):
    """True no botão de tocar do destaque: "Assistir", "▶  Assistir" ou "Continuar" (obra já começada).

    Compara o rótulo inteiro: "Continuar assistindo" é o título da fileira, não o botão."""
    return re.sub(r'[^a-zà-ú ]', '', rotulo.lower()).strip() in {'assistir', 'continuar'}


def verificar_inicio_vazio(nos):
    """Detecta se a tela de Início na TV está vazia (sem linhas de conteúdo fora do trilho lateral).

    Modelo A: o destaque com [Assistir] + [Detalhes] já é conteúdo do servidor, e a fileira Continuar
    assistindo sem itens ("Nenhum item em andamento") é estado normal de conta nova, não Início vazio."""
    rotulos = [(n.get('text') or n.get('desc') or '').strip().lower() for n in nos]
    if 'detalhes' in rotulos and any(e_play_do_destaque(r) for r in rotulos):
        return False
    conteudo = [
        n for n in nos
        if n.get('centro') and n['centro'][0] >= 200
        and not is_tela_inteira(n.get('bounds'))
        and 'em andamento' not in (n.get('text') or n.get('desc') or '').lower()
    ]
    for n in conteudo:
        txt = (n.get('text') or n.get('desc') or '').lower()
        if any(termo in txt for termo in TERMOS_VAZIO):
            return True
    itens_validos = [
        n for n in conteudo
        if (n.get('text') or n.get('desc')) or n.get('clickable') or n.get('focusable')
    ]
    return len(itens_validos) < 2


def focar_destaque_tv(alvo, registrar=None):
    """Leva o foco ao botão `alvo` ('assistir' ou 'detalhes') do destaque do Início modelo A.

    O destaque tem três botões: tocar ("Assistir" ou "Continuar"), a lista e Detalhes. Sobe até achar um deles e
    anda para o lado do alvo; devolve True se o foco terminou nele. Evita o percurso às cegas por contagem de
    teclas, que dependia de onde o foco estava."""
    rec = registrar or (lambda msg, nos=None: None)
    para_a_direita = alvo == 'detalhes'
    for _ in range(8):
        texto = (inspecionar_foco(dump_tv()).get('texto') or '').strip().lower()
        no_play, nos_detalhes = e_play_do_destaque(texto), texto == 'detalhes'
        if (nos_detalhes if para_a_direita else no_play):
            return True
        if no_play or nos_detalhes or texto in ROTULOS_DA_LISTA_TV:
            dpad_right() if para_a_direita else dpad_left()
        else:
            dpad_up()
    rec(f'foco não chegou ao botão {alvo} do destaque')
    return False


def campo_abaixo_do_rotulo_tv(nos, rotulo):
    """Localiza campo abaixo do rótulo na TV com fallback para FocusableTextField (android.view.View)."""
    campo = campo_abaixo_do_rotulo(nos, rotulo)
    if campo is not None:
        return campo
    alvo = rotulo.strip().lower()
    rotulos = [n for n in nos if n.get('centro') and not n.get('cls', '').endswith('EditText')
               and any(r.strip().lower() == alvo for r in (n.get('text'), n.get('desc'), n.get('hint')) if r)]
    candidatos = [n for n in nos if n.get('centro') and (n.get('clickable') or n.get('focused') or n.get('enabled'))
                  and not any(r.strip().lower() == alvo for r in (n.get('text'), n.get('desc'), n.get('hint')) if r)]
    melhor = None
    for r in rotulos:
        base = r['bounds'][3]
        abaixo = [c for c in candidatos if c['bounds'][1] >= base - 8
                  and c['bounds'][0] < r['bounds'][2] + 400 and c['bounds'][2] > r['bounds'][0]]
        if abaixo:
            c = min(abaixo, key=lambda n: n['bounds'][1])
            if melhor is None or c['bounds'][1] < melhor['bounds'][1]:
                melhor = c
    return melhor


def campos_login_tv(nos):
    """Servidor, usuário, senha e botão na TV, compatível com FocusableTextField."""
    achados = {
        'servidor': campo_abaixo_do_rotulo_tv(nos, 'SERVIDOR'),
        'usuario': campo_abaixo_do_rotulo_tv(nos, 'USUÁRIO'),
        'senha': campo_abaixo_do_rotulo_tv(nos, 'SENHA'),
    }
    achados['botao'] = achar_texto(nos, 'Iniciar sessão', 'iniciar sessao', 'sign in', 'login', exato=False)
    return achados


def tamanho_do_campo_tv(nos, rotulo):
    """Quantidade de caracteres no campo sob o rótulo com fallback para campos_login_tv."""
    campo = campo_abaixo_do_rotulo_tv(nos, rotulo)
    if campo is None:
        chave = {'SERVIDOR': 'servidor', 'USUÁRIO': 'usuario', 'SENHA': 'senha'}.get(rotulo)
        campo = campos_login_tv(nos).get(chave) if chave else None
    if campo is None:
        return None
    texto = campo.get('text') or campo.get('desc') or ''
    dicas = {'https://seuservidor.com', 'https://seu.servidor.com', 'nome de usuário', 'nome de usuario', '••••••••'}
    if texto.strip().lower() in dicas:
        return 0
    return len(texto)


MAPA_TECLAS_VIRTUAL_TV = {
    '1': (0, 1), '2': (0, 2), '3': (0, 3), '4': (0, 4), '5': (0, 5),
    '6': (0, 6), '7': (0, 7), '8': (0, 8), '9': (0, 9), '0': (0, 10),
    'q': (1, 1), 'w': (1, 2), 'e': (1, 3), 'r': (1, 4), 't': (1, 5),
    'y': (1, 6), 'u': (1, 7), 'i': (1, 8), 'o': (1, 9), 'p': (1, 10),
    'a': (2, 1), 's': (2, 2), 'd': (2, 3), 'f': (2, 4), 'g': (2, 5),
    'h': (2, 6), 'j': (2, 7), 'k': (2, 8), 'l': (2, 9), "'": (2, 10),
    'z': (3, 2), 'x': (3, 3), 'c': (3, 4), 'v': (3, 5), 'b': (3, 6),
    'n': (3, 7), 'm': (3, 8), '.': (3, 9), '-': (3, 10),
    ' ': (4, 1), '@': (4, 2), '#': (4, 3), '_': (4, 4), '/': (4, 5),
    ':': (4, 6), '=': (4, 7), '&': (4, 8),
}


def teclado_virtual_tv_aberto(nos):
    """Detecta se o overlay do teclado virtual da TV está na tela."""
    if not nos:
        return False
    rotulos = {r.strip().lower() for n in nos for r in (n.get('text'), n.get('desc'), n.get('hint')) if r}
    return bool({'space', 'del'} <= rotulos or 'shift' in rotulos)


def digitar_dpad_tv_virtual_keyboard(valor):
    """Navega pelas teclas do teclado virtual do Flutter usando D-pad (K3, K4a)."""
    curr_r, curr_c = 0, 1
    for char in valor.lower():
        if char not in MAPA_TECLAS_VIRTUAL_TV:
            continue
        dest_r, dest_c = MAPA_TECLAS_VIRTUAL_TV[char]
        dr = dest_r - curr_r
        dc = dest_c - curr_c
        if dr > 0:
            for _ in range(dr):
                dpad_down(0.1)
        elif dr < 0:
            for _ in range(-dr):
                dpad_up(0.1)
        if dc > 0:
            for _ in range(dc):
                dpad_right(0.1)
        elif dc < 0:
            for _ in range(-dc):
                dpad_left(0.1)
        curr_r, curr_c = dest_r, dest_c
        dpad_center(0.1)
    # K4a: Fecha o overlay do teclado virtual via BACK (que no overlay só faz pop, sem keyevent 66)
    back(0.5)
    return True


def preencher_campo_tv(rotulo, valor, registrar=None):
    """Preenche campo no login da TV via teclado do app (overlay virtual ou tecla física/D-pad)."""
    rec = registrar or (lambda msg, nos=None: None)
    for tentativa in (1, 2):
        fechar_teclado()
        time.sleep(0.5)
        nos_atual = dump_tv()

        # K4b: Antes de cada passo (início de cada tentativa), se reconhecer_tela_tv não for mais 'login',
        # pare de mandar teclas. Se a tela for 'inicio', o login deu certo.
        tela = reconhecer_tela_tv(nos_atual)
        if tela in ('inicio', 'inicio-vazio'):
            rec(f'{rotulo}: tela é {tela!r} no início da tentativa {tentativa}', nos_atual)
            return True
        if tela is not None and tela != 'login':
            rec(f'{rotulo}: tela não é mais login ({tela!r}) no início da tentativa {tentativa}', nos_atual)
            return False

        if not valor:
            tam_atual = tamanho_do_campo_tv(nos_atual, rotulo)
            if tam_atual == 0 or tam_atual is None:
                rec(f'{rotulo}: campo já está vazio sem abrir teclado (tentativa {tentativa})', nos_atual)
                return True

        campo = campo_abaixo_do_rotulo_tv(nos_atual, rotulo)
        if campo is None:
            chave = {'SERVIDOR': 'servidor', 'USUÁRIO': 'usuario', 'SENHA': 'senha'}.get(rotulo)
            campo = campos_login_tv(nos_atual).get(chave) if chave else None
        if campo is None:
            rec(f'campo {rotulo} não achado', nos_atual)
            return False
        tocar(campo)
        time.sleep(0.5)
        # K3: Com foco no campo, aperte DPAD_CENTER para abrir o overlay do teclado do app
        dpad_center(0.8)
        time.sleep(0.5)

        if not valor:
            # Campo sem valor que precisou ser aberto para limpar (tam_atual > 0)
            apagar_campo()
            # K4a: Fecha o overlay via BACK (sem keyevent 66)
            back(0.5)
            fechar_teclado()
            time.sleep(0.5)
            nos = dump_tv()
            rec(f'após {rotulo} limpo (tentativa {tentativa})', nos)
            if reconhecer_tela_tv(nos) in ('inicio', 'inicio-vazio'):
                return True
            return True

        apagar_campo()
        # K3: Se o overlay aceitar tecla física (adb shell input text), usa isso
        digitar(valor)
        time.sleep(1.0)
        # K4a: Sem keyevent 66 aqui. Verifica se a tela mudou após digitar.
        nos_digitado = dump_tv()
        tela_digitado = reconhecer_tela_tv(nos_digitado)
        if tela_digitado in ('inicio', 'inicio-vazio'):
            rec(f'{rotulo}: tela mudou para inicio após digitar', nos_digitado)
            return True
        if tela_digitado is not None and tela_digitado != 'login':
            rec(f'{rotulo}: tela mudou para {tela_digitado!r} após digitar', nos_digitado)
            return False

        # K4a: Se o overlay ainda estiver aberto, fecha com BACK para inspecionar o campo fechado
        if teclado_virtual_tv_aberto(nos_digitado):
            back(0.5)
            nos_digitado = dump_tv()

        tam_digitado = tamanho_do_campo_tv(nos_digitado, rotulo)
        if tam_digitado == len(valor):
            fechar_teclado()
            time.sleep(0.5)
            rec(f'após {rotulo} via tecla física (tentativa {tentativa})', nos_digitado)
            return True

        # K4b: Antes do caminho D-pad, se reconhecer_tela_tv não for mais 'login',
        # pare de mandar teclas. Se a tela for 'inicio', o login deu certo.
        tela_pos = reconhecer_tela_tv(nos_digitado)
        if tela_pos in ('inicio', 'inicio-vazio'):
            rec(f'{rotulo}: tela mudou para inicio antes do caminho D-pad', nos_digitado)
            return True
        if tela_pos is not None and tela_pos != 'login':
            rec(f'{rotulo}: tela mudou para {tela_pos!r} antes do caminho D-pad', nos_digitado)
            return False

        campo_novo = campo_abaixo_do_rotulo_tv(nos_digitado, rotulo)
        if campo_novo is None:
            chave = {'SERVIDOR': 'servidor', 'USUÁRIO': 'usuario', 'SENHA': 'senha'}.get(rotulo)
            campo_novo = campos_login_tv(nos_digitado).get(chave) if chave else None
        if campo_novo is None:
            rec(f'{rotulo}: campo não mais visível antes do caminho D-pad', nos_digitado)
            return False
        campo = campo_novo

        if rotulo == 'SENHA':
            # O teclado da tela só digita minúsculas e alguns sinais: a senha sairia errada e o servidor bloqueia a
            # conta depois de alguns erros. Tenta de novo pela tecla física e, se não der, o login não é enviado.
            rec(f'{rotulo}: tecla física não preencheu (tentativa {tentativa})', nos_digitado)
            continue

        # K3: Se não aceitar tecla física, navega pelas teclas com D-pad
        rec(f'{rotulo}: tecla física não preencheu (tam={tam_digitado}), navegando com D-pad...', nos_digitado)
        tocar(campo)
        time.sleep(0.5)
        dpad_center(0.8)
        time.sleep(0.5)
        apagar_campo()
        if digitar_dpad_tv_virtual_keyboard(valor):
            time.sleep(0.5)
            # K4a: O overlay já foi fechado pelo back() no fim de digitar_dpad_tv_virtual_keyboard.
            # Confira pelo tamanho_do_campo_tv com o overlay JÁ FECHADO.
            nos_dpad = dump_tv()
            tela_dpad = reconhecer_tela_tv(nos_dpad)
            if tela_dpad in ('inicio', 'inicio-vazio'):
                rec(f'{rotulo}: tela mudou para inicio após D-pad virtual', nos_dpad)
                return True
            if tela_dpad is not None and tela_dpad != 'login':
                rec(f'{rotulo}: tela mudou para {tela_dpad!r} após D-pad virtual', nos_dpad)
                return False

            tam_dpad = tamanho_do_campo_tv(nos_dpad, rotulo)
            if tam_dpad == len(valor):
                fechar_teclado()
                time.sleep(0.5)
                rec(f'após {rotulo} via D-pad virtual (tentativa {tentativa})', nos_dpad)
                return True

        fechar_teclado()
        time.sleep(0.5)
        nos = dump_tv()
        tela_fim = reconhecer_tela_tv(nos)
        if tela_fim in ('inicio', 'inicio-vazio'):
            rec(f'{rotulo}: tela mudou para inicio no fim da tentativa {tentativa}', nos)
            return True
        if tela_fim is not None and tela_fim != 'login':
            rec(f'{rotulo}: tela mudou para {tela_fim!r} no fim da tentativa {tentativa}', nos)
            return False

        rec(f'após {rotulo} (tentativa {tentativa})', nos)
        tam = tamanho_do_campo_tv(nos, rotulo)
        if tam == len(valor):
            return True
        rec(f'tentativa {tentativa} de {rotulo} falhou (tamanho={tam})', nos)
    return False


def senha_esta_vazia_tv(nos):
    """Confere se o campo SENHA está vazio (sem caracteres digitados)."""
    try:
        tam = tamanho_do_campo_tv(nos, 'SENHA')
        if tam is not None and tam > 0:
            return False
    except Exception:
        pass
    for n in nos:
        txt = (n.get('text') or n.get('desc') or '').strip()
        if txt and txt != '••••••••' and all(c in ('*', '•') for c in txt):
            return False
    return True


def bolinhas_da_senha_tv(nos):
    """Quantos caracteres a senha tem na tela, ou None se não dá para saber (sem bolinhas, ou só a dica do campo)."""
    textos = [(n.get('text') or n.get('desc') or '').strip() for n in nos]
    contagens = {len(t) for t in textos if t and t != '••••••••' and set(t) <= {'•', '*'}}
    return contagens.pop() if len(contagens) == 1 else None


def limpar_overlay_teclado_tv(registrar=None):
    """Aciona a tecla Limpar no overlay do teclado virtual da TV (K5b)."""
    rec = registrar or (lambda msg: None)
    nos = dump_tv()
    btn = achar_texto(nos, 'limpar', 'clear', exato=False)
    if btn:
        rec('Tecla Limpar encontrada no dump; acionando...')
        tocar(btn)
        time.sleep(0.3)
        dpad_center(0.3)
        return
    rec('Navegando via D-pad até a tecla Limpar (linha 4, col 9)...')
    for _ in range(4):
        dpad_down(0.1)
    for _ in range(8):
        dpad_right(0.1)
    dpad_center(0.3)
    time.sleep(0.3)


def acionar_concluir_teclado_virtual(registrar=None):
    """Aciona a tecla Concluir (✓) no teclado virtual do app ou envia ENTER físico com overlay aberto (K5a)."""
    rec = registrar or (lambda msg: None)
    nos = dump_tv()
    btn = achar_texto(nos, 'concluir', 'done', 'ok', exato=False)
    if btn:
        rec('Tecla Concluir encontrada no dump; acionando...')
        tocar(btn)
        time.sleep(0.3)
        dpad_center(0.5)
        return

    rec('Enviando login via tecla Concluir / ENTER físico com overlay do teclado aberto...')
    # K5a: Manda ENTER físico com o overlay aberto (chama onSubmitted -> _signInDirect)
    adb('shell', 'input', 'keyevent', '66')
    time.sleep(0.5)

    # Se ainda estiver aberto, navega D-pad até a tecla Concluir (linha 4, col 11)
    nos_pos = dump_tv()
    if teclado_virtual_tv_aberto(nos_pos):
        rec('Overlay ainda aberto após keyevent 66; navegando D-pad até Concluir (✓)...')
        for _ in range(4):
            dpad_down(0.1)
        for _ in range(10):
            dpad_right(0.1)
        dpad_center(0.5)


def fazer_login_tv(base, conta=CONTA, senha='', registrar=None):
    """Realiza autenticação completa na TV com fechamento de teclado e espera pelo menu lateral."""
    rec = registrar or (lambda msg: None)
    for tentativa in range(1, 26):
        nos = dump_tv()
        tela = reconhecer_tela_tv(nos)
        if tela in ('inicio', 'inicio-vazio'):
            rec(f'Tentativa {tentativa}: App já estava autenticado na tela Início')
            return True
        if tela == 'login':
            rec(f'Tentativa {tentativa}: Tela de login detectada')
            break
        rec(f'Aguardando tela de login ou início (tentativa {tentativa}/25, nós={len(nos)})...')
        time.sleep(2)
    else:
        rec('Tela de login ou início não apareceu após abertura')
        return False

    rec('Preenchendo campos de login...')
    # Sem senha, o campo SENHA nem é tocado aqui (K5a/K5b abaixo).
    for rotulo, val in [('SERVIDOR', base), ('USUÁRIO', conta)] + ([('SENHA', senha)] if senha else []):
        nos = dump_tv()
        tela = reconhecer_tela_tv(nos)
        if tela in ('inicio', 'inicio-vazio'):
            rec(f'Login bem-sucedido: tela Início detectada antes de preencher {rotulo}')
            return True
        if tela != 'login':
            rec(f'Tela não é mais login ({tela!r}) antes de preencher {rotulo}')
            return False
        if not preencher_campo_tv(rotulo, val, registrar=lambda step, n=None: rec(f'login: {step}')):
            nos = dump_tv()
            if reconhecer_tela_tv(nos) in ('inicio', 'inicio-vazio'):
                rec(f'Login bem-sucedido: tela Início detectada após {rotulo}')
                return True
            return False

    nos = dump_tv()
    tela = reconhecer_tela_tv(nos)
    if tela in ('inicio', 'inicio-vazio'):
        rec('Login bem-sucedido: tela Início detectada após preencher usuário')
        return True
    if tela != 'login':
        rec(f'Tela não é mais login ({tela!r}) após preencher usuário')
        return False

    # K5a: Envia o login pelo caminho que o app garante: com o foco na SENHA,
    # abre o overlay e acione a tecla Concluir (✓) ou manda ENTER físico com o overlay aberto.
    rec('Preparando campo SENHA para envio do login...')
    campo_senha = campo_abaixo_do_rotulo_tv(nos, 'SENHA')
    if campo_senha is None:
        chave = {'SERVIDOR': 'servidor', 'USUÁRIO': 'usuario', 'SENHA': 'senha'}.get('SENHA')
        campo_senha = campos_login_tv(nos).get(chave)

    # Abre o overlay do teclado virtual no campo SENHA se ainda não estiver aberto
    if not teclado_virtual_tv_aberto(nos):
        if campo_senha:
            tocar(campo_senha)
            time.sleep(0.5)
        else:
            dpad_down(0.5)
            time.sleep(0.3)
        nos = dump_tv()
        # O toque já abre o teclado, com o foco na tecla "1": o centro do controle aqui digitaria um "1" na senha.
        if not teclado_virtual_tv_aberto(nos):
            dpad_center(0.8)
            time.sleep(0.5)
            nos = dump_tv()

    # Senha com tamanho errado, ou que não dá para contar, nunca é enviada: cada erro conta para o bloqueio da conta
    # no servidor. O teclado da tela mostra um "*" por caractere; a leitura às vezes falha, por isso repete.
    if senha:
        for _ in range(4):
            tamanho = bolinhas_da_senha_tv(nos)
            if tamanho is not None:
                break
            time.sleep(1)
            nos = dump_tv()
        if tamanho != len(senha):
            motivo = 'não dá para contar na tela' if tamanho is None else 'tem tamanho diferente da senha pedida'
            rec(f'Falha no login: a SENHA {motivo}; login não enviado')
            return False

    # K5b: Conta sem senha: antes de enviar, confira que a SENHA está vazia. Se tiver caractere, apague pelo próprio overlay (Limpar).
    if not senha and not senha_esta_vazia_tv(nos):
        rec('SENHA contém caractere; acionando Limpar no overlay do teclado...')
        limpar_overlay_teclado_tv(registrar=rec)
        time.sleep(0.5)
        nos = dump_tv()

    # K5a: Aciona Concluir (✓) ou ENTER físico com o overlay aberto (NÃO navega até o botão nem usa dpad_center nele)
    rec('Enviando login via teclado virtual da TV (Concluir / ENTER físico)...')
    acionar_concluir_teclado_virtual(registrar=rec)

    rec('Aguardando transição para tela Início da TV...')
    for tentativa in range(1, 20):
        time.sleep(1.5)
        nos = dump_tv()
        tela = reconhecer_tela_tv(nos)
        if tela in ('inicio', 'inicio-vazio'):
            rec(f'Login bem-sucedido: tela Início detectada após {tentativa * 1.5:.1f}s')
            return True

        # K5c: Se o dump mostrar o overlay do teclado, saia na hora com motivo claro
        if teclado_virtual_tv_aberto(nos):
            rec('Falha no login: overlay do teclado virtual permaneceu aberto após envio')
            return False

        # Se houver mensagem de erro visível na tela de login
        erro = achar_texto(nos, 'não foi possível conectar', 'incorretos', 'verifique o endereço', exato=False)
        if erro:
            texto_erro = erro.get('text') or erro.get('desc') or 'erro de autenticação'
            rec(f'Falha no login: mensagem de erro detectada na tela: {texto_erro!r}')
            return False

        # K5c: Se o dump ainda mostrar a tela login sem carregamento ativo após envio, saia na hora
        carregando = achar_texto(nos, 'Iniciando sessão...', 'Iniciando sessao...', exato=False)
        if tela == 'login' and not carregando and tentativa >= 2:
            rec('Falha no login: permaneceu na tela de login sem carregamento ativo após envio')
            return False

        rec(f'Aguardando Início após login ({tentativa}/20, tela={tela}, nós={len(nos)})...')
    rec('Tempo limite aguardando transição para tela Início')
    return False


def percorrer_tv(base, perfil='googletv-36', out_dir=None, registrar=None, conta=CONTA, senha='', aparelho=None):
    """Executa o roteiro completo de TV navegando somente via controle remoto.

    [aparelho]: nome único deste emulador, para o fim do job encerrar no servidor só o login dele (sessoes.py).
    """
    rec = registrar or (lambda msg: print(f'[TV-0] {msg}', flush=True))
    out = Path(out_dir or (DEFAULT_OUT / perfil))
    out.mkdir(parents=True, exist_ok=True)

    telas = []
    achados_globais = []

    rec(f'Iniciando bancada TV no perfil {perfil}...')

    # 0. Verifica leanback feature
    if not checar_leanback():
        rec('Falha: o dispositivo não possui o recurso android.software.leanback!')
        achados_globais.append({
            'gravidade': VERMELHO,
            'codigo': 'sem-leanback',
            'detalhe': f'Perfil {perfil} não possui a feature android.software.leanback (pm has-feature retornou falso)'
        })
        salvar_logcat(out / 'logcat-tv.log', base)
        return {
            'perfil': perfil,
            'estado': VERMELHO,
            'motivo': 'Dispositivo/emulador não possui android.software.leanback',
            'telas': [],
            'achados': achados_globais,
        }

    # 1. Instala APK se disponível
    apk_alvo = achar_apk()
    if apk_alvo:
        rec(f'Instalando APK {apk_alvo}...')
        res = adb('install', '-r', '-g', str(apk_alvo), capture_errors=True)
        if res.returncode != 0 or b'Failure' in (res.stdout or b''):
            out_err = res.stdout.decode('utf-8', 'replace').strip() if res.stdout else 'código de retorno diferente de zero'
            rec(f'Falha na instalação do APK: {out_err}')
            salvar_logcat(out / 'logcat-tv.log', base)
            achados_globais.append({
                'gravidade': VERMELHO,
                'codigo': 'falha-instalacao-apk',
                'detalhe': f'Falha ao instalar APK ({out_err})'
            })
            return {
                'perfil': perfil,
                'estado': VERMELHO,
                'motivo': f'Falha na instalação do APK: {out_err}',
                'telas': [],
                'achados': achados_globais,
            }
    else:
        rec('APK não encontrado nos caminhos padrão; assumindo que já está instalado.')

    # 2. Abre o app
    if aparelho:
        # O app manda este nome ao servidor (MainActivity.getDeviceName).
        adb('shell', f"settings put global device_name '{aparelho}'")
        sessoes.anotar(aparelho)
    abrir_app_tv(registrar=rec)
    time.sleep(3)

    # 3. Login pela interface com a conta da bancada
    rec('Autenticando via tela com a conta de teste...')
    sucesso_login = fazer_login_tv(base, conta=conta, senha=senha, registrar=rec)
    if not sucesso_login:
        # Sem foto: a tela de login mostra o servidor e a conta, e o artefato é público.
        nos = dump_tv()
        teclado = 'aberto' if teclado_virtual_tv_aberto(nos) else 'fechado'
        salvar_logcat(out / 'logcat-tv.log', base)
        achados_globais.append({
            'gravidade': VERMELHO,
            'codigo': 'falha-login',
            'detalhe': ('Não conseguiu completar login pela interface na TV '
                        f'(tela: {reconhecer_tela_tv(nos)!r}, teclado {teclado})')
        })
        return {
            'perfil': perfil,
            'estado': VERMELHO,
            'motivo': 'Falha no login pela interface na TV',
            'telas': telas,
            'achados': achados_globais,
        }

    if aparelho:
        sessoes.anotar_login(base, aparelho)
    rec('Login concluído com sucesso. Iniciando navegação exclusivamente por D-pad...')
    time.sleep(3)

    # ==========================================
    # TELA 1: Início (linhas)
    # ==========================================
    rec('1. Início (linhas)')
    nos = dump_tv()
    erro = checar_saude(nos, 'Início')
    achados_inicio = [erro] if erro else []

    cap_inicio = out / '01_inicio.png'
    raw_inicio = capturar_png(cap_inicio)

    vazio = verificar_inicio_vazio(nos)
    if vazio:
        achados_inicio.append({
            'gravidade': VERMELHO,
            'codigo': 'inicio-vazio',
            'detalhe': 'Início sem linhas de conteúdo (Início vazio)'
        })

    foco_inicio = inspecionar_foco(nos)
    if not foco_inicio['visivel']:
        # Tenta acordar foco com DPAD_DOWN
        dpad_down()
        raw_inicio_dpad = capturar_png(out / '01_inicio_foco.png')
        nos = dump_tv()
        foco_inicio = inspecionar_foco(nos)
        if foco_inicio['visivel']:
            foco_inicio['mudanca_visual'] = diferenca_na_regiao(raw_inicio, raw_inicio_dpad, foco_inicio['bounds'])
            if not foco_inicio['mudanca_visual']:
                achados_inicio.append({
                    'gravidade': ATENCAO,
                    'codigo': 'foco-sem-destaque',
                    'detalhe': f'Elemento focado {foco_inicio["elemento"]} não alterou a imagem na região'
                })
        else:
            achados_inicio.append({
                'gravidade': ATENCAO,
                'codigo': 'foco-invisivel',
                'detalhe': 'Nenhum elemento interno focado identificado na Início'
            })

    pequenos = verificar_texto_pequeno(nos)
    if pequenos:
        achados_inicio.append({
            'gravidade': ATENCAO,
            'codigo': 'texto-pequeno',
            'detalhe': f'{len(pequenos)} textos com altura inferior a 18px na Início'
        })

    estado_inicio = classificar_tela(achados_inicio, cap_mudou=True, elementos_presentes=not vazio)
    telas.append({
        'nome': 'inicio',
        'titulo': 'Início (linhas)',
        'estado': estado_inicio,
        'foco': foco_inicio,
        'back_retorna': True,
        'captura': '01_inicio.png',
        'achados': achados_inicio,
    })

    if vazio:
        rec('Início está vazio. Percurso não pode prosseguir para filmes/séries/player.')
        achados_globais.append({
            'gravidade': VERMELHO,
            'codigo': 'percurso-incompleto',
            'detalhe': 'Percurso interrompido pois a tela Início não carregou linhas de conteúdo'
        })
        salvar_logcat(out / 'logcat-tv.log', base)
        return {
            'perfil': perfil,
            'estado': VERMELHO,
            'motivo': 'Início vazio na conta de teste',
            'telas': telas,
            'achados': achados_globais + achados_inicio,
        }

    # ==========================================
    # TELA 2: Detalhe de filme
    # ==========================================
    rec('2. Detalhe de filme')
    # Abre o detalhe pelo botão [Detalhes] do destaque
    focar_destaque_tv('detalhes', registrar=rec)
    dpad_center(espera=3.0)

    nos = dump_tv()
    erro = checar_saude(nos, 'Detalhe de filme')
    achados_filme = [erro] if erro else []

    cap_filme = out / '02_detalhe_filme.png'
    raw_filme = capturar_png(cap_filme)
    mudou_filme = captura_mudou(raw_inicio, raw_filme)
    if not mudou_filme:
        achados_filme.append({
            'gravidade': ATENCAO,
            'codigo': 'toque-obrigatorio',
            'detalhe': 'Detalhe de filme: tela esperada não abriu com D-Pad (requer toque)'
        })

    elementos_filme = tem_rotulo(nos, {'reproduzir', 'assistir', 'trailer', 'sinopse', 'detalhes', 'informações', 'play', 'watch', 'details', 'info', 'overview'})
    if not elementos_filme and mudou_filme:
        achados_filme.append({
            'gravidade': ATENCAO,
            'codigo': 'elemento-esperado-ausente',
            'detalhe': 'Detalhe de filme: botão Reproduzir ou informações não identificados'
        })

    foco_filme = inspecionar_foco(nos)
    if not foco_filme['visivel']:
        achados_filme.append({
            'gravidade': ATENCAO,
            'codigo': 'foco-invisivel',
            'detalhe': 'Foco invisível no detalhe de filme'
        })

    pequenos = verificar_texto_pequeno(nos)
    if pequenos:
        achados_filme.append({
            'gravidade': ATENCAO,
            'codigo': 'texto-pequeno',
            'detalhe': f'{len(pequenos)} textos pequenos no detalhe de filme'
        })

    # Teste de BACK
    back(espera=2.0)
    nos_pos_back = dump_tv()
    erro_back = checar_saude(nos_pos_back, 'BACK no detalhe de filme')
    if erro_back:
        achados_filme.append(erro_back)
        back_retorna_filme = False
    else:
        back_retorna_filme = (reconhecer_tela_tv(nos_pos_back) == 'inicio')
        if not back_retorna_filme:
            achados_filme.append({
                'gravidade': ATENCAO,
                'codigo': 'toque-obrigatorio',
                'detalhe': 'BACK não retornou para Início após detalhe de filme'
            })

    telas.append({
        'nome': 'detalhe_filme',
        'titulo': 'Detalhe de filme',
        'estado': classificar_tela(achados_filme, cap_mudou=mudou_filme, elementos_presentes=elementos_filme),
        'foco': foco_filme,
        'back_retorna': back_retorna_filme,
        'captura': '02_detalhe_filme.png',
        'achados': achados_filme,
    })

    # ==========================================
    # TELA 3: Detalhe de série/temporada
    # ==========================================
    rec('3. Detalhe de série/temporada')
    # Trilho (25/11): no Início novo o OK no "Continuar assistindo" toca o episódio (como no app de Windows), então a
    # série abre pelo caminho da TV: trilho → Séries → 1º pôster (nasce com o foco) → OK.
    serie_dpad, _ = abrir_destino_tv('Séries', rec)
    time.sleep(3.0)
    rec(f'Séries: {resumo_foco_tv(dump_tv())}')
    dpad_center(espera=3.0)

    nos = dump_tv()
    erro = checar_saude(nos, 'Detalhe de série')
    achados_serie = [erro] if erro else []

    cap_serie = out / '03_detalhe_serie.png'
    raw_serie = capturar_png(cap_serie)
    mudou_serie = captura_mudou(raw_inicio, raw_serie)
    if not mudou_serie:
        achados_serie.append({
            'gravidade': ATENCAO,
            'codigo': 'toque-obrigatorio',
            'detalhe': 'Detalhe de série: tela esperada não abriu com D-Pad (requer toque)'
        })

    elementos_serie = tem_rotulo(nos, {'temporada', 'temporadas', 'episódio', 'episódios', 'série', 'reproduzir', 'season', 'seasons', 'episode', 'episodes', 'series', 'play'})
    if not elementos_serie and mudou_serie:
        achados_serie.append({
            'gravidade': ATENCAO,
            'codigo': 'elemento-esperado-ausente',
            'detalhe': 'Detalhe de série: seções de episódios ou temporadas não identificadas'
        })

    foco_serie = inspecionar_foco(nos)
    if not foco_serie['visivel']:
        achados_serie.append({
            'gravidade': ATENCAO,
            'codigo': 'foco-invisivel',
            'detalhe': 'Foco invisível no detalhe de série'
        })

    pequenos = verificar_texto_pequeno(nos)
    if pequenos:
        achados_serie.append({
            'gravidade': ATENCAO,
            'codigo': 'texto-pequeno',
            'detalhe': f'{len(pequenos)} textos pequenos no detalhe de série'
        })

    if not serie_dpad:
        achados_serie.append({
            'gravidade': ATENCAO,
            'codigo': 'menu-avatar',
            'detalhe': 'Detalhe de série: o menu não abriu por D-Pad (abriu pelo toque no avatar)'
        })

    # Teste de BACK: sai da ficha (volta à biblioteca de Séries); o Voltar seguinte leva ao Início.
    back(espera=2.0)
    nos_pos_back = dump_tv()
    erro_back = checar_saude(nos_pos_back, 'BACK no detalhe de série')
    if erro_back:
        achados_serie.append(erro_back)
        back_retorna_serie = False
    else:
        saiu_da_ficha = not tem_rotulo(nos_pos_back, {'temporada', 'episódio', 'episódios'})
        nos_inicio, _ = voltar_ao_inicio()
        back_retorna_serie = saiu_da_ficha and reconhecer_tela_tv(nos_inicio) == 'inicio'
        if not back_retorna_serie:
            achados_serie.append({
                'gravidade': ATENCAO,
                'codigo': 'toque-obrigatorio',
                'detalhe': 'BACK não saiu da ficha da série ou não chegou ao Início'
            })

    telas.append({
        'nome': 'detalhe_serie',
        'titulo': 'Detalhe de série/temporada',
        'estado': classificar_tela(achados_serie, cap_mudou=mudou_serie, elementos_presentes=elementos_serie),
        'foco': foco_serie,
        'back_retorna': back_retorna_serie,
        'captura': '03_detalhe_serie.png',
        'achados': achados_serie,
    })

    # ==========================================
    # TELA 4: Player (reproduzir, pausar, avançar 10s, áudio/legenda, sair)
    # ==========================================
    rec('4. Player')
    # Toca o destaque pelo botão [Assistir]
    focar_destaque_tv('assistir', registrar=rec)
    dpad_center(espera=6.0)

    nos = dump_tv()
    erro = checar_saude(nos, 'Player')
    achados_player = [erro] if erro else []

    cap_player = out / '05_player.png'
    raw_player = capturar_png(cap_player)
    mudou_player = captura_mudou(raw_filme, raw_player) and captura_mudou(raw_inicio, raw_player)

    if not mudou_player:
        achados_player.append({
            'gravidade': ATENCAO,
            'codigo': 'toque-obrigatorio',
            'detalhe': 'Player: vídeo não iniciou com D-Pad (requer toque)'
        })

    if raw_player and mudou_player and verificar_player_preto(raw_player):
        # Filme que abre com fade em preto (30/10, Google TV): só é defeito se continuar preto 4 s depois.
        rec('Player: captura preta, conferindo de novo em 4 s...')
        time.sleep(4.0)
        raw_player = capturar_png(cap_player) or raw_player
    if raw_player and mudou_player and verificar_player_preto(raw_player):
        achados_player.append({
            'gravidade': VERMELHO,
            'codigo': 'player-preto',
            'detalhe': 'Vídeo iniciado com tela totalmente preta'
        })

    # Pausar
    rec('Player: pausando com DPAD_CENTER...')
    dpad_center(espera=1.5)
    if not capturar_player_pausado_tv(out / '06_player_pausado.png'):
        achados_player.append({
            'gravidade': VERMELHO,
            'codigo': 'player-pausa-sem-controles',
            'detalhe': '06: não foi possível confirmar o player pausado com controles visíveis'
        })

    # Avançar 10 s
    rec('Player: avançando 10 s com DPAD_RIGHT...')
    dpad_right(espera=1.5)
    capturar_png(out / '07_player_avanco.png')

    # Abrir áudio/legenda
    rec('Player: abrindo controles de áudio/legenda...')
    if not capturar_menu_de_faixas_tv(out / '08_player_audio_legenda.png'):
        achados_player.append({
            'gravidade': VERMELHO,
            'codigo': 'player-menu-faixas-nao-abriu',
            'detalhe': '08: D-pad + OK não abriram o menu de Áudio/Legendas'
        })

    # Sair do player com BACK
    rec('Player: saindo com BACK...')
    # Se o player já fechou sozinho (ex.: servidor negou o play por limite de telas, 403), o app
    # volta ao Início e um BACK ali fecha o app (androidtv, 30/10): registra e não dá BACK.
    if reconhecer_tela_tv(dump_tv()) == 'inicio':
        achados_player.append({
            'gravidade': VERMELHO,
            'codigo': 'player-fechou-sozinho',
            'detalhe': 'Player voltou ao Início antes do BACK (play negado ou erro; ver logcat e limite de telas)'
        })
    nos_pos_player, _ = voltar_ao_inicio()
    erro_sair = checar_saude(nos_pos_player, 'Saída do player')
    if erro_sair:
        achados_player.append(erro_sair)
        back_retorna_player = False
    else:
        back_retorna_player = True

    telas.append({
        'nome': 'player',
        'titulo': 'Player',
        'estado': classificar_tela(achados_player, cap_mudou=mudou_player, elementos_presentes=mudou_player),
        'foco': inspecionar_foco(nos),
        'back_retorna': back_retorna_player,
        'captura': '05_player.png',
        'achados': achados_player,
    })

    voltar_ao_inicio()

    # ==========================================
    # TELA 5: Busca
    # ==========================================
    rec('5. Busca')
    busca_dpad, menu_ok = abrir_destino_tv('Buscar', rec)

    nos = dump_tv()
    erro = checar_saude(nos, 'Busca')
    achados_busca = [erro] if erro else []
    preso = achado_menu_preso(nos, 'Buscar')
    if preso:
        achados_busca.append(preso)
    if not busca_dpad:
        achados_busca.append({
            'gravidade': ATENCAO if menu_ok else VERMELHO,
            'codigo': 'menu-avatar',
            'detalhe': 'Busca: o menu do avatar não abriu por D-Pad' + ('' if menu_ok else ' nem por toque')
        })

    cap_busca = out / '04_busca.png'
    raw_busca = capturar_png(cap_busca)
    cobrir_conta(cap_busca, nos, conta)
    mudou_busca = captura_mudou(raw_inicio, raw_busca)
    if not mudou_busca:
        achados_busca.append({
            'gravidade': ATENCAO,
            'codigo': 'toque-obrigatorio',
            'detalhe': 'Busca: tela não abriu com D-Pad (requer toque)'
        })

    foco_busca = inspecionar_foco(nos)
    if not foco_busca['visivel']:
        achados_busca.append({
            'gravidade': ATENCAO,
            'codigo': 'foco-invisivel',
            'detalhe': 'Foco invisível na tela de Busca'
        })

    pequenos = verificar_texto_pequeno(nos)
    if pequenos:
        achados_busca.append({
            'gravidade': ATENCAO,
            'codigo': 'texto-pequeno',
            'detalhe': f'{len(pequenos)} textos pequenos na Busca'
        })

    # A Busca abre com o teclado: o 1º BACK só o fecha (Google TV, 30/10).
    nos_pos_back, _ = voltar_ao_inicio()
    erro_back = checar_saude(nos_pos_back, 'BACK na Busca') or avaliar_retorno_da_busca(nos_pos_back)
    if erro_back:
        achados_busca.append(erro_back)
        back_retorna_busca = False
    else:
        back_retorna_busca = True

    telas.append({
        'nome': 'busca',
        'titulo': 'Busca',
        'estado': classificar_tela(achados_busca, cap_mudou=mudou_busca, elementos_presentes=mudou_busca),
        'foco': foco_busca,
        'back_retorna': back_retorna_busca,
        'captura': '04_busca.png',
        'achados': achados_busca,
    })

    # ==========================================
    # TELA 6: Configurações
    # ==========================================
    rec('6. Configurações')
    voltar_ao_inicio()
    config_dpad, menu_ok = abrir_destino_tv('Ajustes', rec)

    nos = dump_tv()
    erro = checar_saude(nos, 'Configurações')
    achados_config = [erro] if erro else []
    preso = achado_menu_preso(nos, 'Ajustes')
    if preso:
        achados_config.append(preso)
    if not config_dpad:
        achados_config.append({
            'gravidade': ATENCAO if menu_ok else VERMELHO,
            'codigo': 'menu-avatar',
            'detalhe': 'Ajustes: o menu do avatar não abriu por D-Pad' + ('' if menu_ok else ' nem por toque')
        })

    cap_config = out / '09_configuracoes.png'
    raw_config = capturar_png(cap_config)
    cobrir_conta(cap_config, nos, conta)
    mudou_config = captura_mudou(raw_inicio, raw_config)
    if not mudou_config:
        achados_config.append({
            'gravidade': ATENCAO,
            'codigo': 'toque-obrigatorio',
            'detalhe': 'Configurações: tela não abriu com D-Pad (requer toque)'
        })

    foco_config = inspecionar_foco(nos)
    if not foco_config['visivel']:
        achados_config.append({
            'gravidade': ATENCAO,
            'codigo': 'foco-invisivel',
            'detalhe': 'Foco invisível em Configurações'
        })

    pequenos = verificar_texto_pequeno(nos)
    if pequenos:
        achados_config.append({
            'gravidade': ATENCAO,
            'codigo': 'texto-pequeno',
            'detalhe': f'{len(pequenos)} textos pequenos em Configurações'
        })

    telas.append({
        'nome': 'configuracoes',
        'titulo': 'Configurações',
        'estado': classificar_tela(achados_config, cap_mudou=mudou_config, elementos_presentes=mudou_config),
        'foco': foco_config,
        'back_retorna': True,
        'captura': '09_configuracoes.png',
        'achados': achados_config,
    })

    # ==========================================
    # TELA 7: Sobre
    # ==========================================
    rec('7. Sobre')
    abriu_sobre = abrir_sobre_tv()
    nos = dump_tv()
    reconheceu_sobre = pagina_sobre_tv(nos)
    erro = checar_saude(nos, 'Sobre')
    achados_sobre = [erro] if erro else []
    if not abriu_sobre or not reconheceu_sobre:
        achados_sobre.append({
            'gravidade': VERMELHO,
            'codigo': 'sobre-nao-abriu',
            'detalhe': 'D-Pad não abriu a página Sobre; mudança de pixels nos Ajustes não é aprovação',
        })

    cap_sobre = out / '10_sobre.png'
    raw_sobre = capturar_png(cap_sobre)
    cobrir_conta(cap_sobre, nos, conta)
    mudou_sobre = captura_mudou(raw_config, raw_sobre)
    if not mudou_sobre:
        achados_sobre.append({
            'gravidade': ATENCAO,
            'codigo': 'toque-obrigatorio',
            'detalhe': 'Sobre: tela não abriu com D-Pad (requer toque)'
        })

    foco_sobre = inspecionar_foco(nos)
    if not foco_sobre['visivel']:
        achados_sobre.append({
            'gravidade': ATENCAO,
            'codigo': 'foco-invisivel',
            'detalhe': 'Foco invisível na tela Sobre'
        })

    pequenos = verificar_texto_pequeno(nos)
    if pequenos:
        achados_sobre.append({
            'gravidade': ATENCAO,
            'codigo': 'texto-pequeno',
            'detalhe': f'{len(pequenos)} textos pequenos na tela Sobre'
        })

    back(espera=2.0)
    nos_pos_back = dump_tv()
    erro_back = checar_saude(nos_pos_back, 'BACK na tela Sobre')
    if erro_back:
        achados_sobre.append(erro_back)
        back_retorna_sobre = False
    else:
        back_retorna_sobre = True

    telas.append({
        'nome': 'sobre',
        'titulo': 'Sobre',
        'estado': classificar_tela(achados_sobre, cap_mudou=mudou_sobre, elementos_presentes=reconheceu_sobre),
        'foco': foco_sobre,
        'back_retorna': back_retorna_sobre,
        'captura': '10_sobre.png',
        'achados': achados_sobre,
    })

    back(espera=1.5)

    # ==========================================
    # Consolidação do Relatório
    # ==========================================
    estado_final = classificar_geral(telas, achados_globais)
    motivo = ''
    if estado_final == VERMELHO:
        motivo = 'Falhas críticas identificadas durante percurso de TV.'
    elif estado_final == ATENCAO:
        motivo = 'Achados de atenção na TV (foco invisível, texto pequeno ou tela que requer toque).'

    relatorio = {
        'perfil': perfil,
        'estado': estado_final,
        'motivo': motivo,
        'telas': telas,
        'achados': achados_globais + [a for t in telas for a in t.get('achados', [])]
    }

    salvar_logcat(out / 'logcat-tv.log', base)
    rec(f'Percurso concluído no perfil {perfil}. Estado: {estado_final}')
    for t in telas:
        rec(f"  - Tela {t.get('titulo', t.get('nome'))}: {t.get('estado')}")
        for a in t.get('achados', []):
            rec(f"      [{a.get('gravidade')}] {a.get('codigo')}: {a.get('detalhe')}")
    return relatorio


def main():
    parser = argparse.ArgumentParser(description='Bancada de TV Heisuca (TV-0)')
    parser.add_argument('--perfil', default='googletv-36',
                        choices=['googletv-36', 'androidtv-36'],
                        help='Perfil de emulador')
    parser.add_argument('--saida', default=None,
                        help='Diretório de saída para evidências e relatório')
    args = parser.parse_args()

    base = os.environ.get('HEISUCA_TESTE_SERVIDOR', '').strip()
    protegidos = [CONTA, SENHA]

    def limpo(valor):
        return limpar_log(valor, protegidos, base)

    out = Path(args.saida) if args.saida else (DEFAULT_OUT / args.perfil)
    out.mkdir(parents=True, exist_ok=True)

    # Conta sem biblioteca deixa o Início vazio e o percurso para: confere antes que ela tem vídeo (run 41073856934).
    try:
        exigir_segredos(base, CONTA, SENHA)
        cliente, _video = abrir_conta(base, CONTA, SENHA)
        cliente.logout()
    except BancadaIndisponivel as erro:
        relatorio = {'perfil': args.perfil, 'estado': VERMELHO, 'motivo': str(erro), 'telas': [], 'achados': []}
    else:
        relatorio = percorrer_tv(base, perfil=args.perfil, out_dir=out, conta=CONTA, senha=SENHA,
                                 aparelho=f'TV {uuid.uuid4().hex[:8]}')

    json_str = limpo(json.dumps(relatorio, ensure_ascii=False, indent=2))
    (out / 'relatorio.json').write_text(json_str)

    tv_dir = ROOT / 'tv'
    tv_dir.mkdir(parents=True, exist_ok=True)
    (tv_dir / 'relatorio.json').write_text(json_str)

    print(f'Relatório gravado em {out / "relatorio.json"}. Estado: {relatorio["estado"]}')


if __name__ == '__main__':
    main()
