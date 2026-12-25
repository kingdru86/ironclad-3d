#!/usr/bin/env python3
"""Permissions over real HTTP: operator bootstrap, level and permission changes,
audit trail persistence across restarts, fail-closed configuration, and blank
environment variables (as Docker Compose passes them). Requires
`sh godot/build.sh server`."""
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
WORK=ROOT/'work'; WORK.mkdir(exist_ok=True)
directory=Path(tempfile.mkdtemp(prefix='permissions-http-',dir=WORK))
with socket.socket() as probe: probe.bind(('127.0.0.1',0)); port=probe.getsockname()[1]
process=None

def start(extra=None):
    """Returns True when the server is listening, False when it exits (refused to start)."""
    global process
    env=dict(os.environ,DATA_DIR=str(directory),AUTH_STORAGE='json',HTTP_PORT=str(port),PORT='0',HTTP_MODULE_CATALOG='',**(extra or {}))
    log=(directory/'server.log').open('a')
    process=subprocess.Popen(['godot','--headless','--path',str(ROOT/'godot/build/server')],env=env,stdout=log,stderr=log)
    for _ in range(100):
        if process.poll() is not None: return False
        try:
            with socket.create_connection(('127.0.0.1',port),timeout=.1): return True
        except OSError: time.sleep(.1)
    return False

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

def register(name):
    code,result=request('/v1/auth/register',{'username':name,'password':'Perm-test-pass-1','device':name})
    assert code==200,(name,code,result)
    return result['token'],result['account']

try:
    # A blank REGISTER_LIMIT_PER_HOUR (what Compose passes when unset) must not block sign-ups.
    assert start({'REGISTER_LIMIT_PER_HOUR':'','BOOTSTRAP_ADMIN':'','PERMISSIONS_FILE':'','TRUST_PROXY':''}),(directory/'server.log').read_text()
    owner,owner_account=register('owner')
    helper,_=register('helper')
    player,_=register('player')
    assert owner_account['user_level']==10 and owner_account['permissions']==[]
    print('PASS: blank environment variables behave as unset; new accounts are players')

    code,_=request('/v1/admin/accounts',token=owner)
    assert code==403,code
    code,_=request('/v1/admin/account/level',{'user_id':'owner','user_level':40},owner)
    assert code==403,code
    code,_=request('/v1/admin/accounts',token=owner,extra={'X-User-Level':'40','X-Admin':'1'})
    assert code==403,code
    print('PASS: nobody is an administrator by default, and spoofed headers change nothing')

    # Operator bootstrap: only a restart with BOOTSTRAP_ADMIN promotes an existing account.
    stop()
    assert start({'BOOTSTRAP_ADMIN':'owner, nobody_yet'}),(directory/'server.log').read_text()
    code,result=request('/v1/permissions',token=owner)
    assert code==200 and result['level']==40 and 'accounts.set_level' in result['permissions'] and 'catalogue' in result,result
    code,result=request('/v1/permissions',token=player)
    assert result['level']==10 and result['permissions']==[],result
    print('PASS: BOOTSTRAP_ADMIN promoted the named existing account on restart')

    # Administrator promotes a helper; the helper can read audit but not change levels.
    code,result=request('/v1/admin/accounts',token=owner)
    ids={row['username']:row['user_id'] for row in result['accounts']}
    code,result=request('/v1/admin/account/level',{'user_id':ids['helper'],'user_level':30},owner)
    assert code==200 and result['account']['user_level']==30,result
    code,result=request('/v1/admin/audit?limit=20',token=helper)
    actions=[entry['action'] for entry in result['entries']]
    assert code==200 and 'account.set_level' in actions and 'bootstrap.administrator' in actions,actions
    code,_=request('/v1/admin/account/level',{'user_id':ids['player'],'user_level':20},helper)
    assert code==403,code
    code,_=request('/v1/admin/audit',token=player)
    assert code==403,code
    code,_=request('/v1/admin/items/give',{'kind':'bow','level':1,'rarity':0},helper)
    assert code==403,code
    code,result=request('/v1/admin/items/give',{'kind':'bow','level':1,'rarity':0},owner)
    assert code==503,(code,result)
    code,result=request('/v1/admin/account/level',{'user_id':ids['player'],'user_level':35},owner)
    assert code==400,(code,result)
    code,result=request('/v1/admin/account/permissions',{'user_id':ids['player'],'permission':'reports.review','effect':'grant'},owner)
    assert code==200,result
    code,result=request('/v1/permissions',token=player)
    assert result['permissions']==['reports.review'],result
    print('PASS: levels, granular grants and refusals work over HTTP')

    # JSON can put any type in any field. Each must get a clean answer, never a dropped connection.
    for field,path in [('user_level','/v1/admin/account/level'),('accept','/v1/friends/respond'),('keep_current','/v1/auth/logout_all')]:
        for value in [{},[1],None,True,'x'*10,1e308]:
            body={'user_id':ids['player'],'user_level':30,'accept':True,'keep_current':True}; body[field]=value
            code,result=request(path,body,owner)
            assert code in (200,400,404),(path,field,value,code,result)
            if field=='keep_current' and not isinstance(value,bool): assert code==400,(value,code)
    code,result=request('/v1/permissions',token=owner)
    assert code==200 and result['level']==40,(code,result)
    print('PASS: wrongly typed JSON fields are answered cleanly')

    # Everything survives a restart, including the audit trail.
    stop()
    assert start(),(directory/'server.log').read_text()
    code,result=request('/v1/permissions',token=helper)
    assert result['level']==30,result
    code,result=request('/v1/permissions',token=player)
    assert result['permissions']==['reports.review'],result
    code,result=request('/v1/admin/audit?limit=50',token=owner)
    actions=[entry['action'] for entry in result['entries']]
    assert actions.count('account.set_level')>=1 and 'account.permission' in actions and 'permission.denied' in actions,actions
    assert all('password' not in json.dumps(entry).lower() for entry in result['entries'])
    print('PASS: levels, overrides and the audit trail persist across a restart')

    # Operators can retune levels; bad configuration stops the server instead of weakening it.
    stop()
    good=directory/'policy.json'; good.write_text('{"audit.read": 40}')
    assert start({'PERMISSIONS_FILE':str(good)}),(directory/'server.log').read_text()
    code,_=request('/v1/admin/audit',token=helper)
    assert code==403,code
    code,_=request('/v1/admin/audit',token=owner)
    assert code==200,code
    stop()
    bad=directory/'bad-policy.json'; bad.write_text('{"permissions.manage": 10}')
    assert not start({'PERMISSIONS_FILE':str(bad)}),'server must refuse a policy that weakens locked permissions'
    stop()
    assert not start({'PERMISSIONS_FILE':str(directory/'missing.json')}),'server must refuse a missing policy file'
    print('PASS: PERMISSIONS_FILE retunes levels; invalid files stop the server')
    print('PASS: permissions HTTP integration')
finally:
    stop()
