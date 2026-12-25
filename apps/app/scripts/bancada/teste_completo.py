#!/usr/bin/env python3
"""Roda o teste completo do app no emulador, num servidor de mentira que toca vídeo: nenhuma conta, nenhum segredo.

Uso: teste_completo.py [perfil]. O perfil imita o aparelho de uma pessoa (ver PERFIS); sem nada, é o celular comum.
Precisa do APK compilado com `--target integration_test/teste_completo_android_test.dart`. Sai com erro se algum passo
não passar, se o app não fechar o que abriu ou se o teste contar ao servidor o que assistiu.
"""
import json
import os
import re
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path

import servidor_com_video
from capturas import APP_ID, adb
from servidor_falso import PORTA
from ui import esperar_launcher, texto

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / '.bancada/teste-completo'
APK = 'build/app/outputs/flutter-apk/app-debug.apk'
PRAZO = 22 * 60

# (tela em pontos, densidade, tamanho da letra, idioma do aparelho, passos que esse aparelho pula).
# O AVD é um Pixel 6 com metade dos pixels por eixo e da densidade, os mesmos ~411 x 914 dp: com a tela cheia, a CPU do
# runner ia a 91% (run 40312145102). Só o AVD muda; nenhuma redução de efeitos ou prazo no aplicativo.
PERFIS = {
    'comum': ('540x1200', 210, '1.0', 'pt-BR', ()),
    'letra-grande': ('540x1200', 210, '2.0', 'pt-BR', ()),
    'celular-pequeno': ('480x854', 213, '1.0', 'pt-BR', ()),
    'tablet': ('800x1280', 160, '1.0', 'pt-BR', ('Girar a tela',)),
    # O app segue o idioma do aparelho; em inglês ele abre em português. O alemão tem as palavras mais compridas.
    'aparelho-em-alemao': ('540x1200', 210, '1.0', 'de-DE', ()),
}


def falhas(resultado, trechos, pode_pular=()):
    """O que reprova a rodada, em frases. [trechos] são as partes do vídeo que o servidor mandou."""
    if not resultado:
        return ['O app não devolveu resultado.']
    lista = []
    if not resultado.get('testeEncerrado'):
        lista.append(f"O teste parou em: {resultado.get('etapa', 'antes do login')}.")
    passos = resultado.get('passos') or []
    if not passos:
        lista.append('Nenhum passo rodou.')
    lista += [f"{p['nome']}: {p['estado']} ({p.get('motivo') or 'sem motivo'})" for p in passos
              if p['estado'] != 'passou' and not (p['estado'] == 'pulado' and p['nome'] in pode_pular)]
    if passos and not resultado.get('encerrouBem'):
        lista.append('O app não voltou ao que era no fim do teste.')
    if resultado.get('relatosDoTeste'):
        lista.append(f"O teste deixou rastro: {', '.join(sorted(set(resultado['relatosDoTeste'])))}.")
    if resultado.get('testeEncerrado') and not resultado.get('relatosDoJeitoNormal'):
        lista.append('O medidor de rastro não viu nem o filme aberto do jeito normal.')
    if not trechos:
        lista.append('O servidor não chegou a mandar vídeo.')
    lista += [f'Apareceu um erro de tela: {erro}' for erro in resultado.get('erros') or []]
    return lista


def vestir(perfil):
    """Deixa o emulador como o aparelho do [perfil]. O idioma vale só para o app: não precisa reiniciar o Android."""
    tela, densidade, letra, idioma, _ = PERFIS[perfil]
    adb('shell', 'wm', 'size', tela, check=True)
    adb('shell', 'wm', 'density', str(densidade), check=True)
    adb('shell', 'settings', 'put', 'system', 'font_scale', letra, check=True)
    adb('shell', 'cmd', 'locale', 'set-app-locales', APP_ID, '--locales', idioma, check=True)
    for pergunta in (('wm', 'size'), ('wm', 'density'), ('settings', 'get', 'system', 'font_scale'),
                     ('cmd', 'locale', 'get-app-locales', APP_ID)):
        print(texto('shell', *pergunta).strip(), flush=True)


def so_wifi(tentativas=30):
    """Tira o emulador dos dados móveis e espera o Wi-Fi: nos dados móveis o app não baixa o vídeo, e é o certo."""
    adb('shell', 'svc', 'wifi', 'enable')
    adb('shell', 'svc', 'data', 'disable')
    for _ in range(tentativas):
        if 'Wifi is connected' in texto('shell', 'cmd', 'wifi', 'status'):
            print('Wi-Fi ligado, dados móveis desligados.', flush=True)
            return True
        time.sleep(2)
    print('::warning::O emulador não entrou no Wi-Fi.', flush=True)
    return False


def travado_de_fora(janelas):
    """O pacote que não é o app e pôs na tela o aviso "não está respondendo" (`dumpsys window windows`), ou None."""
    for pacote in re.findall(r'Application Not Responding: ([\w.]+)', janelas):
        if pacote != APP_ID:
            return pacote
    return None


def fotografar(parar):
    """Uma foto da tela a cada 4 s: mostra onde o teste estava se algo der errado."""
    numero = 0
    while not parar.wait(4):
        numero += 1
        try:
            # O launcher do emulador trava no boot e o aviso dele cobre o app nas fotos. O aviso do nosso app fica.
            travado = travado_de_fora(texto('shell', 'dumpsys', 'window', 'windows'))
            if travado:
                adb('shell', 'am', 'force-stop', travado)
            (OUT / f'tela-{numero:03d}.png').write_bytes(adb('exec-out', 'screencap', '-p').stdout)
        except Exception as erro:  # Foto é apoio: nunca derruba o teste.
            print(f'Foto {numero} não saiu: {type(erro).__name__}', flush=True)


def rodar_no_app():
    """`flutter drive` com prazo. Devolve o código de saída."""
    comando = ['flutter', 'drive', '--driver', 'test_driver/teste_completo_android_test.dart',
               '--target', 'integration_test/teste_completo_android_test.dart',
               '--use-application-binary', APK, '--keep-app-running']
    with (OUT / 'execucao.log').open('w') as registro:
        processo = subprocess.Popen(comando, cwd=ROOT, stdout=registro, stderr=subprocess.STDOUT, start_new_session=True,
                                    env={**os.environ, 'HEISUCA_BANCADA_EVIDENCIAS': str(OUT)})
        try:
            return processo.wait(timeout=PRAZO)
        finally:
            if processo.poll() is None:
                os.killpg(processo.pid, signal.SIGKILL)
                processo.wait(timeout=10)


def main(perfil='comum'):
    OUT.mkdir(parents=True, exist_ok=True)
    relatorio = {'estado': 'vermelho', 'perfil': perfil}
    servidor, tratador = servidor_com_video.ligar(servidor_com_video.gerar_video(OUT.parent / 'video.mkv'))
    parar = threading.Event()
    fotos = threading.Thread(target=fotografar, args=(parar,), daemon=True)
    try:
        adb('install', '-r', str(ROOT / APK), check=True)
        adb('shell', 'pm', 'grant', APP_ID, 'android.permission.POST_NOTIFICATIONS')
        adb('shell', 'settings', 'put', 'secure', 'immersive_mode_confirmations', 'confirmed')
        adb('shell', 'settings', 'put', 'global', 'hide_error_dialogs', '1')
        adb('reverse', f'tcp:{PORTA}', f'tcp:{PORTA}', check=True)
        esperar_launcher(60)
        vestir(perfil)
        so_wifi()
        fotos.start()
        relatorio['codigo'] = rodar_no_app()
    except Exception as erro:
        relatorio['erro'] = f'{type(erro).__name__}: {erro}'
    finally:
        parar.set()
        servidor.shutdown()
    arquivo = OUT / 'resultado-teste.json'
    resultado = json.loads(arquivo.read_text()) if arquivo.is_file() else None
    relatorio['falhas'] = falhas(resultado, tratador.trechos, PERFIS[perfil][4])
    if relatorio.get('codigo') == 0 and not relatorio['falhas']:
        relatorio['estado'] = 'verde'
    (OUT / 'relatorio.json').write_text(json.dumps(relatorio, ensure_ascii=False, indent=2))
    (OUT / 'logcat.log').write_bytes(adb('logcat', '-d', '-v', 'time').stdout)
    print((resultado or {}).get('relatorio', 'Sem relatório do app.'))
    print(json.dumps(relatorio, ensure_ascii=False, indent=2))
    return 0 if relatorio['estado'] == 'verde' else 1


if __name__ == '__main__':
    sys.exit(main(*sys.argv[1:2]))
