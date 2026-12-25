import io
import os
import subprocess
import sys
import unittest
from copy import deepcopy
from pathlib import Path
from unittest import mock

from servidor import (CONTA_DE_MENTIRA, VEZES, BancadaIndisponivel, RestauracaoFalhou, Servidor, abrir_conta,
                      de_outro_trabalho, estado,
                      exigir_segredos, intacto, limpar_log)

PRISTINO = {'Played': False, 'PlaybackPositionTicks': 0, 'PlayCount': 0, 'LastPlayedDate': None,
            'IsFavorite': True, 'Likes': True, 'Key': 'filme'}


class ServidorFalso(Servidor):
    def __init__(self, base='https://exemplo.invalid', sessions=None, data=None, reset=True):
        super().__init__(base, 'token-falso', 'abc-def')
        self.sessions = sessions or []
        self.data = deepcopy(data if data is not None else PRISTINO)
        self.calls = []
        self.reset = reset

    def request(self, method, path, body=None, query=None):
        self.calls.append((method, path))
        if path == '/Sessions': return self.sessions
        if method == 'DELETE':
            if self.reset:
                self.data.update({'Played': False, 'PlaybackPositionTicks': 0, 'PlayCount': 0, 'LastPlayedDate': None})
            return deepcopy(self.data)
        return {'Id': 'filme', 'Name': 'Filme de teste', 'UserData': deepcopy(self.data)}


class SegurancaDaBancada(unittest.TestCase):
    def test_midia_curta_demais_nao_termina_no_meio_do_percurso_ampliado(self):
        class Videos(ServidorFalso):
            def request(self, method, path, body=None, query=None):
                if path.endswith('/Items'):
                    return {'Items': [
                        {'Id': 'curto', 'RunTimeTicks': 30 * 10_000_000, 'UserData': PRISTINO},
                        {'Id': 'suficiente', 'RunTimeTicks': 360 * 10_000_000, 'UserData': PRISTINO}]}
                return {'Id': path.rsplit('/', 1)[-1], 'UserData': PRISTINO}
        self.assertEqual('suficiente', Videos().escolher_video()['Id'])

    def test_busca_proxima_pagina_quando_os_primeiros_filmes_sao_curtos(self):
        offsets = []
        class Videos(ServidorFalso):
            def request(self, method, path, body=None, query=None):
                if path.endswith('/Items'):
                    offsets.append(query['StartIndex'])
                    if query['StartIndex'] == 0:
                        return {'Items': [{'Id': f'curto-{i}', 'RunTimeTicks': 30 * 10_000_000,
                                           'UserData': PRISTINO} for i in range(200)]}
                    return {'Items': [{'Id': 'adequado', 'RunTimeTicks': 360 * 10_000_000,
                                       'UserData': PRISTINO}]}
                return {'Id': path.rsplit('/', 1)[-1], 'UserData': PRISTINO}
        self.assertEqual('adequado', Videos().escolher_video()['Id'])
        self.assertEqual([0, 200], offsets)

    def test_trabalhos_simultaneos_nunca_pegam_o_mesmo_filme(self):
        # Cada trabalho filtra do seu jeito e o histórico muda no meio: a lista de um nunca é igual à do outro.
        filtros = {'bancada': {}, 'tv': {}, 'desastrado': {'min_ticks': 0, 'apenas_intacto': False}}
        self.assertEqual(set(VEZES), set(filtros))
        vistos = {job: set() for job in filtros}

        def escolher(job, filmes):
            class Videos(ServidorFalso):
                def request(self, method, path, body=None, query=None):
                    if path.endswith('/Items'):
                        return {'Items': deepcopy(filmes)}
                    return next(f for f in filmes if f['Id'] == path.rsplit('/', 1)[-1])
            with mock.patch.dict('os.environ', {'GITHUB_JOB': job}):
                return Videos().escolher_video(**filtros[job])['Id']

        filmes = [{'Id': f'{i:032x}', 'RunTimeTicks': (60 if i % 4 == 0 else 900 + i) * 10_000_000,
                   'UserData': deepcopy(PRISTINO),
                   'MediaStreams': [{'Type': 'Video', 'Codec': 'h264' if i % 3 else 'hevc'}]} for i in range(60)]
        for em_uso in range(12):  # quantos filmes já estavam tocando quando o trabalho leu a lista
            agora = deepcopy(filmes)
            for filme in agora[len(agora) - em_uso:]:
                filme['UserData']['PlayCount'] = 1
            for job in filtros:
                vistos[job].add(escolher(job, agora))
        for a, b in (('bancada', 'desastrado'), ('bancada', 'tv'), ('desastrado', 'tv')):
            self.assertEqual(set(), vistos[a] & vistos[b], f'{a} e {b} pegaram o mesmo filme')
        # Conta com um filme só: melhor dividir do que parar a bancada.
        self.assertEqual(1, len({escolher(job, [dict(filmes[1], UserData=PRISTINO)]) for job in filtros}))

    def test_procura_filme_proprio_nas_outras_paginas_antes_de_dividir(self):
        def ids_de(job):
            with mock.patch.dict('os.environ', {'GITHUB_JOB': job}):
                return next(i for i in (f'{n:032x}' for n in range(1000, 2000)) if not de_outro_trabalho(i))

        def filme(item_id, segundos):
            return {'Id': item_id, 'RunTimeTicks': segundos * 10_000_000, 'UserData': deepcopy(PRISTINO),
                    'MediaStreams': [{'Type': 'Video', 'Codec': 'h264'}]}
        paginas = {0: [filme(f'{i:032x}', 60) for i in range(199)] + [filme(ids_de('desastrado'), 600)],
                   200: [filme(ids_de('bancada'), 900)]}

        class Videos(ServidorFalso):
            def request(self, method, path, body=None, query=None):
                if path.endswith('/Items'):
                    return {'Items': deepcopy(paginas[query['StartIndex']])}
                return next(f for p in paginas.values() for f in p if f['Id'] == path.rsplit('/', 1)[-1])
        for job in ('desastrado', 'bancada'):
            with mock.patch.dict('os.environ', {'GITHUB_JOB': job}):
                self.assertEqual(ids_de(job), Videos().escolher_video()['Id'], job)

    def test_todo_trabalho_que_usa_a_conta_do_ci_tem_a_sua_vez(self):
        fluxos = Path(__file__).resolve().parents[4] / '.github/workflows'
        jobs = set()
        for fluxo in fluxos.glob('*.yml'):
            job = None
            for linha in fluxo.read_text().split('\njobs:\n')[-1].splitlines():
                if linha[:2] == '  ' and linha[2:3].isalpha() and linha.endswith(':'):
                    job = linha.strip(' :')
                elif 'secrets.HEISUCA_CI_CONTA' in linha:
                    jobs.add(job)
        self.assertEqual(jobs, set(VEZES))
        self.assertEqual(len(VEZES), len(set(VEZES)))

    def test_o_desastrado_pede_filme_mesmo_com_historico(self):
        self.assertIn("escolher_video(min_ticks=0, tipos='Movie', apenas_intacto=False)",
                      (Path(__file__).parent / 'caos.py').read_text())

    def test_abre_a_conta_do_ci_com_a_senha_e_escolhe_o_video(self):
        entradas = []
        class Fake:
            token = None
            def __init__(self, base): self.base = base
            def autenticar(self, name, senha=''):
                entradas.append((name, senha))
                self.token = 'token'
            # Outro trabalho do CI pode estar tocando com a mesma conta: isso não impede a abertura.
            def ocupado(self, **_): raise AssertionError('não é para perguntar se a conta está ocupada')
            def logout(self): raise AssertionError('sessão boa não sai')
            def escolher_video(self): return {'Id': 'filme', 'UserData': PRISTINO}
        client, video = abrir_conta('https://exemplo.invalid', 'conta', 'segredo', Fake)
        self.assertEqual(entradas, [('conta', 'segredo')])
        self.assertEqual(client.base, 'https://exemplo.invalid')
        self.assertEqual(video['Id'], 'filme')

    def test_senha_vai_no_corpo_do_login_e_continua_vazia_por_padrao(self):
        for argumentos, esperado in ((('conta', 'segredo'), 'segredo'), (('conta',), '')):
            servidor = Servidor('https://exemplo.invalid')
            with mock.patch.object(servidor, 'request',
                                   return_value={'AccessToken': 't', 'User': {'Id': 'u'}}) as pedido:
                servidor.autenticar(*argumentos)
            pedido.assert_called_once_with('POST', '/Users/AuthenticateByName', {'Username': 'conta', 'Pw': esperado})

    def test_sem_servidor_conta_ou_senha_a_bancada_nem_comeca(self):
        for base, conta, senha in (('', 'conta', 'segredo'), ('https://exemplo.invalid', '', 'segredo'),
                                   ('https://exemplo.invalid', 'conta', '')):
            with self.assertRaises(BancadaIndisponivel) as erro:
                exigir_segredos(base, conta, senha)
            self.assertIn('Segredos da bancada', str(erro.exception))
            self.assertNotIn('segredo', str(erro.exception))
        exigir_segredos('https://exemplo.invalid', 'conta', 'segredo')

    def test_so_a_senha_no_segredo_nao_vira_tentativa_com_a_conta_de_mentira(self):
        with self.assertRaises(BancadaIndisponivel):
            exigir_segredos('https://exemplo.invalid', CONTA_DE_MENTIRA, 'segredo')

    def test_senha_do_segredo_chega_inteira(self):
        codigo = 'import servidor; print(repr(servidor.SENHA))'
        saida = subprocess.run([sys.executable, '-c', codigo], capture_output=True, text=True, check=True,
                               cwd=Path(__file__).parent, env={**os.environ, 'HEISUCA_CI_SENHA': ' com espaço \n'})
        self.assertEqual(saida.stdout.strip(), repr(' com espaço '))

    def test_token_vai_no_authorization_porque_o_servidor_recusa_o_cabecalho_legado(self):
        # 30/10: EnableLegacyAuthorization=false; só X-Emby-Token dava 401 em todas as contas.
        enviados = []
        def urlopen(request, timeout):
            enviados.append(dict(request.header_items()))
            return io.BytesIO(b'[]')
        client = Servidor('https://exemplo.invalid', 'token-falso', 'abc-def', 'aparelho')
        with mock.patch('servidor.urllib.request.urlopen', side_effect=urlopen):
            client.request('GET', '/Sessions')
        self.assertIn('Token="token-falso"', enviados[0]['Authorization'])
        self.assertIn('DeviceId="aparelho"', enviados[0]['Authorization'])

    def test_login_sem_token_nao_manda_token_vazio(self):
        enviados = []
        def urlopen(request, timeout):
            enviados.append(dict(request.header_items()))
            return io.BytesIO(b'{}')
        with mock.patch('servidor.urllib.request.urlopen', side_effect=urlopen):
            Servidor('https://exemplo.invalid', device='aparelho').request('POST', '/Users/AuthenticateByName', {})
        self.assertNotIn('Token=', enviados[0]['Authorization'])
        self.assertNotIn('X-emby-token', enviados[0])

    def test_conta_que_nao_abre_mostra_o_erro_do_servidor_e_sai(self):
        saidas = []
        class Fake:
            token = None
            def __init__(self, base): self.ultimo_erro = None
            def autenticar(self, name, senha=''): self.token = 'token'
            def escolher_video(self):
                self.ultimo_erro = 'GET /Users -> HTTP 401'
                raise BancadaIndisponivel('Sem resposta')
            def logout(self): saidas.append(self.token)
        with self.assertRaises(BancadaIndisponivel) as erro:
            abrir_conta('https://exemplo.invalid', 'conta', 'segredo', Fake)
        self.assertEqual(saidas, ['token'])
        self.assertIn('GET /Users -> HTTP 401', str(erro.exception))
        for privado in ('token', 'segredo', 'conta-'):
            self.assertNotIn(privado, str(erro.exception))

    def test_sessao_pausada_tambem_faz_conta_ser_poupada(self):
        client = ServidorFalso(sessions=[{'UserId': 'ABCDEF', 'DeviceId': 'outro',
            'NowPlayingItem': {'Id': 'filme'}, 'PlayState': {'IsPaused': True}}])
        self.assertTrue(client.ocupado())
        self.assertFalse(client.ocupado(exceto_device='outro'))

    def test_qualquer_historico_impede_escolha_do_item(self):
        self.assertTrue(intacto(PRISTINO))
        for key, value in [('Played', True), ('PlaybackPositionTicks', 1), ('PlayCount', 1), ('LastPlayedDate', '2026-01-01')]:
            changed = {**PRISTINO, key: value}
            self.assertFalse(intacto(changed), key)
            client = ServidorFalso()
            with self.assertRaises(RestauracaoFalhou): client.restaurar('filme', changed)
            self.assertEqual(client.calls, [])

    def test_reset_oficial_restaura_quatro_campos_e_preserva_favorito(self):
        after = {**PRISTINO, 'Played': True, 'PlayCount': 1, 'PlaybackPositionTicks': 30, 'LastPlayedDate': '2026-10-25'}
        client = ServidorFalso(data=after)
        client.restaurar('filme', PRISTINO)
        self.assertEqual(estado(client.data), estado(PRISTINO))
        self.assertEqual([c for c in client.calls if c[0] == 'DELETE'], [('DELETE', '/Users/abc-def/PlayedItems/filme')])

    def test_nao_declara_restaurado_quando_servidor_nao_confirma(self):
        client = ServidorFalso(data={**PRISTINO, 'PlaybackPositionTicks': 15}, reset=False)
        with self.assertRaises(RestauracaoFalhou): client.restaurar('filme', PRISTINO)

    def test_nao_apaga_uso_de_outra_sessao_no_mesmo_item(self):
        client = ServidorFalso(sessions=[{'UserId': 'abcdef', 'DeviceId': 'externo', 'NowPlayingItem': {'Id': 'filme'}}])
        with self.assertRaises(RestauracaoFalhou): client.restaurar('filme', PRISTINO)
        self.assertFalse(any(method == 'DELETE' for method, _ in client.calls))

    def test_espera_a_outra_sessao_largar_o_item_antes_de_restaurar(self):
        ocupada = [{'UserId': 'abcdef', 'DeviceId': 'externo', 'NowPlayingItem': {'Id': 'filme'}}]
        client = ServidorFalso(sessions=ocupada, data={**PRISTINO, 'PlayCount': 1})
        with mock.patch('servidor.time.sleep', side_effect=lambda _s: client.sessions.clear()):
            client.restaurar('filme', PRISTINO, espera=60)
        self.assertEqual(estado(client.data), estado(PRISTINO))

    def test_desiste_de_esperar_no_prazo_sem_apagar_nada(self):
        client = ServidorFalso(sessions=[{'UserId': 'abcdef', 'DeviceId': 'externo', 'NowPlayingItem': {'Id': 'filme'}}])
        relogio = iter(range(0, 10_000, 5))
        with mock.patch('servidor.time.sleep'), mock.patch('servidor.time.monotonic', side_effect=lambda: next(relogio)):
            with self.assertRaises(RestauracaoFalhou): client.restaurar('filme', PRISTINO, espera=60)
        self.assertFalse(any(method == 'DELETE' for method, _ in client.calls))

    def test_log_omite_nome_cru_codificado_token_e_endereco(self):
        text = 'Pessoa-á PESSOA-Á Pessoa-%C3%A1 Pessoa-\\u00e1 https://exemplo.invalid/a 0123456789abcdef0123456789abcdef'
        result = limpar_log(text, ['Pessoa-á'], 'https://exemplo.invalid')
        for forbidden in ['Pessoa', 'PESSOA', 'exemplo.invalid', '0123456789abcdef']:
            self.assertNotIn(forbidden, result)

    def test_escolher_video_caos_aceita_episodio_e_item_com_historico(self):
        class Midias(ServidorFalso):
            def request(self, method, path, body=None, query=None):
                if path.endswith('/Items'):
                    return {'Items': [
                        {'Id': 'ep-1', 'RunTimeTicks': 60 * 10_000_000,
                         'UserData': {**PRISTINO, 'Played': True},
                         'MediaStreams': [{'Type': 'Video', 'Codec': 'h264'}]}]}
                return {'Id': path.rsplit('/', 1)[-1], 'UserData': {**PRISTINO, 'Played': True}}
        m = Midias()
        video = m.escolher_video(min_ticks=50 * 10_000_000, tipos='Movie,Episode', apenas_intacto=False)
        self.assertEqual(video['Id'], 'ep-1')

    def test_escolher_video_caos_aceita_tipos_none_e_duracao_zero(self):
        class Midias(ServidorFalso):
            def request(self, method, path, body=None, query=None):
                if path.endswith('/Items'):
                    return {'Items': [
                        {'Id': 'video-qualquer', 'RunTimeTicks': 10 * 10_000_000,
                         'UserData': {**PRISTINO, 'Played': True}}]}
                return {'Id': path.rsplit('/', 1)[-1], 'UserData': {**PRISTINO, 'Played': True}}
        m = Midias()
        video = m.escolher_video(min_ticks=0, tipos=None, apenas_intacto=False)
        self.assertEqual(video['Id'], 'video-qualquer')

    def test_escolher_video_fallback_sem_include_item_types(self):
        consultas = []
        class Midias(ServidorFalso):
            def request(self, method, path, body=None, query=None):
                if path.endswith('/Items'):
                    consultas.append(dict(query))
                    if 'IncludeItemTypes' in query:
                        return {'Items': []}
                    return {'Items': [{'Id': 'salvo', 'RunTimeTicks': 20 * 10_000_000, 'UserData': PRISTINO}]}
                return {'Id': path.rsplit('/', 1)[-1], 'UserData': PRISTINO}
        m = Midias()
        video = m.escolher_video(min_ticks=0, tipos='Movie,Episode', apenas_intacto=False)
        self.assertEqual(video['Id'], 'salvo')
        self.assertEqual(len(consultas), 2)
        self.assertNotIn('IncludeItemTypes', consultas[1])

    def test_escolher_video_acha_streams_em_media_sources(self):
        class Midias(ServidorFalso):
            def request(self, method, path, body=None, query=None):
                if path.endswith('/Items'):
                    return {'Items': [{
                        'Id': 'midia-sources',
                        'RunTimeTicks': 60 * 10_000_000,
                        'UserData': PRISTINO,
                        'MediaSources': [{'MediaStreams': [{'Type': 'Video', 'Codec': 'h264'}]}]
                    }]}
                return {'Id': path.rsplit('/', 1)[-1], 'UserData': PRISTINO}
        m = Midias()
        video = m.escolher_video(min_ticks=0, tipos=None, apenas_intacto=False)
        self.assertEqual(video['Id'], 'midia-sources')

    def test_restaurar_item_com_historico_nao_lanca_quando_apenas_intacto_falso(self):
        client = ServidorFalso(data={**PRISTINO, 'Played': True, 'PlaybackPositionTicks': 500})
        client.restaurar('filme', {**PRISTINO, 'Played': True, 'PlaybackPositionTicks': 500}, apenas_intacto=False)
        self.assertTrue(any(method == 'POST' for method, _ in client.calls))


if __name__ == '__main__': unittest.main()
