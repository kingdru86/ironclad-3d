#!/usr/bin/env python3
"""Runs the real Godot client account flow (godot/next/tests/account_flow_probe.gd)
against a real server: register, recovery codes, change password, devices,
sign out others and recovery; then profiles, pictures and privacy. Requires `sh godot/build.sh server`."""
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time

ROOT=Path(__file__).resolve().parents[1]
WORK=ROOT/'work'; WORK.mkdir(exist_ok=True)
directory=Path(tempfile.mkdtemp(prefix='client-flow-',dir=WORK))
with socket.socket() as probe: probe.bind(('127.0.0.1',0)); port=probe.getsockname()[1]
log=(directory/'server.log').open('w')
server=subprocess.Popen(['godot','--headless','--path',str(ROOT/'godot/build/server')],stdout=log,stderr=log,
    env=dict(os.environ,DATA_DIR=str(directory),AUTH_STORAGE='json',HTTP_PORT=str(port),PORT='0'))
try:
    for _ in range(100):
        if server.poll() is not None: raise SystemExit((directory/'server.log').read_text())
        try:
            with socket.create_connection(('127.0.0.1',port),timeout=.1): break
        except OSError: time.sleep(.1)
    # The client writes its session file under user://; keep that inside the work folder.
    home=directory/'home'; home.mkdir()
    for probe_script in ['account_flow_probe.gd','profile_flow_probe.gd']:
        done=subprocess.run(['godot','--headless','--path',str(ROOT/'godot/next'),'--script','tests/'+probe_script],
            env=dict(os.environ,PROBE_URL=f'http://127.0.0.1:{port}',HOME=str(home),XDG_DATA_HOME=str(home)),
            capture_output=True,text=True,timeout=300)
        lines=[line for line in done.stdout.splitlines()+done.stderr.splitlines() if line.startswith(('PASS','FAIL'))]
        print('\n'.join(lines))
        assert done.returncode==0 and lines and not any(l.startswith('FAIL') for l in lines),probe_script+'\n'+done.stdout[-1500:]+done.stderr[-1500:]
    print('PASS: client account flow')
finally:
    if server.poll() is None: server.terminate(); server.wait(timeout=15)
