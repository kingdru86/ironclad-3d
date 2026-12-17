#!/usr/bin/env python3
"""Profiles, privacy and pictures over real HTTP: field limits, the three privacy levels
(including friend lists and the avatar module), picture upload validation and
re-encoding, metadata removal, privacy on reads, rate limits and restart persistence.
Requires Pillow and `sh godot/build.sh server`."""
import base64
import io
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

from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
WORK=ROOT/'work'; WORK.mkdir(exist_ok=True)
directory=Path(tempfile.mkdtemp(prefix='profile-http-',dir=WORK))
with socket.socket() as probe: probe.bind(('127.0.0.1',0)); port=probe.getsockname()[1]
process=None

def start(extra=None):
    global process
    env=dict(os.environ,DATA_DIR=str(directory),AUTH_STORAGE='json',HTTP_PORT=str(port),PORT='0',BOOTSTRAP_ADMIN='root',**(extra or {}))
    log=(directory/'server.log').open('a')
    process=subprocess.Popen(['godot','--headless','--path',str(ROOT/'godot/build/server')],env=env,stdout=log,stderr=log)
    for _ in range(100):
        if process.poll() is not None: raise RuntimeError((directory/'server.log').read_text())
        try:
            with socket.create_connection(('127.0.0.1',port),timeout=.1): return
        except OSError: time.sleep(.1)
    raise RuntimeError('Server readiness timeout')

def stop():
    if process is not None and process.poll() is None: process.terminate(); process.wait(timeout=15)

def request(path,body=None,token=None,method=None):
    headers={'Content-Type':'application/json'}
    if token: headers['Authorization']='Bearer '+token
    req=urllib.request.Request(f'http://127.0.0.1:{port}'+path,data=json.dumps(body).encode() if body is not None else None,headers=headers,method=method)
    try:
        with urllib.request.urlopen(req,timeout=60) as response: return response.status,json.load(response)
    except urllib.error.HTTPError as exc: return exc.code,json.load(exc)

def register(name):
    code,result=request('/v1/auth/register',{'username':name,'password':'Profile-test-pass-1','device':name})
    assert code==200,(name,code,result)
    return result['token'],result['account']['user_id']

def photo(width,height,fmt='PNG',exif=False):
    """A smooth, photo-like gradient (noise would be unrealistically hard to compress)."""
    image=Image.new('RGB',(width,height))
    pixels=image.load()
    for x in range(0,width): 
        for y in range(0,height): pixels[x,y]=(x*255//width,y*255//height,(x+y)*255//(width+height))
    buffer=io.BytesIO()
    if fmt=='JPEG' and exif:
        data=Image.Exif(); data[0x010F]='SecretCameraMaker'; data[0x8825]={1:'N',2:(40.0,44.0,55.0)}
        image.save(buffer,fmt,exif=data.tobytes(),quality=90)
    else: image.save(buffer,fmt)
    return buffer.getvalue()

def b64(data): return base64.b64encode(data).decode()

def png_header_only(width,height):
    """A PNG signature + IHDR claiming a huge size, with no pixel data at all."""
    ihdr=struct.pack('>IIBBBBB',width,height,8,2,0,0,0)
    chunk=struct.pack('>I',len(ihdr))+b'IHDR'+ihdr+struct.pack('>I',zlib.crc32(b'IHDR'+ihdr))
    return b'\x89PNG\r\n\x1a\n'+chunk

try:
    start()
    root,_=register('root'); stop(); start()      # BOOTSTRAP_ADMIN promotes root on restart
    alice,alice_id=register('alice'); bob,bob_id=register('bob'); carol,_=register('carol'); mod,mod_id=register('mod')
    code,result=request('/v1/admin/account/level',{'user_id':mod_id,'user_level':30},root); assert code==200,result

    # --- editable fields -------------------------------------------------------
    code,result=request('/v1/profile',{'display_name':'  Alice\nWonder\x07 ','status':'Questing','bio':'Line one\nLine two'},alice)
    profile=result['profile']
    assert code==200 and profile['display_name']=='AliceWonder' and profile['bio']=='Line one\nLine two',profile
    code,result=request('/v1/profile',{'status':'Resting'},alice)
    assert result['profile']['bio']=='Line one\nLine two' and result['profile']['status']=='Resting','partial update must keep other fields'
    for field,value in [('bio','x'*501),('status','y'*81),('display_name','z'*33),('bio',['list']),('status',{'a':1}),('privacy','secret'),('privacy',5)]:
        code,result=request('/v1/profile',{field:value},alice); assert code==400,(field,code,result)
    code,result=request('/v1/profile',{'bio':'x'*500,'user_level':40,'rank':'Administrator'},alice)
    assert code==200 and result['profile']['user_level']==10,result
    print('PASS: profile fields are validated, cleaned, partial and cannot carry a level')

    # --- privacy matrix --------------------------------------------------------
    def view(token,target_id):
        return request('/v1/profile?user_id='+target_id,token=token)
    code,result=view(bob,alice_id); assert code==200 and result['profile']['bio'],result
    request('/v1/profile',{'privacy':'friends'},alice)
    code,result=view(bob,alice_id); assert code==403 and 'friends only' in result['error'],(code,result)
    assert request('/v1/friends/request',{'user_id':bob_id},alice)[0]==200
    assert request('/v1/friends/respond',{'user_id':alice_id,'accept':True},bob)[0]==200
    code,result=view(bob,alice_id); assert code==200 and result['profile']['display_name']=='AliceWonder',result
    code,result=view(carol,alice_id); assert code==403,(code,result)
    request('/v1/profile',{'privacy':'private'},alice)
    code,result=view(bob,alice_id); assert code==403 and 'private' in result['error'],(code,result)
    code,result=view(alice,alice_id); assert code==200,result
    code,result=view(mod,alice_id); assert code==200 and result['profile']['bio'],'moderators may view private profiles'
    code,result=request('/v1/friends',token=bob)
    card=[friend for friend in result['friends'] if friend['username']=='alice'][0]
    assert card.get('restricted') is True and 'bio' not in card and 'status' not in card,card
    carol_id=request('/v1/auth/session',token=carol)[1]['account']['user_id']
    assert request('/v1/admin/account/level',{'user_id':carol_id,'user_level':20},root)[0]==200
    code,result=request('/v1/admin/accounts',token=carol)
    row=[entry for entry in result['accounts'] if entry['username']=='alice'][0]
    assert code==200 and row.get('restricted') is True and 'bio' not in row and row['user_level']==10,row
    code,result=request('/v1/admin/accounts',token=mod)
    row=[entry for entry in result['accounts'] if entry['username']=='alice'][0]
    assert 'bio' in row,'moderators see the full profile in the staff list'
    print('PASS: public, friends and private profiles are enforced, including friend lists and moderators')

    # --- pictures --------------------------------------------------------------
    request('/v1/profile',{'privacy':'public'},alice)
    code,result=request('/v1/media/profile?kind=avatar',token=alice); assert code==404,(code,result)
    code,result=request('/v1/media/profile',{'kind':'avatar','data':b64(photo(600,300))},alice)
    assert code==200 and result['media']['width']==256 and 'data' not in result['media'],result
    code,result=request('/v1/media/profile?username=alice&kind=avatar',token=bob)
    stored=Image.open(io.BytesIO(base64.b64decode(result['media']['data'])))
    assert code==200 and stored.size==(256,256) and stored.format=='PNG',(code,stored.size)
    code,result=request('/v1/media/profile',{'kind':'cover','data':b64(photo(3000,1000,'JPEG',exif=True))},alice)
    assert code==200,result
    code,result=request('/v1/media/profile?username=alice&kind=cover',token=bob)
    raw=base64.b64decode(result['media']['data']); cover=Image.open(io.BytesIO(raw))
    assert cover.size==(1200,400) and cover.format=='JPEG' and b'Exif' not in raw and b'SecretCameraMaker' not in raw,(cover.size,)
    print('PASS: pictures are cropped, resized, re-encoded and stripped of metadata')

    # rejected uploads
    gif=io.BytesIO(); Image.new('RGB',(64,64)).save(gif,'GIF')
    big_but_small=photo(1200,1200,'PNG')
    tiny=photo(10,10)
    cases={'GIF':b64(gif.getvalue()),'not an image':b64(b'hello world, definitely not a picture'*10),'truncated PNG':b64(photo(300,300)[:200]),
           'tiny image':b64(tiny),'huge claimed size':b64(png_header_only(60000,60000)),'over the upload limit':b64(b'\x89PNG\r\n\x1a\n'+b'0'*(600*1024))}
    for label,data in cases.items():
        code,result=request('/v1/media/profile',{'kind':'avatar','data':data},alice); assert code==400,(label,code,result)
    for body in [{'kind':'avatar','data':12345},{'kind':'avatar'},{'kind':'banner','data':b64(photo(100,100))},{'kind':['x'],'data':'x'}]:
        code,result=request('/v1/media/profile',body,alice); assert code==400,(body,code,result)
    assert request('/v1/media/profile',{'kind':'avatar','data':b64(photo(100,100))})[0]==401
    assert request('/v1/permissions',token=alice)[0]==200,'server must survive every bad upload'
    print('PASS: bad uploads (wrong type, junk, truncated, tiny, huge claimed size, oversized, wrong fields) are refused')

    # privacy on reads
    request('/v1/profile',{'privacy':'friends'},alice)
    assert request('/v1/media/profile?username=alice&kind=avatar',token=bob)[0]==200
    assert request('/v1/media/profile?username=alice&kind=avatar',token=carol)[0]==403
    assert request('/v1/avatars/profile?username=alice',token=carol)[0]==403,'avatar module must follow profile privacy'
    request('/v1/profile',{'privacy':'private'},alice)
    assert request('/v1/media/profile?username=alice&kind=avatar',token=bob)[0]==403
    assert request('/v1/media/profile?username=alice&kind=avatar',token=mod)[0]==200
    assert request('/v1/media/profile?username=nobody&kind=avatar',token=bob)[0]==403,'unknown and hidden accounts look the same'
    assert request('/v1/media/profile?kind=avatar',token=alice)[0]==200
    print('PASS: picture reads follow the profile privacy setting')

    # survive a restart, then removal
    stop(); start()
    code,result=request('/v1/media/profile?kind=cover',token=alice)
    assert code==200 and base64.b64decode(result['media']['data'])==raw,'cover must persist across restart'
    assert request('/v1/media/remove',{'kind':'cover'},alice)[0]==200
    assert request('/v1/media/profile?kind=cover',token=alice)[0]==404
    print('PASS: pictures persist across a restart and can be removed')

    # upload rate limit (12 an hour per account)
    small=b64(photo(64,64)); statuses=[request('/v1/media/profile',{'kind':'avatar','data':small},bob)[0] for _ in range(14)]
    assert statuses[:12]==[200]*12 and 429 in statuses[12:],statuses
    print('PASS: uploads are rate limited per account')
    print('PASS: profile HTTP integration')
finally:
    stop()
