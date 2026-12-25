import contextlib
import io
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import sessoes
from servidor import BancadaIndisponivel

BASE = 'https://exemplo.invalid'
MEU = 'Desastrado 1a2b3c'


def sessao(device, nome, cliente='CGFLIX Android'):
    return {'Client': cliente, 'DeviceId': device, 'DeviceName': nome}


class ServidorFalso:
    """Como o Jellyfin: entrar com um DeviceId cancela o login anterior dele, e o logout cancela o novo."""
    abertas, logins, chamadas, fora = [], set(), [], False

    def __init__(self, base, device=None):
        self.token, self.device, self.ultimo_erro = None, device or 'o-medidor', None

    def autenticar(self, conta, senha=''):
        if ServidorFalso.fora:
            self.ultimo_erro = 'POST /Users/AuthenticateByName -> HTTP 502'
            raise BancadaIndisponivel('fora do ar')
        self.token = 't'
        ServidorFalso.logins.add(self.device)
        ServidorFalso.chamadas.append(('entrar', self.device, conta, senha))

    def request(self, metodo, caminho, body=None, query=None):
        if metodo != 'GET':
            raise AssertionError(f'a conta comum não pode {metodo} {caminho}')
        return list(ServidorFalso.abertas)

    def logout(self):
        ServidorFalso.logins.discard(self.device)
        ServidorFalso.abertas = [s for s in ServidorFalso.abertas if s['DeviceId'] != self.device]
        ServidorFalso.chamadas.append(('sair', self.device))


class SessoesDoAparelho(unittest.TestCase):
    """A conta é a mesma em todos os jobs do CI: só a sessão deste emulador conta."""

    def setUp(self):
        pasta = tempfile.TemporaryDirectory()
        self.addCleanup(pasta.cleanup)
        ServidorFalso.chamadas, ServidorFalso.fora = [], False
        ServidorFalso.logins = {'aaaa-1', 'bbbb-2', 'cccc-3', 'dddd-4'}
        ServidorFalso.abertas = [
            sessao('aaaa-1', f'Google sdk ({MEU})'),
            sessao('bbbb-2', 'Android TV'),
            sessao('cccc-3', 'Google sdk (Desastrado ffffff)'),
            sessao('dddd-4', MEU.upper(), cliente='Outro app'),
            sessao('o-medidor', MEU),
        ]
        for alvo, valor in (('Servidor', ServidorFalso), ('CONTA', 'conta'), ('SENHA', 'segredo'),
                            ('ANOTADAS', Path(pasta.name) / 'sessoes.json'), ('PAUSA', 0)):
            troca = mock.patch.object(sessoes, alvo, valor)
            troca.start()
            self.addCleanup(troca.stop)

    def passo_final(self, base=BASE):
        saida = io.StringIO()
        with mock.patch.dict('os.environ', {'HEISUCA_TESTE_SERVIDOR': base}), contextlib.redirect_stdout(saida):
            self.assertEqual(sessoes.main(), 0)
        return saida.getvalue()

    def test_conta_so_as_sessoes_deste_emulador(self):
        self.assertEqual(sessoes.restantes(BASE, MEU), 1)
        self.assertEqual(ServidorFalso.chamadas, [('entrar', 'o-medidor', 'conta', 'segredo'), ('sair', 'o-medidor')])

    def test_encerra_so_o_login_deste_emulador_sem_pedir_administrador(self):
        self.assertEqual(sessoes.encerrar(BASE, sessoes.ids_do_app(BASE, MEU)), (0, ['encerrada (aaaa…)']))
        self.assertEqual(ServidorFalso.logins, {'bbbb-2', 'cccc-3', 'dddd-4'})

    def test_emulador_que_morreu_tem_o_login_encerrado_pelo_que_foi_anotado(self):
        self.assertEqual(sessoes.anotar_login(BASE, MEU), 1)
        ServidorFalso.abertas = [s for s in ServidorFalso.abertas if s['DeviceId'] != 'aaaa-1']
        saida = self.passo_final()
        self.assertNotIn('aaaa-1', ServidorFalso.logins)
        self.assertIn('1 encerrada(s)', saida)
        for privado in ('aaaa-1', 'conta de', 'segredo', '::warning::'):
            self.assertNotIn(privado, saida.replace('conta da bancada', ''))
        self.assertFalse(sessoes.ANOTADAS.exists())

    def test_login_que_o_roteiro_nao_viu_e_achado_pelo_nome_do_aparelho(self):
        sessoes.anotar(MEU)
        self.passo_final()
        self.assertEqual(ServidorFalso.logins, {'bbbb-2', 'cccc-3', 'dddd-4'})

    def test_login_que_ninguem_viu_nao_e_dado_como_encerrado(self):
        # O emulador morreu antes da primeira leitura: a sessão já saiu da lista, mas o login pode seguir valendo.
        sessoes.anotar(MEU)
        ServidorFalso.abertas = []
        self.assertIn('::warning::', self.passo_final())
        self.assertTrue(sessoes.ANOTADAS.exists())

    def test_um_aparelho_encerrado_nao_esconde_o_outro_que_ninguem_viu(self):
        sessoes.anotar(MEU, ['aaaa-1'])
        sessoes.anotar('Desastrado 999999')
        saida = self.passo_final()
        self.assertIn('1 encerrada(s)', saida)
        self.assertIn('::warning::', saida)

    def test_login_que_demora_a_aparecer_na_lista_e_procurado_de_novo(self):
        with mock.patch.object(sessoes, 'ids_do_app', side_effect=[None, [], ['aaaa-1']]):
            self.assertEqual(sessoes.anotar_login(BASE, MEU), 1)
        self.assertEqual(sessoes.ler(), {MEU: ['aaaa-1']})

    def test_servidor_fora_do_ar_vira_aviso_e_nao_reprova(self):
        sessoes.anotar(MEU, ['aaaa-1'])
        ServidorFalso.fora = True
        saida = self.passo_final()
        self.assertIn('::warning::', saida)
        self.assertNotIn('aaaa-1', saida)
        self.assertTrue(sessoes.ANOTADAS.exists())

    def test_sem_nada_anotado_nao_entra_no_servidor(self):
        self.assertIn('Nenhum login', self.passo_final())
        self.assertEqual(ServidorFalso.chamadas, [])

    def test_o_que_foi_anotado_fica_fora_dos_artefatos(self):
        self.assertNotIn('.bancada', str(sessoes.ANOTADAS))

    def test_tv_e_desastrado_encerram_o_login_mesmo_se_o_emulador_morrer(self):
        fluxos = Path(__file__).resolve().parents[4] / '.github/workflows'
        for nome in ('heisuca-tv-android.yml', 'heisuca-desastrado-android.yml'):
            passo = (fluxos / nome).read_text().split('- name: Encerrar o login do app no servidor')[1].split('- name:')[0]
            self.assertIn('if: always()', passo)
            self.assertIn('run: python3 scripts/bancada/sessoes.py', passo)
            for segredo in ('HEISUCA_TESTE_SERVIDOR', 'HEISUCA_CI_CONTA', 'HEISUCA_CI_SENHA'):
                self.assertIn(f'{segredo}: ${{{{ secrets.{segredo} }}}}', passo)


if __name__ == '__main__':
    unittest.main()
