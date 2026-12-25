"""O servidor falso com um vídeo que toca, duas temporadas e busca, para o teste completo do app.

Também anota os relatos de uso que o app manda (o que assistiu, favoritos, visto): o teste completo não pode deixar
nenhum. O vídeo é gerado na hora pelo ffmpeg; nada de binário no repositório.
"""
import json
import re
import subprocess
import threading
import urllib.parse
from pathlib import Path

import servidor_falso
from servidor_falso import FILME, SERIE, VAZIO

SEGUNDOS = 180
TICKS = 10_000_000
_IDIOMAS = (('por', 'Português'), ('jpn', 'Japonês'))
FAIXAS = [
    {'Index': 0, 'Type': 'Video', 'Codec': 'h264', 'Width': 320, 'Height': 180, 'IsDefault': True},
    *({'Index': i, 'Type': 'Audio', 'Codec': 'aac', 'Channels': 2, 'Language': sigla, 'DisplayTitle': nome,
       'IsDefault': i == 1} for i, (sigla, nome) in enumerate(_IDIOMAS, 1)),
    *({'Index': i, 'Type': 'Subtitle', 'Codec': 'subrip', 'Language': sigla, 'DisplayTitle': nome, 'IsDefault': False,
       'IsExternal': False, 'IsTextSubtitleStream': True, 'DeliveryMethod': 'Embed'}
      for i, (sigla, nome) in enumerate(_IDIOMAS, 3)),
]
FONTE = {'Id': 'filme', 'Name': 'Original', 'Container': 'mkv', 'Protocol': 'File', 'Type': 'Default',
         'RunTimeTicks': SEGUNDOS * TICKS, 'SupportsDirectPlay': True, 'SupportsDirectStream': True,
         'SupportsTranscoding': False, 'DefaultAudioStreamIndex': 1, 'MediaStreams': FAIXAS}
FILME_COM_VIDEO = {**FILME, 'RunTimeTicks': SEGUNDOS * TICKS, 'MediaSources': [FONTE], 'MediaStreams': FAIXAS}
SERIE_COM_TEMPORADAS = {**SERIE, 'ChildCount': 2}
TEMPORADAS = [{'Id': f'temporada-{n}', 'Name': f'Temporada {n}', 'Type': 'Season', 'IndexNumber': n,
               'SeriesId': 'serie', 'SeriesName': SERIE['Name'], 'ChildCount': 3, 'ImageTags': {}} for n in (1, 2)]
EPISODIOS = [{'Id': f'episodio-{t}-{n}', 'Name': f'Capítulo {n}', 'Type': 'Episode', 'IndexNumber': n,
              'ParentIndexNumber': t, 'SeasonId': f'temporada-{t}', 'SeasonName': f'Temporada {t}',
              'SeriesId': 'serie', 'SeriesName': SERIE['Name'], 'RunTimeTicks': SEGUNDOS * TICKS, 'ImageTags': {},
              'UserData': {'Played': False}} for t in (1, 2) for n in (1, 2, 3)]
_ITENS = {i['Id']: i for i in (FILME_COM_VIDEO, SERIE_COM_TEMPORADAS, *TEMPORADAS, *EPISODIOS)}
_RELATO = re.compile(r'^/Sessions/Playing|PlayedItems/|PlayingItems/|FavoriteItems/|/UserData$|/Rating$', re.I)


def _lista(itens):
    return 200, {'Items': itens, 'TotalRecordCount': len(itens)}


def responder(metodo, url):
    """Como o do servidor falso, com vídeo, temporadas e busca."""
    partes = urllib.parse.urlsplit(url)
    caminho = partes.path.rstrip('/')
    consulta = {k.lower(): v[0] for k, v in urllib.parse.parse_qs(partes.query).items()}
    pai = consulta.get('parentid')
    if caminho == '/Items/filme/PlaybackInfo':
        return 200, {'MediaSources': [FONTE], 'PlaySessionId': 'sessao-falsa'}
    if metodo not in ('GET', 'HEAD'):
        return servidor_falso.responder(metodo, url)
    if caminho == '/Shows/serie/Seasons' or (caminho.endswith('/Items') and pai == 'serie'):
        return _lista(TEMPORADAS)
    if caminho == '/Shows/serie/Episodes' or (pai or '').startswith('temporada-'):
        temporada = consulta.get('seasonid') or pai
        numero = consulta.get('season')
        return _lista([e for e in EPISODIOS if (not temporada or e['SeasonId'] == temporada)
                       and (not numero or str(e['ParentIndexNumber']) == numero)])
    if 'searchterm' in consulta:
        termo = consulta['searchterm'].casefold()
        tipos = consulta.get('includeitemtypes', 'Movie,Series').split(',')
        return _lista([i for i in (FILME_COM_VIDEO, SERIE_COM_TEMPORADAS)
                       if termo in i['Name'].casefold() and i['Type'] in tipos])
    codigo, corpo = servidor_falso.responder(metodo, url)
    um = re.search(r'/Items/([\w-]+)$', caminho)
    if um and um[1] in _ITENS:
        return 200, _ITENS[um[1]]
    if isinstance(corpo, list):
        corpo = [_ITENS.get(i.get('Id'), i) for i in corpo]
    elif isinstance(corpo, dict) and corpo is not VAZIO and 'Items' in corpo:
        corpo = {**corpo, 'Items': [_ITENS.get(i.get('Id'), i) for i in corpo['Items']]}
    return codigo, corpo


def trecho(cabecalho, tamanho):
    """(primeiro, último) byte pedido em `Range`, None sem pedido de trecho, ou ValueError se não cabe no arquivo."""
    achado = re.fullmatch(r'bytes=(\d*)-(\d*)', (cabecalho or '').strip())
    if not achado or achado.groups() == ('', ''):
        return None
    comeco, fim = achado.groups()
    if comeco == '':
        primeiro, ultimo = max(0, tamanho - int(fim)), tamanho - 1
    else:
        primeiro, ultimo = int(comeco), min(int(fim or tamanho - 1), tamanho - 1)
    if primeiro > ultimo:
        raise ValueError('Trecho fora do arquivo.')
    return primeiro, ultimo


def gerar_video(destino, segundos=SEGUNDOS):
    """Vídeo mexendo (cores e relógio do ffmpeg), dois áudios e duas legendas, sem depender de arquivo de ninguém."""
    destino = Path(destino)
    legenda = destino.with_suffix('.srt')
    legenda.write_text(''.join(
        f'{n + 1}\n00:{s // 60:02}:{s % 60:02},000 --> 00:{(s + 4) // 60:02}:{(s + 4) % 60:02},000\nLegenda {n + 1}\n\n'
        for n, s in enumerate(range(0, segundos - 5, 5))), encoding='utf-8')
    entradas = ['-f', 'lavfi', '-i', f'testsrc2=size=320x180:rate=24:duration={segundos}']
    for tom in (330, 440):
        entradas += ['-f', 'lavfi', '-i', f'sine=frequency={tom}:sample_rate=48000:duration={segundos}']
    entradas += ['-i', str(legenda), '-i', str(legenda)]
    idiomas = [parte for tipo in ('a', 's') for n, (sigla, nome) in enumerate(_IDIOMAS)
               for parte in (f'-metadata:s:{tipo}:{n}', f'language={sigla}', f'-metadata:s:{tipo}:{n}', f'title={nome}')]
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', *entradas,
                    *(parte for n in range(5) for parte in ('-map', str(n))),
                    '-c:v', 'libx264', '-preset', 'veryfast', '-pix_fmt', 'yuv420p', '-g', '48', '-c:a', 'aac',
                    '-b:a', '64k', '-ac', '2', '-c:s', 'srt', *idiomas, str(destino)], check=True, timeout=300)
    return destino


def criar_tratador(video):
    """Tratador com o vídeo de [video]. Anota em `relatos` o uso que o app contou e em `trechos` quanto do vídeo saiu."""
    dados = Path(video).read_bytes()

    class ComVideo(servidor_falso.Tratador):
        relatos, trechos, trava = [], [], threading.Lock()
        responder = staticmethod(responder)

        def _tratar(self):
            caminho = urllib.parse.urlsplit(self.path).path
            if self.command in ('GET', 'HEAD') and re.match(r'/Videos/filme/stream(\.\w+)?$', caminho):
                return self._video()
            if caminho == '/bancada/relatos':
                return self._relatos()
            if self.command != 'GET' and _RELATO.search(caminho):
                with self.trava:
                    self.relatos.append(f'{self.command} {caminho}')
            if self.command == 'HEAD':
                self.send_response(200)
                self.send_header('Content-Length', '0')
                return self.end_headers()
            return super()._tratar()

        do_GET = do_POST = do_DELETE = do_PUT = do_HEAD = _tratar

        def _relatos(self):
            """O teste pergunta aqui, de dentro do app, o que o servidor recebeu até agora."""
            with self.trava:
                corpo = json.dumps(self.relatos).encode()
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Content-Length', str(len(corpo)))
            self.end_headers()
            self.wfile.write(corpo)

        def _video(self):
            try:
                pedido = trecho(self.headers.get('Range'), len(dados))
            except ValueError:
                self.send_response(416)
                self.send_header('Content-Range', f'bytes */{len(dados)}')
                self.send_header('Content-Length', '0')
                return self.end_headers()
            primeiro, ultimo = pedido or (0, len(dados) - 1)
            self.send_response(206 if pedido else 200)
            self.send_header('Content-Type', 'video/x-matroska')
            self.send_header('Accept-Ranges', 'bytes')
            self.send_header('Content-Length', str(ultimo - primeiro + 1))
            if pedido:
                self.send_header('Content-Range', f'bytes {primeiro}-{ultimo}/{len(dados)}')
            self.end_headers()
            if self.command == 'HEAD':
                return None
            with self.trava:
                self.trechos.append((primeiro, ultimo))
            try:
                self.wfile.write(dados[primeiro:ultimo + 1])
            except (BrokenPipeError, ConnectionResetError):
                self.close_connection = True  # O player larga o trecho quando a pessoa avança ou fecha.
            return None

    return ComVideo


def ligar(video, porta=servidor_falso.PORTA):
    """Sobe o servidor e devolve (servidor, tratador): o tratador guarda `relatos` e `trechos`."""
    tratador = criar_tratador(video)
    return servidor_falso.ligar(porta, tratador), tratador
