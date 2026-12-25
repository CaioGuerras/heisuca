#!/usr/bin/env python3
"""Pacote .ipk do Heisuca para TV LG (webOS 22 ou mais novo, TVs de 2022 em diante), com o mesmo código da Samsung.

Uso:  HS_ARES=/pasta/node_modules/.bin python3 scripts/empacotar-webos.py PASTA     (versão: HS_VERSAO_TV, padrão 0.10.5)

Precisa do ares-package (@webos-tools/cli, Apache-2.0) em HS_ARES e do ffmpeg para os ícones.
Sai PASTA/heisuca-tv-lg-<versão>.ipk; a pasta PASTA/app guarda o que foi empacotado.
O Heisuca para LG ainda não foi testado em uma TV LG de verdade.
"""
import hashlib, json, os, shutil, subprocess, sys
from pathlib import Path

TV = Path(__file__).resolve().parent.parent
ICONE = TV / "comum" / "icon-512.png"
VERSAO = os.environ.get("HS_VERSAO_TV", "0.10.5")
ID = "br.com.docaio.heisuca.tv"


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 1 or "HS_ARES" not in os.environ:
        sys.exit(__doc__)
    saida = Path(args[0]).resolve()
    app = saida / "app"
    ipk = saida / f"heisuca-tv-lg-{VERSAO}.ipk"
    env = dict(os.environ, HS_TV_ALVO="webos", HS_VERSAO_TV=VERSAO, HS_CANAL_TV="estavel")
    saida.mkdir(parents=True, exist_ok=True)
    subprocess.run(["npx", "tsc", "-p", "."], cwd=TV, check=True)
    subprocess.run(["npx", "vite", "build", "--configLoader", "native", "--outDir", str(app), "--emptyOutDir", "--logLevel", "error"], cwd=TV, env=env, check=True)
    h = (app / "index.html").read_text()
    linha = '<script src="$WEBAPIS/webapis/webapis.js"></script>'   # só existe na Samsung
    assert linha in h and 'type="module"' not in h
    (app / "index.html").write_text(h.replace(linha, "").replace("Heisuca TV prova", "Heisuca"))
    # CSS que o Chromium 87 do webOS 22 ignora em silêncio
    css = "".join(p.read_text() for p in (app / "assets").glob("*.css"))
    for prop in ("aspect-ratio", ":is(", ":where(", ":has("):
        assert prop not in css, f"CSS com '{prop}', que o Chromium 87 não entende"
    (app / "appinfo.json").write_text(json.dumps({
        "id": ID, "version": VERSAO, "vendor": "Heisuca", "type": "web", "main": "index.html",
        "title": "Heisuca", "icon": "icon.png", "largeIcon": "largeIcon.png", "resolution": "1920x1080",
        "bgColor": "#000000", "disableBackHistoryAPI": True, "requiredACG": []}, indent=2))
    for nome, lado in (("icon.png", 80), ("largeIcon.png", 130)):
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(ICONE), "-vf", f"scale={lado}:{lado}", str(app / nome)], check=True)
    subprocess.run([os.path.join(os.environ["HS_ARES"], "ares-package"), "--no-minify", "-o", str(saida), str(app)], check=True)
    shutil.move(saida / f"{ID}_{VERSAO}_all.ipk", ipk)
    sha = hashlib.sha256(ipk.read_bytes()).hexdigest()
    print(f"{ipk}: {ipk.stat().st_size // 1024} KB, versão {VERSAO}, sha256 {sha}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
