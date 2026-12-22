#!/usr/bin/env python3
"""P4 over real HTTP: friend lifecycle (request, cancel, accept, remove), blocking,
privacy under a block, presence (and its independence from the core), malformed
input, limits and restart persistence. Requires `sh godot/build.sh server`."""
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
directory = Path(tempfile.mkdtemp(prefix='friends-http-', dir=WORK))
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


def friends_card(token, user_id):
    return request('/v1/profile?user_id=' + user_id, token=token)[1]['profile']


def friends(token):
    return request('/v1/friends', token=token)[1]


try:
    start()
    ann, ann_id = register('ann')
    bob, bob_id = register('bob')
    cat, cat_id = register('cat')

    # --- request, cancel, accept --------------------------------------------
    expect(200, '/v1/friends/request', {'user_id': bob_id}, ann)
    expect(200, '/v1/friends/request', {'user_id': bob_id}, ann)  # repeat is a no-op
    assert names(friends(bob), 'requests') == ['ann']
    assert names(friends(ann), 'outgoing') == ['bob']
    expect(200, '/v1/friends/cancel', {'user_id': bob_id}, ann)
    assert friends(bob)['requests'] == [] and friends(ann)['outgoing'] == []
    expect(404, '/v1/friends/cancel', {'user_id': bob_id}, ann)  # nothing left to cancel
    expect(404, '/v1/friends/request', {'user_id': ann_id}, ann)  # yourself
    expect(404, '/v1/friends/request', {'user_id': '0000000'}, ann)  # nobody
    expect(200, '/v1/friends/request', {'user_id': bob_id}, ann)
    expect(200, '/v1/friends/respond', {'user_id': ann_id, 'accept': True}, bob)
    assert names(friends(ann), 'friends') == ['bob'] and names(friends(bob), 'friends') == ['ann']
    expect(200, '/v1/friends/request', {'user_id': bob_id}, ann)  # already friends: no-op
    assert friends(bob)['requests'] == []

    # --- remove ---------------------------------------------------------------
    expect(200, '/v1/friends/remove', {'user_id': bob_id}, ann)
    assert friends(ann)['friends'] == [] and friends(bob)['friends'] == []
    expect(404, '/v1/friends/remove', {'user_id': bob_id}, ann)

    # --- block ----------------------------------------------------------------
    expect(200, '/v1/friends/request', {'user_id': bob_id}, ann)
    expect(200, '/v1/friends/respond', {'user_id': ann_id, 'accept': True}, bob)
    expect(200, '/v1/friends/request', {'user_id': cat_id}, ann)
    expect(200, '/v1/friends/block', {'user_id': bob_id}, ann)
    expect(200, '/v1/friends/block', {'user_id': bob_id}, ann)  # repeat is a no-op
    assert friends(ann)['friends'] == [] and friends(bob)['friends'] == []
    assert names(friends(ann), 'blocked') == ['bob']
    assert friends(bob)['blocked'] == []  # the blocked side learns nothing
    # Neither side can send a request, and the answer is the same as for no player.
    unknown = expect(404, '/v1/friends/request', {'user_id': '0000000'}, bob)
    blocked = expect(404, '/v1/friends/request', {'user_id': ann_id}, bob)
    assert unknown == blocked, (unknown, blocked)
    expect(404, '/v1/friends/request', {'user_id': bob_id}, ann)
    # A block removes pending requests in both directions.
    expect(200, '/v1/friends/block', {'user_id': cat_id}, ann)
    assert friends(cat)['requests'] == []
    expect(200, '/v1/friends/unblock', {'user_id': cat_id}, ann)
    expect(404, '/v1/friends/unblock', {'user_id': cat_id}, ann)

    # --- privacy under a block ------------------------------------------------
    code, _ = request('/v1/profile?user_id=' + ann_id, token=bob)
    assert code == 403, 'a blocked viewer must not read a public profile'
    private_code, private_body = request('/v1/profile', {'privacy': 'private'}, ann)
    code, hidden = request('/v1/profile?user_id=' + ann_id, token=bob)
    assert code == 403
    code, _ = request('/v1/profile?user_id=' + ann_id, token=cat)
    assert code == 403  # private for everyone else too
    request('/v1/profile', {'privacy': 'public'}, ann)
    code, _ = request('/v1/profile?user_id=' + ann_id, token=cat)
    assert code == 200
    code, _ = request('/v1/profile?user_id=' + bob_id, token=ann)
    assert code == 200, 'a blocker can still see the player they blocked'

    # --- presence -------------------------------------------------------------
    # A live session must not reveal a player: only the presence module may, and it honors invisible.
    assert 'online' not in friends_card(cat, ann_id), 'online leaked in a profile view'
    expect(200, '/v1/friends/request', {'user_id': cat_id}, ann)
    expect(200, '/v1/friends/respond', {'user_id': ann_id, 'accept': True}, cat)
    assert request('/v1/presence/friends', token=ann)[1]['friends'] == []
    expect(200, '/v1/presence/heartbeat', {'state': 'online'}, cat)
    assert request('/v1/presence/friends', token=ann)[1]['friends'] == [{'username': 'cat', 'state': 'online'}]
    expect(200, '/v1/presence/heartbeat', {'state': 'away'}, cat)
    assert request('/v1/presence/friends', token=ann)[1]['friends'][0]['state'] == 'away'
    expect(200, '/v1/presence/heartbeat', {'state': 'busy'}, cat)
    assert request('/v1/presence/friends', token=ann)[1]['friends'][0]['state'] == 'busy'
    expect(200, '/v1/presence/heartbeat', {'state': 'invisible'}, cat)
    assert request('/v1/presence/friends', token=ann)[1]['friends'] == []
    expect(200, '/v1/presence/heartbeat', {'state': 'online'}, cat)
    # Presence is for friends only, never for strangers or blocked players.
    expect(200, '/v1/presence/heartbeat', {'state': 'online'}, bob)
    assert request('/v1/presence/friends', token=cat)[1]['friends'] == []
    expect(200, '/v1/friends/block', {'user_id': cat_id}, ann)
    assert request('/v1/presence/friends', token=ann)[1]['friends'] == []
    expect(200, '/v1/friends/unblock', {'user_id': cat_id}, ann)
    assert friends(ann)['friends'] == [], 'unblocking does not restore the friendship'
    expect(200, '/v1/friends/request', {'user_id': cat_id}, ann)
    expect(200, '/v1/friends/respond', {'user_id': ann_id, 'accept': True}, cat)
    for bad in ({'state': 'sleeping'}, {'state': 5}, {'state': None}, {'state': ['online']}, {'state': {}}):
        expect(400, '/v1/presence/heartbeat', bad, bob)
    assert request('/v1/presence/friends', token='nonsense')[0] == 401

    # --- malformed input ------------------------------------------------------
    for path in ('request', 'cancel', 'remove', 'block', 'unblock', 'respond'):
        for bad in ({}, {'user_id': None}, {'user_id': 5}, {'user_id': ['x']}, {'user_id': {}},
                    {'user_id': 'a' * 10000}, {'user_id': '\u202e\u0000'}):
            code, _ = request('/v1/friends/' + path, bad, ann)
            assert code in (400, 404), (path, bad, code)
    assert request('/v1/friends/unknown', {}, ann)[0] == 404

    # --- restart keeps blocks and friends; the module is optional --------------
    stop()
    start()
    assert names(friends(ann), 'blocked') == ['bob']
    assert names(friends(ann), 'friends') == ['cat']
    stop()
    catalog = directory / 'catalog.json'
    catalog.write_text('[]')
    start({'HTTP_MODULE_CATALOG': str(catalog)})
    assert request('/v1/presence/friends', token=ann)[0] == 404
    assert names(friends(ann), 'friends') == ['cat'], 'core friends must work with every module off'
    expect(200, '/v1/friends/block', {'user_id': cat_id}, ann)
    stop()
    start()
    assert names(friends(ann), 'blocked') == ['bob', 'cat']

    # --- limits ---------------------------------------------------------------
    dan, _ = register('dan')
    codes = [request('/v1/friends/request', {'user_id': cat_id}, dan)[0] for _ in range(31)]
    assert codes[:30] == [200] * 30 and codes[30] == 429, codes
    print('PASS: friends lifecycle, blocking, privacy under block, presence, malformed input, restart')
finally:
    stop()
