import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

import ui
from desastre import parse_uiautomator
from test_desastre import INICIO, LOGIN, no, xml


def tela(*nos_):
    return parse_uiautomator(xml(*nos_))


class SairPelaInterface(unittest.TestCase):
    def sair(self, linha_de_sair):
        """Percorre Início → Você → confirmação → login, trocando de tela a cada toque. Devolve (saiu, toques)."""
        telas = [
            tela(no(desc='Você, teste', b='[0,0][200,90]'), no(desc='Início'), no(desc='Explorar'), no(desc='Minha lista'),
                 no(desc='Baixados')),
            tela(no(desc='Voltar'), no(desc='Minha conta, Foto e senha'), no(desc=linha_de_sair, b='[0,900][500,960]')),
            tela(no(desc='Sair', b='[100,500][900,560]'), no(text='Quer mesmo sair?'), no(desc='Cancelar'),
                 no('android.widget.Button', desc='Sair', b='[500,700][900,800]')),
            parse_uiautomator(LOGIN),
        ]
        toques = []

        def tocar(alvo):
            toques.append(alvo['desc'])
            if len(telas) > 1:
                telas.pop(0)

        with patch('ui.dump', side_effect=lambda: telas[0]), patch('ui.tocar', side_effect=tocar), \
             patch('ui.adb'), patch('ui.fechar_teclado'), patch('ui.abrir_app'), patch('ui.time.sleep'), \
             patch('ui.esperar_marco', side_effect=lambda *_a, **_k: (ui.marco(telas[0]), telas[0])):
            return ui.sair_pela_interface(), toques

    def test_acha_a_linha_de_sair_das_duas_telas(self):
        # Run 51785026773: a tela Você nova diz "Sair, Encerrar a sessão neste aparelho", e o roteiro procurava "Sair da conta".
        for linha in ('Sair, Encerrar a sessão neste aparelho', 'Sair da conta Encerrar a sessão neste dispositivo'):
            with self.subTest(linha=linha):
                self.assertEqual(self.sair(linha), (True, ['Você, teste', linha, 'Sair']))


class Recuperar(unittest.TestCase):
    def recuperar(self, *telas):
        """Uma tela por leitura; a última se repete."""
        fila = list(telas)
        achados = []
        with patch('ui.dump', side_effect=lambda: fila.pop(0) if len(fila) > 1 else fila[0]), patch('ui.adb'), \
             patch('ui.abrir_app'), patch('ui.em_primeiro_plano', return_value=True), patch('ui.time.sleep'):
            ui.recuperar(achados, 'etapa')
        return [codigo for _, codigo, _ in achados]

    def test_tela_que_o_voltar_nao_muda_esta_presa(self):
        self.assertEqual(self.recuperar(tela(no(text='Carregando'))), ['tela-presa'])

    def test_pilha_de_telas_que_o_voltar_ainda_desfaz_nao_esta_presa(self):
        # Relançar o app mostra a mesma tela de antes: só o Voltar sem efeito prova que ela está presa.
        self.assertEqual(self.recuperar(*[tela(no(text=f'Tela {i}')) for i in range(6)]), [])

    def test_tela_conhecida_encerra_a_recuperacao(self):
        self.assertEqual(self.recuperar(tela(no(text='Carregando')), parse_uiautomator(INICIO)), [])


class FotoSemConta(unittest.TestCase):
    """Os artefatos do CI são públicos: nenhuma foto sai com o nome da conta na tela."""

    def foto(self, antes, depois, ja_havia=False):
        with tempfile.TemporaryDirectory() as pasta, patch('ui.CONTA', 'conta-ci'), \
             patch('ui.dump', side_effect=[antes, depois]), patch('ui.adb', return_value=Mock(stdout=b'png')):
            destino = Path(pasta) / 'foto.png'
            if ja_havia:
                destino.write_bytes(b'antiga')
            return ui.fotografar_sem_conta(destino), destino.exists()

    def test_foto_so_sai_sem_o_nome_na_tela(self):
        limpa, com_nome = tela(no(desc='Início')), tela(no(desc='C\nConta-CI\nAtivo\nHeisuca'))
        self.assertEqual(self.foto(limpa, limpa), (True, True))
        self.assertEqual(self.foto(com_nome, limpa), (False, False))
        self.assertEqual(self.foto(limpa, com_nome), (False, False))

    def test_sem_leitura_da_tela_nao_ha_foto(self):
        self.assertEqual(self.foto([], []), (False, False))

    def test_recusar_a_foto_tira_a_que_ja_estava_la(self):
        self.assertEqual(self.foto([], [], ja_havia=True), (False, False))


if __name__ == '__main__':
    unittest.main()
