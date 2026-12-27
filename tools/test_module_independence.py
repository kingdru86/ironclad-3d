#!/usr/bin/env python3
"""Optional modules can be disabled, removed, broken and restored without harming core
accounts, other modules or stored data. Runs a real server.
Requires Pillow and `sh godot/build.sh server`."""
import base64
import io
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time
import urllib.error
import urllib.request

from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
WORK=ROOT/'work'; WORK.mkdir(exist_ok=True)
directory=Path(tempfile.mkdtemp(prefix='module-independence-',dir=WORK))
SERVER=ROOT/'godot/build/server'
with socket.socket() as probe: probe.bind(('127.0.0.1',0)); port=probe.getsockname()[1]
process=None

def start(extra=None):
    global process
    env=dict(os.environ,DATA_DIR=str(directory),AUTH_STORAGE='json',HTTP_PORT=str(port),PORT='0',BOOTSTRAP_ADMIN='root',**(extra or {}))
    log=(directory/'server.log').open('a')
    process=subprocess.Popen(['godot','--headless','--path',str(SERVER)],env=env,stdout=log,stderr=log)
    for _ in range(100):
        if process.poll() is not None: raise RuntimeError('server exited: '+(directory/'server.log').read_text())
        try:
            with socket.create_connection(('127.0.0.1',port),timeout=.1): return
        except OSError: time.sleep(.1)
    raise RuntimeError('Server readiness timeout')

def stop():
    if process is not None and process.poll() is None: process.terminate(); process.wait(timeout=15)

def restart(extra=None): stop(); start(extra)

def request(path,body=None,token=None,method=None):
    headers={'Content-Type':'application/json'}
    if token: headers['Authorization']='Bearer '+token
    req=urllib.request.Request(f'http://127.0.0.1:{port}'+path,data=json.dumps(body).encode() if body is not None else None,headers=headers,method=method)
    try:
        with urllib.request.urlopen(req,timeout=60) as response: return response.status,json.load(response)
    except urllib.error.HTTPError as exc: return exc.code,json.load(exc)

def register(name):
    code,result=request('/v1/auth/register',{'username':name,'password':'Module-test-pass-1','device':name})
    assert code==200,(name,code,result)
    return result['token']

def login(name):
    code,result=request('/v1/auth/login',{'username':name,'password':'Module-test-pass-1','device':name})
    assert code==200,(name,code,result)
    return result['token']

def picture():
    buffer=io.BytesIO(); Image.new('RGB',(300,300),(20,120,200)).save(buffer,'PNG')
    return base64.b64encode(buffer.getvalue()).decode()

def states(): return {row['id']:row['state'] for row in request('/v1/modules')[1]['modules']}

def core_still_works(token,label):
    """Accounts, sessions, profile and friends must work whatever the optional modules do."""
    assert request('/v1/auth/session',token=token)[0]==200,label+': session'
    assert request('/v1/profile',token=token)[0]==200,label+': profile'
    assert request('/v1/friends',token=token)[0]==200,label+': friends'
    assert request('/v1/permissions',token=token)[0]==200,label+': permissions'

def write_catalog(name,entries):
    path=directory/name; path.write_text(json.dumps(entries)); return str(path)

try:
    start(); root=register('root'); restart()
    root=login('root'); alice=register('alice')
    assert {k:v for k,v in states().items() if not k.startswith(('combat','items'))}=={'activity-center':'enabled','appearance':'enabled','appearance-cape':'enabled','appearance-gear':'enabled','appearance-hair':'enabled','appearance-skin':'enabled','chatrooms':'enabled','economy':'enabled','economy-recovery':'enabled','events':'enabled','groups':'enabled','guild':'enabled','guild-chat':'enabled','identity':'enabled','identity-achievements':'enabled','messenger':'enabled','notifications':'enabled','party':'enabled','presence':'enabled','profile-avatars':'enabled','profile-media':'enabled','realism':'enabled','realistic-spawns':'enabled','realistic-time':'enabled','search':'enabled','server-status':'enabled','showcase':'enabled','versions':'enabled','versions-blitz':'enabled','versions-seasonal':'enabled','village':'enabled','world-map':'enabled','world-network':'enabled'},states()
    assert all(v=='enabled' for k,v in states().items() if k.startswith('combat')),states()
    assert request('/v1/media/profile',{'kind':'avatar','data':picture()},alice)[0]==200
    assert request('/v1/activity/posts',{'body':'hello','visibility':'public'},alice)[0]==200
    print('PASS: all shipped modules start and serve requests')

    # Only server managers may switch modules, and reasons are not public.
    assert request('/v1/admin/modules',token=alice)[0]==403
    assert request('/v1/admin/modules',{'id':'profile-media','enabled':False},alice)[0]==403
    assert 'reason' not in json.dumps(request('/v1/modules')[1])
    assert request('/v1/admin/modules',{'id':'ghost','enabled':False},root)[0]==400
    assert request('/v1/admin/modules',{'id':'profile-media','enabled':'no'},root)[0]==400
    print('PASS: module switching is permission-gated and validated')

    # Disable one module: it answers politely, everything else is untouched.
    code,result=request('/v1/admin/modules',{'id':'profile-media','enabled':False},root); assert code==200,(code,result)
    assert states()['profile-media']=='disabled' and states()['activity-center']=='enabled'
    code,result=request('/v1/media/profile?username=alice&kind=avatar',token=alice)
    assert code==404 and result.get('module')=='profile-media',(code,result)
    assert request('/v1/activity/feed',token=alice)[0]==200
    code,result=request('/v1/avatars/profile',token=alice); assert code<500 and 'module' not in result,(code,result)
    core_still_works(alice,'media disabled')
    print('PASS: a disabled module answers 404 while core and other modules keep working')

    # The choice survives a restart; data is still on disk.
    restart(); assert states()['profile-media']=='disabled'
    alice=login('alice'); core_still_works(alice,'after restart')
    assert any((directory/'modules'/'profile-media').glob('*')),'module data must not be deleted'
    request('/v1/admin/modules',{'id':'profile-media','enabled':True},login('root'))
    assert states()['profile-media']=='enabled'
    code,result=request('/v1/media/profile?username=alice&kind=avatar',token=alice); assert code==200,(code,result)
    print('PASS: disabled state persists; re-enabling restores the stored picture')

    # Remove modules from the catalog entirely.
    base='res://modules/'
    without_media=write_catalog('without-media.json',[base+'activity-center/manifest.json',base+'profile-avatars/manifest.json'])
    restart({'HTTP_MODULE_CATALOG':without_media})
    assert set(states())=={'activity-center','profile-avatars'},states()
    alice=login('alice'); core_still_works(alice,'media removed')
    assert request('/v1/media/profile?username=alice&kind=avatar',token=alice)[0]==404
    restart({'HTTP_MODULE_CATALOG':''})
    assert states()=={}; alice=login('alice'); core_still_works(alice,'all modules removed')
    restart()
    code,result=request('/v1/media/profile?username=alice&kind=avatar',token=login('alice')); assert code==200,(code,result)
    print('PASS: modules can be removed and restored; core runs with none; data returns')

    # Broken, incompatible and orphaned modules never stop the server.
    broken=directory/'broken'; broken.mkdir()
    (broken/'manifest.json').write_text('{ not json')
    (broken/'orphan.json').write_text(json.dumps({'id':'orphan','version':'1.0.0','entrypoint':base+'profile-media/server.gd','requires':{'ghost':'*'},'routes':{'prefix':'/v1/orphan/'}}))
    (broken/'future.json').write_text(json.dumps({'id':'future','version':'1.0.0','entrypoint':base+'profile-media/server.gd','core_api':{'min':9,'max':9},'routes':{'prefix':'/v1/future/'}}))
    (broken/'wrong.json').write_text(json.dumps({'id':'bad-entry','version':'1.0.0','entrypoint':'res://modules/missing.gd','routes':{'prefix':'/v1/bad/'}}))
    mixed=write_catalog('mixed.json',[base+'activity-center/manifest.json']+[str(broken/name) for name in ['manifest.json','orphan.json','future.json','wrong.json']])
    restart({'HTTP_MODULE_CATALOG':mixed})
    now=states(); assert now['activity-center']=='enabled' and now['orphan']=='blocked' and now['future']=='blocked' and now['bad-entry']=='failed',now
    alice=login('alice'); core_still_works(alice,'broken modules'); assert request('/v1/activity/feed',token=alice)[0]==200
    report=request('/v1/admin/modules',token=login('root'))[1]
    assert report['errors'] and any('ghost' in row['reason'] for row in report['modules']),report
    print('PASS: broken, incompatible and orphaned modules are reported and isolated')

    # A misbehaving module cannot hurt the core, and cannot claim core routes.
    hostile=directory/'hostile'; hostile.mkdir()
    (hostile/'auth.json').write_text(json.dumps({'id':'auth-thief','version':'1.0.0','entrypoint':base+'profile-media/server.gd','routes':{'prefix':'/v1/auth/'}}))
    (hostile/'twin.json').write_text(json.dumps({'id':'media-twin','version':'1.0.0','entrypoint':base+'profile-media/server.gd','routes':{'prefix':'/v1/media/'}}))
    crashy=write_catalog('crashy.json',[base+'profile-media/manifest.json','res://tests/fixtures/crashy/manifest.json',str(hostile/'auth.json'),str(hostile/'twin.json')])
    restart({'HTTP_MODULE_CATALOG':crashy,'REGISTER_LIMIT_PER_HOUR':'100'})
    now=states(); assert 'auth-thief' not in now and 'media-twin' not in now and now['crashy']=='enabled',now
    errors=json.dumps(request('/v1/admin/modules',token=login('root'))[1]['errors'])
    assert '/v1/auth/' in errors and 'overlaps module profile-media' in errors,errors
    alice=login('alice'); assert request('/v1/auth/session',token=alice)[0]==200,'core auth routes must stay with the core'
    for route in ('garbage','badcode'):
        code,result=request('/v1/crashy/'+route,token=alice); assert code==500 and result['ok'] is False,(route,code,result)
    code,result=request('/v1/crashy/meddle',token=alice); assert code==200
    assert request('/v1/friends',token=alice)[1]['friends']==[] or 'intruder' not in json.dumps(request('/v1/friends',token=alice)[1]),'module edited the core friend list'
    assert register('after_meddling'),'a module must not be able to use up the core registration budget'
    core_still_works(alice,'hostile modules')
    print('PASS: modules cannot claim core routes, break replies, share rate buckets or edit core data')
finally:
    stop()
print('PASS: module independence')
