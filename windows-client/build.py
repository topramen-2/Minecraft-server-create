"""Build the household Windows client from the tested Arch profile."""
import argparse
import hashlib
import json
import os
import re
import urllib.request
import struct
import tempfile
import zipfile
from pathlib import Path

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--game", type=Path, default=Path.home()/".minecraft-atm10-alaska-test")
p.add_argument("--pack", type=Path, default=Path.home()/"Downloads/atm10-8.6-setup/All-the-Mods-10-8.6.zip")
p.add_argument("--out", type=Path, default=Path.cwd()/"atm10-windows-release")
p.add_argument("--server", default="192.168.0.5:25567")
p.add_argument("--repo", default="topramen-2/atm10-alaska-client")
p.add_argument("--tag", default="atm10-8.6-alaska-1")
args = p.parse_args()
game = args.game.resolve()
# Only client-pack override paths and explicitly shared gameplay directories.
with zipfile.ZipFile(args.pack) as original:
    manifest = json.loads(original.read("manifest.json"))
    mc = manifest["minecraft"]
    if mc["version"] != "1.21.1" or not any(x["id"] == "neoforge-21.1.266" for x in mc["modLoaders"]) or not re.search(r"(?<![.0-9])8[.]6$", str(manifest["version"])):
        raise SystemExit(f"Expected ATM10 8.6 / NeoForge 21.1.266. Found {manifest['version']} / {mc}")
    prefix = manifest.get("overrides","overrides") + "/"
    names = {i.filename[len(prefix):] for i in original.infolist() if i.filename.startswith(prefix) and not i.is_dir()}
jars = sorted((game/"mods").glob("*.jar"))
if not any("distanthorizons" in f.name.lower() for f in jars) or not any("mekanism-" in f.name.lower() for f in jars):
    raise SystemExit(f"Expected the tested client with Mekanism and Distant Horizons in {game}/mods")
files = {f.relative_to(game).as_posix() for f in jars}
if (game/"config/DistantHorizons.toml").is_file():
    files.add("config/DistantHorizons.toml")
for name in names:
    parts = Path(name).parts
    if not parts or ".." in parts or Path(name).is_absolute():
        raise SystemExit("Unexpected override path")
    if parts[0] in {"config","defaultconfigs","kubejs","resourcepacks","shaderpacks","global_packs","openloader","scripts","patchouli_books","paxi","fancymenu","packmenu","configureddefaults","pack_defaults"}:
        if (game/name).is_file():
            files.add(name)
for directory in ("defaultconfigs","kubejs","global_packs","scripts","openloader","configureddefaults","pack_defaults"):
    files.update(f.relative_to(game).as_posix() for f in (game/directory).rglob("*") if f.is_file() and f.suffix.lower() not in {".log",".bak",".old"})
def utf(s):
    b = s.encode("ascii")
    return struct.pack(">H",len(b))+b
server_list = b"\x0a\x00\x00\x09"+utf("servers")+b"\x0a\x00\x00\x00\x01\x08"+utf("name")+utf("Alaska ATM10 Test")+b"\x08"+utf("ip")+utf(args.server)+b"\x00\x00"
args.out.parent.mkdir(parents=True,exist_ok=True)
if args.out.exists():
    raise SystemExit(f"Output exists: {args.out}. Choose a fresh --out directory.")
with tempfile.TemporaryDirectory(dir=args.out.parent) as tmp:
    stage=Path(tmp)/"release"
    stage.mkdir()
    assets=[]
    archive=None
    total=0
    try:
        for name in sorted(files):
            src=game/name
            if not src.resolve().is_relative_to(game):
                raise SystemExit(f"Unexpected external file: {name}")
            size=src.stat().st_size
            if archive is None or total+size > 750*1024**2:
                if archive: archive.close()
                path=stage/f"client-{len(assets)+1:02d}.zip"
                assets.append(path)
                archive=zipfile.ZipFile(path,"w",zipfile.ZIP_DEFLATED,compresslevel=1)
                total=0
            archive.write(src,name)
            total+=size
        archive.writestr("servers.dat",server_list)
    finally:
        if archive: archive.close()
    def digest(path):
        with path.open("rb") as stream:
            return hashlib.file_digest(stream,"sha256").hexdigest()
    meta={"minecraft":"1.21.1","atm10":"8.6","neoforge":"21.1.266","javaMajor":21,"jars":len(jars),"assets":[{"name":x.name,"sha256":digest(x)} for x in assets]}
    # Resolve the actual Windows runtime once per release so every client gets the same patch.
    api="https://api.adoptium.net/v3/assets/latest/21/hotspot?architecture=x64&image_type=jre&os=windows&vendor=eclipse"
    with urllib.request.urlopen(api, timeout=60) as response:
        runtime=json.load(response)[0]
    package=runtime["binary"]["package"]
    meta.update(repo=args.repo, tag=args.tag, javaVersion=runtime["version"]["semver"],
                javaUrl=package["link"], javaSha256=package["checksum"])
    neo="https://maven.neoforged.net/releases/net/neoforged/neoforge/21.1.266/neoforge-21.1.266-installer.jar"
    with urllib.request.urlopen(neo+".sha1", timeout=60) as response:
        sha1=response.read().decode().strip().split()[0]
    if not re.fullmatch("[0-9a-fA-F]{40}",sha1):
        raise ValueError("Invalid NeoForge checksum")
    meta.update(neoUrl=neo, neoSha1=sha1)
    (stage/"versions.json").write_text(json.dumps(meta,indent=2))
    with zipfile.ZipFile(stage/"Windows-Setup.zip","w",zipfile.ZIP_DEFLATED) as z:
        for name in ("Install.cmd","Install.ps1"):
            z.write(Path(__file__).with_name(name),name)
        z.writestr("build.json",json.dumps(meta,indent=2))
    os.rename(stage,args.out)
print(f"Built {len(jars)} mods in {args.out.resolve()}")
