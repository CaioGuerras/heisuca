import unittest
from pathlib import Path
from unittest import mock

import teste_completo
from capturas import APP_ID
from teste_completo import PERFIS, falhas, travado_de_fora

BOM = {'testeEncerrado': True, 'encerrouBem': True, 'passos': [{'nome': 'Busca', 'estado': 'passou'}],
       'relatosDoTeste': [], 'relatosDoJeitoNormal': ['POST /Sessions/Playing']}


class AvisoDeFora(unittest.TestCase):
    def test_so_o_aviso_de_outro_app_e_fechado(self):
        janela = 'Window #3 Window{3f1 u0 Application Not Responding: %s}:'
        launcher = 'com.google.android.apps.nexuslauncher'
        self.assertEqual(launcher, travado_de_fora(janela % launcher))
        self.assertIsNone(travado_de_fora(janela % APP_ID))
        self.assertEqual(launcher, travado_de_fora(janela % APP_ID + '\n' + janela % launcher))
        self.assertIsNone(travado_de_fora('Window #3 Window{3f1 u0 NotificationShade}:'))


class SoWifi(unittest.TestCase):
    """O emulador nasce nos dados móveis, e o app (certo) não baixa vídeo neles: o teste espera o Wi-Fi."""

    def rodar(self, respostas):
        comandos = []
        with mock.patch.object(teste_completo, 'adb', lambda *a, **k: comandos.append(a)), \
                mock.patch.object(teste_completo, 'texto', side_effect=respostas), \
                mock.patch.object(teste_completo.time, 'sleep'):
            return teste_completo.so_wifi(tentativas=3), comandos

    def test_desliga_os_dados_moveis_e_espera_o_wifi(self):
        entrou, comandos = self.rodar(['Wifi is enabled\nWifi is not connected', 'Wifi is connected to "AndroidWifi"'])
        self.assertTrue(entrou)
        self.assertEqual([('shell', 'svc', 'wifi', 'enable'), ('shell', 'svc', 'data', 'disable')], comandos)

    def test_sem_wifi_avisa_e_deixa_o_teste_dizer_o_que_falhou(self):
        self.assertFalse(self.rodar(['Wifi is not connected'] * 3)[0])


class Perfis(unittest.TestCase):
    def test_o_workflow_roda_todos(self):
        workflow = (Path(__file__).parents[4] / '.github/workflows/heisuca-teste-completo-android.yml').read_text()
        self.assertIn(f"perfil: [{', '.join(PERFIS)}]", workflow)


class Falhas(unittest.TestCase):
    def conferir(self, trecho, trechos=((0, 9),), **muda):
        lista = falhas({**BOM, **muda}, trechos)
        self.assertEqual(len(lista), 1, lista)
        self.assertIn(trecho, lista[0])

    def test_tudo_certo(self):
        self.assertEqual(falhas(BOM, [(0, 9)]), [])

    def test_cada_defeito_reprova(self):
        self.conferir('Busca: falhou (não achou)', passos=[{'nome': 'Busca', 'estado': 'falhou', 'motivo': 'não achou'}])
        self.conferir('pulado', passos=[{'nome': 'Busca', 'estado': 'pulado', 'motivo': 'nada baixado'}])
        self.conferir('Nenhum passo', passos=[])
        self.conferir('voltou ao que era', encerrouBem=False)
        self.conferir('deixou rastro', relatosDoTeste=['POST /Sessions/Playing'])
        self.conferir('não viu nem o filme', relatosDoJeitoNormal=[])
        self.conferir('mandar vídeo', trechos=())
        self.conferir('erro de tela: A RenderFlex overflowed', erros=['A RenderFlex overflowed by 20 pixels'])
        self.conferir('parou em: login', testeEncerrado=False, etapa='login')

    def test_so_o_perfil_que_nao_gira_pode_pular_o_giro(self):
        giro = {**BOM, 'passos': [{'nome': 'Girar a tela', 'estado': 'pulado', 'motivo': 'tela grande'}]}
        self.assertEqual([], falhas(giro, [(0, 9)], PERFIS['tablet'][4]))
        self.assertEqual(1, len(falhas(giro, [(0, 9)], PERFIS['comum'][4])))
        falhou = {**BOM, 'passos': [{'nome': 'Girar a tela', 'estado': 'falhou', 'motivo': 'não deitou'}]}
        self.assertEqual(1, len(falhas(falhou, [(0, 9)], PERFIS['tablet'][4])))

    def test_sem_resultado(self):
        self.assertEqual(falhas(None, []), ['O app não devolveu resultado.'])


if __name__ == '__main__':
    unittest.main()
