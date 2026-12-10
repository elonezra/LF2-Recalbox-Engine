"""Recalbox standalone launcher for Little Fighter All In Ultimate."""
import argparse
import fcntl
import hashlib
import os
from pathlib import Path
import subprocess
import sys
from datetime import datetime, timezone

from hotkey import watch

HERE = Path(__file__).resolve().parent
SHARE = Path('/recalbox/share')
STATE = SHARE / 'saves/ports/lf2-all-in-ultimate'
LOADER = '/lib/ld-linux-aarch64.so.1'
INSTALLER_HASHES = {
    '540c485547e234b0d09595f54d067aafd7176092c308aca61868f3cbc03030e1',
    '2d9629fa1ca67d636c595842aafeb563603b97de4c8530d0bcb7641ad717e9ee',
}


def verify_installer(path):
    with path.open('rb') as stream:
        if hashlib.file_digest(stream, 'sha256').hexdigest() not in INSTALLER_HASHES:
            raise ValueError(f'Unsupported LF2 v2.0a installer SHA-256: {path}')


def environment():
    env = os.environ.copy()
    for key in ('LD_PRELOAD', 'LD_LIBRARY_PATH', 'SDL_RENDER_DRIVER',
                'SDL_VIDEO_DRIVER', 'SDL_VIDEODRIVER', 'SDL_AUDIO_DRIVER',
                'SDL_AUDIODRIVER'):
        env.pop(key, None)
    # Let the bundled SDL3 shim choose its backend as upstream does.
    env['XDG_DATA_HOME'] = str(STATE)
    env['XDG_CONFIG_HOME'] = str(STATE)
    if Path('/var/run/pipewire-0').exists():
        env['XDG_RUNTIME_DIR'] = '/var/run'
    if (STATE / 'gamecontrollerdb.txt').is_file():
        env['SDL_GAMECONTROLLERCONFIG_FILE'] = str(STATE / 'gamecontrollerdb.txt')
    return env


def start(check, log):
    if os.uname().machine != 'aarch64':
        raise RuntimeError('OpenLF2 requires AArch64')
    runtime = HERE / 'runtime'
    binary = runtime / 'openlf2.aarch64'
    if not binary.is_file():
        raise FileNotFoundError(f'OpenLF2 runtime is missing: {binary}')
    base = [LOADER, '--library-path', str(runtime / 'libs.aarch64')]
    common = dict(cwd=runtime, env=environment(), stdout=log, stderr=subprocess.STDOUT)
    subprocess.run([*base, '--list', str(binary)], check=True, **common)
    if check:
        subprocess.run([*base, str(binary), '--help'], check=True, **common)
        return 0

    installer = HERE / 'defaults/LF2_v2.0a.exe'
    verify_installer(installer)
    assets = HERE / 'assets.zip'
    if not assets.is_file():
        raise FileNotFoundError(f'Mod asset archive is missing: {assets}')
    config = STATE / 'config.json'
    if not config.exists():
        pending = config.with_suffix('.new')
        pending.write_bytes((HERE / 'defaults/config.json').read_bytes())
        pending.replace(config)
    command = [*base, str(binary), '--config-dir', str(STATE),
               '--installer', str(installer), '--assets-zip', str(assets), '--scripts', str(runtime / 'scripts'),
               '--renderer',
               os.environ.get('OPENLF2_RENDERER', 'opengles2')]
    with subprocess.Popen(command, **common) as game:
        status = watch(game, SHARE / 'system/.emulationstation/es_input.cfg', log)
    return status if status >= 0 else 128 - status


def preserve_previous_log(name):
    """Keep a bounded history before truncating the active log."""
    path = STATE / name
    if not path.is_file() or not path.stat().st_size:
        return
    history = STATE / 'log-history'
    history.mkdir(exist_ok=True)
    stamp = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')
    path.replace(history / f'{name}.{stamp}')
    for old in sorted(history.glob(f'{name}.*'), reverse=True)[5:]:
        old.unlink()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--on-vt', action='store_true')
    args, _ = parser.parse_known_args()
    STATE.mkdir(parents=True, exist_ok=True)
    if args.on_vt:
        preserve_previous_log('game.log')
        with (STATE / 'game.log').open('w', buffering=1) as log:
            return run_logged(args.check, log)
    with (STATE / 'launch.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        preserve_previous_log('launcher.log')
        with (STATE / 'launcher.log').open('w', buffering=1) as log:
            if args.check:
                return run_logged(True, log)
            command = ['openvt', '-c', '1', '-f', '-s', '-w', '--',
                       sys.executable, str(HERE / 'launch.py'), '--on-vt']
            result = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT,
                                    start_new_session=True)
            return result.returncode


def run_logged(check, log):
    try:
        version = Path('/recalbox/recalbox.version').read_text().strip()
        print(f'Recalbox {version}, {os.uname().machine}, page size {os.sysconf("SC_PAGE_SIZE")}', file=log)
        status = start(check, log)
        print(f'OpenLF2 status {status}', file=log)
        return status
    except (OSError, ValueError, RuntimeError, subprocess.CalledProcessError) as error:
        print(error, file=log)
        print(error, file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
