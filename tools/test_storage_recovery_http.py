#!/usr/bin/env python3
"""Storage recovery over real HTTP: accounts.json is saved with a backup; a damaged file
stops the server from starting (fails closed) unless the operator sets
AUTH_RECOVER_FROM_BACKUP=1, which restores the previous save. Requires `sh godot/build.sh server`."""
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / 'work'
WORK.mkdir(exist_ok=True)
directory = Path(tempfile.mkdtemp(prefix='storage-recovery-', dir=WORK))
with socket.socket() as probe:
    probe.bind(('127.0.0.1', 0))
    port = probe.getsockname()[1]
process = None


def start(extra=None):
    global process
    env = dict(os.environ, DATA_DIR=str(directory), AUTH_STORAGE='json', HTTP_PORT=str(port),
               PORT='0', **(extra or {}))
    log = (directory / 'server.log').open('a')
    process = subprocess.Popen(['godot', '--headless', '--path', str(ROOT / 'godot/build/server')],
                               env=env, stdout=log, stderr=log)
    for _ in range(100):
        if process.poll() is not None:
            raise RuntimeError((directory / 'server.log').read_text())
        try:
            with socket.create_connection(('127.0.0.1', port), timeout=.1):
                return
        except OSError:
            time.sleep(.1)
    raise RuntimeError('Server readiness timeout')


def stop():
    if process is not None and process.poll() is None:
        process.terminate()
        process.wait(timeout=15)


def request(path, body=None, token=None, method=None):
    headers = {'Content-Type': 'application/json'}
    if token:
        headers['Authorization'] = 'Bearer ' + token
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(f'http://127.0.0.1:{port}' + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=60) as response:
            return response.status, json.load(response)
    except urllib.error.HTTPError as exc:
        return exc.code, json.load(exc)



def register(name):
    code, result = request('/v1/auth/register', {'username': name, 'password': 'Recovery-test-pass-1', 'device': name})
    assert code == 200, result
    return result['token']


def login(name):
    return request('/v1/auth/login', {'username': name, 'password': 'Recovery-test-pass-1', 'device': 'again'})


try:
    start()
    register('ann')
    register('bob')  # a second save, so the first save is kept as accounts.json.bak
    stop()
    accounts = directory / 'accounts.json'
    assert (directory / 'accounts.json.bak').exists(), 'the previous save is kept as a backup'
    good = accounts.read_text()
    accounts.write_text('{"ann": {"broken')
    try:
        start()
        raise AssertionError('a damaged accounts file must stop the server')
    except RuntimeError:
        pass
    stop()
    assert accounts.read_text() == '{"ann": {"broken', 'the damaged file is left for the operator'
    start({'AUTH_RECOVER_FROM_BACKUP': '1'})
    code, result = login('ann')
    assert code == 200, result
    stop()
    # Both files damaged: even with recovery allowed the server refuses to start.
    accounts.write_text('nope')
    (directory / 'accounts.json.bak').write_text('nope')
    try:
        start({'AUTH_RECOVER_FROM_BACKUP': '1'})
        raise AssertionError('two damaged files must stop the server')
    except RuntimeError:
        pass
    print('PASS: storage backup, fail-closed start and operator-approved recovery')
finally:
    stop()
