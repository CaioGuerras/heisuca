#!/usr/bin/env python3
"""Pacote .wgt do Heisuca para TV Samsung (Tizen 6.5 ou mais novo).

Uso:  python3 scripts/empacotar-tizen.py          (versão: HS_VERSAO_TV, padrão 0.10.5)

Sai heisuca-tv-<versão>.wgt nesta pasta. O pacote vai sem assinatura: quem instala (o Apps2Samsung, por exemplo)
assina com o certificado da própria TV. O id é o do pacote publicado (HeisucaApp.Heisuca): instala por cima dele.
Smart Hub: o serviço servico/preview.js entrega os cartões ao webapis.preview, e o app-control eden_resume faz o
cartão escolhido abrir o título.
"""
import hashlib, os, subprocess, sys, zipfile
from pathlib import Path

TV = Path(__file__).resolve().parent.parent
SAIDA = TV / "dist"
ICONE = TV / "comum" / "icon-512.png"
VERSAO = os.environ.get("HS_VERSAO_TV", "0.10.5")
# O Tizen exige package com exatamente 10 letras ou números (e o id do app = package + "." + nome).
PACOTE, APP, NOME, WIDGET = "HeisucaApp", "Heisuca", "Heisuca", "http://docaio.com.br/heisuca-tv-app"
assert len(PACOTE) == 10 and PACOTE.isalnum()
WGT = TV / f"heisuca-tv-{VERSAO}.wgt"

CONFIG = f"""<?xml version="1.0" encoding="UTF-8"?>
<widget xmlns:tizen="http://tizen.org/ns/widgets" xmlns="http://www.w3.org/ns/widgets" id="{WIDGET}" version="{VERSAO}" viewmodes="fullscreen">
    <access origin="*" subdomains="true"></access>
    <tizen:application id="{PACOTE}.{APP}" package="{PACOTE}" required_version="6.5"/>
    <content src="index.html"/>
    <feature name="http://tizen.org/feature/screen.size.all"/>
    <icon src="icon.png"/>
    <tizen:metadata key="http://tizen.org/metadata/app_ui_type/base_screen_resolution" value="fullscreen"/>
    <name>{NOME}</name>
    <tizen:privilege name="http://tizen.org/privilege/internet"/>
    <tizen:privilege name="http://tizen.org/privilege/tv.inputdevice"/>
    <tizen:privilege name="http://tizen.org/privilege/application.launch"/>
    <tizen:metadata key="http://samsung.com/tv/metadata/use.preview" value="bg_service"/>
    <tizen:app-control>
        <tizen:src name="index.html" reload="disable"/>
        <tizen:operation name="http://samsung.com/appcontrol/operation/eden_resume"/>
    </tizen:app-control>
    <tizen:service id="{PACOTE}.preview" auto-restart="false" on-boot="false">
        <tizen:content src="servico/preview.js"/>
        <tizen:name>preview</tizen:name>
        <tizen:icon src="icon.png"/>
        <tizen:description>Cartões do Heisuca no Smart Hub</tizen:description>
        <tizen:category name="http://tizen.org/category/service"/>
    </tizen:service>
    <tizen:profile name="tv-samsung"/>
    <tizen:setting screen-orientation="landscape" context-menu="disable" background-support="disable" encryption="disable" install-location="auto" hwkey-event="enable"/>
</widget>
"""


def main():
    env = dict(os.environ, HS_VERSAO_TV=VERSAO, HS_CANAL_TV="estavel", HS_TV_PACOTE=PACOTE)
    subprocess.run(["npx", "tsc", "-p", "."], cwd=TV, check=True)
    subprocess.run(["npx", "vite", "build", "--configLoader", "native", "--outDir", str(SAIDA), "--emptyOutDir"], cwd=TV, env=env, check=True)
    h = (SAIDA / "index.html").read_text()
    assert 'type="module"' not in h and "<script defer src=" in h, "index.html sem script clássico"
    assert "$WEBAPIS/webapis/webapis.js" in h, "index.html sem o webapis.js da TV"
    js = "".join(p.read_text() for p in (SAIDA / "assets").glob("*.js"))
    assert "import.meta" not in js and "type:`module`" not in js, "JS com resto de módulo ES"
    # CSS que o Chromium 85 da TV ignora em silêncio (inset e aspect-ratio são do 87/88; :is/:where do 88)
    css = "".join(p.read_text() for p in (SAIDA / "assets").glob("*.css"))
    for prop in ("inset:", "aspect-ratio", ":is(", ":where(", ":has("):
        assert prop not in css, f"CSS com '{prop}', que o Chromium 85 não entende"
    with zipfile.ZipFile(WGT, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("config.xml", CONFIG)
        z.write(ICONE, "icon.png")
        # o serviço guarda os cartões na pasta do package
        preview = (TV / "servico" / "preview.js").read_text().replace("HeisucaTV1", PACOTE)
        z.writestr("servico/preview.js", preview)
        for f in sorted(SAIDA.rglob("*")):
            if f.is_file():
                z.write(f, f.relative_to(SAIDA).as_posix())
    sha = hashlib.sha256(WGT.read_bytes()).hexdigest()
    print(f"{WGT.name}: {WGT.stat().st_size // 1024} KB, package {PACOTE}, versão {VERSAO}, sha256 {sha}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
