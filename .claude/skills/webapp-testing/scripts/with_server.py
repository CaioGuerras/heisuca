#!/usr/bin/env python3
# Derivado de anthropics/skills, skills/webapp-testing/scripts/with_server.py
# (commit e4bb5d960d87126ff3b3a8af1a104b7db67560ba), Apache-2.0, Copyright 2026 Anthropic, PBC.
# ARQUIVO MODIFICADO em 28/11/2026 para o Heisuca:
#   - servidor sem shell (argv por shlex.split) e pasta por servidor em --cwd, no lugar de "cd x && ...";
#   - saída do servidor em arquivo de log (o PIPE sem leitura do original podia travar o servidor);
#   - "pronto" = o servidor responde HTTP (http.client), não só aceita conexão;
#   - recusa porta que já está ocupada antes de subir (senão "pronto" seria outro processo);
#   - falha logo se o servidor morrer antes de abrir a porta;
#   - encerra o grupo de processos inteiro no fim (npm/vite deixam filhos);
#   - mensagens em português.
"""Sobe um ou mais servidores locais, espera cada um responder HTTP, roda um comando e encerra tudo.

Uso:
    python3 with_server.py --server "npm run dev" --port 5173 -- node teste.mjs
    python3 with_server.py \\
      --server "python3 -m http.server 8000" --cwd build/web --port 8000 \\
      --server "npm run dev" --cwd site --port 5173 \\
      -- python3 teste.py
"""

import argparse
import http.client
import os
import shlex
import signal
import subprocess
import sys
import tempfile
import time


def porta_aberta(porta):
    """Pronto = o servidor responde HTTP na porta (qualquer código de status)."""
    conexao = http.client.HTTPConnection("localhost", porta, timeout=2)
    try:
        conexao.request("HEAD", "/")
        conexao.getresponse()
        return True
    except (OSError, http.client.HTTPException):
        return False
    finally:
        conexao.close()


def esperar_porta(porta, processo, limite):
    inicio = time.monotonic()
    while time.monotonic() - inicio < limite:
        if processo.poll() is not None:
            return "morreu"
        if porta_aberta(porta):
            return "pronto"
        time.sleep(0.5)
    return "tempo"


def encerrar(processo):
    if processo.poll() is not None:
        return
    try:
        os.killpg(processo.pid, signal.SIGTERM)
        processo.wait(timeout=5)
    except ProcessLookupError:
        return
    except subprocess.TimeoutExpired:
        try:
            os.killpg(processo.pid, signal.SIGKILL)
        except ProcessLookupError:
            return
        processo.wait()


def main():
    p = argparse.ArgumentParser(description="Roda um comando com um ou mais servidores locais no ar.")
    p.add_argument("--server", action="append", dest="servidores", required=True,
                   help="comando do servidor, sem shell (pode repetir)")
    p.add_argument("--port", action="append", dest="portas", type=int, required=True,
                   help="porta de cada servidor, na mesma ordem dos --server")
    p.add_argument("--cwd", action="append", dest="pastas",
                   help="pasta de cada servidor (se usar, um por --server)")
    p.add_argument("--timeout", type=int, default=30, help="segundos de espera por servidor (padrão: 30)")
    p.add_argument("--log-dir", help="pasta dos logs dos servidores (padrão: pasta temporária nova)")
    p.add_argument("comando", nargs=argparse.REMAINDER, help="comando a rodar depois de '--'")
    a = p.parse_args()
    sys.stdout.reconfigure(line_buffering=True)

    comando = a.comando[1:] if a.comando and a.comando[0] == "--" else a.comando
    if not comando:
        p.error("falta o comando depois de '--'")
    if len(a.servidores) != len(a.portas):
        p.error("o número de --server e de --port tem de ser igual")
    if a.pastas is not None and len(a.pastas) != len(a.servidores):
        p.error("use um --cwd para cada --server, ou nenhum")
    pastas = a.pastas or [None] * len(a.servidores)

    pasta_log = a.log_dir or tempfile.mkdtemp(prefix="with_server_")
    os.makedirs(pasta_log, exist_ok=True)

    processos = []
    try:
        for i, (cmd, porta, pasta) in enumerate(zip(a.servidores, a.portas, pastas), start=1):
            if porta_aberta(porta):
                raise RuntimeError(f"a porta {porta} já está ocupada; feche o que está nela ou use outra")
            log = os.path.join(pasta_log, f"servidor{i}.log")
            print(f"Subindo servidor {i}/{len(a.servidores)}: {cmd} (log: {log})")
            with open(log, "wb") as saida:
                processo = subprocess.Popen(shlex.split(cmd), cwd=pasta, stdin=subprocess.DEVNULL,
                                            stdout=saida, stderr=subprocess.STDOUT, start_new_session=True)
            processos.append(processo)
            estado = esperar_porta(porta, processo, a.timeout)
            if estado == "morreu":
                raise RuntimeError(f"o servidor {i} terminou (código {processo.returncode}) antes de responder; veja {log}")
            if estado == "tempo":
                raise RuntimeError(f"o servidor {i} não respondeu na porta {porta} em {a.timeout} s; veja {log}")
            print(f"Servidor {i} pronto na porta {porta}")

        print(f"Rodando: {shlex.join(comando)}\n")
        resultado = subprocess.run(comando)
        return resultado.returncode
    except RuntimeError as erro:
        print(f"Erro: {erro}", file=sys.stderr)
        return 1
    finally:
        for processo in reversed(processos):
            encerrar(processo)
        if processos:
            print(f"{len(processos)} servidor(es) encerrado(s). Logs em {pasta_log}")


if __name__ == "__main__":
    sys.exit(main())
