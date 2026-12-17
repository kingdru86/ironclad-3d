#!/usr/bin/env python3
"""Two independent HTTP sessions, isolated server data, restart + module disable."""
import base64
import binascii
import json
import os
from pathlib import Path
import socket
import struct
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
import zlib

ROOT=Path(__file__).resolve().parents[1]
WORK=ROOT/'work'; WORK.mkdir(exist_ok=True)
directory=Path(tempfile.mkdtemp(prefix='community-http-',dir=WORK))
with socket.socket() as probe: probe.bind(('127.0.0.1',0)); port=probe.getsockname()[1]
process=None

def start(disabled=False):
    global process
    env=dict(os.environ,DATA_DIR=str(directory),AUTH_STORAGE='json',HTTP_PORT=str(port),PORT='0')
    if disabled: env['HTTP_MODULE_CATALOG']=''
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

def request(path,body=None,token=None):
    headers={'Content-Type':'application/json'}
    if token: headers['Authorization']='Bearer '+token
    req=urllib.request.Request(f'http://127.0.0.1:{port}'+path,data=json.dumps(body).encode() if body is not None else None,headers=headers)
    try:
        with urllib.request.urlopen(req,timeout=45) as response: return response.status,json.load(response)
    except urllib.error.HTTPError as exc: return exc.code,json.load(exc)

def ok(path,body=None,token=None):
    code,result=request(path,body,token)
    assert code==200 and result['ok'],(path,code,result)
    return result

def png():
    def chunk(kind,data): return struct.pack('>I',len(data))+kind+data+struct.pack('>I',binascii.crc32(kind+data)&0xffffffff)
    raw=b''.join(b'\0'+os.urandom(200*4) for _ in range(200))
    return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',200,200,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b'')

try:
    start()
    assert request('/v1/activity/feed')[0]==401
    alice=ok('/v1/auth/register',{'username':'alice','password':'Test-password-123'})['token']
    bob=ok('/v1/auth/register',{'username':'bob','password':'Test-password-456'})['token']
    image=png()
    ok('/v1/activity/posts',{'body':'Friends-only screenshot','visibility':'friends','image':base64.b64encode(image).decode()},alice)
    alice_feed=ok('/v1/activity/feed?filter=all',token=alice)['activities']
    identifier=alice_feed[0]['id']
    assert ok('/v1/activity/feed?filter=all',token=bob)['activities']==[]
    assert request('/v1/activity/image?id='+identifier,token=bob)[0]==404
    assert request('/v1/activity/comment',{'id':identifier,'body':'Blocked'},bob)[0]==404
    assert request('/v1/activity/posts',{'body':'Forged win','visibility':'public','kind':'pvp'},bob)[0]==403
    ok('/v1/friends/request',{'user_id':'alice'},bob)
    ok('/v1/friends/respond',{'user_id':'bob','accept':True},alice)
    assert len(ok('/v1/activity/feed?filter=friends',token=bob)['activities'])==1
    downloaded=ok('/v1/activity/image?id='+identifier,token=bob)['image']['data']
    assert base64.b64decode(downloaded)==image
    ok('/v1/activity/comment',{'id':identifier,'body':'Meet at Foundry City.'},bob)
    ok('/v1/activity/react',{'id':identifier},bob)
    ok('/v1/activity/preferences',{'visibility':'friends','automatic':True},alice)
    assert ok('/v1/avatars/profile?username=alice',token=alice)['avatar']['id']=='neutral-wanderer'
    ok('/v1/avatars/select',{'avatar_id':'female-ranger','username':'bob'},alice)
    assert ok('/v1/avatars/profile?username=alice',token=bob)['avatar']['id']=='female-ranger'
    assert ok('/v1/avatars/profile?username=bob',token=bob)['avatar']['id']=='neutral-wanderer'
    assert request('/v1/avatars/select',{'avatar_id':'../../accounts.json'},alice)[0]==400
    stop(); start()
    post=ok('/v1/activity/feed?filter=all',token=bob)['activities'][0]
    assert post['comments'][0]['author']=='bob' and post['reactions']==['bob']
    assert ok('/v1/activity/feed?filter=all',token=alice)['preferences']['automatic']
    assert ok('/v1/avatars/profile?username=alice',token=bob)['avatar']['id']=='female-ranger'
    stop(); start(disabled=True)
    assert request('/v1/activity/feed',token=alice)[0]==404
    assert ok('/v1/auth/session',{},alice)['account']['username']=='alice'
    stop(); start()
    assert ok('/v1/activity/feed?filter=all',token=bob)['activities'][0]['id']==identifier
    assert ok('/v1/avatars/profile?username=alice',token=alice)['avatar']['id']=='female-ranger'
    client=subprocess.run(['godot','--headless','--path',str(ROOT/'godot/next'),'--script','tests/remote_social_integration.gd'],
        env=dict(os.environ,COMMUNITY_TEST_URL=f'http://127.0.0.1:{port}',XDG_DATA_HOME=str(directory/'client-user')),
        text=True,capture_output=True,timeout=60)
    assert client.returncode==0 and 'SCRIPT ERROR' not in client.stderr and 'FAIL:' not in client.stderr,client.stdout+client.stderr
    print(client.stdout.strip())
    print('PASS: independent sessions, friend privacy, 160 KiB PNG transfer, comments/reactions, avatar ownership/defaults, restart and disable/re-enable persistence')
finally:
    stop()
