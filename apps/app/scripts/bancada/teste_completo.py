#!/usr/bin/env python3
"""Roda o teste completo do app no emulador, num servidor de mentira que toca vídeo: nenhuma conta, nenhum segredo.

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
from pathlib import Path

import servidor_com_video
from capturas import APP_ID, adb
from servidor_falso import PORTA
from ui import esperar_launcher, texto

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / '.bancada/teste-completo'
APK = 'build/app/outputs/flutter-apk/app-debug.apk'
PRAZO = 22 * 60


def falhas(resultado, trechos):
    """O que reprova a rodada, em frases. [trechos] são as partes do vídeo que o servidor mandou."""
    if not resultado:
        return ['O app não devolveu resultado.']
    lista = []
    if not resultado.get('testeEncerrado'):
        lista.append(f"O teste parou em: {resultado.get('etapa', 'antes do login')}.")
    passos = resultado.get('passos') or []
    if not passos:
        lista.append('Nenhum passo rodou.')
    lista += [f"{p['nome']}: {p['estado']} ({p.get('motivo') or 'sem motivo'})" for p in passos if p['estado'] != 'passou']
    if passos and not resultado.get('encerrouBem'):
        lista.append('O app não voltou ao que era no fim do teste.')
    if resultado.get('relatosDoTeste'):
        lista.append(f"O teste deixou rastro: {', '.join(sorted(set(resultado['relatosDoTeste'])))}.")
    if resultado.get('testeEncerrado') and not resultado.get('relatosDoJeitoNormal'):
        lista.append('O medidor de rastro não viu nem o filme aberto do jeito normal.')
    if not trechos:
        lista.append('O servidor não chegou a mandar vídeo.')
    return lista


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


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    relatorio = {'estado': 'vermelho'}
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
        fotos.start()
        relatorio['codigo'] = rodar_no_app()
    except Exception as erro:
        relatorio['erro'] = f'{type(erro).__name__}: {erro}'
    finally:
        parar.set()
        servidor.shutdown()
    arquivo = OUT / 'resultado-teste.json'
    resultado = json.loads(arquivo.read_text()) if arquivo.is_file() else None
    relatorio['falhas'] = falhas(resultado, tratador.trechos)
    if relatorio.get('codigo') == 0 and not relatorio['falhas']:
        relatorio['estado'] = 'verde'
    (OUT / 'relatorio.json').write_text(json.dumps(relatorio, ensure_ascii=False, indent=2))
    (OUT / 'logcat.log').write_bytes(adb('logcat', '-d', '-v', 'time').stdout)
    print((resultado or {}).get('relatorio', 'Sem relatório do app.'))
    print(json.dumps(relatorio, ensure_ascii=False, indent=2))
    return 0 if relatorio['estado'] == 'verde' else 1


if __name__ == '__main__':
    sys.exit(main())
