import unittest

from tamanhos_tv import ITENS, avaliar_inicio, avaliar_menu, caixas_do_nome, fracoes


def no(rotulo, *bounds):
    return {'text': rotulo, 'desc': '', 'bounds': bounds}


def menu(largura, altura, escala=1.0):
    """Menu com os sete itens; `escala` 1.0 = tamanho da Samsung (64 px de 1080)."""
    px = altura / 1080 * escala
    return [no(r, int(48 * px), int((150 + 76 * i) * px), int(344 * px), int((214 + 76 * i) * px))
            for i, r in enumerate(ITENS)]


class TamanhosTvTest(unittest.TestCase):
    def setUp(self):
        self.comum = fracoes(menu(1920, 1080), (1920, 1080), ITENS)

    def test_mesmo_desenho_em_outro_painel_passa(self):
        medida = fracoes(menu(1280, 720), (1280, 720), ITENS)
        self.assertEqual(avaliar_menu(self.comum, medida), [])

    def test_menu_enorme_e_acusado(self):
        medida = fracoes(menu(1920, 1080, 1.5), (1920, 1080), ITENS)
        problemas = ' | '.join(avaliar_menu(self.comum, medida))
        self.assertIn('mudou', problemas)

    def test_enorme_e_acusado_mesmo_na_tv_comum(self):
        medida = fracoes(menu(1920, 1080, 1.7), (1920, 1080), ITENS)
        self.assertTrue(any('da altura' in p for p in avaliar_menu(medida, medida)))

    def test_item_escondido_e_acusado_tambem_com_letra_grande(self):
        medida = {r: v for r, v in self.comum.items() if r != 'Ajustes'}
        self.assertEqual(avaliar_menu(self.comum, medida, 1.3), ['fora da tela: Ajustes'])

    def test_menu_que_nao_abriu_nao_passa(self):
        self.assertTrue(avaliar_menu(self.comum, {}))

    def test_inicio_compara_so_o_que_e_comum(self):
        a = {f't{i}': (0.1, i / 10, 0.3, i / 10 + 0.05) for i in range(6)}
        b = dict(a, novo=(0.5, 0.5, 0.6, 0.6))
        self.assertEqual(avaliar_inicio(a, b), [])
        maior = {r: tuple(v * 1.5 for v in m) for r, m in a.items()}
        self.assertTrue(avaliar_inicio(a, maior))
        self.assertTrue(avaliar_inicio(a, {}))

    def test_nome_da_conta_e_coberto_na_escala_da_imagem(self):
        nos = [no('Fulano', 100, 60, 300, 100), *menu(1280, 720)]
        self.assertEqual(caixas_do_nome(nos, (1280, 720), (1920, 1080)), [(150, 90, 301, 61)])


if __name__ == '__main__':
    unittest.main()
