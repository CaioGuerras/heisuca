import json
import shutil
import subprocess
import tempfile
import unittest
import urllib.error
import urllib.request
from pathlib import Path

from servidor_com_video import EPISODIOS, FAIXAS, gerar_video, ligar, responder, trecho


class Respostas(unittest.TestCase):
    def itens(self, url):
        codigo, corpo = responder('GET', url)
        self.assertEqual(codigo, 200)
        return [i['Id'] for i in corpo['Items']]

    def test_filme_tem_o_que_o_player_precisa(self):
        for url in ('/Users/usuario-falso/Items/filme', '/Items/filme'):
            self.assertEqual(responder('GET', url)[1]['MediaSources'][0]['MediaStreams'], FAIXAS)
        self.assertTrue(responder('POST', '/Items/filme/PlaybackInfo?userId=x')[1]['MediaSources'][0]['SupportsDirectPlay'])
        self.assertIn('MediaSources', responder('GET', '/Items/Latest?ParentId=filmes')[1][0])

    def test_serie_tem_duas_temporadas_com_episodios(self):
        self.assertEqual(self.itens('/Shows/serie/Seasons?userId=x'), ['temporada-1', 'temporada-2'])
        self.assertEqual(self.itens('/Items?ParentId=serie'), ['temporada-1', 'temporada-2'])
        self.assertEqual(len(self.itens('/Shows/serie/Episodes')), len(EPISODIOS))
        dois = ['episodio-2-1', 'episodio-2-2', 'episodio-2-3']
        self.assertEqual(self.itens('/Shows/serie/Episodes?SeasonId=temporada-2'), dois)
        self.assertEqual(self.itens('/Items?ParentId=temporada-2'), dois)

    def test_busca_so_devolve_o_que_bate(self):
        self.assertEqual(self.itens('/Items?searchTerm=viagem'), ['filme'])
        self.assertEqual(self.itens('/Items?searchTerm=viagem&IncludeItemTypes=Series'), [])
        self.assertEqual(self.itens('/Items?searchTerm=nada+disso'), [])

    def test_o_resto_vem_do_servidor_falso(self):
        self.assertEqual(responder('GET', '/System/Info/Public')[1]['Id'], 'servidor-falso')
        self.assertEqual(responder('POST', '/Sessions/Playing'), (204, None))

    def test_trecho(self):
        self.assertIsNone(trecho(None, 100))
        self.assertEqual(trecho('bytes=0-', 100), (0, 99))
        self.assertEqual(trecho('bytes=10-19', 100), (10, 19))
        self.assertEqual(trecho('bytes=90-500', 100), (90, 99))
        self.assertEqual(trecho('bytes=-10', 100), (90, 99))
        with self.assertRaises(ValueError):
            trecho('bytes=100-', 100)


class NoAr(unittest.TestCase):
    def setUp(self):
        self.pasta = tempfile.TemporaryDirectory()
        self.addCleanup(self.pasta.cleanup)
        video = Path(self.pasta.name) / 'video.mkv'
        video.write_bytes(bytes(range(100)))
        servidor, self.tratador = ligar(video, porta=0)
        self.addCleanup(servidor.server_close)
        self.addCleanup(servidor.shutdown)
        self.base = f'http://127.0.0.1:{servidor.server_address[1]}'

    def pedir(self, caminho, metodo='GET', **cabecalhos):
        pedido = urllib.request.Request(self.base + caminho, method=metodo, headers=cabecalhos,
                                        data=b'{}' if metodo == 'POST' else None)
        with urllib.request.urlopen(pedido, timeout=5) as resposta:
            return resposta.status, dict(resposta.headers), resposta.read()

    def test_video_inteiro_e_em_trechos(self):
        self.assertEqual(self.pedir('/Videos/filme/stream.mkv?Static=true')[2], bytes(range(100)))
        codigo, cabecalhos, corpo = self.pedir('/Videos/filme/stream', Range='bytes=10-19')
        self.assertEqual((codigo, corpo), (206, bytes(range(10, 20))))
        self.assertEqual(cabecalhos['Content-Range'], 'bytes 10-19/100')
        codigo, cabecalhos, corpo = self.pedir('/Videos/filme/stream', 'HEAD')
        self.assertEqual((codigo, cabecalhos['Content-Length'], corpo), (200, '100', b''))
        with self.assertRaises(urllib.error.HTTPError) as erro:
            self.pedir('/Videos/filme/stream', Range='bytes=100-')
        self.assertEqual(erro.exception.code, 416)
        self.assertEqual(self.tratador.trechos, [(0, 99), (10, 19)])

    def test_anota_so_os_relatos_de_uso(self):
        self.pedir('/Items/filme/PlaybackInfo', 'POST')
        self.pedir('/Sessions/Capabilities/Full', 'POST')
        self.assertEqual(self.tratador.relatos, [])
        self.pedir('/Sessions/Playing/Progress', 'POST')
        self.pedir('/UserPlayedItems/filme', 'POST')
        self.pedir('/Users/usuario-falso/PlayedItems/filme', 'POST')
        self.assertEqual(self.tratador.relatos, [
            'POST /Sessions/Playing/Progress', 'POST /UserPlayedItems/filme',
            'POST /Users/usuario-falso/PlayedItems/filme'])
        self.assertEqual(json.loads(self.pedir('/bancada/relatos')[2]), self.tratador.relatos)


@unittest.skipUnless(shutil.which('ffmpeg') and shutil.which('ffprobe'), 'sem ffmpeg nesta máquina')
class Video(unittest.TestCase):
    def test_o_arquivo_tem_as_faixas_anunciadas(self):
        with tempfile.TemporaryDirectory() as pasta:
            video = gerar_video(Path(pasta) / 'video.mkv', segundos=8)
            saida = subprocess.run(['ffprobe', '-v', 'error', '-show_streams', '-of', 'json', str(video)],
                                   capture_output=True, check=True, timeout=30).stdout
        faixas = json.loads(saida)['streams']
        self.assertEqual([(f['codec_type'], f['codec_name']) for f in faixas],
                         [(f['Type'].lower(), f['Codec']) for f in FAIXAS])
        self.assertEqual([f['tags']['language'] for f in faixas[1:]], ['por', 'jpn', 'por', 'jpn'])


if __name__ == '__main__':
    unittest.main()
