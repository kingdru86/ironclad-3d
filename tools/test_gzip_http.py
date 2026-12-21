#!/usr/bin/env python3
"""Response compression over real HTTP: large replies are gzip-compressed only for clients that
send Accept-Encoding: gzip, small replies and other clients get plain JSON, and the
compressed body decodes to exactly the plain one. Requires `sh godot/build.sh server`."""
import gzip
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
directory = Path(tempfile.mkdtemp(prefix='gzip-http-', dir=WORK))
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



def raw(path, token, accept):
    headers = {'Authorization': 'Bearer ' + token}
    if accept:
        headers['Accept-Encoding'] = accept
    req = urllib.request.Request(f'http://127.0.0.1:{port}' + path, headers=headers)
    # urllib does not decode Content-Encoding by itself, so the raw body is visible.
    with urllib.request.urlopen(req, timeout=60) as response:
        return response.status, response.headers, response.read()


try:
    start()
    code, result = request('/v1/auth/register', {'username': 'ann', 'password': 'Gzip-test-pass-1', 'device': 'a'})
    assert code == 200, result
    token = result['token']
    for index in range(4):
        code, result = request('/v1/activity/posts', {'body': ('post %d ' % index) + 'lorem ipsum ' * 70, 'visibility': 'public'}, token)
        assert code == 200, result
    path = '/v1/activity/feed?filter=all'
    status, headers, plain = raw(path, token, None)
    assert headers.get('Content-Encoding') is None and len(plain) > 1024, 'no Accept-Encoding means plain JSON'
    status, headers, packed = raw(path, token, 'gzip, deflate')
    assert headers.get('Content-Encoding') == 'gzip' and headers.get('Vary') == 'Accept-Encoding'
    assert int(headers['Content-Length']) == len(packed) and len(packed) < len(plain) / 2, (len(packed), len(plain))
    assert json.loads(gzip.decompress(packed)).get('ok') is True
    assert json.loads(gzip.decompress(packed))== json.loads(plain), 'same content either way'
    status, headers, small = raw('/v1/auth/session', token, 'gzip')
    assert headers.get('Content-Encoding') is None and len(small) < 1024, 'small replies stay plain'
    status, headers, other = raw(path, token, 'br')
    assert headers.get('Content-Encoding') is None, 'unsupported encodings get plain JSON'
    print('PASS: gzip for large replies only when accepted, identical content, small and other clients plain')
finally:
    stop()
