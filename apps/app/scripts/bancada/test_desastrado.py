import unittest
from unittest import mock

import desastrado


def sessao(device, nome, cliente='CGFLIX Android'):
    return {'Client': cliente, 'DeviceId': device, 'DeviceName': nome}


class ServidorFalso:
    sessoes, chamadas = [], []

    def __init__(self, base):
        self.token, self.device, self.ultimo_erro = None, 'o-medidor', None

    def autenticar(self, conta, senha=''):
        self.token = 't'
        ServidorFalso.chamadas.append(('entrar', conta, senha))

    def request(self, metodo, caminho, body=None, query=None):
        if metodo == 'DELETE':
            ServidorFalso.chamadas.append(('apagar', query['id']))
            ServidorFalso.sessoes = [s for s in ServidorFalso.sessoes if s['DeviceId'] != query['id']]
            return None
        return list(ServidorFalso.sessoes)

    def logout(self):
        ServidorFalso.chamadas.append(('sair',))


class SessoesDoAparelho(unittest.TestCase):
    """A conta é a mesma em todos os jobs do CI: só a sessão deste emulador conta."""

    def setUp(self):
        ServidorFalso.chamadas = []
        ServidorFalso.sessoes = [
            sessao('a', 'Google sdk (Desastrado 1a2b3c)'),
            sessao('b', 'Android TV'),
            sessao('c', 'Google sdk (Desastrado ffffff)'),
            sessao('d', 'desastrado 1A2B3C', cliente='Outro app'),
            sessao('o-medidor', 'desastrado 1a2b3c'),
        ]
        for alvo, valor in (('Servidor', ServidorFalso), ('CONTA', 'conta'), ('SENHA', 'segredo')):
            troca = mock.patch.object(desastrado, alvo, valor)
            troca.start()
            self.addCleanup(troca.stop)

    def test_conta_so_as_sessoes_deste_emulador(self):
        self.assertEqual(desastrado.sessoes_restantes('https://exemplo.invalid', 'Desastrado 1a2b3c'), 1)
        self.assertEqual(ServidorFalso.chamadas, [('entrar', 'conta', 'segredo'), ('sair',)])

    def test_encerra_so_a_sessao_deste_emulador(self):
        restantes, _ = desastrado.encerrar_sessao_do_app_por_api('https://exemplo.invalid', 'Desastrado 1a2b3c')
        self.assertEqual(restantes, 0)
        self.assertEqual([c for c in ServidorFalso.chamadas if c[0] == 'apagar'], [('apagar', 'a')])
        self.assertIn('b', [s['DeviceId'] for s in ServidorFalso.sessoes])

    def test_sem_achar_a_propria_sessao_depois_do_login_o_medidor_avisa(self):
        self.assertEqual(desastrado.conferir_medidor(1), [])
        for contagem in (0, None):
            (gravidade, codigo, _), = desastrado.conferir_medidor(contagem)
            self.assertEqual((gravidade, codigo), (desastrado.ATENCAO, 'medidor-de-sessoes'))


if __name__ == '__main__':
    unittest.main()
