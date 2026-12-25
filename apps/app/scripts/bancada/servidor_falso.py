"""Servidor Jellyfin falso para medir o app sem conta, sem segredo e sem rede.

Responde só o bastante para o login e o Início abrirem com um filme e uma série inventados. O emulador chega aqui por
`adb reverse`, em http://localhost (o único endereço sem HTTPS que o app aceita). Aceita qualquer usuário e senha.
"""
import json
import threading
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORTA = 8096
FILME = {'Id': 'filme', 'Name': 'Uma viagem para lembrar', 'Type': 'Movie', 'ProductionYear': 2026,
         'Overview': 'Uma história para assistir em família.', 'CommunityRating': 8.2, 'RunTimeTicks': 54000000000,
         'ImageTags': {}, 'UserData': {'Played': False}}
SERIE = {'Id': 'serie', 'Name': 'Histórias da nossa família', 'Type': 'Series', 'ProductionYear': 2026,
         'Overview': 'Um novo capítulo a cada encontro.', 'ChildCount': 1, 'ImageTags': {}}
BIBLIOTECAS = [{'Id': 'filmes', 'Name': 'Filmes', 'Type': 'CollectionFolder', 'CollectionType': 'movies'},
               {'Id': 'series', 'Name': 'Séries', 'Type': 'CollectionFolder', 'CollectionType': 'tvshows'}]
VAZIO = {'Items': [], 'TotalRecordCount': 0}


def responder(metodo, url):
    """(código, corpo JSON) para um pedido. Função pura, para o teste."""
    partes = urllib.parse.urlsplit(url)
    caminho = partes.path.rstrip('/')
    consulta = {k.lower(): v[0] for k, v in urllib.parse.parse_qs(partes.query).items()}
    pai = consulta.get('parentid')
    if caminho == '/System/Info/Public':
        return 200, {'Id': 'servidor-falso', 'ServerName': 'Servidor de teste', 'Version': '10.11.0',
                     'ProductName': 'Jellyfin Server', 'StartupWizardCompleted': True}
    if caminho == '/Users/AuthenticateByName' and metodo == 'POST':
        return 200, {'AccessToken': 'token-falso', 'ServerId': 'servidor-falso',
                     'User': {'Id': 'usuario-falso', 'Name': 'Teste', 'Policy': {'IsAdministrator': False}}}
    if caminho == '/QuickConnect/Enabled':
        return 200, False
    if caminho in ('/Users/Me', '/Users/usuario-falso'):
        return 200, {'Id': 'usuario-falso', 'Name': 'Teste', 'Policy': {'IsAdministrator': False}, 'Configuration': {}}
    if caminho.startswith('/Sessions/') or metodo == 'POST':
        return 204, None
    if caminho == '/socket' or '/Images/' in caminho:
        return 404, {}
    if caminho.startswith('/cgflix/'):
        return 200, {}
    if caminho.endswith('/Views'):
        return 200, {'Items': BIBLIOTECAS, 'TotalRecordCount': len(BIBLIOTECAS)}
    for item in (FILME, SERIE):
        if caminho.endswith('/Items/' + item['Id']):
            return 200, item
    if caminho.endswith('/Latest'):
        return 200, [SERIE if pai == 'series' else FILME]
    if caminho.endswith('/Items') and pai != 'serie':
        return 200, {'Items': [SERIE if pai == 'series' else FILME], 'TotalRecordCount': 1}
    return 200, VAZIO


class Tratador(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    responder = staticmethod(responder)

    def _tratar(self):
        tamanho = int(self.headers.get('Content-Length') or 0)
        if tamanho:
            self.rfile.read(tamanho)
        codigo, corpo = self.responder(self.command, self.path)
        dados = b'' if corpo is None else json.dumps(corpo, ensure_ascii=False).encode()
        self.send_response(codigo)
        self.send_header('Content-Type', 'application/json; charset=utf-8')
        if codigo != 204:
            self.send_header('Content-Length', str(len(dados)))
        self.end_headers()
        self.wfile.write(dados)

    do_GET = do_POST = do_DELETE = do_PUT = _tratar

    def log_message(self, *args):
        pass


def ligar(porta=PORTA, tratador=Tratador):
    """Sobe o servidor em segundo plano, só em 127.0.0.1. Porta 0 = qualquer livre (`servidor.server_address[1]`)."""
    servidor = ThreadingHTTPServer(('127.0.0.1', porta), tratador)
    threading.Thread(target=servidor.serve_forever, daemon=True).start()
    return servidor
