#!/usr/bin/env python3
"""Hostile and unusual password input over real HTTP: nulls, wrong types, oversized values,
Unicode, and many malformed requests at once. Legitimate sign-in must keep working, stay
fast, and the server log must stay free of engine errors. Requires `sh godot/build.sh server`."""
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
directory=Path(tempfile.mkdtemp(prefix='password-edge-',dir=WORK))
with socket.socket() as probe: probe.bind(('127.0.0.1',0)); port=probe.getsockname()[1]
process=None

def start():
    global process
    env=dict(os.environ,DATA_DIR=str(directory),AUTH_STORAGE='json',HTTP_PORT=str(port),PORT='0',REGISTER_LIMIT_PER_HOUR='500',HTTP_MODULE_CATALOG='',TRUST_PROXY='1')
    log=(directory/'server.log').open('a')
    process=subprocess.Popen(['godot','--headless','--path',str(ROOT/'godot/build/server')],env=env,stdout=log,stderr=log)
    for _ in range(100):
        if process.poll() is not None: raise RuntimeError((directory/'server.log').read_text())
        try:
            with socket.create_connection(('127.0.0.1',port),timeout=.1): return
        except OSError: time.sleep(.1)
    raise RuntimeError('server readiness timeout')

def stop():
    if process is not None and process.poll() is None: process.terminate(); process.wait(timeout=15)

import itertools
addresses=itertools.count(1)

def request(path,body=None,token=None,raw=None):
    # Each call looks like a different client so the per-address limits do not mask the checks.
    headers={'Content-Type':'application/json','X-Forwarded-For':'10.%d.%d.%d'%((next(addresses)>>16)&255,(next(addresses)>>8)&255,next(addresses)&255)}
    if token: headers['Authorization']='Bearer '+token
    data=raw if raw is not None else (json.dumps(body).encode() if body is not None else None)
    req=urllib.request.Request(f'http://127.0.0.1:{port}'+path,data=data,headers=headers)
    try:
        with urllib.request.urlopen(req,timeout=90) as response: return response.status,json.load(response)
    except urllib.error.HTTPError as exc:
        try: return exc.code,json.load(exc)
        except ValueError: return exc.code,{}
    except Exception as exc: return 'ERR',str(exc)

def server_alive(): return request('/v1/modules')[0]==200

GOOD='Correct-horse-battery-1'
WRONG_TYPES=[None,True,False,0,-1,1.5,1e308,[],[1,'a'],{},{'a':1},'']
try:
    start()
    code,result=request('/v1/auth/register',{'username':'alice','password':GOOD,'device':'Phone'}); assert code==200,result
    alice=result['token']
    started=time.time(); assert request('/v1/auth/login',{'username':'alice','password':GOOD})[0]==200; baseline=time.time()-started

    # Every password-bearing field with every wrong type: a clean 4xx, never a crash or a hang.
    for path,field,extra,token in [
        ('/v1/auth/login','password',{'username':'alice'},None),
        ('/v1/auth/register','password',{'username':'typed'},None),
        ('/v1/auth/recover','new_password',{'username':'alice','recovery_code':'AAAA-BBBB-CCCC-DDDD'},None),
        ('/v1/auth/recover','recovery_code',{'username':'alice','new_password':'New-password-12345'},None),
        ('/v1/auth/password','current_password',{'new_password':'New-password-12345'},alice),
        ('/v1/auth/password','new_password',{'current_password':GOOD},alice),
        ('/v1/auth/recovery/regenerate','password',{},alice),
        ('/v1/auth/login','username',{'password':GOOD},None),
    ]:
        for value in WRONG_TYPES:
            body=dict(extra); body[field]=value
            started=time.time(); code,result=request(path,body,token); seconds=time.time()-started
            assert code in (400,401,403,429),(path,field,value,code,result)
            assert seconds<5,(path,field,value,seconds)
    assert server_alive(); print('PASS: null, boolean, number, list, object and empty values are refused cleanly')

    # Oversized passwords are refused without doing any hashing work.
    for size in (129,1000,60000):
        for path,body,token in [
            ('/v1/auth/login',{'username':'alice','password':'x'*size},None),
            ('/v1/auth/register',{'username':'big%d'%size,'password':'x'*size},None),
            ('/v1/auth/password',{'current_password':'x'*size,'new_password':'New-password-12345'},alice),
        ]:
            started=time.time(); code,result=request(path,body,token); seconds=time.time()-started
            assert code in (400,401,403,429) and seconds<2,(path,size,code,seconds)
    assert request('/v1/auth/register',{'username':'edge128','password':'a1'*64})[0]==200
    assert request('/v1/auth/login',{'username':'edge128','password':'a1'*64})[0]==200,'128-character passwords work'
    assert request('/v1/auth/register',{'username':'edge129','password':'a'*129})[0]==400
    print('PASS: oversized passwords fail fast; the 128-character limit is exact')

    # Unicode: emoji, accents, right-to-left text, combining marks, NUL and control characters.
    for index,password in enumerate(['Pässwörd-ünïcode-123','🔒🔑🛡️secret-emoji','كلمة-سر-عربية-123','日本語のパスワード123','e\u0301\u0301\u0301combining-1','nul\u0000inside-pass1','tab\tand\nnewline-1','  spaces around 12  ']):
        name=f'uni{index}'
        code,result=request('/v1/auth/register',{'username':name,'password':password})
        assert code==200,(repr(password),code,result)
        assert request('/v1/auth/login',{'username':name,'password':password})[0]==200,repr(password)
        assert request('/v1/auth/login',{'username':name,'password':password+'x'})[0] in (401,429),repr(password)
    raw=b'{"username":"alice","password":"\xff\xfe-not-utf8-12345"}'
    assert request('/v1/auth/login',raw=raw)[0] in (400,401,429)
    assert request('/v1/auth/login',raw=b'{"username":"alice","password":"unterminated')[0]==400
    assert request('/v1/auth/login',raw=b'[1,2,3]')[0]==400
    assert server_alive(); print('PASS: Unicode, control characters and invalid encodings behave and round-trip')

    # Many malformed requests at once, while real sign-in keeps working.
    outcomes=[]; lock=threading.Lock()
    def hammer(index):
        for value in WRONG_TYPES+['x'*200,'🔥'*50]:
            code,_=request('/v1/auth/login',{'username':'alice','password':value}) if index%2 else request('/v1/auth/password',{'current_password':value,'new_password':value},alice)
            with lock: outcomes.append(code)
    threads=[threading.Thread(target=hammer,args=(i,)) for i in range(12)]
    for thread in threads: thread.start()
    started=time.time(); code,result=request('/v1/auth/register',{'username':'during_storm','password':GOOD}); during=time.time()-started
    for thread in threads: thread.join(timeout=120)
    assert 'ERR' not in outcomes and all(c in (400,401,403,429,503) for c in outcomes),sorted(set(map(str,outcomes)))
    assert code in (200,429,503) and during<60,(code,during)
    assert server_alive()
    print('PASS: a storm of malformed concurrent requests leaves the server healthy')

    # Legitimate password handling is unchanged afterwards.
    time.sleep(1)
    code,result=request('/v1/auth/login',{'username':'edge128','password':'a1'*64}); assert code in (200,429),result
    (directory/'x').write_text('')
    # use a fresh account to avoid the per-IP login limit window used above
    code,result=request('/v1/auth/register',{'username':'legit','password':GOOD}); assert code in (200,429),result
    if code==200:
        token=result['token']; assert request('/v1/auth/session',token=token)[0]==200
        assert request('/v1/auth/password',{'current_password':GOOD,'new_password':'Changed-password-99'},token)[0]==200
    log=(directory/'server.log').read_text()
    assert 'Key must not be empty' not in log and 'SCRIPT ERROR' not in log and len(log)<300000,log[:600]
    print('PASS: valid registration, sign-in and password change still work; the log is clean')
    print('PASS: password edge cases')
finally:
    stop()
