import io
import tempfile
import json
from pathlib import Path
import unittest
from unittest.mock import patch, Mock

import tv
from tv import (
    ATENCAO,
    achado_menu_preso,
    VERDE,
    VERMELHO,
    achar_apk,
    avaliar_retorno_da_busca,
    captura_mudou,
    checar_leanback,
    checar_saude,
    classificar_geral,
    classificar_tela,
    diferenca_na_regiao,
    inspecionar_foco,
    is_tela_inteira,
    reconhecer_tela_tv,
    menu_tv_aberto,
    ITENS_MENU_TV,
    campo_abaixo_do_rotulo_tv,
    campos_login_tv,
    tamanho_do_campo_tv,
    MAPA_TECLAS_VIRTUAL_TV,
    teclado_virtual_tv_aberto,
    digitar_dpad_tv_virtual_keyboard,
    preencher_campo_tv,
    fazer_login_tv,
    verificar_inicio_vazio,
    verificar_player_preto,
    verificar_texto_pequeno,
    voltar_ao_inicio,
)
from servidor import limpar_log

PNG_HEADER = b'\x89PNG\r\n\x1a\n' + b'0' * 24


class TestTvBancada(unittest.TestCase):
    def test_inspecionar_foco_presente(self):
        nos = [
            {'text': 'Início', 'cls': 'android.view.View', 'focused': False, 'bounds': (0, 0, 100, 50)},
            {'text': 'Filme A', 'cls': 'android.widget.Button', 'focused': True, 'bounds': (100, 200, 300, 400)},
        ]
        info = inspecionar_foco(nos)
        self.assertTrue(info['visivel'])
        self.assertEqual(info['elemento'], 'Filme A')
        self.assertEqual(info['classe'], 'android.widget.Button')
        self.assertEqual(info['bounds'], [100, 200, 300, 400])

    def test_inspecionar_foco_ignora_raiz_tela_inteira(self):
        nos = [
            # Nó raiz da janela ou view que cobre 1080p
            {'text': '', 'cls': 'android.widget.FrameLayout', 'focused': True, 'bounds': (0, 0, 1920, 1080)},
            # Nó filho interno realmente focado
            {'text': 'Reproduzir', 'cls': 'android.widget.Button', 'focused': True, 'bounds': (200, 500, 400, 560)},
        ]
        info = inspecionar_foco(nos)
        self.assertTrue(info['visivel'])
        self.assertEqual(info['elemento'], 'Reproduzir')
        self.assertEqual(info['bounds'], [200, 500, 400, 560])

    def test_inspecionar_foco_apenas_raiz_focada(self):
        nos = [
            {'text': '', 'cls': 'android.widget.FrameLayout', 'focused': True, 'bounds': (0, 0, 1920, 1080)},
        ]
        info = inspecionar_foco(nos)
        self.assertFalse(info['visivel'])
        self.assertTrue(info['raiz'])
        self.assertIsNone(info['elemento'])

    def test_inspecionar_foco_ausente(self):
        nos = [
            {'text': 'Início', 'cls': 'android.view.View', 'focused': False, 'bounds': (0, 0, 100, 50)},
            {'text': 'Filme A', 'cls': 'android.widget.Button', 'focused': False, 'bounds': (100, 200, 300, 400)},
        ]
        info = inspecionar_foco(nos)
        self.assertFalse(info['visivel'])
        self.assertIsNone(info['elemento'])
        self.assertIsNone(info['bounds'])

    def test_is_tela_inteira(self):
        self.assertTrue(is_tela_inteira([0, 0, 1920, 1080]))
        self.assertTrue(is_tela_inteira([5, 5, 1915, 1075]))
        self.assertFalse(is_tela_inteira([100, 200, 400, 300]))

    def test_diferenca_na_regiao_com_pillow(self):
        try:
            from PIL import Image
            img1 = Image.new('RGB', (100, 100), color=(0, 0, 0))
            img2 = Image.new('RGB', (100, 100), color=(0, 0, 0))
            img2.putpixel((50, 50), (255, 255, 255))
            b1 = io.BytesIO()
            img1.save(b1, format='PNG')
            b2 = io.BytesIO()
            img2.save(b2, format='PNG')

            self.assertTrue(diferenca_na_regiao(b1.getvalue(), b2.getvalue(), [40, 40, 60, 60]))
            self.assertFalse(diferenca_na_regiao(b1.getvalue(), b2.getvalue(), [0, 0, 20, 20]))
        except ImportError:
            pass

    def test_captura_mudou(self):
        try:
            from PIL import Image
            img1 = Image.new('RGB', (100, 100), color=(0, 0, 0))
            img2 = Image.new('RGB', (100, 100), color=(255, 255, 255))
            b1 = io.BytesIO()
            img1.save(b1, format='PNG')
            b2 = io.BytesIO()
            img2.save(b2, format='PNG')

            self.assertFalse(captura_mudou(b1.getvalue(), b1.getvalue()))
            self.assertTrue(captura_mudou(b1.getvalue(), b2.getvalue()))
        except ImportError:
            pass

    def test_verificar_texto_pequeno(self):
        nos = [
            {'text': 'Texto minúsculo', 'bounds': (0, 0, 100, 12)},
            {'text': 'Texto normal', 'bounds': (0, 0, 100, 24)},
            {'text': '·', 'bounds': (0, 0, 10, 8)},
        ]
        pequenos = verificar_texto_pequeno(nos, altura_minima=18)
        self.assertEqual(len(pequenos), 1)
        self.assertEqual(pequenos[0]['texto'], 'Texto minúsculo')
        self.assertEqual(pequenos[0]['altura'], 12)

    def test_classificar_tela_criterios_completos(self):
        self.assertEqual(classificar_tela([]), VERDE)
        self.assertEqual(classificar_tela([{'gravidade': ATENCAO, 'codigo': 'foco-invisivel'}]), ATENCAO)
        self.assertEqual(classificar_tela([
            {'gravidade': ATENCAO, 'codigo': 'foco-invisivel'},
            {'gravidade': VERMELHO, 'codigo': 'player-preto'},
        ]), VERMELHO)
        # Se captura não mudou ou elementos esperados não apareceram, é ATENCAO (toque obrigatório)
        self.assertEqual(classificar_tela([], cap_mudou=False), ATENCAO)
        self.assertEqual(classificar_tela([], elementos_presentes=False), ATENCAO)
        # Achados críticos forçam VERMELHO
        self.assertEqual(classificar_tela([{'gravidade': VERMELHO, 'codigo': 'crash'}]), VERMELHO)

    def test_classificar_geral(self):
        telas_verdes = [
            {'nome': 'inicio', 'estado': VERDE, 'achados': []},
            {'nome': 'filme', 'estado': VERDE, 'achados': []},
        ]
        self.assertEqual(classificar_geral(telas_verdes, []), VERDE)

        telas_com_atencao = [
            {'nome': 'inicio', 'estado': ATENCAO, 'achados': [{'gravidade': ATENCAO}]},
            {'nome': 'filme', 'estado': VERDE, 'achados': []},
        ]
        self.assertEqual(classificar_geral(telas_com_atencao, []), ATENCAO)

        telas_com_vermelho = [
            {'nome': 'inicio', 'estado': ATENCAO, 'achados': [{'gravidade': ATENCAO}]},
            {'nome': 'player', 'estado': VERMELHO, 'achados': [{'gravidade': VERMELHO}]},
        ]
        self.assertEqual(classificar_geral(telas_com_vermelho, []), VERMELHO)

    @patch('tv.texto')
    def test_checar_leanback(self, mock_texto):
        mock_texto.return_value = 'true\n'
        self.assertTrue(checar_leanback())

        mock_texto.return_value = 'false\n'
        self.assertFalse(checar_leanback())

    def test_reconhecer_tela_tv(self):
        nos_login = [
            {'text': 'Iniciar sessão', 'cls': 'android.widget.Button'},
            {'text': '', 'cls': 'android.widget.EditText'},
        ]
        self.assertEqual(reconhecer_tela_tv(nos_login), 'login')

        nos_login_en = [
            {'text': 'Sign in', 'cls': 'android.widget.Button'},
            {'text': '', 'cls': 'android.widget.EditText'},
        ]
        self.assertEqual(reconhecer_tela_tv(nos_login_en), 'login')

        nos_login_campos = [
            {'text': 'Server', 'cls': 'android.widget.TextView'},
            {'text': '', 'cls': 'android.widget.EditText'},
            {'text': 'Username', 'cls': 'android.widget.TextView'},
            {'text': '', 'cls': 'android.widget.EditText'},
        ]
        self.assertEqual(reconhecer_tela_tv(nos_login_campos), 'login')

        # TV Heisuca com FocusableTextField: antes do foco, o campo tem readOnly: true (android.view.View)
        nos_login_tv = [
            {'text': 'SERVIDOR', 'cls': 'android.view.View', 'bounds': (40, 200, 200, 240), 'centro': (120, 220)},
            {'text': '', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 250, 600, 320), 'centro': (320, 285)},
            {'text': 'USUÁRIO', 'cls': 'android.view.View', 'bounds': (40, 340, 200, 380), 'centro': (120, 360)},
            {'text': '', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 390, 600, 460), 'centro': (320, 425)},
            {'text': 'SENHA', 'cls': 'android.view.View', 'bounds': (40, 480, 200, 520), 'centro': (120, 500)},
            {'text': '', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 530, 600, 600), 'centro': (320, 565)},
            {'desc': 'Iniciar sessão', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 620, 600, 690), 'centro': (320, 655)},
        ]
        self.assertEqual(reconhecer_tela_tv(nos_login_tv), 'login')

        nos_inicio = [
            {'text': 'Início', 'cls': 'android.widget.TextView'},
            {'text': 'Buscar', 'cls': 'android.widget.TextView'},
            {'text': 'Configurações', 'cls': 'android.widget.TextView'},
        ]
        self.assertEqual(reconhecer_tela_tv(nos_inicio), 'inicio')

        nos_inicio_en = [
            {'desc': 'Home', 'cls': 'android.view.View'},
            {'desc': 'Search', 'cls': 'android.view.View'},
            {'desc': 'Settings', 'cls': 'android.view.View'},
        ]
        self.assertEqual(reconhecer_tela_tv(nos_inicio_en), 'inicio')

        # Modelo A (30/10): destaque com Assistir/Detalhes, sem trilho lateral
        nos_modelo_a = [
            {'desc': 'EM ALTA NO BRASIL · Nº 1\nO Homem do Norte', 'cls': 'android.view.View'},
            {'desc': '▶  Assistir', 'cls': 'android.widget.Button'},
            {'desc': 'Detalhes', 'cls': 'android.widget.Button'},
        ]
        self.assertEqual(reconhecer_tela_tv(nos_modelo_a), 'inicio')
        self.assertEqual(reconhecer_tela_tv(nos_modelo_a[1:]), 'inicio')

        # Busca da TV (30/10): campo readOnly (sem EditText) e chips de filtro não contam como Início
        nos_busca = [
            {'text': 'Buscar', 'cls': 'android.view.View'},
            {'desc': 'Buscar filmes, séries, músicas...', 'cls': 'android.view.View'},
            {'text': 'Filmes', 'cls': 'android.view.View'},
            {'text': 'Séries', 'cls': 'android.view.View'},
            {'text': 'Início', 'cls': 'android.view.View'},
        ]
        self.assertEqual(reconhecer_tela_tv(nos_busca), 'busca')
        self.assertIsNotNone(avaliar_retorno_da_busca(nos_busca))
        self.assertIsNone(avaliar_retorno_da_busca(nos_modelo_a))

        # Obra já começada: o botão do destaque diz "Continuar" (23/12)
        nos_continuar = [{'desc': 'Continuar'}, {'desc': 'Favoritar'}, {'desc': 'Detalhes'}]
        self.assertEqual(reconhecer_tela_tv(nos_continuar), 'inicio')

        self.assertIsNone(reconhecer_tela_tv([{'text': 'Outra tela'}]))
        self.assertIsNone(reconhecer_tela_tv([{'desc': '▶  Assistir'}, {'desc': 'Episódios'}]))

    def test_campos_login_tv_focusable_text_field(self):
        nos = [
            {'text': 'SERVIDOR', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 200, 200, 240), 'centro': (120, 220)},
            {'text': 'https://teste.com', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 250, 600, 320), 'centro': (320, 285)},
            {'text': 'USUÁRIO', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 340, 200, 380), 'centro': (120, 360)},
            {'text': 'admin', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 390, 600, 460), 'centro': (320, 425)},
            {'text': 'SENHA', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 480, 200, 520), 'centro': (120, 500)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 530, 600, 600), 'centro': (320, 565)},
            {'text': '', 'desc': 'Iniciar sessão', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 620, 600, 690), 'centro': (320, 655)},
        ]
        self.assertEqual(tamanho_do_campo_tv(nos, 'SERVIDOR'), len('https://teste.com'))
        self.assertEqual(tamanho_do_campo_tv(nos, 'USUÁRIO'), len('admin'))
        self.assertEqual(tamanho_do_campo_tv(nos, 'SENHA'), 0)
        campos = campos_login_tv(nos)
        self.assertEqual(campos['servidor']['centro'], (320, 285))
        self.assertEqual(campos['usuario']['centro'], (320, 425))
        self.assertEqual(campos['senha']['centro'], (320, 565))
        self.assertIsNotNone(campos['botao'])

        # Nós com valor em desc (estrutura gerada pelo AccessibilityBridge do Flutter em FocusableTextField readOnly)
        nos_desc = [
            {'text': 'SERVIDOR', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 200, 200, 240), 'centro': (120, 220)},
            {'text': '', 'desc': 'http://10.0.2.2:8096', 'hint': '', 'cls': 'android.view.View', 'enabled': True, 'bounds': (40, 250, 600, 320), 'centro': (320, 285)},
            {'text': 'USUÁRIO', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 340, 200, 380), 'centro': (120, 360)},
            {'text': '', 'desc': 'teste-sem-senha', 'hint': '', 'cls': 'android.view.View', 'enabled': True, 'bounds': (40, 390, 600, 460), 'centro': (320, 425)},
            {'text': 'SENHA', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 480, 200, 520), 'centro': (120, 500)},
            {'text': '', 'desc': '••••••••', 'hint': '', 'cls': 'android.view.View', 'enabled': True, 'bounds': (40, 530, 600, 600), 'centro': (320, 565)},
        ]
        self.assertEqual(tamanho_do_campo_tv(nos_desc, 'SERVIDOR'), len('http://10.0.2.2:8096'))
        self.assertEqual(tamanho_do_campo_tv(nos_desc, 'USUÁRIO'), len('teste-sem-senha'))
        self.assertEqual(tamanho_do_campo_tv(nos_desc, 'SENHA'), 0)  # placeholder de senha não conta como texto digitado

    def test_teclado_virtual_tv_aberto(self):
        nos_teclado = [
            {'text': 'Space', 'desc': '', 'hint': '', 'cls': 'android.view.View'},
            {'text': 'Del', 'desc': '', 'hint': '', 'cls': 'android.view.View'},
            {'text': 'Shift', 'desc': '', 'hint': '', 'cls': 'android.view.View'},
        ]
        self.assertTrue(teclado_virtual_tv_aberto(nos_teclado))
        self.assertFalse(teclado_virtual_tv_aberto([{'text': 'Início'}]))
        self.assertFalse(teclado_virtual_tv_aberto([]))

    def test_digitar_dpad_tv_virtual_keyboard(self):
        chamadas = []
        with patch('tv.dpad_up', lambda *a: chamadas.append('up')), \
             patch('tv.dpad_down', lambda *a: chamadas.append('down')), \
             patch('tv.dpad_left', lambda *a: chamadas.append('left')), \
             patch('tv.dpad_right', lambda *a: chamadas.append('right')), \
             patch('tv.dpad_center', lambda *a: chamadas.append('center')), \
             patch('tv.back', lambda *a: chamadas.append('back')), \
             patch('tv.adb', lambda *a: chamadas.append(('adb', a))):
            ok = digitar_dpad_tv_virtual_keyboard('ab')
            self.assertTrue(ok)
            self.assertIn('center', chamadas)
            self.assertIn('back', chamadas)
            # K4a: Tirar os keyevent 66 do fim de digitar_dpad_tv_virtual_keyboard
            self.assertNotIn(('adb', ('shell', 'input', 'keyevent', '66')), chamadas)

    def test_preencher_campo_tv_k3(self):
        chamadas = []
        nos_vazio = [
            {'text': 'SERVIDOR', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 200, 200, 240), 'centro': (120, 220)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'enabled': True, 'bounds': (40, 250, 600, 320), 'centro': (320, 285)},
        ]
        nos_preenchido = [
            {'text': 'SERVIDOR', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 200, 200, 240), 'centro': (120, 220)},
            {'text': 'http://10.0.2.2:8096', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'enabled': True, 'bounds': (40, 250, 600, 320), 'centro': (320, 285)},
        ]
        dumps = [nos_vazio, nos_preenchido]

        with patch('tv.dump_tv', side_effect=lambda: dumps.pop(0) if dumps else nos_preenchido), \
             patch('tv.fechar_teclado'), \
             patch('tv.tocar', lambda no: chamadas.append(('tocar', no['centro']))), \
             patch('tv.dpad_center', lambda *a: chamadas.append('dpad_center')), \
             patch('tv.apagar_campo'), \
             patch('tv.digitar', lambda txt: chamadas.append(('digitar', txt))), \
             patch('tv.adb', lambda *a: chamadas.append(('adb', a))), \
             patch('time.sleep'):
            res = preencher_campo_tv('SERVIDOR', 'http://10.0.2.2:8096')
            self.assertTrue(res)
            self.assertIn(('tocar', (320, 285)), chamadas)
            self.assertIn('dpad_center', chamadas)
            self.assertIn(('digitar', 'http://10.0.2.2:8096'), chamadas)

    def test_preencher_campo_tv_k4_sem_keyevent_66(self):
        chamadas = []
        nos_login = [
            {'text': 'SERVIDOR', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 200, 200, 240), 'centro': (120, 220)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 250, 600, 320), 'centro': (320, 285)},
            {'text': 'USUÁRIO', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 340, 200, 380), 'centro': (120, 360)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 390, 600, 460), 'centro': (320, 425)},
            {'text': 'SENHA', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 480, 200, 520), 'centro': (120, 500)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 530, 600, 600), 'centro': (320, 565)},
            {'text': '', 'desc': 'Iniciar sessão', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 620, 600, 690), 'centro': (320, 655)},
        ]
        nos_login_preenchido = [
            {'text': 'SERVIDOR', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 200, 200, 240), 'centro': (120, 220)},
            {'text': 'http://10.0.2.2:8096', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 250, 600, 320), 'centro': (320, 285)},
            {'text': 'USUÁRIO', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 340, 200, 380), 'centro': (120, 360)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 390, 600, 460), 'centro': (320, 425)},
            {'text': 'SENHA', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 480, 200, 520), 'centro': (120, 500)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 530, 600, 600), 'centro': (320, 565)},
            {'text': '', 'desc': 'Iniciar sessão', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 620, 600, 690), 'centro': (320, 655)},
        ]
        dumps = [nos_login, nos_login_preenchido]

        with patch('tv.dump_tv', side_effect=lambda: dumps.pop(0) if dumps else nos_login_preenchido), \
             patch('tv.fechar_teclado'), \
             patch('tv.tocar', lambda no: chamadas.append(('tocar', no['centro']))), \
             patch('tv.dpad_center', lambda *a: chamadas.append('dpad_center')), \
             patch('tv.apagar_campo'), \
             patch('tv.digitar', lambda txt: chamadas.append(('digitar', txt))), \
             patch('tv.adb', lambda *a: chamadas.append(('adb', a))), \
             patch('time.sleep'):
            res = preencher_campo_tv('SERVIDOR', 'http://10.0.2.2:8096')
            self.assertTrue(res)
            # K4a/K4c: preencher_campo_tv NUNCA deve chamar keyevent 66
            self.assertNotIn(('adb', ('shell', 'input', 'keyevent', '66')), chamadas)

    def test_preencher_campo_tv_senha_vazia_preserva_foco_e_nao_abre_teclado(self):
        chamadas = []
        nos_login = [
            {'text': 'SENHA', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 480, 200, 520), 'centro': (120, 500)},
            {'text': '', 'desc': '', 'hint': '••••••••', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 530, 600, 600), 'centro': (320, 565)},
        ]
        with patch('tv.dump_tv', return_value=nos_login), \
             patch('tv.fechar_teclado'), \
             patch('tv.tocar', lambda no: chamadas.append(('tocar', no))), \
             patch('tv.dpad_center', lambda *a: chamadas.append('dpad_center')), \
             patch('tv.back', lambda *a: chamadas.append('back')), \
             patch('time.sleep'):
            res = preencher_campo_tv('SENHA', '')
            self.assertTrue(res)
            # Para senha vazia que já está sem texto, não deve abrir overlay virtual nem dar back indevido
            self.assertNotIn('dpad_center', chamadas)
            self.assertNotIn('back', chamadas)
            self.assertEqual([c for c in chamadas if c[0] == 'tocar'], [])

    def test_preencher_campo_tv_para_quando_inicio(self):
        chamadas = []
        nos_inicio = [
            {'text': '', 'desc': 'EM ALTA NO BRASIL · Nº 1\nO Homem do Norte', 'hint': '', 'cls': 'android.view.View', 'bounds': (48, 390, 400, 420), 'centro': (224, 405)},
            {'text': '', 'desc': '▶  Assistir', 'hint': '', 'cls': 'android.widget.Button', 'bounds': (42, 736, 270, 810), 'centro': (156, 773)},
            {'text': '', 'desc': 'Detalhes', 'hint': '', 'cls': 'android.widget.Button', 'bounds': (288, 740, 478, 808), 'centro': (383, 774)},
        ]
        with patch('tv.dump_tv', return_value=nos_inicio), \
             patch('tv.fechar_teclado'), \
             patch('tv.tocar', lambda no: chamadas.append(('tocar', no))), \
             patch('tv.dpad_center', lambda *a: chamadas.append('dpad_center')), \
             patch('tv.apagar_campo', lambda: chamadas.append('apagar_campo')), \
             patch('tv.digitar', lambda txt: chamadas.append(('digitar', txt))), \
             patch('tv.adb', lambda *a: chamadas.append(('adb', a))), \
             patch('time.sleep'):
            res = preencher_campo_tv('USUÁRIO', 'teste-sem-senha')
            # K4b/K4c: se a tela já é inicio, considera sucesso e não manda nenhuma tecla
            self.assertTrue(res)
            self.assertEqual(chamadas, [])

    def test_fazer_login_tv_reconhece_inicio_durante_preenchimento(self):
        chamadas = []
        nos_inicio = [
            {'text': '', 'desc': 'EM ALTA NO BRASIL · Nº 1\nO Homem do Norte', 'hint': '', 'cls': 'android.view.View', 'bounds': (48, 390, 400, 420), 'centro': (224, 405)},
            {'text': '', 'desc': '▶  Assistir', 'hint': '', 'cls': 'android.widget.Button', 'bounds': (42, 736, 270, 810), 'centro': (156, 773)},
            {'text': '', 'desc': 'Detalhes', 'hint': '', 'cls': 'android.widget.Button', 'bounds': (288, 740, 478, 808), 'centro': (383, 774)},
        ]
        with patch('tv.dump_tv', return_value=nos_inicio), \
             patch('tv.fechar_teclado'), \
             patch('time.sleep'):
            # Se o app já está na tela Início, fazer_login_tv retorna True imediatamente
            self.assertTrue(fazer_login_tv('http://10.0.2.2:8096', 'teste-sem-senha'))

    def test_fazer_login_tv_para_quando_inicio_apos_usuario(self):
        # Simula transição para Início logo após USUÁRIO: SENHA e botão não devem ser acionados
        nos_login = [
            {'text': 'SERVIDOR', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 200, 200, 240), 'centro': (120, 220)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 250, 600, 320), 'centro': (320, 285)},
            {'text': 'USUÁRIO', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 340, 200, 380), 'centro': (120, 360)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 390, 600, 460), 'centro': (320, 425)},
            {'desc': 'Iniciar sessão', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 620, 600, 690), 'centro': (320, 655)},
        ]
        nos_inicio = [
            {'text': '', 'desc': 'EM ALTA NO BRASIL · Nº 1\nO Homem do Norte', 'hint': '', 'cls': 'android.view.View', 'bounds': (48, 390, 400, 420), 'centro': (224, 405)},
            {'text': '', 'desc': '▶  Assistir', 'hint': '', 'cls': 'android.widget.Button', 'bounds': (42, 736, 270, 810), 'centro': (156, 773)},
            {'text': '', 'desc': 'Detalhes', 'hint': '', 'cls': 'android.widget.Button', 'bounds': (288, 740, 478, 808), 'centro': (383, 774)},
        ]
        dumps = [nos_login, nos_login, nos_login, nos_inicio]
        preenchidos = []

        def mock_preencher(rotulo, valor, registrar=None):
            preenchidos.append(rotulo)
            return True

        with patch('tv.dump_tv', side_effect=lambda: dumps.pop(0) if dumps else nos_inicio), \
             patch('tv.preencher_campo_tv', side_effect=mock_preencher), \
             patch('tv.fechar_teclado'), \
             patch('tv.tocar', lambda botao: self.fail("Não deveria tocar no botão")), \
             patch('time.sleep'):
            res = fazer_login_tv('http://10.0.2.2:8096', 'teste-sem-senha')
            self.assertTrue(res)
            # Preencheu SERVIDOR e USUÁRIO, mas parou ao detectar Início antes de SENHA
            self.assertEqual(preenchidos, ['SERVIDOR', 'USUÁRIO'])

    def test_fazer_login_tv_envio_via_senha_sem_dpad_center_no_botao(self):
        # K5a/K5d: Envio do login NÃO usa DPAD_CENTER sobre o botão nem toca no botão
        nos_login = [
            {'text': 'SERVIDOR', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 200, 200, 240), 'centro': (120, 220)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 250, 600, 320), 'centro': (320, 285)},
            {'text': 'USUÁRIO', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 340, 200, 380), 'centro': (120, 360)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 390, 600, 460), 'centro': (320, 425)},
            {'text': 'SENHA', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 480, 200, 520), 'centro': (120, 500)},
            {'text': '', 'desc': '', 'hint': '••••••••', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 530, 600, 600), 'centro': (320, 565)},
            {'text': '', 'desc': 'Iniciar sessão', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 620, 600, 690), 'centro': (320, 655)},
        ]
        nos_inicio = [
            {'text': '', 'desc': 'EM ALTA NO BRASIL · Nº 1\nO Homem do Norte', 'hint': '', 'cls': 'android.view.View', 'bounds': (48, 390, 400, 420), 'centro': (224, 405)},
            {'text': '', 'desc': '▶  Assistir', 'hint': '', 'cls': 'android.widget.Button', 'bounds': (42, 736, 270, 810), 'centro': (156, 773)},
            {'text': '', 'desc': 'Detalhes', 'hint': '', 'cls': 'android.widget.Button', 'bounds': (288, 740, 478, 808), 'centro': (383, 774)},
        ]
        # Sequência de dumps: detecção, servidor, usuário, pós-preenchimento, abertura overlay, envio, início
        dumps = [nos_login, nos_login, nos_login, nos_login, nos_login, nos_login, nos_login, nos_inicio]
        chamadas_tocar = []

        with patch('tv.dump_tv', side_effect=lambda: dumps.pop(0) if dumps else nos_inicio), \
             patch('tv.preencher_campo_tv', return_value=True), \
             patch('tv.fechar_teclado'), \
             patch('tv.tocar', lambda no: chamadas_tocar.append(no['centro'])), \
             patch('time.sleep'):
            res = fazer_login_tv('http://10.0.2.2:8096', 'teste-sem-senha')
            self.assertTrue(res)
            # K5a/K5d: NÃO deve tocar no botão Iniciar sessão (320, 655)
            self.assertNotIn((320, 655), chamadas_tocar)

    def test_fazer_login_tv_espera_aborta_ao_ver_overlay(self):
        # K5c/K5d: Na espera do Início, se o dump mostrar o overlay do teclado, aborta na hora
        nos_login = [
            {'text': 'SERVIDOR', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 200, 200, 240), 'centro': (120, 220)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 250, 600, 320), 'centro': (320, 285)},
            {'text': 'USUÁRIO', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 340, 200, 380), 'centro': (120, 360)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 390, 600, 460), 'centro': (320, 425)},
            {'text': 'SENHA', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 480, 200, 520), 'centro': (120, 500)},
            {'text': '', 'desc': '', 'hint': '••••••••', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 530, 600, 600), 'centro': (320, 565)},
            {'text': '', 'desc': 'Iniciar sessão', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 620, 600, 690), 'centro': (320, 655)},
        ]
        nos_overlay = [
            {'text': 'Space', 'desc': '', 'hint': '', 'cls': 'android.view.View'},
            {'text': 'Del', 'desc': '', 'hint': '', 'cls': 'android.view.View'},
            {'text': 'Shift', 'desc': '', 'hint': '', 'cls': 'android.view.View'},
        ]
        # Após a etapa de preenchimento, o dump retorna o overlay do teclado aberto durante a espera do início
        # 1: detecção de login, 2: servidor, 3: usuário, 4: senha, 5: pós-preenchimento
        dumps = [nos_login, nos_login, nos_login, nos_login, nos_login, nos_login, nos_login, nos_overlay]
        contagem_dumps = [0]

        def mock_dump():
            contagem_dumps[0] += 1
            if dumps:
                return dumps.pop(0)
            return nos_overlay

        with patch('tv.dump_tv', side_effect=mock_dump), \
             patch('tv.preencher_campo_tv', return_value=True), \
             patch('tv.fechar_teclado'), \
             patch('tv.tocar'), \
             patch('tv.dpad_center'), \
             patch('time.sleep'):
            res = fazer_login_tv('http://10.0.2.2:8096', 'teste-sem-senha')
            self.assertFalse(res)
            # K5c/K5d: Deve abortar na hora ao ver o overlay, sem fazer as 35 esperas da transição
            self.assertLess(contagem_dumps[0], 15)

    def test_fazer_login_tv_limpa_senha_se_nao_vazia(self):
        # K5b: Antes de enviar, confere se SENHA está vazia. Se tiver caractere, apaga pelo overlay (Limpar).
        nos_login_com_senha_preenchida = [
            {'text': 'SERVIDOR', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 200, 200, 240), 'centro': (120, 220)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 250, 600, 320), 'centro': (320, 285)},
            {'text': 'USUÁRIO', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 340, 200, 380), 'centro': (120, 360)},
            {'text': '', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 390, 600, 460), 'centro': (320, 425)},
            {'text': 'SENHA', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 480, 200, 520), 'centro': (120, 500)},
            {'text': '•', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'enabled': True, 'bounds': (40, 530, 600, 600), 'centro': (320, 565)},
            {'text': '', 'desc': 'Iniciar sessão', 'hint': '', 'cls': 'android.view.View', 'clickable': True, 'bounds': (40, 620, 600, 690), 'centro': (320, 655)},
        ]
        nos_overlay_com_senha = [
            {'text': 'Space', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (0, 0, 50, 50), 'centro': (25, 25)},
            {'text': 'Del', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (50, 0, 100, 50), 'centro': (75, 25)},
            {'text': 'Shift', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (100, 0, 150, 50), 'centro': (125, 25)},
            {'text': 'Limpar', 'desc': 'Limpar', 'hint': '', 'cls': 'android.view.View', 'bounds': (500, 500, 600, 600), 'centro': (550, 550)},
            {'text': '•', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (40, 530, 600, 600), 'centro': (320, 565)},
        ]
        nos_overlay_limpo = [
            {'text': 'Space', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (0, 0, 50, 50), 'centro': (25, 25)},
            {'text': 'Del', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (50, 0, 100, 50), 'centro': (75, 25)},
            {'text': 'Shift', 'desc': '', 'hint': '', 'cls': 'android.view.View', 'bounds': (100, 0, 150, 50), 'centro': (125, 25)},
            {'text': 'Limpar', 'desc': 'Limpar', 'hint': '', 'cls': 'android.view.View', 'bounds': (500, 500, 600, 600), 'centro': (550, 550)},
        ]
        nos_inicio = [
            {'text': '', 'desc': 'EM ALTA NO BRASIL · Nº 1\nO Homem do Norte', 'hint': '', 'cls': 'android.view.View', 'bounds': (48, 390, 400, 420), 'centro': (224, 405)},
            {'text': '', 'desc': '▶  Assistir', 'hint': '', 'cls': 'android.widget.Button', 'bounds': (42, 736, 270, 810), 'centro': (156, 773)},
            {'text': '', 'desc': 'Detalhes', 'hint': '', 'cls': 'android.widget.Button', 'bounds': (288, 740, 478, 808), 'centro': (383, 774)},
        ]
        dumps = [
            nos_login_com_senha_preenchida,  # detecção
            nos_login_com_senha_preenchida,  # servidor
            nos_login_com_senha_preenchida,  # usuário
            nos_login_com_senha_preenchida,  # senha detectada com caractere
            nos_overlay_com_senha,           # overlay aberto mostrando caractere na senha
            nos_overlay_limpo,               # dump dentro de limpar_overlay_teclado_tv
            nos_overlay_limpo,               # dump após limpar
            nos_inicio,                      # início
        ]
        chamadas_tocar = []

        with patch('tv.dump_tv', side_effect=lambda: dumps.pop(0) if dumps else nos_inicio), \
             patch('tv.preencher_campo_tv', return_value=True), \
             patch('tv.fechar_teclado'), \
             patch('tv.tocar', lambda no: chamadas_tocar.append(no['centro'])), \
             patch('time.sleep'):
            res = fazer_login_tv('http://10.0.2.2:8096', 'teste-sem-senha')
            self.assertTrue(res)
            # K5b: Tecla Limpar (550, 550) deve ter sido acionada
            self.assertIn((550, 550), chamadas_tocar)

    def test_reconhecer_tela_tv_iniciando_sessao_e_inicio_vazio(self):
        # Durante o envio, botão fica 'Iniciando sessão...'
        nos_carregando = [
            {'text': 'SERVIDOR', 'cls': 'android.view.View'},
            {'text': 'Iniciando sessão...', 'cls': 'android.view.View'},
        ]
        self.assertEqual(reconhecer_tela_tv(nos_carregando), 'login')

        # Início modelo A com conta nova sem itens
        nos_inicio_vazio = [
            {'text': 'HEISUCA', 'cls': 'android.view.View'},
            {'text': 'Continuar assistindo', 'cls': 'android.view.View'},
            {'text': 'Nenhum item em andamento', 'cls': 'android.view.View'},
        ]
        self.assertEqual(reconhecer_tela_tv(nos_inicio_vazio), 'inicio')

    def test_retorno_da_busca_exige_inicio(self):
        # 47df8a9: o BACK saía da Busca, mas a bancada não conferia e o passo seguinte falhava às cegas.
        inicio = [{'desc': '▶  Assistir', 'cls': 'android.widget.Button'}, {'desc': 'Detalhes', 'cls': 'android.widget.Button'}]
        self.assertIsNone(avaliar_retorno_da_busca(inicio))
        busca = [{'hint': 'Buscar', 'cls': 'android.widget.EditText', 'focused': True}, {'text': 'Filmes'}]
        achado = avaliar_retorno_da_busca(busca)
        self.assertEqual(achado['gravidade'], 'vermelho')
        self.assertEqual(achado['codigo'], 'busca-presa')
        self.assertEqual(avaliar_retorno_da_busca([])['codigo'], 'busca-presa')

    @patch('tv.back')
    @patch('tv.dump_tv')
    def test_voltar_ao_inicio_um_back_por_vez(self, mock_dump, mock_back):
        inicio = [{'desc': 'Detalhes'}, {'desc': '▶  Assistir'}]
        busca = [{'cls': 'android.widget.EditText', 'hint': 'Buscar filmes, séries'}]
        # Busca: o 1º BACK só fecha o teclado (a tela continua na Busca); o 2º volta ao Início.
        mock_dump.side_effect = [busca, busca, inicio]
        nos, backs = voltar_ao_inicio()
        self.assertEqual(nos, inicio)
        self.assertEqual(backs, 2)
        self.assertEqual(mock_back.call_count, 2)

    @patch('tv.back')
    @patch('tv.dump_tv')
    def test_voltar_ao_inicio_nao_da_back_no_inicio(self, mock_dump, mock_back):
        # BACK no Início fecha o app (androidtv, 30/10).
        mock_dump.return_value = [{'desc': 'Detalhes'}, {'desc': '▶  Assistir'}]
        _, backs = voltar_ao_inicio()
        self.assertEqual(backs, 0)
        mock_back.assert_not_called()

    @patch('tv.time.sleep')
    @patch('tv.back')
    @patch('tv.dump_tv')
    def test_voltar_ao_inicio_rele_tela_nao_reconhecida(self, mock_dump, mock_back, _sleep):
        # Google TV, 31/10: leitura no meio da transição não reconhece o Início; o BACK seguinte fecharia o app.
        inicio = [{'desc': 'Detalhes'}, {'desc': '▶  Assistir'}]
        busca = [{'cls': 'android.widget.EditText', 'hint': 'Buscar filmes, séries'}]
        mock_dump.side_effect = [busca, busca, [], inicio]
        nos, backs = voltar_ao_inicio()
        self.assertEqual(nos, inicio)
        self.assertEqual(backs, 2)

    @patch('tv.time.sleep')
    @patch('tv.back')
    @patch('tv.dump_tv')
    def test_voltar_ao_inicio_respeita_limite(self, mock_dump, mock_back, _sleep):
        mock_dump.return_value = [{'text': 'Outra tela'}]
        _, backs = voltar_ao_inicio(max_backs=3)
        self.assertEqual(backs, 3)
        self.assertEqual(mock_back.call_count, 3)

    def test_menu_tv_aberto(self):
        menu = [{'desc': 'Família\nTrocar perfil'}] + [{'desc': d} for d in ITENS_MENU_TV]
        self.assertTrue(menu_tv_aberto(menu))
        # Trilho (25/11): os destinos sem "Trocar perfil" já são o menu; as pílulas de biblioteca do Explorar, não.
        self.assertTrue(menu_tv_aberto(menu[1:]))
        self.assertFalse(menu_tv_aberto([{'desc': d} for d in ('Animes', 'Filmes', 'Séries', 'Não vistos')]))

    def test_achado_menu_preso(self):
        menu = [{'desc': 'Claudia\nTrocar perfil'}] + [{'desc': d} for d in ITENS_MENU_TV]
        achado = achado_menu_preso(menu, 'Buscar')
        self.assertEqual(achado['gravidade'], VERMELHO)
        self.assertEqual(achado['codigo'], 'menu-preso')
        self.assertIsNone(achado_menu_preso([{'text': 'Buscar'}, {'text': 'Digite o título'}], 'Buscar'))

    def _percorrer_destaque(self, alvo, partida, botoes):
        """Destaque de mentira: `botoes` lado a lado e uma fileira embaixo; devolve (chegou, foco final)."""
        foco = {'em': partida}

        def lado(passo):
            if foco['em'] in botoes:
                i = botoes.index(foco['em']) + passo
                foco['em'] = botoes[max(0, min(len(botoes) - 1, i))]

        def subir():
            foco['em'] = botoes[0]

        with patch('tv.dump_tv', return_value=[]), \
                patch('tv.inspecionar_foco', side_effect=lambda nos: {'texto': foco['em']}), \
                patch('tv.dpad_left', side_effect=lambda *a, **k: lado(-1)), \
                patch('tv.dpad_right', side_effect=lambda *a, **k: lado(1)), \
                patch('tv.dpad_up', side_effect=lambda *a, **k: subir()):
            return tv.focar_destaque_tv(alvo), foco['em']

    def test_focar_destaque_com_tres_botoes(self):
        for tocar in ('Assistir', 'Continuar'):
            botoes = [tocar, 'Favoritar', 'Detalhes']
            for partida in botoes + ['Filme A, 42 minutos restantes', 'Continuar assistindo']:
                with self.subTest(tocar=tocar, partida=partida):
                    self.assertEqual(self._percorrer_destaque('detalhes', partida, botoes), (True, 'Detalhes'))
                    self.assertEqual(self._percorrer_destaque('assistir', partida, botoes), (True, tocar))

    def test_inicio_com_continuar_no_destaque_nao_e_vazio(self):
        nos = [{'desc': 'Continuar', 'centro': (180, 520), 'bounds': (96, 490, 300, 550)},
               {'desc': 'Detalhes', 'centro': (420, 520), 'bounds': (390, 490, 450, 550)},
               {'desc': 'Nenhum item em andamento', 'centro': (400, 700), 'bounds': (96, 680, 700, 720)}]
        self.assertFalse(verificar_inicio_vazio(nos))

    def test_verificar_inicio_vazio(self):
        nos_vazio = [
            # Trilho lateral esquerdo
            {'text': 'Início', 'bounds': (0, 100, 150, 150), 'centro': (75, 125)},
            {'text': 'Buscar', 'bounds': (0, 160, 150, 210), 'centro': (75, 185)},
        ]
        self.assertTrue(verificar_inicio_vazio(nos_vazio))

        nos_nenhum_conteudo = [
            {'text': 'Início', 'bounds': (0, 100, 150, 150), 'centro': (75, 125)},
            {'text': 'Nenhum conteúdo disponível', 'bounds': (600, 500, 1300, 560), 'centro': (950, 530)},
            {'text': 'Adicione filmes e séries às suas bibliotecas', 'bounds': (600, 570, 1300, 620), 'centro': (950, 595)},
        ]
        self.assertTrue(verificar_inicio_vazio(nos_nenhum_conteudo))

        nos_nenhum_conteudo_en = [
            {'desc': 'Home', 'bounds': (0, 100, 150, 150), 'centro': (75, 125)},
            {'text': 'No content available', 'bounds': (600, 500, 1300, 560), 'centro': (950, 530)},
        ]
        self.assertTrue(verificar_inicio_vazio(nos_nenhum_conteudo_en))

        nos_com_linhas = [
            # Trilho lateral
            {'text': 'Início', 'bounds': (0, 100, 150, 150), 'centro': (75, 125)},
            # Conteúdo na área central (x >= 200)
            {'text': 'Continuar assistindo', 'bounds': (220, 100, 600, 150), 'centro': (410, 125), 'clickable': False},
            {'text': 'Filme A', 'bounds': (220, 160, 420, 460), 'centro': (320, 310), 'clickable': True, 'focusable': True},
        ]
        self.assertFalse(verificar_inicio_vazio(nos_com_linhas))

        # Modelo A (30/10): destaque presente + Continuar assistindo sem itens não é Início vazio
        nos_modelo_a = [
            {'text': 'EM ALTA NO BRASIL · Nº 1', 'bounds': (48, 390, 400, 420), 'centro': (224, 405)},
            {'text': '▶  Assistir', 'bounds': (42, 736, 270, 810), 'centro': (156, 773), 'focusable': True, 'focused': True},
            {'text': 'Detalhes', 'bounds': (288, 740, 478, 808), 'centro': (383, 774), 'focusable': True},
            {'text': 'Continuar assistindo', 'bounds': (48, 780, 380, 815), 'centro': (214, 797)},
            {'text': 'Nenhum item em andamento', 'bounds': (48, 930, 380, 960), 'centro': (214, 945)},
        ]
        self.assertFalse(verificar_inicio_vazio(nos_modelo_a))
        # Só a fileira vazia, sem destaque nem linhas: continua vazio
        self.assertTrue(verificar_inicio_vazio(nos_modelo_a[3:]))

    def test_tamanho_do_campo_tv(self):
        nos = [
            {'text': 'USUÁRIO', 'desc': '', 'hint': '', 'cls': 'android.widget.TextView', 'bounds': (40, 100, 200, 140), 'centro': (120, 120)},
            {'text': 'usuario_teste', 'desc': '', 'hint': '', 'cls': 'android.widget.EditText', 'bounds': (40, 150, 400, 200), 'centro': (220, 175)},
        ]
        self.assertEqual(tamanho_do_campo_tv(nos, 'USUÁRIO'), len('usuario_teste'))
        self.assertIsNone(tamanho_do_campo_tv([], 'USUÁRIO'))

    @patch('tv.texto')
    def test_checar_saude_app_fechado(self, mock_texto):
        mock_texto.return_value = 'mResumedActivity=com.android.launcher/MainActivity\n'
        erro = checar_saude([], 'Tela')
        self.assertIsNotNone(erro)
        self.assertEqual(erro['gravidade'], VERMELHO)
        self.assertEqual(erro['codigo'], 'crash')

    @patch('tv.reconhecer_anr')
    @patch('tv.texto')
    def test_checar_saude_anr(self, mock_texto, mock_anr):
        mock_anr.return_value = [{'texto': 'App parou', 'esperar': None}]
        erro = checar_saude([], 'Tela')
        self.assertIsNotNone(erro)
        self.assertEqual(erro['gravidade'], VERMELHO)
        self.assertEqual(erro['codigo'], 'anr')

    def test_achar_apk_candidatos(self):
        with patch('pathlib.Path.exists') as mock_exists:
            mock_exists.side_effect = [False, True]
            achado = achar_apk([Path('/nao/existe/a.apk'), Path('/existe/b.apk')])
            self.assertEqual(achado, Path('/existe/b.apk'))

        with patch('pathlib.Path.exists') as mock_exists:
            mock_exists.return_value = False
            self.assertIsNone(achar_apk([Path('/nao/existe/a.apk')]))

    def test_sanitizacao_relatorio(self):
        servidor = 'https://jellyfin.segredo.org:8096'
        contas = ['admin_secreto', 'teste-sem-senha']
        relatorio = {
            'perfil': 'androidtv',
            'estado': 'verde',
            'motivo': 'Conectado em https://jellyfin.segredo.org:8096 com o usuário admin_secreto',
            'telas': []
        }
        json_limpo = limpar_log(json.dumps(relatorio), contas, servidor)
        self.assertNotIn('jellyfin.segredo.org', json_limpo)
        self.assertNotIn('admin_secreto', json_limpo)
        self.assertIn('[endereço omitido]', json_limpo)
        self.assertIn('[conta omitida]', json_limpo)

    @patch('tv.checar_leanback')
    def test_percorrer_tv_sem_leanback(self, mock_leanback):
        mock_leanback.return_value = False
        res = tv.percorrer_tv('http://teste:8096', perfil='firetv-11')
        self.assertEqual(res['estado'], VERMELHO)
        self.assertEqual(res['achados'][0]['codigo'], 'sem-leanback')

    @patch('tv.percorrer_tv')
    @patch('tv.abrir_conta')
    def test_main_percorre_com_a_conta_do_ci_e_nao_publica_nome_nem_senha(self, mock_abrir, mock_percorrer):
        cliente = Mock()
        mock_abrir.return_value = (cliente, {'Id': 'x'})
        mock_percorrer.return_value = {'perfil': 'googletv-36', 'estado': VERDE, 'telas': ['conta-ci', 'segredo-ci'],
                                       'achados': []}
        ambiente = {'HEISUCA_TESTE_SERVIDOR': 'http://teste:8096'}
        with tempfile.TemporaryDirectory() as pasta, patch.dict('os.environ', ambiente), \
                patch('tv.CONTA', 'conta-ci'), patch('tv.SENHA', 'segredo-ci'), \
                patch('sys.argv', ['tv.py', '--saida', pasta]), patch('tv.ROOT', Path(pasta)):
            tv.main()
            relatorio = (Path(pasta) / 'relatorio.json').read_text()
        mock_abrir.assert_called_once_with('http://teste:8096', 'conta-ci', 'segredo-ci')
        cliente.logout.assert_called_once()
        self.assertEqual(mock_percorrer.call_args.kwargs['conta'], 'conta-ci')
        self.assertEqual(mock_percorrer.call_args.kwargs['senha'], 'segredo-ci')
        self.assertRegex(mock_percorrer.call_args.kwargs['aparelho'], r'^TV [0-9a-f]{8}$')
        self.assertNotIn('conta-ci', relatorio)
        self.assertNotIn('segredo-ci', relatorio)

    @patch('tv.percorrer_tv')
    @patch('tv.abrir_conta')
    def test_main_sem_os_segredos_fica_vermelho_sem_abrir_o_app(self, mock_abrir, mock_percorrer):
        with tempfile.TemporaryDirectory() as pasta, \
                patch.dict('os.environ', {'HEISUCA_TESTE_SERVIDOR': 'http://teste:8096'}), patch('tv.SENHA', ''), \
                patch('sys.argv', ['tv.py', '--saida', pasta]), patch('tv.ROOT', Path(pasta)):
            tv.main()
            relatorio = json.loads((Path(pasta) / 'relatorio.json').read_text())
        mock_abrir.assert_not_called()
        mock_percorrer.assert_not_called()
        self.assertEqual(relatorio['estado'], VERMELHO)
        self.assertIn('Segredos da bancada', relatorio['motivo'])

    @patch('subprocess.run')
    def test_logcat_da_tv_sai_sem_servidor_conta_nem_senha(self, mock_run):
        mock_run.return_value = Mock(returncode=0, stdout='I/flutter: conta-ci segredo-ci http://meu.servidor:8096/x ção'.encode())
        with tempfile.TemporaryDirectory() as pasta, patch('tv.CONTA', 'conta-ci'), patch('tv.SENHA', 'segredo-ci'):
            destino = Path(pasta) / 'logcat-tv.log'
            tv.salvar_logcat(destino, 'http://meu.servidor:8096')
            texto = destino.read_text()
        self.assertIn('I/flutter:', texto)
        for privado in ('conta-ci', 'segredo-ci', 'meu.servidor'):
            self.assertNotIn(privado, texto)

    @patch('tv.time.sleep')
    @patch('tv.acionar_concluir_teclado_virtual')
    @patch('tv.limpar_overlay_teclado_tv')
    @patch('tv.teclado_virtual_tv_aberto', return_value=False)
    @patch('tv.dpad_center')
    @patch('tv.tocar')
    @patch('tv.preencher_campo_tv', return_value=True)
    @patch('tv.reconhecer_tela_tv')
    @patch('tv.dump_tv')
    def test_login_com_senha_preenche_o_campo_e_nao_aciona_limpar(self, mock_dump, mock_tela, mock_preencher, _tocar,
                                                                _centro, _aberto, mock_limpar, mock_concluir, _sono):
        senha = {'text': '•' * len('segredo-ci'), 'desc': '', 'cls': 'android.widget.EditText', 'centro': (5, 5), 'bounds': (0, 0, 9, 9),
                 'focused': True}
        mock_dump.return_value = [senha]
        mock_tela.side_effect = lambda _nos: 'inicio' if mock_concluir.called else 'login'
        passos = []
        with patch('tv.campo_abaixo_do_rotulo_tv', return_value=senha):
            self.assertTrue(tv.fazer_login_tv('http://10.0.2.2:8096', 'conta-ci', 'segredo-ci', registrar=passos.append))
        self.assertEqual([c.args[:2] for c in mock_preencher.call_args_list],
                         [('SERVIDOR', 'http://10.0.2.2:8096'), ('USUÁRIO', 'conta-ci'), ('SENHA', 'segredo-ci')])
        mock_limpar.assert_not_called()
        mock_concluir.assert_called_once()
        self.assertNotIn('segredo-ci', ' '.join(passos))

    def _entrar_com_senha(self, toque_abre_o_teclado, sobra=0, na_tela=lambda senha: '•' * len(senha)):
        """Faz o login numa TV de mentira. Devolve (resultado, senhas enviadas).

        No app, tocar no campo já abre o teclado da tela, com o foco na tecla "1"; o centro do controle aperta essa tecla.
        """
        tv_falsa = {'aberto': False, 'senha': 'segredo-ci' + 'x' * sobra, 'enviadas': []}

        def dump():
            campo = {'text': na_tela(tv_falsa['senha']), 'desc': '', 'hint': '', 'cls': 'android.widget.EditText',
                     'centro': (5, 5), 'bounds': (0, 0, 9, 9), 'focused': True}
            teclas = [{'text': t, 'desc': '', 'hint': '', 'cls': 'android.view.View'} for t in ('Space', 'Del', 'Shift')]
            return [campo] + (teclas if tv_falsa['aberto'] else [])

        def tocar(_no):
            tv_falsa['aberto'] = tv_falsa['aberto'] or toque_abre_o_teclado

        def centro(*_):
            if tv_falsa['aberto']:
                tv_falsa['senha'] += '1'
            tv_falsa['aberto'] = True

        with patch('tv.dump_tv', side_effect=dump), patch('tv.tocar', side_effect=tocar), \
             patch('tv.dpad_center', side_effect=centro), patch('tv.preencher_campo_tv', return_value=True), \
             patch('tv.reconhecer_tela_tv', side_effect=lambda _: 'inicio' if tv_falsa['enviadas'] else 'login'), \
             patch('tv.campo_abaixo_do_rotulo_tv', side_effect=lambda nos, _: nos[0]), patch('tv.time.sleep'), \
             patch('tv.acionar_concluir_teclado_virtual',
                   side_effect=lambda **_: tv_falsa['enviadas'].append(tv_falsa['senha'])):
            return tv.fazer_login_tv('http://10.0.2.2:8096', 'conta-ci', 'segredo-ci'), tv_falsa['enviadas']

    def test_abrir_o_teclado_da_senha_nao_digita_nada(self):
        # Run 51785026830: a senha saiu com um "1" a mais, e o servidor respondeu "Usuário ou senha incorretos".
        for toque_abre in (True, False):
            with self.subTest(toque_abre_o_teclado=toque_abre):
                self.assertEqual(self._entrar_com_senha(toque_abre), (True, ['segredo-ci']))

    def test_senha_com_tamanho_errado_nao_e_enviada(self):
        # Cada envio errado conta para o bloqueio da conta no servidor.
        self.assertEqual(self._entrar_com_senha(True, sobra=1), (False, []))

    def test_senha_que_nao_da_para_contar_nao_e_enviada(self):
        # Sem a senha na leitura, ou só com oito bolinhas (iguais à dica do campo), o tamanho é desconhecido.
        for na_tela in ('', '••••••••'):
            with self.subTest(na_tela=na_tela):
                self.assertEqual(self._entrar_com_senha(True, na_tela=lambda _senha: na_tela), (False, []))

    def test_leitura_que_falha_uma_vez_nao_derruba_o_login(self):
        leituras = iter(['', ''])
        self.assertEqual(self._entrar_com_senha(True, na_tela=lambda senha: next(leituras, '*' * len(senha))),
                         (True, ['segredo-ci']))

    @patch('tv.time.sleep')
    def test_senha_que_a_tecla_fisica_nao_preenche_nunca_e_digitada_por_tentativa(self, _sono):
        # O teclado da tela só tem minúsculas e alguns sinais: a senha sairia errada, e o servidor bloqueia a conta.
        campo = {'text': '•••', 'desc': '', 'cls': 'android.widget.EditText', 'bounds': (0, 0, 9, 9), 'centro': (5, 5)}
        with patch('tv.dump_tv', return_value=[campo]), patch('tv.reconhecer_tela_tv', return_value='login'), \
                patch('tv.campo_abaixo_do_rotulo_tv', return_value=campo), patch('tv.tamanho_do_campo_tv', return_value=3), \
                patch('tv.fechar_teclado'), patch('tv.tocar'), patch('tv.dpad_center'), patch('tv.apagar_campo'), \
                patch('tv.digitar') as fisica, patch('tv.digitar_dpad_tv_virtual_keyboard', return_value=True) as na_tela:
            self.assertFalse(tv.preencher_campo_tv('SENHA', 'Segredo-CI'))
            na_tela.assert_not_called()
            self.assertEqual(fisica.call_count, 2)
            tv.preencher_campo_tv('SERVIDOR', 'http://10.0.2.2:8096')
            na_tela.assert_called()

    def entrar(self, sucesso, aparelho='TV 1a2b3c4d'):
        ordem = []
        pare = RuntimeError('fim do que interessa')
        with tempfile.TemporaryDirectory() as pasta, patch('tv.checar_leanback', return_value=True), \
                patch('tv.achar_apk', return_value=None), patch('tv.time.sleep'), patch('tv.salvar_logcat'), \
                patch('tv.adb', side_effect=lambda *a, **_: ordem.append(' '.join(a))), \
                patch('tv.abrir_app_tv', side_effect=lambda **_: ordem.append('abrir')), \
                patch('tv.fazer_login_tv', side_effect=lambda *a, **_: ordem.append('login') or sucesso), \
                patch('tv.sessoes.anotar', side_effect=lambda nome: ordem.append(f'anotar {nome}')), \
                patch('tv.sessoes.anotar_login', side_effect=lambda _b, nome: ordem.append(f'anotar login {nome}')), \
                patch('tv.capturar_png') as foto, patch('tv.reconhecer_tela_tv', return_value='login'), \
                patch('tv.teclado_virtual_tv_aberto', return_value=True), \
                patch('tv.dump_tv', side_effect=pare if sucesso else [[]]):
            try:
                res = tv.percorrer_tv('http://teste:8096', out_dir=pasta, conta='conta-ci', senha='s', aparelho=aparelho)
            except RuntimeError as erro:
                self.assertIs(erro, pare)
                res = None
            foto.assert_not_called()
        return res, ordem

    def test_login_que_falha_diz_a_tela_e_nunca_fotografa_servidor_e_conta(self):
        res, _ = self.entrar(False)
        achado, = res['achados']
        self.assertEqual(achado['codigo'], 'falha-login')
        self.assertIn("'login'", achado['detalhe'])
        self.assertIn('teclado aberto', achado['detalhe'])

    def test_login_da_tv_fica_anotado_para_ser_encerrado_no_fim_do_job(self):
        _, ordem = self.entrar(True)
        self.assertEqual(ordem, ["shell settings put global device_name 'TV 1a2b3c4d'", 'anotar TV 1a2b3c4d', 'abrir',
                                 'login', 'anotar login TV 1a2b3c4d'])

    @patch('tv.checar_leanback')
    @patch('tv.achar_apk')
    @patch('tv.adb')
    def test_percorrer_tv_falha_instalacao_apk(self, mock_adb, mock_achar_apk, mock_leanback):
        mock_leanback.return_value = True
        mock_achar_apk.return_value = Path('/tmp/app.apk')
        mock_res = Mock()
        mock_res.returncode = 1
        mock_res.stdout = b'Failure [INSTALL_FAILED_NO_MATCHING_ABIS]'
        mock_adb.return_value = mock_res
        res = tv.percorrer_tv('http://teste:8096', perfil='firetv-9')
        self.assertEqual(res['estado'], VERMELHO)
        self.assertEqual(res['achados'][0]['codigo'], 'falha-instalacao-apk')
        self.assertIn('INSTALL_FAILED_NO_MATCHING_ABIS', res['motivo'])

    @patch('subprocess.run')
    def test_dump_tv_via_exec_out(self, mock_run):
        xml_exemplo = '<?xml version="1.0"?><hierarchy><node text="Início" class="android.widget.TextView" bounds="[0,0][100,50]" /></hierarchy>'
        mock_run.return_value = Mock(returncode=0, stdout=xml_exemplo.encode('utf-8'))
        nos = tv.dump_tv()
        self.assertEqual(len(nos), 1)
        self.assertEqual(nos[0]['text'], 'Início')

    @patch('tv.dump')
    @patch('tv.adb')
    @patch('subprocess.run')
    def test_dump_tv_fallback_sdcard(self, mock_run, mock_adb, mock_dump):
        # 1. Falha em /dev/tty e /dev/stdout
        # 2. Sucesso no cat do /sdcard/tv_dump.xml
        xml_exemplo = '<?xml version="1.0"?><hierarchy><node text="Login" class="android.widget.TextView" bounds="[0,0][100,50]" /></hierarchy>'
        mock_run.side_effect = [
            Mock(returncode=1, stdout=b''),
            Mock(returncode=1, stdout=b''),
            Mock(returncode=0, stdout=xml_exemplo.encode('utf-8')),
        ]
        nos = tv.dump_tv()
        self.assertEqual(len(nos), 1)
        self.assertEqual(nos[0]['text'], 'Login')
        mock_dump.assert_not_called()

    @patch('tv.adb')
    @patch('tv.texto')
    def test_abrir_app_tv(self, mock_texto, mock_adb):
        # Primeiro plano direto na MainActivity
        mock_texto.return_value = 'mResumedActivity=app.heisuca.player.teste.home/app.heisuca.MainActivity\n'
        tv.abrir_app_tv()
        mock_adb.assert_any_call('shell', 'am', 'start', '-n', 'app.heisuca.player.teste.home/app.heisuca.MainActivity')

    @patch('subprocess.run')
    def test_salvar_logcat(self, mock_run):
        mock_run.return_value = Mock(returncode=0, stdout=b'log de teste\n')
        destino = Path('/tmp/test_tv_logcat.log')
        try:
            tv.salvar_logcat(destino, 'http://10.0.2.2:8096')
            self.assertTrue(destino.exists())
            self.assertEqual(destino.read_bytes(), b'log de teste\n')
        finally:
            if destino.exists():
                destino.unlink()

    def test_tem_rotulo_por_trecho(self):
        nos = [{'text': '▶  Assistir', 'desc': '', 'hint': ''}, {'text': 'Áudio e legenda', 'desc': '', 'hint': ''}]
        self.assertTrue(tv.tem_rotulo(nos, {'assistir'}))
        self.assertFalse(tv.tem_rotulo(nos, {'temporada'}))


class CobrirContaTest(unittest.TestCase):
    """Os artefatos da TV são públicos: a linha Perfil dos Ajustes mostra o nome da conta (run 51689919274)."""

    AJUSTES = [{'text': '', 'desc': 'Perfil, Conta-CI', 'bounds': (400, 660, 1530, 730)},
               {'text': '', 'desc': 'Tema, Glicínia', 'bounds': (400, 730, 1530, 800)}]

    def cobrir(self, nos, ffmpeg=None):
        with tempfile.TemporaryDirectory() as pasta, patch('tv.subprocess.run', side_effect=ffmpeg) as rodar:
            png = Path(pasta) / '09.png'
            png.write_bytes(b'original')
            tv.cobrir_conta(png, nos, 'conta-ci')
            return (png.read_bytes() if png.exists() else None), rodar.call_args

    def test_pinta_a_linha_com_o_nome_da_conta(self):
        def ffmpeg(comando, **_):
            Path(comando[-1]).write_bytes(b'pintada')

        imagem, chamada = self.cobrir(self.AJUSTES, ffmpeg)
        self.assertEqual(imagem, b'pintada')
        filtro = chamada.args[0][chamada.args[0].index('-vf') + 1]
        self.assertEqual(filtro, 'drawbox=x=400:y=660:w=1130:h=70:color=gray:t=fill')

    def test_sem_conseguir_pintar_a_foto_nao_fica(self):
        self.assertIsNone(self.cobrir(self.AJUSTES, OSError('sem ffmpeg'))[0])

    def test_nome_sem_lugar_conhecido_na_tela_a_foto_nao_fica(self):
        for lugar in (None, (0, 0, 0, 0)):
            with self.subTest(lugar=lugar):
                self.assertIsNone(self.cobrir([{'text': 'Conta-CI', 'desc': '', 'bounds': lugar}, *self.AJUSTES[1:]])[0])

    def test_tela_sem_o_nome_fica_como_esta(self):
        self.assertEqual(self.cobrir(self.AJUSTES[1:])[0], b'original')

    def test_sem_leitura_da_tela_a_foto_nao_fica(self):
        self.assertIsNone(self.cobrir([])[0])


if __name__ == '__main__':
    unittest.main()


class TestAbrirDestinoNoTrilho(unittest.TestCase):
    """Trilho da TV (25/11): Ajustes vem depois de Modo infantil, Retrospectiva e Trocar perfil. A bancada desce até o
    item com foco ter o rótulo do destino; contar teclas pela lista do Modelo A parava no Modo infantil."""

    TRILHO = ['Início', 'Filmes', 'Séries', 'Animes', 'Buscar', 'Modo infantil', 'Minha retrospectiva',
              'Trocar perfil', 'Ajustes']

    def _rodar(self, destino):
        estado = {'menu': False, 'indice': 0}
        abertos = []

        def dump():
            if not estado['menu']:
                return [{'text': 'Assistir', 'focused': True, 'bounds': (90, 550, 330, 630)}]
            return [{'desc': d, 'focused': i == estado['indice'], 'bounds': (90, 200 + 60 * i, 630, 250 + 60 * i)}
                    for i, d in enumerate(self.TRILHO)]

        def center(*_a, **_k):
            if estado['menu']:
                abertos.append(self.TRILHO[estado['indice']])
                estado['menu'] = False
            else:
                estado['menu'] = True

        def down(*_a, **_k):
            estado['indice'] = min(estado['indice'] + 1, len(self.TRILHO) - 1)

        with patch('tv.dump_tv', dump), patch('tv.dpad_up', lambda *a, **k: None), \
             patch('tv.dpad_down', down), patch('tv.dpad_center', center), \
             patch('tv.menu_tv_aberto', lambda nos: estado['menu']):
            resultado = tv.abrir_destino_tv(destino)
        return resultado, abertos

    def test_ajustes_depois_dos_extras(self):
        resultado, abertos = self._rodar('Ajustes')
        self.assertEqual(resultado, (True, True))
        self.assertEqual(abertos, ['Ajustes'])

    def test_buscar(self):
        _, abertos = self._rodar('Buscar')
        self.assertEqual(abertos, ['Buscar'])


class TestToqueNoAvatar(unittest.TestCase):
    def test_toca_no_centro_dos_bounds_reais_sem_reescalar(self):
        # O dump já usa pixels da tela: independe da densidade, da resolução e da margem segura.
        for bounds in [(96, 54, 160, 118), (48, 27, 80, 59), (193, 109, 321, 237)]:
            with self.subTest(bounds=bounds), patch('tv.dump_tv', return_value=[
                {'desc': 'Abrir o menu, perfil Claudia', 'bounds': bounds},
            ]), patch('tv.adb') as adb, patch('tv.texto', return_value='Physical size: 3840x2160'), \
                    patch('tv.time.sleep'):
                tv.tocar_avatar_tv()
                x1, y1, x2, y2 = bounds
                adb.assert_called_once_with('shell', 'input', 'tap', str((x1 + x2) // 2), str((y1 + y2) // 2))

    def test_aceita_rotulo_em_texto_e_ignora_no_sem_area(self):
        with patch('tv.dump_tv', return_value=[
            {'desc': 'Abrir o menu', 'bounds': (0, 0, 0, 0)},
            {'text': 'Abrir o menu, perfil Caio', 'bounds': (110, 70, 190, 150)},
        ]), patch('tv.adb') as adb, patch('tv.texto', return_value='Physical size: 1920x1080'), \
                patch('tv.time.sleep'):
            tv.tocar_avatar_tv()
            adb.assert_called_once_with('shell', 'input', 'tap', '150', '110')

    def test_sem_no_ou_bounds_validos_falha_sem_tocar_as_cegas(self):
        for nos in [[], [{'text': 'Início', 'bounds': (96, 54, 160, 118)}],
                    [{'desc': 'Abrir o menu', 'bounds': None}],
                    [{'desc': 'Abrir o menu', 'bounds': (10, 20, 0, 0)}]]:
            with self.subTest(nos=nos), patch('tv.dump_tv', return_value=nos), patch('tv.adb') as adb, \
                    patch('tv.texto', return_value='Physical size: 1920x1080'), patch('tv.time.sleep'):
                with self.assertRaisesRegex(RuntimeError, 'Abrir o menu.*bounds'):
                    tv.tocar_avatar_tv()
                adb.assert_not_called()


class TestMenuTrilho(unittest.TestCase):
    def test_trilho_sem_trocar_perfil_na_tela(self):
        nos = [{'desc': d} for d in ('Claudia', 'Início', 'Filmes', 'Séries', 'Animes', 'Buscar', 'Modo infantil')]
        self.assertTrue(menu_tv_aberto(nos))

    def test_inicio_nao_e_menu(self):
        nos = [{'desc': d} for d in ('Abrir o menu, perfil Claudia', 'HEISUCA', 'Assistir', 'Detalhes',
                                      'Continuar assistindo')]
        self.assertFalse(menu_tv_aberto(nos))


class TestBibliotecaTv(unittest.TestCase):
    def test_biblioteca_nao_passa_por_inicio(self):
        nos = [{'desc': d} for d in ('Séries', 'Filmes', 'Animes', 'Não vistos', 'Título A–Z', 'Frieren, 2023')]
        self.assertEqual(reconhecer_tela_tv(nos), 'biblioteca')

    def test_voltar_da_biblioteca_da_back(self):
        telas = [[{'desc': d} for d in ('Séries', 'Filmes', 'Título A–Z')],
                 [{'desc': 'Continuar assistindo'}, {'desc': 'Assistir'}, {'desc': 'Detalhes'}]]
        with patch('tv.dump_tv', lambda: telas[0] if not voltas else telas[1]), \
             patch('tv.back', lambda *a, **k: voltas.append(1)):
            voltas = []
            nos, backs = voltar_ao_inicio(espera=0)
        self.assertEqual(backs, 1)
        self.assertEqual(reconhecer_tela_tv(nos), 'inicio')


class TestCapturasDoPlayerTv(unittest.TestCase):
    """Capturas de regressão: controle sumido e tecla MENU não provam o seletor de faixas."""

    def _barra(self, foco='Assistir'):
        return [
            {'desc': r, 'focused': r == foco, 'bounds': (100 + i * 180, 700, 260 + i * 180, 800)}
            for i, r in enumerate(['Voltar 10 segundos', 'Assistir', 'Avançar 10 segundos',
                                   'Áudio', 'Legendas', 'Capítulos'])
        ]

    def test_06_acorda_controles_sumidos_antes_da_captura(self):
        eventos = []
        with patch('tv.dump_tv', side_effect=[[], self._barra()]), patch('tv.tecla_pausar'), \
             patch('tv.dpad_down', side_effect=lambda **kw: eventos.append('baixo')), \
             patch('tv.capturar_png', side_effect=lambda path: eventos.append(path.name)):
            ok = tv.capturar_player_pausado_tv(Path('/tmp/06_player_pausado.png'))
        self.assertTrue(ok)
        self.assertEqual(eventos, ['baixo', 'baixo', 'baixo', '06_player_pausado.png'])

    def test_06_nao_declara_pausado_se_controles_nao_aparecem(self):
        with patch('tv.dump_tv', return_value=[]), patch('tv.dpad_down'), patch('tv.tecla_pausar'), \
                patch('tv.time.sleep'), patch('tv.capturar_png') as captura:
            self.assertFalse(tv.capturar_player_pausado_tv(Path('/tmp/06_player_pausado.png')))
        captura.assert_called_once()  # A falha também deixa evidência visual.

    def test_06_pausa_pela_tecla_quando_o_ok_pulou_a_abertura(self):
        # O OK caiu em "Pular abertura": o vídeo segue tocando e os controles somem antes de o dump acabar.
        eventos = []
        with patch('tv.dump_tv', side_effect=[[], self._barra()]), patch('tv.time.sleep'), \
             patch('tv.dpad_down', side_effect=lambda **kw: eventos.append('baixo')), \
             patch('tv.tecla_pausar', side_effect=lambda **kw: eventos.append('pausar')), \
             patch('tv.capturar_png', side_effect=lambda path: eventos.append(path.name)):
            self.assertTrue(tv.capturar_player_pausado_tv(Path('/tmp/06_player_pausado.png')))
        self.assertEqual(eventos, ['baixo', 'pausar', 'baixo', 'baixo', '06_player_pausado.png'])

    def test_06_pausa_pelo_botao_quando_ok_anterior_so_acordou_hud(self):
        tocando = self._barra()
        tocando[1]['desc'] = 'Pausar'
        tocando[1]['focused'] = True
        eventos = []
        with patch('tv.dump_tv', side_effect=[tocando, self._barra()]), \
             patch('tv.dpad_down', side_effect=lambda **kw: eventos.append('baixo')), \
             patch('tv.dpad_center', side_effect=lambda **kw: eventos.append('ok')), \
             patch('tv.capturar_png', side_effect=lambda path: eventos.append(path.name)):
            self.assertTrue(tv.capturar_player_pausado_tv(Path('/tmp/06_player_pausado.png')))
        self.assertEqual(eventos, ['baixo', 'ok', 'baixo', '06_player_pausado.png'])

    def test_08_caminha_ate_audio_e_abre_com_ok_antes_de_capturar(self):
        eventos = []
        folha = [{'text': 'Áudio e legendas'}, {'text': 'Português (Brasil)'}, {'text': 'Desligada'}]
        with patch('tv.dump_tv', side_effect=[self._barra(), self._barra('Avançar 10 segundos'),
                                              self._barra('Áudio'), folha]), \
             patch('tv.dpad_down', side_effect=lambda **kw: eventos.append('baixo')), \
             patch('tv.dpad_right', side_effect=lambda **kw: eventos.append('direita')), \
             patch('tv.dpad_center', side_effect=lambda **kw: eventos.append('ok')), \
             patch('tv.menu') as menu, \
             patch('tv.capturar_png', side_effect=lambda path: eventos.append(path.name)):
            ok = tv.capturar_menu_de_faixas_tv(Path('/tmp/08_player_audio_legenda.png'))
        self.assertTrue(ok)
        self.assertEqual(eventos, ['baixo', 'direita', 'direita', 'ok', '08_player_audio_legenda.png'])
        menu.assert_not_called()

    def test_08_toolbar_com_audio_legendas_nao_prova_menu_aberto(self):
        with patch('tv.dump_tv', return_value=self._barra('Áudio')), patch('tv.dpad_down'), \
             patch('tv.dpad_center'), patch('tv.capturar_png'):
            self.assertFalse(tv.capturar_menu_de_faixas_tv(Path('/tmp/08_player_audio_legenda.png')))
