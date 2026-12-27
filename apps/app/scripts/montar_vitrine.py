#!/usr/bin/env python3
"""Vitrine da loja: sobe, só para esta execução, um Jellyfin de demonstração com os filmes abertos da Blender.

Usado pelo workflow heisuca-vitrine; o servidor existe apenas em 127.0.0.1 da máquina do CI e some com ela.
O acervo (textos em português e arte com licença aberta) está em scripts/vitrine_acervo/. A senha da conta é
sorteada a cada execução e fica em .vitrine/servidor.json, que serve de --dart-define-from-file.

Só o Sintel toca de verdade. Os outros títulos são um quadro parado com a duração do filme original: aparecem
no catálogo, com a arte e os dados certos, sem baixar dezenas de gigabytes.

Uso: montar_vitrine.py --sintel ARQUIVO.mkv [--perfil celular|tv]
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import re
import secrets
import shutil
import string
import subprocess
import time
import urllib.error
import urllib.parse
import urllib.request
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parents[1]
ACERVO = ROOT / 'scripts/vitrine_acervo'
TRABALHO = ROOT / '.vitrine/servidor'
SAIDA = ROOT / '.vitrine/servidor.json'
PORTA = 8096
BASE = f'http://127.0.0.1:{PORTA}'
JELLYFIN = 'jellyfin/jellyfin:10.11.11'
PORTEIRO = 'nginx:1.29-alpine'
SERVIDOR, CONTA = 'Cinema de casa', 'Sala'  # sem acento: na TV o nome é digitado no teclado da tela

# O destaque do Início sorteia até 8 títulos. O Jellyfin lê "fundo,logo" como "um ou outro", então todos entrariam:
# os escolhidos levam a etiqueta "vitrine", e o porteiro acrescenta esse filtro ao pedido do destaque. No celular entram
# os oito de melhor arte; na TV só o Sintel, porque o percurso abre a ficha e o player a partir do destaque.
DESTAQUES = {
    'celular': {'sprite-fright', 'sintel', 'charge', 'spring', 'cosmos-laundromat', 'wing-it', 'big-buck-bunny',
                'caminandes'},
    'tv': {'sintel'},
}

NGINX = """
map $http_upgrade $conexao { default upgrade; '' close; }
server {
  listen 80;
  location = /cgflix/emalta.json { alias /vitrine/emalta.json; default_type application/json; }
  location /cgflix/ { return 404; }
  location / {
    if ($args ~* "ImageTypes=Backdrop(,|%2C)Logo") { set $args "$args&Tags=vitrine"; }
    proxy_pass http://vitrine-jellyfin:8096;
    proxy_http_version 1.1;
    proxy_set_header Host $http_host;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection $conexao;
    proxy_buffering off;
    proxy_read_timeout 600s;
  }
}
"""


def rodar(*cmd):
    r = subprocess.run([str(c) for c in cmd], stdin=subprocess.DEVNULL, capture_output=True, text=True)
    if r.returncode:
        raise SystemExit(f'{cmd[0]} falhou: {r.stderr.strip()[-800:]}')
    return r.stdout.strip()


def nome_de_arquivo(titulo):
    return re.sub(r'\s+', ' ', re.sub(r'[:/\\?*"<>|!]', ' ', titulo)).strip()


def nfo(raiz, dados, listas=()):
    linhas = [f'  <{k}>{escape(str(v))}</{k}>' for k, v in dados.items() if v is not None]
    linhas += [f'  <{k}>{escape(v)}</{k}>' for k, v in listas]
    return f'<?xml version="1.0" encoding="utf-8" standalone="yes"?>\n<{raiz}>\n' + '\n'.join(linhas) + f'\n</{raiz}>\n'


def quadro_parado(imagem, destino, segundos):
    """Vídeo leve com a duração do original: um quadro por segundo, em Full HD, com áudio mudo."""
    rodar('ffmpeg', '-loglevel', 'error', '-y', '-loop', '1', '-framerate', '1', '-i', imagem,
          '-f', 'lavfi', '-i', 'anullsrc=r=48000:cl=stereo', '-t', segundos,
          '-vf', 'scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080,format=yuv420p',
          '-c:v', 'libx264', '-preset', 'ultrafast', '-tune', 'stillimage', '-c:a', 'aac', '-b:a', '64k',
          '-movflags', '+faststart', destino)


def sintel(origem, destino):
    """O filme inteiro, sem recodificar, com a legenda em português na frente e ligada."""
    rodar('ffmpeg', '-loglevel', 'error', '-y', '-i', origem, '-map', '0:v:0', '-map', '0:a:0',
          *[p for i in ('por', 'eng', 'spa', 'fre') for p in ('-map', f'0:s:m:language:{i}')],
          '-c', 'copy', '-metadata', 'title=', '-metadata:s:a:0', 'title=',
          '-disposition:s', '0', '-disposition:s:0', 'default', destino)


def copiar_arte(slug, pasta):
    arte = ACERVO / 'arte' / slug
    for nome in ('poster.jpg', 'backdrop.jpg', 'logo.png'):
        shutil.copy(arte / nome, pasta / nome)


def montar_arquivos(acervo, origem_sintel, perfil):
    midia = TRABALHO / 'midia'
    tarefas, agora = [], datetime.now()
    destaques = DESTAQUES[perfil]
    for i, f in enumerate(acervo['filmes']):
        nome = f"{nome_de_arquivo(f['titulo'])} ({f['ano']})"
        pasta = midia / 'Filmes' / nome
        pasta.mkdir(parents=True)
        copiar_arte(f['slug'], pasta)
        (pasta / f'{nome}.nfo').write_text(nfo('movie', {
            'title': f['titulo'], 'plot': f['sinopse'], 'year': f['ano'], 'premiered': f"{f['ano']}-07-01",
            'rating': f.get('nota'), 'lockdata': 'true',
            'dateadded': (agora - timedelta(days=1 + i)).strftime('%Y-%m-%d %H:%M:%S'),
        }, [('genre', g) for g in f['generos']] + [('studio', f['estudio'])]
           + [('tag', 'vitrine')] * (f['slug'] in destaques)), encoding='utf-8')
        if f.get('arquivo') == 'sintel':
            tarefas.append((sintel, origem_sintel, pasta / f'{nome}.mkv'))
        else:
            tarefas.append((quadro_parado, pasta / 'backdrop.jpg', pasta / f'{nome}.mp4', f['segundos']))

    s = acervo['serie']
    pasta = midia / 'Series' / f"{s['titulo']} ({s['ano']})"
    temporada = pasta / 'Season 01'
    temporada.mkdir(parents=True)
    copiar_arte(s['slug'], pasta)
    shutil.copy(pasta / 'poster.jpg', pasta / 'season01-poster.jpg')
    (pasta / 'tvshow.nfo').write_text(nfo('tvshow', {
        'title': s['titulo'], 'plot': s['sinopse'], 'year': s['ano'], 'premiered': f"{s['ano']}-07-01",
        'rating': s.get('nota'), 'lockdata': 'true',
    }, [('genre', g) for g in s['generos']] + [('studio', s['estudio'])]
       + [('tag', 'vitrine')] * (s['slug'] in destaques)), encoding='utf-8')
    for n, ep in enumerate(s['episodios'], 1):
        base = f"{s['titulo']} S01E{n:02d}"
        imagem = ACERVO / 'arte' / s['slug'] / f'ep{n}.jpg'
        shutil.copy(imagem, temporada / f'{base}-thumb.jpg')
        (temporada / f'{base}.nfo').write_text(nfo('episodedetails', {
            'title': ep['titulo'], 'plot': ep['sinopse'], 'season': 1, 'episode': n, 'lockdata': 'true',
            'dateadded': (agora - timedelta(days=1, hours=n)).strftime('%Y-%m-%d %H:%M:%S'),
        }), encoding='utf-8')
        tarefas.append((quadro_parado, imagem, temporada / f'{base}.mp4', ep['segundos']))
    with ThreadPoolExecutor(4) as fila:
        for feito in [fila.submit(t[0], *t[1:]) for t in tarefas]:
            feito.result()
    print(f'Acervo: {len(tarefas)} vídeos prontos.', flush=True)


def subir():
    (TRABALHO / 'config').mkdir(parents=True, exist_ok=True)
    porta = TRABALHO / 'porteiro'
    porta.mkdir(exist_ok=True)
    porta.chmod(0o755)
    (TRABALHO / 'nginx.conf').write_text(NGINX)
    rodar('docker', 'network', 'create', 'vitrine')
    rodar('docker', 'run', '-d', '--name', 'vitrine-jellyfin', '--network', 'vitrine',
          '-v', f'{TRABALHO}/config:/config', '-v', f'{TRABALHO}/midia:/media:ro', JELLYFIN)
    rodar('docker', 'run', '-d', '--name', 'vitrine-porteiro', '--network', 'vitrine',
          '-p', f'127.0.0.1:{PORTA}:80', '-v', f'{porta}:/vitrine:ro',
          '-v', f'{TRABALHO}/nginx.conf:/etc/nginx/conf.d/default.conf:ro', PORTEIRO)


class Jellyfin:
    token = ''

    def __call__(self, metodo, caminho, corpo=None, **consulta):
        if consulta:
            caminho += '?' + urllib.parse.urlencode(consulta)
        cabecalho = 'MediaBrowser Client="Vitrine", Device="CI", DeviceId="vitrine-ci", Version="1.0"'
        if self.token:
            cabecalho += f', Token="{self.token}"'
        pedido = urllib.request.Request(
            BASE + caminho, method=metodo,
            data=json.dumps(corpo).encode() if corpo is not None else (b'' if metodo == 'POST' else None),
            headers={'Authorization': cabecalho, 'Content-Type': 'application/json'})
        with urllib.request.urlopen(pedido, timeout=30) as r:
            dados = r.read()
        return json.loads(dados) if dados[:1] in (b'{', b'[') else None


def insistir(acao, etapa, segundos=120):
    limite = time.time() + segundos
    while True:
        try:
            r = acao()
            if r is not False:
                return r
            erro = 'ainda não'
        except (OSError, ValueError) as e:  # HTTPError e URLError são OSError
            erro = f'{e} {e.read()[:300]!r}' if isinstance(e, urllib.error.HTTPError) else str(e)
        if time.time() > limite:
            subprocess.run(['docker', 'logs', '--tail', '40', 'vitrine-jellyfin'], check=False)
            raise SystemExit(f'Servidor de demonstração parou em "{etapa}": {erro}')
        time.sleep(1.5)


def biblioteca(jf, nome, tipo, caminho, itens):
    jf('POST', '/Library/VirtualFolders', {'LibraryOptions': {
        'Enabled': True, 'EnableRealtimeMonitor': False, 'EnableInternetProviders': False,
        'PathInfos': [{'Path': caminho}], 'PreferredMetadataLanguage': 'pt', 'MetadataCountryCode': 'BR',
        'LocalMetadataReaderOrder': ['Nfo'], 'MetadataSavers': [], 'SaveLocalMetadata': False,
        'EnableChapterImageExtraction': False, 'EnableTrickplayImageExtraction': False,
        'TypeOptions': [{'Type': t, 'MetadataFetchers': [], 'MetadataFetcherOrder': [], 'ImageFetchers': [],
                         'ImageFetcherOrder': []} for t in itens],
    }}, name=nome, collectionType=tipo, refreshLibrary='false')


def configurar(acervo, senha):
    jf = Jellyfin()
    # Enquanto liga, o Jellyfin 10.11 responde por um servidor provisório, sem este campo.
    insistir(lambda: jf('GET', '/System/Info/Public').get('StartupWizardCompleted') is False, 'início', 180)
    insistir(lambda: jf('POST', '/Startup/Configuration', {
        'ServerName': SERVIDOR, 'UICulture': 'pt-BR', 'MetadataCountryCode': 'BR',
        'PreferredMetadataLanguage': 'pt'}), 'idioma')
    insistir(lambda: jf('GET', '/Startup/User'), 'primeira conta')
    insistir(lambda: jf('POST', '/Startup/User', {'Name': CONTA, 'Password': senha}), 'conta')
    jf('POST', '/Startup/RemoteAccess', {'EnableRemoteAccess': True, 'EnableAutomaticPortMapping': False})
    jf('POST', '/Startup/Complete')
    entrada = insistir(lambda: jf('POST', '/Users/AuthenticateByName', {'Username': CONTA, 'Pw': senha}), 'entrada')
    jf.token, conta = entrada['AccessToken'], entrada['User']

    ajustes = jf('GET', '/System/Configuration')
    if ajustes.get('ServerName') != SERVIDOR:
        jf('POST', '/System/Configuration', {**ajustes, 'ServerName': SERVIDOR})
    jf('POST', '/Users/Configuration', {**conta['Configuration'], 'SubtitleLanguagePreference': 'por',
                                        'SubtitleMode': 'Always'}, userId=conta['Id'])
    biblioteca(jf, 'Filmes', 'movies', '/media/Filmes', ['Movie'])
    biblioteca(jf, 'Séries', 'tvshows', '/media/Series', ['Series', 'Season', 'Episode'])
    jf('POST', '/Library/Refresh')

    filmes, episodios = acervo['filmes'], acervo['serie']['episodios']
    esperado = len(filmes) + 1 + len(episodios)

    def itens():
        r = jf('GET', '/Items', userId=conta['Id'], recursive='true', includeItemTypes='Movie,Series,Episode',
               fields='Genres,Overview,MediaStreams')['Items']
        pronto = len(r) == esperado and all(i.get('RunTimeTicks') or i['Type'] == 'Series' for i in r)
        return r if pronto and all(i.get('Overview') for i in r) else False

    lista = insistir(itens, f'leitura dos {esperado} títulos', 180)
    por_titulo = {(i['Type'], i['Name']): i for i in lista}
    por_slug = {f['slug']: por_titulo['Movie', f['titulo']] for f in filmes}
    por_slug[acervo['serie']['slug']] = por_titulo['Series', acervo['serie']['titulo']]
    for n, ep in enumerate(episodios, 1):
        por_slug[f'episodio-{n}'] = por_titulo['Episode', ep['titulo']]
    return jf, conta, por_slug


def marcar(jf, conta, por_slug, acervo, perfil):
    """Continuar assistindo, favoritos e vistos. A ordem de Continuar é a do acervo; na TV o Sintel vem primeiro:
    lá o destaque grande do Início é o primeiro de Continuar assistindo, e é por ele que se abrem a ficha e o player."""
    ordem = list(acervo['continuar'].items())
    if perfil == 'tv':
        ordem.sort(key=lambda par: par[0] != 'sintel')
    agora = datetime.now(timezone.utc)
    dados = {}
    for i, (slug, parte) in enumerate(ordem):
        dados[slug] = {'PlaybackPositionTicks': int(por_slug[slug]['RunTimeTicks'] * parte), 'Played': False,
                       'LastPlayedDate': (agora - timedelta(hours=2 + 20 * i)).strftime('%Y-%m-%dT%H:%M:%SZ')}
    for slug in acervo['vistos']:
        dados.setdefault(slug, {})['Played'] = True
    for slug in acervo['favoritos']:
        dados.setdefault(slug, {})['IsFavorite'] = True
    for slug, d in dados.items():
        jf('POST', f"/UserItems/{por_slug[slug]['Id']}/UserData", d, userId=conta['Id'])

    def linha(slug):
        i = por_slug[slug]
        serie = i['Type'] == 'Series'
        return {'id': i['Id'], 'nome': i['Name'], 'tipo': i['Type'], 'biblioteca': 'Séries' if serie else 'Filmes'}

    alta = [linha(s) for s in acervo['emalta']]
    destino = TRABALHO / 'porteiro/emalta.json'
    destino.write_text(json.dumps({'titulo': 'Em alta', 'itens': alta, 'porBiblioteca': {
        'filmes': [i for i in alta if i['tipo'] == 'Movie'],
        'series': [i for i in alta if i['tipo'] == 'Series'], 'animes': []}}, ensure_ascii=False), encoding='utf-8')
    destino.chmod(0o644)
    # Prova rápida do que a tela vai mostrar, antes de gastar tempo com o APK e o emulador.
    publicado = jf('GET', '/cgflix/emalta.json')
    andamento = jf('GET', '/UserItems/Resume', userId=conta['Id'], mediaTypes='Video')['Items']
    heroi = jf('GET', '/Items', userId=conta['Id'], recursive='true', includeItemTypes='Movie,Series',
               imageTypes='Backdrop,Logo')['Items']
    print('Em alta:', len(publicado['itens']), '| Continuar:', [i['Name'] for i in andamento],
          '| Destaque:', sorted(i['Name'] for i in heroi), flush=True)
    if len(andamento) != len(ordem) or len(heroi) != len(DESTAQUES[perfil]):
        raise SystemExit('O acervo de demonstração não ficou como o esperado.')
    legendas = [m.get('Language') for m in por_slug['sintel'].get('MediaStreams', []) if m['Type'] == 'Subtitle']
    if legendas[:1] != ['por']:
        raise SystemExit(f'A legenda em português do Sintel não veio primeiro: {legendas}')


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--sintel', type=Path, required=True)
    ap.add_argument('--perfil', choices=DESTAQUES, default='celular')
    ap.add_argument('--so-arquivos', action='store_true', help='monta as pastas e para antes do Docker')
    args = ap.parse_args()
    if TRABALHO.exists():
        raise SystemExit(f'{TRABALHO} já existe: cada execução monta a vitrine do zero.')
    acervo = json.loads((ACERVO / 'acervo.json').read_text(encoding='utf-8'))
    montar_arquivos(acervo, args.sintel, args.perfil)
    if args.so_arquivos:
        return
    # Dez letras: com oito, as bolinhas ficam iguais à dica do campo vazio e a bancada da TV acha que não digitou.
    senha = ''.join(secrets.choice(string.ascii_lowercase + string.digits) for _ in range(10))
    subir()
    marcar(*configurar(acervo, senha), acervo, args.perfil)
    SAIDA.write_text(json.dumps({'VITRINE_SERVIDOR': BASE, 'VITRINE_CONTA': CONTA, 'VITRINE_SENHA': senha}))
    SAIDA.chmod(0o600)
    print('Servidor de demonstração pronto.', flush=True)


if __name__ == '__main__':
    main()
