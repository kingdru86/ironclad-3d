#!/usr/bin/env python3
"""Real HTTP checks against the dedicated server: password hashing must not freeze
other players, multi-device sessions, password change, recovery codes, abuse
limits, and persistence across a restart. Requires `sh godot/build.sh server`."""
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import threading
import time
import urllib.error
import urllib.request

ROOT=Path(__file__).resolve().parents[1]
WORK=ROOT/'work'; WORK.mkdir(exist_ok=True)
directory=Path(tempfile.mkdtemp(prefix='auth-http-',dir=WORK))
with socket.socket() as probe: probe.bind(('127.0.0.1',0)); port=probe.getsockname()[1]
process=None

def start():
    global process
    env=dict(os.environ,DATA_DIR=str(directory),AUTH_STORAGE='json',HTTP_PORT=str(port),PORT='0',HTTP_MODULE_CATALOG='')
    with (directory/'server.log').open('a') as log:
        process=subprocess.Popen(['godot','--headless','--path',str(ROOT/'godot/build/server')],env=env,stdout=log,stderr=log)
    for _ in range(100):
        if process.poll() is not None: raise RuntimeError((directory/'server.log').read_text())
        try:
            with socket.create_connection(('127.0.0.1',port),timeout=.1): return
        except OSError: time.sleep(.1)
    raise RuntimeError('Server readiness timeout')

def stop():
    if process is not None and process.poll() is None: process.terminate(); process.wait(timeout=15)

def request(path,body=None,token=None,method=None,extra=None):
    headers={'Content-Type':'application/json'}
    if token: headers['Authorization']='Bearer '+token
    headers.update(extra or {})
    req=urllib.request.Request(f'http://127.0.0.1:{port}'+path,data=json.dumps(body).encode() if body is not None else None,headers=headers,method=method)
    try:
        with urllib.request.urlopen(req,timeout=60) as response: return response.status,json.load(response)
    except urllib.error.HTTPError as exc: return exc.code,json.load(exc)

def ok(path,body=None,token=None,method=None):
    code,result=request(path,body,token,method)
    assert code==200 and result['ok'],(path,code,result)
    return result

def timed(function,*args):
    started=time.time(); value=function(*args); return value,time.time()-started

try:
    start()
    # --- registration returns recovery codes and a first session
    registered,register_seconds=timed(ok,'/v1/auth/register',{'username':'alice','password':'Test-password-123','device':'Phone'})
    assert len(registered['recovery_codes'])==8
    phone=registered['token']
    print(f'PASS: registration issued 8 recovery codes ({register_seconds:.1f}s of hashing)')
    # An empty password used to make the hash routine fail on every one of its 600,000
    # rounds, flooding the log and holding a CPU core for each attempt.
    for endpoint,body,token in [
        ('/v1/auth/login',{'username':'alice','password':''},None),
        ('/v1/auth/password',{'current_password':'','new_password':'Another-password-1'},phone),
        ('/v1/auth/recovery/regenerate',{'password':''},phone),
    ]:
        (code,result),seconds=timed(request,endpoint,body,token)
        assert code in (401,403) and seconds<2,(endpoint,code,result,seconds)
    log=(directory/'server.log').read_text()
    assert 'Key must not be empty' not in log and len(log)<200000,'empty passwords must not reach the hash routine'
    print('PASS: empty passwords are refused instantly without flooding the log')

    # --- other players are not blocked while a password is being verified
    outcome={}
    def slow_login(): outcome['login'],outcome['seconds']=timed(request,'/v1/auth/login',{'username':'alice','password':'Test-password-123','device':'PC'})
    worker=threading.Thread(target=slow_login); worker.start()
    time.sleep(0.4)
    assert worker.is_alive(),'login finished too quickly to prove anything; hashing is not slow enough to test'
    latencies=[]
    for _ in range(8):
        _,seconds=timed(ok,'/v1/auth/session',None,phone); latencies.append(seconds)
    still_running=worker.is_alive()
    worker.join()
    assert outcome['login'][0]==200,outcome
    assert still_running,'login ended before the other requests; measurement is not meaningful'
    assert max(latencies)<0.75,f'other requests were blocked by password hashing: {latencies}'
    pc=outcome['login'][1]['token']
    print(f'PASS: 8 other requests answered during a {outcome["seconds"]:.1f}s login; slowest {max(latencies)*1000:.0f} ms')

    # --- several simultaneous logins all succeed and the server stays responsive
    results=[]
    def parallel_login(index): results.append(request('/v1/auth/login',{'username':'alice','password':'Test-password-123','device':f'Tablet {index}'}))
    threads=[threading.Thread(target=parallel_login,args=(index,)) for index in range(4)]
    for thread in threads: thread.start()
    time.sleep(0.4)
    _,busy_latency=timed(ok,'/v1/auth/session',None,phone)
    for thread in threads: thread.join()
    assert [code for code,_ in results]==[200]*4,results
    assert busy_latency<0.75,f'server stalled during simultaneous logins: {busy_latency:.2f}s'
    print(f'PASS: 4 simultaneous logins succeeded; a normal request took {busy_latency*1000:.0f} ms meanwhile')

    # --- multiple devices and revocation
    sessions=ok('/v1/auth/sessions',None,phone,'GET')['sessions']
    assert len(sessions)>=6 and sum(1 for row in sessions if row['current'])==1
    pc_id=[row['id'] for row in sessions if row['device']=='PC'][0]
    ok('/v1/auth/sessions/revoke',{'session_id':pc_id},phone)
    assert request('/v1/auth/session',None,pc)[0]==401 and request('/v1/auth/session',None,phone)[0]==200
    print('PASS: multiple device sessions listed; revoking one device leaves the others signed in')

    # --- password change signs out other devices
    ok('/v1/auth/password',{'current_password':'Test-password-123','new_password':'Changed-password-456'},phone)
    others=[row for row in ok('/v1/auth/sessions',None,phone,'GET')['sessions']]
    assert len(others)==1 and others[0]['current']
    assert request('/v1/auth/login',{'username':'alice','password':'Test-password-123'})[0]==401
    new_phone=ok('/v1/auth/login',{'username':'alice','password':'Changed-password-456','device':'Phone'})['token']
    print('PASS: password change revoked other devices; old password rejected, new accepted')

    # --- recovery with a one-time code, then persistence across a restart
    recovery=registered['recovery_codes'][0]
    recovered=ok('/v1/auth/recover',{'username':'alice','recovery_code':recovery,'new_password':'Recovered-password-789'})
    assert recovered['recovery_codes_remaining']==7
    assert request('/v1/auth/session',None,new_phone)[0]==401
    assert request('/v1/auth/recover',{'username':'alice','recovery_code':recovery,'new_password':'Another-password-000'})[0]==401
    final=ok('/v1/auth/login',{'username':'alice','password':'Recovered-password-789','device':'Phone'})['token']
    stop(); start()
    assert request('/v1/auth/session',None,final)[0]==200 and request('/v1/auth/session',None,new_phone)[0]==401
    print('PASS: recovery code worked once; sessions and revocations survived a server restart')

    # --- brute force from one address is throttled even if X-Forwarded-For rotates
    codes=[]
    for index in range(7):
        code,_=request('/v1/auth/login',{'username':'alice','password':f'wrong-{index}'},extra={'X-Forwarded-For':f'203.0.113.{index}'})
        codes.append(code)
    assert codes[:5]==[401]*5 and 429 in codes[5:],codes
    print('PASS: repeated failures throttled (spoofed X-Forwarded-For ignored by default):',codes)
    # --- response hygiene: tokens must never be cached, status line must be truthful
    probe=urllib.request.Request(f'http://127.0.0.1:{port}/v1/auth/session',headers={'Authorization':'Bearer '+'0'*64})
    try: urllib.request.urlopen(probe,timeout=10); raise AssertionError('expected 401')
    except urllib.error.HTTPError as exc:
        assert exc.code==401 and exc.reason=='Unauthorized',(exc.code,exc.reason)
        assert exc.headers['Cache-Control']=='no-store' and exc.headers['X-Content-Type-Options']=='nosniff',dict(exc.headers)
    preflight=urllib.request.Request(f'http://127.0.0.1:{port}/v1/auth/login',method='OPTIONS')
    with urllib.request.urlopen(preflight,timeout=10) as response:
        assert response.status==204 and response.read()==b'',response.status
    print('PASS: no-store and nosniff headers, truthful status lines, empty 204 preflight')
    print('PASS: authentication HTTP integration')
finally:
    stop()
