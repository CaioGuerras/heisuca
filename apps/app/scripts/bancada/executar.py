#!/usr/bin/env python3
"""Executa o teste no emulador e sempre encerra sessões/restaura o item do teste."""
import base64
import json
import os
from pathlib import Path
import subprocess
import sys
import signal
import threading
import time

from servidor import (CONTA, SENHA, BancadaIndisponivel, RestauracaoFalhou, Servidor, abrir_conta, estado,
                      exigir_segredos, limpar_log)

from capturas import APP_ID, Capturas, adb
from diagnosticos import coletar

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / '.bancada/evidencias'


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    base = os.environ.get('HEISUCA_TESTE_SERVIDOR', '').strip()
    report = {'status': 'instável', 'restauracao': 'não necessária'}
    protected = [CONTA, SENHA]
    client = video = None
    playback_possible = False
    captures = Capturas(OUT, sanitize=lambda value: limpar_log(value, protected, base))
    result_code = 75
    def stop_group(pid):
        try: os.killpg(pid, signal.SIGTERM)
        except ProcessLookupError: pass
    def interrupted(_signal, _frame):
        raise KeyboardInterrupt
    signal.signal(signal.SIGTERM, interrupted)
    try:
        exigir_segredos(base.startswith(('https://', 'http://')), CONTA, SENHA)
        if adb('get-state').stdout.strip() != b'device':
            raise BancadaIndisponivel('Emulador não ficou pronto.')
        client, video = abrir_conta(base, CONTA, SENHA)
        previous = video['UserData']
        report['duracao_arquivo_segundos'] = video.get('RunTimeTicks', 0) / 10_000_000
        # O APK não contém credenciais. Configuração vai por stdin ao diretório privado.
        adb('install', '-r', str(ROOT / 'build/app/outputs/flutter-apk/app-debug.apk'), check=True)
        # Emulador novo mostra o aviso do sistema "Viewing full screen" na 1ª tela cheia; o Back da bancada
        # fechava o aviso em vez do player (run 40247726001). Marca o aviso como já visto, como num aparelho em uso.
        adb('shell', 'settings', 'put', 'secure', 'immersive_mode_confirmations', 'confirmed', check=True)
        config = json.dumps({'server': base, 'user': CONTA, 'password': SENHA, 'item': video['Id'],
                             'title': video['Name']}).encode()
        adb('exec-out', 'run-as', APP_ID, 'mkdir', '-p', 'files', check=True)
        # `adb exec-out` não repassa o fim da entrada ao processo remoto (o `tee` esperava para sempre:
        # TimeoutExpired no run 40233769703). A configuração vai em base64 no argumento, direto para o
        # diretório privado do app, e é conferida byte a byte. Tem a senha da conta da bancada: o texto em base64
        # entra na lista do que nunca sai em registro.
        encoded = base64.b64encode(config).decode()
        protected += [client.token, encoded]
        adb('shell', f"run-as {APP_ID} sh -c 'echo {encoded} | base64 -d > files/heisuca-bancada-config.json'",
            check=True)
        if adb('exec-out', 'run-as', APP_ID, 'cat', 'files/heisuca-bancada-config.json').stdout != config:
            raise BancadaIndisponivel('Configuração privada não chegou ao emulador.')
        adb('exec-out', 'run-as', APP_ID, 'chmod', '600', 'files/heisuca-bancada-config.json', check=True)
        env = dict(os.environ)
        for segredo in ('HEISUCA_TESTE_SERVIDOR', 'HEISUCA_CI_CONTA', 'HEISUCA_CI_SENHA'):
            env.pop(segredo, None)
        env['HEISUCA_BANCADA_EVIDENCIAS'] = str(OUT)
        captures.start()
        playback_possible = True
        command = ['flutter', 'drive', '--driver', 'test_driver/bancada_android_test.dart',
            '--target', 'integration_test/bancada_android_test.dart', '--use-application-binary',
            'build/app/outputs/flutter-apk/app-debug.apk',
            # Sem isto o drive desinstala o app no fim (drive_service.dart: stop → uninstallApp) e apaga o
            # arquivo de sessão antes de a bancada encerrar a sessão no servidor; a limpeza é feita abaixo.
            '--keep-app-running']
        with (OUT / 'execucao.log').open('w') as log:
            process = subprocess.Popen(command, cwd=ROOT, env=env, stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT, text=True, errors='replace', start_new_session=True)
            deadline = threading.Timer(900, stop_group, args=(process.pid,))
            deadline.daemon = True
            deadline.start()
            try:
                def read_log():
                    for line in process.stdout:
                        if line.startswith('result {'):
                            line = 'Resposta do driver recebida.\n'
                        safe = limpar_log(line, protected, base)
                        if any(marker in safe for marker in ('BANCADA_RETORNO:', 'BANCADA_ROTAS_ANTES:', 'BANCADA_POP_NATIVO', 'BANCADA_FORA_DO_APP:', 'BANCADA_ATENCAO:')):
                            print(safe.strip(), flush=True)
                        log.write(safe[:2000])
                        log.flush()
                reader = threading.Thread(target=read_log, daemon=True)
                reader.start()
                while process.poll() is None:
                    captures.poll()
                    time.sleep(0.2)
                code = process.wait()
                reader.join(timeout=10)
            finally:
                deadline.cancel()
                if process.poll() is None:
                    stop_group(process.pid)
                    try: process.wait(timeout=10)
                    except subprocess.TimeoutExpired: process.kill()
                reader.join(timeout=10)
        if code:
            result_code = 1
            report['status'] = 'falhou'
        else:
            details = json.loads((OUT / 'resultado-teste.json').read_text())
            if not details.get('testeEncerrado') or not details.get('video', {}).get('quadroNativo'):
                raise RuntimeError('O driver não confirmou o percurso completo e o quadro nativo.')
            captures.verificar_marcos()
            for required in ('01-login.png', '02-inicio.png', '03-busca.png', '04-ficha.png', '06-player.png',
                             '09-biblioteca.png', '10-baixados.png', '11-voce.png', '01-abertura-login.mp4',
                             '02-acervo-busca-ficha.mp4', '03-player-nativo.mp4', '04-retorno-abas.mp4'):
                if not (OUT / required).is_file() or (OUT / required).stat().st_size < 100:
                    raise RuntimeError('Falta uma captura ou vídeo obrigatório.')
            for capture in OUT.glob('*.mp4'):
                probe = subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'v:0',
                    '-show_entries', 'stream=width,height', '-show_entries', 'format=duration',
                    '-of', 'json', str(capture)], capture_output=True, text=True)
                metadata = json.loads(probe.stdout) if probe.returncode == 0 else {}
                if not metadata.get('streams') or float(metadata.get('format', {}).get('duration', 0)) <= 0:
                    raise RuntimeError('Uma captura de vídeo não tem faixa de imagem e duração válidas.')
            if not all(details.get('foraDoApp', {}).get(key) is True for key in ['padraoDesligado', 'pipPadrao', 'audioComServico', 'controlesDaSessao', 'audioAposFecharPip']):
                raise RuntimeError('Percurso de mídia fora do app não comprovado.')
            report.update({'status': 'aprovado', 'video': details['video'], 'passos': details['passos'], 'foraDoApp': details['foraDoApp'], 'restaurosNativos': details.get('restaurosNativos')})
            if details.get('avisos'):
                report.update({'status': 'atenção', 'avisos': details['avisos'],
                    'motivo': 'ATENÇÃO: overflow conhecido do HUD em PiP (aguarda teste no Tab A9 e Moto G77)'})
            result_code = 0
    except BancadaIndisponivel as error:
        report.update({'status': 'instável', 'motivo': str(error)})
        result_code = 75
    except Exception as error:
        # Mensagens próprias da bancada não carregam dados privados; outras exceções ficam só com o tipo.
        detalhe = str(error) if isinstance(error, (RuntimeError, RestauracaoFalhou)) else ''
        report.update({'status': 'falhou', 'motivo': 'O percurso da bancada não foi concluído; consulte o log sem dados privados.',
            'erro': f'{type(error).__name__}: {detalhe}'.rstrip(': ')})
        result_code = 1
    finally:
        # Coleta o motivo do Android antes que force-stop apague o contexto.
        if playback_possible:
            native = coletar(OUT, adb, protected, base)
            report['android'] = native
            if native['anrDoApp'] or not native['disponivel']:
                report.update({'status': 'falhou', 'motivo': 'ANR registrado pelo Android ou diagnóstico nativo indisponível; não classificado como infraestrutura.'})
                result_code = 1
        # Nenhum produtor do app pode escrever depois da restauração.
        adb('shell', 'am', 'force-stop', APP_ID)
        captures.close()
        app_session = adb('exec-out', 'run-as', APP_ID, 'cat', 'files/heisuca-bancada-session.json')
        try:
            if client and video:
                try:
                    session = json.loads(app_session.stdout) if app_session.returncode == 0 else None
                except ValueError:
                    session = None  # sem arquivo de sessão: o adb devolve a mensagem de erro com código 0
                falha_sessao = None
                try:
                    if session:
                        if session.get('user', '').replace('-', '').lower() != client.user.replace('-', '').lower():
                            raise RestauracaoFalhou('Sessão do emulador não pertence à conta selecionada.')
                        Servidor(base, session['token'], session['user'], session['device']).logout()
                    elif playback_possible and (OUT / '02-inicio.png').exists():
                        raise RestauracaoFalhou('Não foi possível encerrar com segurança a sessão do emulador.')
                except Exception as error:
                    falha_sessao = error
                # O estado do item volta SEMPRE, mesmo se a sessão falhou (run 40247726001 deixou contagem e data
                # na conta porque a falha da sessão interrompia a restauração antes de chegar aqui).
                if estado(client.item(video['Id'])['UserData']) != estado(video['UserData']):
                    client.restaurar(video['Id'], video['UserData'], espera=180)
                report['restauracao'] = 'confirmada: progresso, assistido, contagem, data e preferências preservados'
                if falha_sessao:
                    report['restauracao'] += '; sessão do emulador NÃO encerrada'
                    raise falha_sessao
        except Exception as error:
            detalhe = str(error) if isinstance(error, RestauracaoFalhou) else ''
            report.update({'status_percurso': report.get('status'),
                'erro_restauracao': f'{type(error).__name__}: {detalhe}'.rstrip(': ')})
            report.update({'status': 'restauração pendente', 'restauracao': 'não confirmada',
                'motivo': 'A bancada recusou marcar verde sem confirmar a limpeza do que criou.',
                'item_id': video.get('Id') if video else None})
            result_code = 1
        finally:
            if client:
                try: client.logout()
                except BancadaIndisponivel: pass
            adb('shell', 'pm', 'clear', APP_ID)
        report['imagens'] = {path.name: json.loads(path.read_text())
                             for path in OUT.glob('*-imagem.json')}
        report['estado'] = {'aprovado': 'verde', 'atenção': 'ATENÇÃO'}.get(report['status'], 'vermelho')
        (OUT / 'relatorio.json').write_text(json.dumps(report, ensure_ascii=False, indent=2))
        print(f'Bancada: {report["status"]}. Restauração: {report["restauracao"]}.')
        if report.get('video'):
            print('Prova do player: ' + json.dumps(report['video'], ensure_ascii=False))
        if result_code != 0 and (OUT / 'execucao.log').exists():
            print('Diagnóstico final (já redigido, sem credenciais):')
            print(''.join((OUT / 'execucao.log').read_text().splitlines(keepends=True)[-120:]))
    return result_code


if __name__ == '__main__': sys.exit(main())
