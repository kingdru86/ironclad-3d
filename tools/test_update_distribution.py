#!/usr/bin/env python3
import hashlib
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time
import urllib.error
import urllib.request

ROOT=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='distribution-',dir=ROOT/'work') as folder:
    folder=Path(folder)
    payload=os.urandom(1024*1024)
    (folder/'content.pck').write_bytes(payload)
    (folder/'update.json').write_text(json.dumps({'product':'ironclad-new-world','version':'0.2.0',
        'content_url':'/v1/updates/content.pck','sha256':hashlib.sha256(payload).hexdigest()}))
    (folder/'accounts.json').write_text('{}')
    with socket.socket() as probe: probe.bind(('127.0.0.1',0)); port=probe.getsockname()[1]
    with (folder/'server.log').open('w') as log:
        process=subprocess.Popen(['godot','--headless','--path',str(ROOT/'godot/build/server')],
            env=dict(os.environ,DATA_DIR=str(folder),AUTH_STORAGE='json',UPDATE_DIR=str(folder),HTTP_PORT=str(port),PORT='0'),stdout=log,stderr=log)
        try:
            for _ in range(100):
                if process.poll() is not None: raise RuntimeError((folder/'server.log').read_text())
                try:
                    with socket.create_connection(('127.0.0.1',port),timeout=.1): break
                except OSError: time.sleep(.1)
            base=f'http://127.0.0.1:{port}'
            with urllib.request.urlopen(base+'/v1/updates/manifest?cache=123',timeout=10) as reply: manifest=json.load(reply)
            with urllib.request.urlopen(base+manifest['content_url'],timeout=15) as reply: received=reply.read()
            assert hashlib.sha256(received).hexdigest()==manifest['sha256']
            for path in ['/v1/updates/accounts.json','/v1/updates/../accounts.json']:
                try:
                    urllib.request.urlopen(base+path,timeout=10)
                    raise AssertionError('Non-whitelisted file exposed')
                except urllib.error.HTTPError as exc: assert exc.code in [401,404]
            print('PASS: private-repository update delivery, chunked file integrity, file whitelist')
        finally:
            process.terminate(); process.wait(timeout=15)
