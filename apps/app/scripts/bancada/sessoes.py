#!/usr/bin/env python3
"""Sessões que o app abre no servidor com a conta da bancada: contar, anotar e encerrar.

A conta é a mesma em todos os jobs do CI. Cada emulador ganha um nome próprio e só as sessões dele são tocadas.
Encerrar não pede administrador: entrar de novo com o mesmo DeviceId faz o Jellyfin cancelar o login anterior daquele
aparelho (SessionManager.GetAuthorizationToken), e o logout logo em seguida cancela o novo.

Como último passo do workflow (`python3 scripts/bancada/sessoes.py`), encerra o que foi anotado mesmo se o emulador
morreu no meio: aí a sessão some de /Sessions, mas o login continuaria valendo.
"""
import json
import os
import tempfile
import time
from pathlib import Path

from servidor import CONTA, SENHA, BancadaIndisponivel, Servidor

# Fora de .bancada: aquela pasta vira artefato público.
ANOTADAS = Path(os.environ.get('RUNNER_TEMP') or tempfile.gettempdir()) / 'heisuca-sessoes.json'
PAUSA = 5  # segundos entre as leituras de anotar_login


def sessoes_do_app(cliente, aparelho):
    """Sessões abertas pelo app no emulador chamado [aparelho].

    O app se anuncia como "CGFLIX <plataforma>" (lib/services/jellyfin_auth_header.dart, jellyfinClientName) e leva
    o nome do aparelho, que o roteiro troca por um código único antes de abrir o app.
    """
    return [s for s in cliente.request('GET', '/Sessions') or []
            if (s.get('Client') or '').lower().startswith('cgflix') and s.get('DeviceId') != cliente.device
            and aparelho.lower() in (s.get('DeviceName') or '').lower()]


def ids_do_app(base, aparelho):
    """DeviceIds das sessões do emulador, lidos com um login próprio que já sai. None = não deu para ver."""
    cliente = Servidor(base)
    try:
        cliente.autenticar(CONTA, SENHA)
        return [str(s['DeviceId']) for s in sessoes_do_app(cliente, aparelho)]
    except (BancadaIndisponivel, KeyError, TypeError):
        return None
    finally:
        _sair(cliente)


def restantes(base, aparelho):
    ids = ids_do_app(base, aparelho)
    return None if ids is None else len(ids)


def ler():
    """{aparelho: [DeviceIds]}. Aparelho sem nenhum id = o app foi aberto nele, mas ninguém viu o login."""
    try:
        return json.loads(ANOTADAS.read_text())
    except (OSError, ValueError):
        return {}


def anotar(aparelho, ids=()):
    dados = ler()
    dados[aparelho] = sorted({*dados.get(aparelho, ()), *ids})
    ANOTADAS.write_text(json.dumps(dados))


def anotar_login(base, aparelho, tentativas=4):
    """Logo depois do login na tela: guarda os DeviceIds para o encerramento e devolve quantos viu."""
    for tentativa in range(tentativas):
        if tentativa:
            time.sleep(PAUSA)
        ids = ids_do_app(base, aparelho)
        if ids:
            break
    anotar(aparelho, ids or ())
    return None if ids is None else len(ids)


def encerrar(base, ids):
    """Cancela o login de cada DeviceId. Devolve (quantos falharam, resumo); o DeviceId sai cortado."""
    falhas, resumo = 0, []
    for device in ids:
        cliente = Servidor(base, device=device)
        try:
            cliente.autenticar(CONTA, SENHA)
            cliente.logout()
            resumo.append(f'encerrada ({device[:4]}…)')
        except (BancadaIndisponivel, KeyError, TypeError):
            falhas += 1
            resumo.append(f'{cliente.ultimo_erro or "sem resposta"} ({device[:4]}…)')
    return falhas, resumo


def _sair(cliente):
    if cliente.token:
        try:
            cliente.logout()
        except BancadaIndisponivel:
            pass


def main():
    """Nunca reprova a bancada: o que não conseguiu encerrar vira aviso."""
    base = os.environ.get('HEISUCA_TESTE_SERVIDOR', '').strip()
    dados = ler()
    if not dados or not base:
        print('Nenhum login do app foi anotado neste job.')
        return 0
    ids, sem_prova = set(), False
    for aparelho, anotados in dados.items():
        achados = ids_do_app(base, aparelho)
        do_aparelho = {*anotados, *(achados or ())}
        ids |= do_aparelho
        # Sem id não há o que encerrar, e a sessão de um emulador morto já saiu da lista: não é prova de que saiu.
        sem_prova = sem_prova or achados is None or not do_aparelho
    falhas, resumo = encerrar(base, sorted(ids))
    print(f'Sessões do app: {len(ids)} anotada(s) ou aberta(s), {len(ids) - falhas} encerrada(s).')
    for linha in resumo:
        print(f'  {linha}')
    if falhas or sem_prova:
        print('::warning::Pode ter ficado login do app aberto na conta da bancada.')
    else:
        ANOTADAS.unlink(missing_ok=True)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
