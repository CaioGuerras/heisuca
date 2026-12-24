#!/usr/bin/env python3
"""Mede quando a abertura do app se repete (relato do Caio, 24/12): sair e voltar recria a tela ou o processo?

Usa o servidor falso (servidor_falso.py): nenhuma conta, nenhum segredo. Para cada jeito de sair, conta nos eventos do
Android as telas criadas e destruídas e os processos iniciados, e fotografa a volta.
`--exigir`: falha se sair com o app vivo (Início, voltar duas vezes, troca de tema) criar a tela de novo, ou se o ícone
não acompanhar o tema nem com o app fechado.
"""
import json
import re
import sys
import time
from pathlib import Path

from capturas import APP_ID, adb
from ui import abrir_app, entrar_pela_interface, esperar_launcher, esperar_marco, pid_do_app, texto
import servidor_falso

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / '.bancada/abertura'
APK = ROOT / 'build/app/outputs/flutter-apk/app-debug.apk'
PREFERENCIAS = f'/data/data/{APP_ID}/files/datastore/FlutterSharedPreferences.preferences_pb'
# Aberta pelo ícone, a tela aparece nos eventos com o nome do ícone (activity-alias), não como MainActivity.
TELA = r'app\.heisuca\.(?:MainActivity|Icone\w+)'
VOLTAR, CASA = '4', '3'
# Nestes, o app continua vivo: a tela que estava aberta tem de ser a mesma na volta.
SEM_RECRIAR = ('inicio', 'voltar-duas-vezes', 'troca-de-icone', 'troca-de-icone-e-voltar')


def contar(eventos):
    """Telas criadas/destruídas e processos iniciados do app no texto de `logcat -b events`."""
    def vezes(marca, alvo):
        return sum(1 for linha in eventos.splitlines()
                   if re.search(rf'\b{marca}\s*:', linha) and re.search(rf'[\[,]{alvo}[,\]]', linha))
    return {'telas_criadas': vezes('wm_on_create_called', TELA), 'telas_destruidas': vezes('wm_on_destroy_called', TELA),
            'processos_iniciados': vezes('am_proc_start', re.escape(APP_ID))}


def preferencia_texto(chave, valor):
    """Entrada de texto no formato do DataStore (protobuf). Acrescentada no fim do arquivo, vale a última."""
    def campo(marca, dados):
        if len(dados) > 127:
            raise ValueError('Entrada longa demais para o formato curto.')
        return bytes([marca, len(dados)]) + dados
    return campo(0x0A, campo(0x0A, chave.encode()) + campo(0x12, campo(0x2A, valor.encode())))


def reprovados(medidas):
    """Jeitos de sair em que o app vivo teve a tela recriada ou não voltou ao Início."""
    return [m['caso'] for m in medidas
            if m['caso'] in SEM_RECRIAR and (m['telas_criadas'] or m['processos_iniciados'] or not m['voltou_ao_inicio'])]


def falhas(medidas, icone_antes, icone_fechado):
    """Tudo o que reprova: tela recriada, contador cego ou ícone que nunca chega a trocar."""
    lista = reprovados(medidas)
    # Processo novo sempre cria tela: se o contador não a vê, os zeros dos outros casos não provam nada.
    if any(m['caso'] == 'processo-encerrado' and not m['telas_criadas'] for m in medidas):
        lista.append('contador-nao-viu-a-tela-do-processo-novo')
    if icone_antes == icone_fechado:
        lista.append('icone-nao-trocou-com-o-app-fechado')
    return lista


def trabalhos_marcados(dump_do_agendador):
    """Números dos trabalhos do WorkManager deste app no `dumpsys jobscheduler`."""
    return re.findall(rf'^\s*JOB \S*u\d+a\d+/(\d+):.*\b{re.escape(APP_ID)}/androidx\.work', dump_do_agendador, re.M)


def tecla(codigo):
    adb('shell', 'input', 'keyevent', codigo)


def medir(caso, sair, espera=5):
    """Sai do app com [sair], espera, reabre pelo ícone e devolve o que o Android registrou."""
    pid_antes = pid_do_app()
    adb('logcat', '-b', 'events', '-c')
    sair()
    time.sleep(espera)
    pid_fora = pid_do_app()
    t0 = time.monotonic()
    abrir_app()
    fotos = []
    while time.monotonic() - t0 < 6:
        quando = time.monotonic() - t0
        png = adb('exec-out', 'screencap', '-p').stdout
        nome = f'{caso}-{int(quando * 1000):05d}ms.png'
        (OUT / nome).write_bytes(png)
        fotos.append(nome)
        time.sleep(.25)
    m, _ = esperar_marco({'inicio'}, 60, passo=2)
    eventos = texto('logcat', '-b', 'events', '-d', '-v', 'epoch', tempo=60)
    (OUT / f'{caso}-eventos.log').write_text('\n'.join(l for l in eventos.splitlines() if 'heisuca' in l))
    medida = {'caso': caso, **contar(eventos), 'processo_vivo_fora': bool(pid_fora) and pid_fora == pid_antes,
              'mesmo_processo': pid_do_app() == pid_antes, 'voltou_ao_inicio': m == 'inicio', 'fotos': fotos}
    print(json.dumps({k: v for k, v in medida.items() if k != 'fotos'}, ensure_ascii=False), flush=True)
    return medida


def voltar_duas_vezes():
    tecla(VOLTAR)
    time.sleep(1)
    tecla(VOLTAR)


def tema_automatico():
    """Põe o tema em Automático (o ícone passa a seguir o claro/escuro do sistema) e reabre o app."""
    adb('shell', 'am', 'force-stop', APP_ID)
    dono = texto('shell', 'stat', '-c', '%u:%g', PREFERENCIAS).strip()
    if not dono:
        raise RuntimeError('O arquivo de preferências do app não foi achado.')
    dados = ''.join(f'\\{b:03o}' for b in preferencia_texto('theme_mode', 'system'))
    adb('shell', f"printf '{dados}' >> {PREFERENCIAS}", check=True)
    adb('shell', 'cmd', 'uimode', 'night', 'yes', check=True)
    abrir_app()
    if esperar_marco({'inicio'}, 90)[0] != 'inicio':
        raise RuntimeError('O app não voltou ao Início com o tema automático.')


def icone_ativo():
    """Nomes dos ícones que o Android oferece no launcher agora."""
    saida = texto('shell', 'cmd', 'package', 'query-activities', '--brief', '-a', 'android.intent.action.MAIN',
                  '-c', 'android.intent.category.LAUNCHER', APP_ID)
    return sorted(set(re.findall(r'app\.heisuca\.(Icone\w+)', saida)))


def sair_e_encerrar():
    tecla(CASA)
    time.sleep(3)
    adb('shell', 'am', 'kill', APP_ID)


def sair_e_android_encerrar():
    """O Android encerra o app sozinho, com ele já fora da tela (o `am kill` fica registrado como pedido da pessoa).

    Nesse registro o WorkManager entende "forçaram a parada" e remarca os trabalhos para a hora certa (run 51687569262:
    o trabalho adiantado voltou para +30 min e o ícone não trocou). Sinal direto no processo não deixa essa marca.
    """
    tecla(CASA)
    time.sleep(3)
    pids = pid_do_app()
    if not pids:
        raise RuntimeError('O app já não estava vivo antes de ser encerrado.')
    adb('shell', 'kill', '-9', *map(str, pids), check=True)
    time.sleep(1)


def adiantar_trabalhos():
    """Roda já o que o app deixou marcado para depois (a troca do ícone espera 30 min)."""
    dump = texto('shell', 'dumpsys', 'jobscheduler', APP_ID, tempo=60)
    (OUT / 'agendador.txt').write_text(dump)
    numeros = trabalhos_marcados(dump)
    print(f'Trabalhos marcados: {len(numeros)}', flush=True)
    for numero in numeros:
        # Do Android 14 em diante o WorkManager marca com nome próprio (-n); antes dele, sem nome.
        for nome in (('-n', 'androidx.work.systemjobscheduler'), ()):
            print(texto('shell', 'cmd', 'jobscheduler', 'run', '-f', *nome, APP_ID, numero).strip(), flush=True)
    time.sleep(8)
    # Se o ícone não trocar, estes dois dizem se o trabalho rodou, falhou ou foi remarcado.
    (OUT / 'agendador-depois.txt').write_text(texto('shell', 'dumpsys', 'jobscheduler', APP_ID, tempo=60))
    registro = texto('logcat', '-b', 'main', '-d', '-v', 'epoch', tempo=60)
    (OUT / 'trabalhos.log').write_text('\n'.join(l for l in registro.splitlines() if 'WM-' in l or 'CgflixAppIcon' in l))


def main(argumentos):
    OUT.mkdir(parents=True, exist_ok=True)
    relatorio = {'estado': 'vermelho', 'medidas': []}
    medidas = relatorio['medidas']
    servidor = servidor_falso.ligar()
    try:
        adb('install', '-r', str(APK), check=True)
        adb('shell', 'pm', 'grant', APP_ID, 'android.permission.POST_NOTIFICATIONS')
        adb('shell', 'settings', 'put', 'secure', 'immersive_mode_confirmations', 'confirmed')
        adb('shell', 'settings', 'put', 'global', 'hide_error_dialogs', '1')
        adb('reverse', f'tcp:{servidor_falso.PORTA}', f'tcp:{servidor_falso.PORTA}', check=True)
        esperar_launcher(60)
        abrir_app()
        if not entrar_pela_interface(f'http://localhost:{servidor_falso.PORTA}'):
            raise RuntimeError('O login no servidor falso não chegou ao Início.')
        time.sleep(5)
        medidas.append(medir('inicio', lambda: tecla(CASA)))
        medidas.append(medir('voltar-duas-vezes', voltar_duas_vezes))
        tema_automatico()
        relatorio['icone_antes'] = icone_ativo()
        adb('shell', 'cmd', 'uimode', 'night', 'no', check=True)
        time.sleep(4)
        medidas.append(medir('troca-de-icone', lambda: tecla(CASA)))
        relatorio['icone_ao_sair'] = icone_ativo()
        adb('shell', 'cmd', 'uimode', 'night', 'yes', check=True)
        time.sleep(4)
        medidas.append(medir('troca-de-icone-e-voltar', voltar_duas_vezes))
        medidas.append(medir('processo-encerrado', sair_e_encerrar))
        adb('shell', 'cmd', 'uimode', 'night', 'no', check=True)
        time.sleep(4)

        def sair_e_trocar_fechado():
            sair_e_android_encerrar()
            adiantar_trabalhos()
            relatorio['icone_com_app_fechado'] = icone_ativo()
        medidas.append(medir('troca-com-app-fechado', sair_e_trocar_fechado))
        relatorio['falhas'] = falhas(medidas, relatorio['icone_antes'], relatorio['icone_com_app_fechado'])
        relatorio['estado'] = 'vermelho' if relatorio['falhas'] else 'verde'
    except Exception as erro:
        relatorio['erro'] = f'{type(erro).__name__}: {erro}'
        (OUT / 'falha.png').write_bytes(adb('exec-out', 'screencap', '-p').stdout)
    finally:
        servidor.shutdown()
        (OUT / 'relatorio.json').write_text(json.dumps(relatorio, ensure_ascii=False, indent=2))
        print(json.dumps({k: v for k, v in relatorio.items() if k != 'medidas'}, ensure_ascii=False))
    if 'erro' in relatorio:
        return 1
    return 1 if '--exigir' in argumentos and relatorio['estado'] != 'verde' else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
