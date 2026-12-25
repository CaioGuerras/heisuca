import unittest

import desastrado


class SessoesDoAparelho(unittest.TestCase):
    """Contar e encerrar ficam em sessoes.py (test_sessoes_tv.py); aqui, o que o relatório diz."""

    def test_sem_achar_a_propria_sessao_depois_do_login_o_medidor_avisa(self):
        self.assertEqual(desastrado.conferir_medidor(1), [])
        for contagem in (0, None):
            (gravidade, codigo, _), = desastrado.conferir_medidor(contagem)
            self.assertEqual((gravidade, codigo), (desastrado.ATENCAO, 'medidor-de-sessoes'))

    def test_fim_sem_leitura_nao_passa_por_zero_sessoes(self):
        self.assertEqual(desastrado.conferir_fim(0), [])
        for contagem, esperado in ((2, 'sessao-aberta'), (None, 'sessoes-sem-leitura')):
            (gravidade, codigo, _), = desastrado.conferir_fim(contagem)
            self.assertEqual((gravidade, codigo), (desastrado.ATENCAO, esperado))


if __name__ == '__main__':
    unittest.main()
