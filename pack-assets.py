from pathlib import Path, PurePosixPath
from tempfile import TemporaryDirectory
import collections, re, shutil, subprocess, zipfile

ROOT = Path.cwd()
ARCHIVE = Path('/recalbox/share/LF2 All-In-Ultimate.rar')
UNRAR = ROOT / 'tools/usr/bin/unrar-nonfree'
PREFIX = 'LF2 All-In-Ultimate/LF2-All-In-Ultimate/'
inventory = (ROOT / 'archive-inventory.log').read_text()
files = re.findall(r'Name: (.*?)\n        Type: File\n        Size: (\d+)', inventory)
extensions = {'.dat', '.txt', '.bmp', '.wav', '.mp3', '.ogg', '.wma', '.png', '.ini', '.as', '.jpg'}
chosen = {}
for path, size in files:
    if not path.startswith(PREFIX):
        continue
    rel = path[len(PREFIX):].lower()
    if not rel.isascii() or set(rel.split('/')) & {'', '.', '..'} or ':' in rel or '\\' in rel:
        continue
    if PurePosixPath(rel).suffix not in extensions:
        continue
    if rel in chosen:
        print('Case collision', path, chosen[rel][0], flush=True)
        continue
    chosen[rel] = (path, int(size))

with zipfile.ZipFile(ROOT / 'assets.zip', 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=1) as package:
    remaining = iter(chosen.items())
    while True:
        batch = []
        size = 0
        for item in remaining:
            batch.append(item)
            size += item[1][1]
            if size >= 210_000_000:
                break
        if not batch:
            break
        with TemporaryDirectory(dir=ROOT) as folder:
            folder = Path(folder)
            names = folder / 'names.txt'
            names.write_text(''.join(path + '\n' for _, (path, _) in batch))
            result = subprocess.run([UNRAR, 'x', '-idq', '-scfl', '-o-', ARCHIVE, '@' + str(names), str(folder) + '/'],
                                    capture_output=True)
            if result.returncode:
                print(result.returncode, result.stderr.decode(errors='replace'), flush=True)
            for rel, (path, intended) in batch:
                source = folder / path
                if not source.is_file() or source.stat().st_size != intended:
                    print('Unpacked asset missing or wrong size:', path, flush=True)
                    continue
                package.write(source, rel)
        print(f'{len(package.filelist)}/{len(chosen)} entries', flush=True)
