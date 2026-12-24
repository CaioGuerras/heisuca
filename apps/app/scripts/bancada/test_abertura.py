import json
import unittest
import urllib.request

import servidor_falso
from abertura import APP_ID, contar, falhas, preferencia_texto, reprovados, trabalhos_marcados

EVENTOS = f'''1766600000.100  500  900 I wm_on_destroy_called: [1234,app.heisuca.MainActivity,performDestroy,3]
1766600001.200  500  900 I wm_on_create_called: [5678,app.heisuca.MainActivity,performCreate,120]
1766600001.300  500  900 I wm_on_create_called: [9,com.android.launcher3.Launcher,performCreate,20]
1766600001.000  400  800 I am_proc_start: [0,4321,10190,{APP_ID},next-top-activity,{{app/x}}]
1766600001.000  400  800 I am_proc_start: [0,4322,10191,{APP_ID}.outro,service,x]'''

# Linhas reais do emulador (Android 15, run 51681966592): pelo ícone, o nome da tela é o do alias, não MainActivity.
TROCA_DE_ICONE = '''1798153583.584  5233  5233 I wm_on_stop_called: [195092337,app.heisuca.IconeIsis,STOP_ACTIVITY_ITEM,8]
1798153584.610  5233  5233 I wm_on_destroy_called: [195092337,app.heisuca.IconeIsis,performDestroy,29]
1798153588.805  5233  5233 I wm_on_create_called: [234552329,app.heisuca.IconeHeitor,performCreate,682]'''


def medida(caso, criadas=0, processos=0, voltou=True):
    return {'caso': caso, 'telas_criadas': criadas, 'processos_iniciados': processos, 'voltou_ao_inicio': voltou}


class Abertura(unittest.TestCase):
    def test_conta_so_a_tela_e_o_processo_do_app(self):
        self.assertEqual(contar(EVENTOS), {'telas_criadas': 1, 'telas_destruidas': 1, 'processos_iniciados': 1})
        self.assertEqual(contar(''), {'telas_criadas': 0, 'telas_destruidas': 0, 'processos_iniciados': 0})

    def test_conta_a_tela_aberta_pelo_icone(self):
        self.assertEqual(contar(TROCA_DE_ICONE), {'telas_criadas': 1, 'telas_destruidas': 1, 'processos_iniciados': 0})

    def test_reprova_so_quem_devia_guardar_a_tela(self):
        self.assertEqual(reprovados([medida('inicio'), medida('processo-encerrado', 1, 1)]), [])
        self.assertEqual(reprovados([medida('voltar-duas-vezes', 1), medida('inicio', voltou=False)]),
                         ['voltar-duas-vezes', 'inicio'])

    def test_exige_que_o_contador_enxergue_e_que_o_icone_troque_com_o_app_fechado(self):
        certo = [medida('inicio'), medida('processo-encerrado', 1, 1)]
        self.assertEqual(falhas(certo, ['IconeIsis'], ['IconeHeitor']), [])
        self.assertEqual(falhas(certo, ['IconeIsis'], ['IconeIsis']), ['icone-nao-trocou-com-o-app-fechado'])
        self.assertEqual(falhas([medida('inicio'), medida('processo-encerrado', 0, 1)], ['IconeIsis'], ['IconeHeitor']),
                         ['contador-nao-viu-a-tela-do-processo-novo'])

    def test_acha_so_os_trabalhos_do_app(self):
        dump = f'''  JOB androidx.work.systemjobscheduler:u0a190/12: 1a2b @androidx.work.systemjobscheduler@{APP_ID}/androidx.work.impl.background.systemjob.SystemJobService
  JOB #u0a190/7: 3c4d {APP_ID}/androidx.work.impl.background.systemjob.SystemJobService
  JOB #u0a77/9: 5e6f com.outro.app/androidx.work.impl.background.systemjob.SystemJobService'''
        self.assertEqual(trabalhos_marcados(dump), ['12', '7'])

    def test_preferencia_no_formato_do_datastore(self):
        self.assertEqual(preferencia_texto('theme_mode', 'system'),
                         b'\x0a\x16\x0a\x0atheme_mode\x12\x08\x2a\x06system')


class ServidorFalso(unittest.TestCase):
    def test_login_e_inicio_por_http(self):
        servidor = servidor_falso.ligar(0)
        base = f'http://127.0.0.1:{servidor.server_address[1]}'
        try:
            with urllib.request.urlopen(f'{base}/System/Info/Public', timeout=5) as r:
                self.assertEqual(json.load(r)['ServerName'], 'Servidor de teste')
            pedido = urllib.request.Request(f'{base}/Users/AuthenticateByName', data=b'{"Username":"x"}', method='POST')
            with urllib.request.urlopen(pedido, timeout=5) as r:
                self.assertEqual(json.load(r)['User']['Id'], 'usuario-falso')
            with urllib.request.urlopen(f'{base}/Items/Latest?parentId=series', timeout=5) as r:
                self.assertEqual(json.load(r)[0]['Id'], 'serie')
        finally:
            servidor.shutdown()
            servidor.server_close()


if __name__ == '__main__':
    unittest.main()
