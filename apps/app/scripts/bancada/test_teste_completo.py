import unittest

from capturas import APP_ID
from teste_completo import falhas, travado_de_fora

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
        self.conferir('parou em: login', testeEncerrado=False, etapa='login')

    def test_sem_resultado(self):
        self.assertEqual(falhas(None, []), ['O app não devolveu resultado.'])


if __name__ == '__main__':
    unittest.main()
