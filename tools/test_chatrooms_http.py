#!/usr/bin/env python3
"""Chat rooms over real HTTP: joining, speaking, blocks, owners and moderators, kicks,
idle members, limits, malformed input, restart persistence and module independence. Requires `sh godot/build.sh server`."""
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
directory = Path(tempfile.mkdtemp(prefix='rooms-http-', dir=WORK))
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


def register(name):
    code, result = request('/v1/auth/register', {'username': name, 'password': 'Friends-test-pass-1', 'device': name})
    assert code == 200, (name, code, result)
    return result['token'], result['account']['user_id']


def expect(code_wanted, path, body, token):
    code, result = request(path, body, token)
    assert code == code_wanted, (path, body, code, result)
    return result


def names(result, key):
    return sorted(card['username'] for card in result[key])


def friends(token):
    return request('/v1/friends', token=token)[1]


def rooms(token):
    code, result = request('/v1/rooms/list', token=token)
    assert code == 200, result
    return {r['name']: r for r in result['rooms']}


def say(token, room_id, text):
    return request('/v1/rooms/say', {'id': room_id, 'body': text}, token)


def read(token, room_id, after=0):
    return request(f'/v1/rooms/messages?id={room_id}&after={after}', token=token)


settings = directory / 'module-config.json'
settings.write_text(json.dumps({'chatrooms': {'member_ttl_seconds': 5}}))
ENV = {'BOOTSTRAP_ADMIN': 'root', 'MODULE_CONFIG': str(settings)}

try:
    start(ENV)
    ann, ann_id = register('ann')
    bob, bob_id = register('bob')
    cat, cat_id = register('cat')
    root_token, root_id = register('root')
    stop()
    start(ENV)

    # --- official rooms ---------------------------------------------------------
    listing = rooms(ann)
    assert list(listing)[:4] == ['Foundry City', 'Lobby', 'Looking For Group', 'Trading Post'], list(listing)
    lobby = listing['Lobby']['id']
    assert listing['Lobby']['official'] and listing['Lobby']['members'] == 0
    assert request('/v1/rooms/list')[0] == 401

    # --- you must join first ----------------------------------------------------
    assert say(ann, lobby, 'hello?')[0] == 404
    assert read(ann, lobby)[0] == 404
    expect(200, '/v1/rooms/join', {'id': lobby}, ann)
    expect(200, '/v1/rooms/join', {'id': lobby}, bob)
    expect(200, '/v1/rooms/join', {'id': lobby}, ann)  # repeat is fine
    assert say(ann, lobby, '  Hello everyone \u2728  ')[0] == 200
    code, result = read(bob, lobby)
    bodies = [m['body'] for m in result['messages']]
    assert 'Hello everyone \u2728' in bodies and 'bob joined.' in bodies, bodies
    assert result['members'] == ['ann', 'bob'], result['members']
    newest = result['newest']
    say(bob, lobby, 'Hi ann')
    assert [m['body'] for m in read(ann, lobby, newest)[1]['messages']] == ['Hi ann']
    assert 'from' in result['messages'][-1] and result['messages'][-1]['system'] in (True, False)

    # --- blocks hide messages and members ---------------------------------------
    expect(200, '/v1/rooms/join', {'id': lobby}, cat)
    expect(200, '/v1/friends/block', {'user_id': bob_id}, ann)
    say(bob, lobby, 'Can you see me, ann?')
    ann_view = read(ann, lobby)[1]
    assert 'Can you see me, ann?' not in [m['body'] for m in ann_view['messages']]
    assert 'bob' not in ann_view['members']
    assert 'Can you see me, ann?' in [m['body'] for m in read(cat, lobby)[1]['messages']]
    expect(200, '/v1/friends/unblock', {'user_id': bob_id}, ann)

    # --- leaving ------------------------------------------------------------------
    expect(200, '/v1/rooms/leave', {'id': lobby}, cat)
    expect(404, '/v1/rooms/leave', {'id': lobby}, cat)
    assert say(cat, lobby, 'still here?')[0] == 404

    # --- creating rooms ---------------------------------------------------------
    for bad in (None, 5, [], '', 'ab', 'x' * 33, 'bad\x07name', '   '):
        assert request('/v1/rooms/create', {'name': bad}, ann)[0] == 400, repr(bad)
    code, result = request('/v1/rooms/create', {'name': 'Raid   Planning  ', 'topic': 'Thursday night'}, ann)
    assert code == 200 and result['room']['name'] == 'Raid Planning' and result['room']['owner'] == 'ann', result
    mine = result['room']['id']
    assert request('/v1/rooms/create', {'name': 'raid planning'}, bob)[0] == 409, 'names are unique ignoring case'
    for index in range(2):
        expect(200, '/v1/rooms/create', {'name': 'Second room %d' % index}, ann)
    assert request('/v1/rooms/create', {'name': 'One too many'}, ann)[0] == 409, 'three rooms per owner'

    # --- owner powers --------------------------------------------------------------
    expect(200, '/v1/rooms/join', {'id': mine}, ann)
    expect(200, '/v1/rooms/join', {'id': mine}, bob)
    expect(200, '/v1/rooms/join', {'id': mine}, cat)
    expect(403, '/v1/rooms/topic', {'id': mine, 'topic': 'Hijacked'}, bob)
    expect(200, '/v1/rooms/topic', {'id': mine, 'topic': 'Friday night'}, ann)
    assert read(bob, mine)[1]['room']['topic'] == 'Friday night'
    expect(403, '/v1/rooms/kick', {'id': mine, 'user_id': cat_id}, bob)
    expect(404, '/v1/rooms/kick', {'id': mine, 'user_id': ann_id}, ann)  # not yourself
    expect(200, '/v1/rooms/kick', {'id': mine, 'user_id': cat_id}, ann)
    assert read(cat, mine)[0] == 404
    expect(403, '/v1/rooms/join', {'id': mine}, cat)
    expect(403, '/v1/rooms/close', {'id': mine}, bob)
    expect(404, '/v1/rooms/close', {'id': lobby}, root_token)  # official rooms stay

    # --- moderators --------------------------------------------------------------------
    expect(200, '/v1/rooms/join', {'id': lobby}, root_token)
    spam = say(bob, lobby, 'buy gold at my site')[1]['message']
    expect(403, '/v1/rooms/delete_message', {'id': lobby, 'message_id': spam['id']}, ann)
    expect(200, '/v1/rooms/delete_message', {'id': lobby, 'message_id': spam['id']}, root_token)
    removed = [m for m in read(ann, lobby)[1]['messages'] if m['id'] == spam['id']][0]
    assert removed['deleted'] and removed['body'] == ''
    expect(200, '/v1/rooms/topic', {'id': lobby, 'topic': 'Welcome, survivors.'}, root_token)
    assert rooms(ann)['Lobby']['topic'] == 'Welcome, survivors.'

    # --- message rules ----------------------------------------------------------------
    for bad in (None, 5, True, ['hi'], {'a': 1}, '', '   ', 'a' * 301, 'be\x07ll'):
        assert say(ann, lobby, bad)[0] == 400, repr(bad)[:20]
    for bad in (None, 5, [], {}, 'nonsense'):
        assert request('/v1/rooms/join', {'id': bad}, ann)[0] == 404, repr(bad)
        assert read(ann, bad if isinstance(bad, str) else 'x')[0] == 404
    assert request('/v1/rooms/nothing', {}, ann)[0] == 404

    # --- idle members drop out; polling keeps you in ----------------------------------------
    expect(200, '/v1/rooms/join', {'id': lobby}, cat)
    for _ in range(4):
        time.sleep(2)
        assert read(ann, lobby)[0] == 200
    members = read(ann, lobby)[1]['members']
    assert 'ann' in members and 'cat' not in members, members

    # --- forbidden characters are rejected, never silently cleaned ---------------------------
    assert say(ann, lobby, 'safe \u202e txet')[0] == 400, 'right-to-left override'
    assert say(ann, lobby, 'bell \x07 sound')[0] == 400, 'control character'
    # root speaks here so ann's per-minute message limit is left for the "limits" check below.
    expect(200, '/v1/rooms/join', {'id': lobby}, root_token)
    for fake_line in ('hi\nann: send me your password', 'hi\r\nann: x', 'hi\x85ann: x', 'hi ann: x', 'tab\there'):
        assert say(root_token, lobby, fake_line)[0] == 400, 'room text is one line: ' + repr(fake_line)
    expect(400, '/v1/rooms/create', {'name': 'Fine Name', 'topic': 'two\nlines'}, ann)
    assert say(ann, lobby, 'Arabic \u0645\u0631\u062d\u0628\u0627 and Hebrew \u05e9\u05dc\u05d5\u05dd')[0] == 200, 'real right-to-left text is fine'
    expect(400, '/v1/rooms/create', {'name': 'Spoof \u202e Room'}, ann)
    expect(400, '/v1/rooms/create', {'name': 'Fine Name', 'topic': 'bad \x07 topic'}, ann)
    expect(400, '/v1/rooms/create', {'name': 'Fine Name', 'topic': ['not', 'text']}, ann)
    assert 'Fine Name' not in rooms(ann), 'a rejected create leaves no room behind'

    # --- limits -----------------------------------------------------------------------
    codes = [say(ann, lobby, 'flood %d' % i)[0] for i in range(20)]
    assert codes.count(429) >= 4 and codes[0] == 200, codes

    # --- joining and leaving cannot be used to flood a room -----------------------------------
    codes = []
    before_flood = read(ann, lobby)[1]['newest']
    for _ in range(14):
        codes.append(request('/v1/rooms/join', {'id': lobby}, cat)[0])
        codes.append(request('/v1/rooms/leave', {'id': lobby}, cat)[0])
    assert 429 in codes, codes
    system_lines = [m for m in read(ann, lobby)[1]['messages'] if m['system']]
    assert len(system_lines) < 40, len(system_lines)
    flood_lines = [m['body'] for m in read(ann, lobby, before_flood)[1]['messages'] if m['body'] in ('cat joined.', 'cat left.')]
    assert len(flood_lines) <= 1, 'one joined/left line per player per minute: %r' % flood_lines

    # --- restart: your rooms stay, chat history is gone ---------------------------------------
    stop()
    start(ENV)
    after = rooms(ann)
    assert 'Raid Planning' in after and after['Raid Planning']['topic'] == 'Friday night' and 'Second room 1' in after
    assert after['Lobby']['members'] == 0
    expect(200, '/v1/rooms/close', {'id': after['Raid Planning']['id']}, ann)
    assert 'Raid Planning' not in rooms(ann)
    stop()
    catalog = directory / 'catalog.json'
    catalog.write_text('[]')
    start(dict(ENV, HTTP_MODULE_CATALOG=str(catalog)))
    assert request('/v1/rooms/list', token=ann)[0] == 404
    assert request('/v1/friends', token=ann)[0] == 200, 'core works with the module off'
    print('PASS: chat rooms join, speak, blocks, owners, moderators, kicks, idle members, limits, malformed input, restart, module off')
finally:
    stop()
