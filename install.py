#!/usr/bin/env python3
"""Install the bundled port into a writable Recalbox SHARE directory."""
import argparse
from datetime import datetime, timezone
from pathlib import Path
import shutil
import tempfile
import xml.etree.ElementTree as ET

SYSTEM = 'lf2allinultimate'
PORT = 'lf2-all-in-ultimate'


def install(share, bundle):
    settings = share / 'system/.emulationstation'
    config = settings / 'systemlist.xml'
    destination = share / 'roms/ports' / PORT
    if destination.exists():
        raise FileExistsError(destination)
    original = config.read_bytes() if config.exists() else None
    template = original if original is not None else b'<?xml version="1.0"?>\n<systemList>\n</systemList>\n'
    fragment = (bundle / 'ultimate-system.xml').read_bytes()
    systems = ET.fromstring(template)
    if systems.tag != 'systemList' or ET.fromstring(fragment).get('name') != SYSTEM:
        raise ValueError('Invalid EmulationStation configuration')
    if any(node.get('name') == SYSTEM for node in systems.findall('system')):
        raise ValueError(f'Existing registration for {SYSTEM}')
    if template.count(b'</systemList>') != 1:
        raise ValueError('Could not locate the system list closing tag')
    updated = template.replace(b'</systemList>', fragment + b'</systemList>')
    new_tree = ET.fromstring(updated)
    if [ET.tostring(node) for node in systems] != [ET.tostring(node) for node in list(new_tree)[:-1]]:
        raise ValueError('Installation would change existing registrations')
    stamp = datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S-%f')
    backup = settings / f'systemlist.pre-{PORT}-{stamp}.xml'
    if original is not None:
        with backup.open('xb') as fd:
            fd.write(original)
    with tempfile.TemporaryDirectory(prefix=f'.{PORT}-', dir=share / 'roms/ports') as staging:
        staged_port = Path(staging) / PORT
        shutil.copytree(bundle / PORT, staged_port)
        with tempfile.NamedTemporaryFile(prefix=f'.{PORT}-', dir=settings, delete=False) as pending:
            pending.write(updated)
            staged_config = Path(pending.name)
        try:
            current = config.read_bytes() if config.exists() else None
            if current != original:
                raise RuntimeError('EmulationStation config changed during installation')
            staged_port.rename(destination)
            try:
                staged_config.replace(config)
            except OSError:
                destination.rename(staged_port)
                raise
        finally:
            if staged_config.exists():
                staged_config.unlink()
    print(f'Installed {destination}')
    if original is not None:
        print(f'Backed up {backup}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('share', type=Path, help='Recalbox SHARE root or its SMB-mounted path')
    install(parser.parse_args().share, Path(__file__).resolve().parent)
