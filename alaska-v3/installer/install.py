#!/usr/bin/env python3
"""Install exact Alaska v3.0.0 files into a dedicated game directory."""
import argparse, hashlib, json, shutil, sys, tempfile, urllib.request
from pathlib import Path
from urllib.parse import urlparse
ROOT = Path(__file__).resolve().parent

def digest(path):
    h = hashlib.sha512()
    with path.open('rb') as f:
        for block in iter(lambda: f.read(1024*1024), b''): h.update(block)
    return h.hexdigest()

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('destination', type=Path)
    p.add_argument('--import-mods', type=Path, action='append', default=[], help='Folder containing existing or manually downloaded JARs; repeat as needed')
    args = p.parse_args()
    dest = args.destination.expanduser().resolve()
    source = json.loads((ROOT/'download-sources.json').read_text())
    unresolved = json.loads((ROOT/'unresolved-mods.json').read_text())
    rows = source['matched'] + unresolved
    expected = {r['filename']:r for r in rows}
    if len(rows)!=161 or len(expected)!=161 or any(Path(n).name!=n or not n.endswith('.jar') for n in expected): raise SystemExit('Invalid manifest')
    if set(source['unmatched']) != {r['filename'] for r in unresolved}: raise SystemExit('Manifest mismatch')
    if dest == ROOT or ROOT in dest.parents: raise SystemExit('Choose a game directory outside the installer directory.')
    mods = dest/'mods'
    extras = sorted(p.name for p in mods.glob('*.jar') if p.name not in expected)
    if extras: raise SystemExit('Destination has extra mods; use a fresh directory:\n'+'\n'.join(extras))
    overrides = ROOT/'overrides'
    if not (overrides/'resourcepacks/Alaska-Academy-Diagrams.zip').is_file(): raise SystemExit('Missing overrides: use the complete installer folder.')
    mods.mkdir(parents=True,exist_ok=True)
    imports = {}
    for folder in args.import_mods:
        folder=folder.expanduser()
        if not folder.is_dir(): raise SystemExit(f'Import folder does not exist: {folder}')
        for jar in folder.glob('*.jar'):
            imports.setdefault(digest(jar),jar)
    missing=[]
    for i,r in enumerate(rows,1):
        name=r['filename']; target=mods/name; sha=r['sha512']
        if target.is_file() and digest(target)==sha:
            print(f'[{i}/161] Verified {name}'); continue
        try:
            with tempfile.TemporaryDirectory(dir=mods) as temp:
                f=Path(temp)/name
                if sha in imports: shutil.copyfile(imports[sha],f)
                elif r in source['matched']:
                    url=r['url']; parsed=urlparse(url)
                    if parsed.scheme!='https' or parsed.hostname!='cdn.modrinth.com': raise ValueError('Unexpected download host')
                    req=urllib.request.Request(url,headers={'User-Agent':'AlaskaModpack/3.0.0'})
                    with urllib.request.urlopen(req,timeout=90) as response, f.open('wb') as out: shutil.copyfileobj(response,out)
                else: raise ValueError('Manual download or import required')
                if digest(f)!=sha: raise ValueError('SHA-512 mismatch')
                f.replace(target)
            print(f'[{i}/161] Installed {name}')
        except Exception as exc:
            print(f'[{i}/161] PENDING {name}: {exc}'); missing.append(name)
    if missing:
        print('\nIncomplete installation. Missing or invalid files:\n'+'\n'.join(missing)); return 1
    for f in overrides.rglob('*'):
        if f.is_file():
            target=dest/f.relative_to(overrides)
            if target.exists(): continue
            target.parent.mkdir(parents=True,exist_ok=True); shutil.copy2(f,target)
    print('All 161 mod hashes verified. Missing configuration files installed. Existing settings preserved.')
    return 0
if __name__=='__main__': sys.exit(main())
