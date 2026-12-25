import unittest
from pathlib import Path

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
