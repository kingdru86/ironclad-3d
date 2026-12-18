#!/usr/bin/env python3
"""Optional TLS: the server serves HTTPS from TLS_CERT/TLS_KEY, refuses plain HTTP on the
TLS port, fails closed on bad configuration, serves HTTP and HTTPS together when HTTPS_PORT
is set, and the Godot client can trust a private CA.
Requires openssl and `sh godot/build.sh server`."""
import json
import os
from pathlib import Path
import socket
import ssl
import subprocess
import tempfile
import time
import urllib.error
import urllib.request

ROOT=Path(__file__).resolve().parents[1]
WORK=ROOT/'work'; WORK.mkdir(exist_ok=True)
directory=Path(tempfile.mkdtemp(prefix='tls-http-',dir=WORK))
cert,key=directory/'cert.pem',directory/'key.pem'
subprocess.run(['openssl','req','-x509','-newkey','rsa:2048','-nodes','-keyout',str(key),'-out',str(cert),'-days','2','-subj','/CN=localhost','-addext','subjectAltName=DNS:localhost,IP:127.0.0.1'],check=True,capture_output=True)
with socket.socket() as probe: probe.bind(('127.0.0.1',0)); port=probe.getsockname()[1]
with socket.socket() as probe: probe.bind(('127.0.0.1',0)); secure_port=probe.getsockname()[1]
process=None

def start(extra=None,expect_ready=True):
    global process
    env=dict(os.environ,DATA_DIR=str(directory),AUTH_STORAGE='json',HTTP_PORT=str(port),PORT='0',HTTP_MODULE_CATALOG='',**(extra or {}))
    log=(directory/'server.log').open('w')
    process=subprocess.Popen(['godot','--headless','--path',str(ROOT/'godot/build/server')],env=env,stdout=log,stderr=log)
    for _ in range(100):
        if process.poll() is not None: return False
        try:
            with socket.create_connection(('127.0.0.1',port),timeout=.1): return True
        except OSError: time.sleep(.1)
    return False

def stop():
    if process is not None and process.poll() is None: process.terminate(); process.wait(timeout=15)

try:
    # fail closed: half-configured TLS must not fall back to plain HTTP
    assert not start({'TLS_CERT':str(cert)}),'server must refuse to start with a certificate but no key'
    stop()
    assert not start({'TLS_CERT':str(cert),'TLS_KEY':str(directory/'missing.pem')}),'server must refuse a missing key file'
    stop()
    print('PASS: misconfigured TLS stops the server instead of serving plain HTTP')

    assert start({'TLS_CERT':str(cert),'TLS_KEY':str(key)}),(directory/'server.log').read_text()
    trusted=ssl.create_default_context(cafile=str(cert))
    body=json.dumps({'username':'tlsuser','password':'Tls-password-123'}).encode()
    request=urllib.request.Request(f'https://localhost:{port}/v1/auth/register',data=body,headers={'Content-Type':'application/json'})
    with urllib.request.urlopen(request,context=trusted,timeout=60) as response: result=json.load(response)
    assert response.status==200 and result['ok'] and len(result['recovery_codes'])==8
    print('PASS: HTTPS registration works with a trusted certificate')

    try:
        urllib.request.urlopen(urllib.request.Request(f'https://localhost:{port}/v1/auth/session'),timeout=20)
        raise AssertionError('an untrusted certificate must be rejected by clients')
    except (ssl.SSLError,urllib.error.URLError) as exc:
        assert 'CERTIFICATE_VERIFY_FAILED' in str(exc) or isinstance(exc.reason if hasattr(exc,'reason') else exc,ssl.SSLError),exc
    print('PASS: clients without the CA reject the self-signed certificate')

    plain=socket.create_connection(('127.0.0.1',port),timeout=5)
    plain.sendall(b'GET /v1/auth/session HTTP/1.1\r\nHost: x\r\n\r\n'); plain.settimeout(12)
    try: reply=plain.recv(4096)
    except (socket.timeout,ConnectionError): reply=b''
    plain.close()
    assert b'HTTP/1.1' not in reply and b'"ok"' not in reply,reply
    print('PASS: plain HTTP on the TLS port gets no application response')

    # the real Godot client, trusting the private CA
    env=dict(os.environ,XDG_DATA_HOME=str(directory/'xdg'),TLS_PROBE_URL=f'https://localhost:{port}',TLS_PROBE_CA=str(cert))
    done=subprocess.run(['godot','--headless','--path',str(ROOT/'godot/next'),'--script','tests/tls_client_probe.gd'],env=env,capture_output=True,text=True,timeout=120)
    assert 'PROBE ok=true' in done.stdout,done.stdout+done.stderr
    env.pop('TLS_PROBE_CA')
    done=subprocess.run(['godot','--headless','--path',str(ROOT/'godot/next'),'--script','tests/tls_client_probe.gd'],env=env,capture_output=True,text=True,timeout=120)
    assert 'PROBE ok=true' not in done.stdout,'Godot client must not trust an unknown CA by default'
    print('PASS: Godot client registers over HTTPS with the private CA and refuses it without')
    stop()

    # both at once: plain HTTP on HTTP_PORT, HTTPS on HTTPS_PORT, one server
    assert not start({'HTTPS_PORT':str(secure_port)}),'HTTPS_PORT without a certificate must stop the server'
    stop()
    assert not start({'TLS_CERT':str(cert),'TLS_KEY':str(key),'HTTPS_PORT':str(port)}),'HTTPS_PORT equal to HTTP_PORT must stop the server'
    stop()
    assert start({'TLS_CERT':str(cert),'TLS_KEY':str(key),'HTTPS_PORT':str(secure_port)}),(directory/'server.log').read_text()
    for _ in range(100):
        try:
            with socket.create_connection(('127.0.0.1',secure_port),timeout=.1): break
        except OSError: time.sleep(.1)
    body=json.dumps({'username':'bothways','password':'Both-ways-password-1'}).encode()
    with urllib.request.urlopen(urllib.request.Request(f'http://127.0.0.1:{port}/v1/auth/register',data=body,headers={'Content-Type':'application/json'}),timeout=60) as response:
        token=json.load(response)['token']
    probe=urllib.request.Request(f'https://localhost:{secure_port}/v1/auth/session',data=b'{}',headers={'Content-Type':'application/json','Authorization':'Bearer '+token})
    with urllib.request.urlopen(probe,context=trusted,timeout=60) as response:
        assert json.load(response)['account']['username']=='bothways'
    print('PASS: one server answers plain HTTP and HTTPS at the same time, sharing accounts')
    print('PASS: TLS integration')
finally:
    stop()
