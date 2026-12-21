#!/usr/bin/env python3
"""P7 over real HTTP: the notifications module. Friend requests, accepted requests, messages,
comments and reactions become notifications; combining, muting, read/clear, per-player
privacy, limits, malformed input, restart persistence and module independence.
Requires `sh godot/build.sh server`."""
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
directory = Path(tempfile.mkdtemp(prefix='notifications-http-', dir=WORK))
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


def names(result, key):
    return sorted(card['username'] for card in result[key])


def friends(token):
    return request('/v1/friends', token=token)[1]


def friend_up(first, second, second_id, first_id):
    expect(200, '/v1/friends/request', {'user_id': second_id}, first)
    expect(200, '/v1/friends/respond', {'user_id': first_id, 'accept': True}, second)


def send(token, user_id, text):
    return request('/v1/messages/send', {'user_id': user_id, 'body': text}, token)


def thread(token, user_id, after=0):
    return request(f'/v1/messages/thread?user_id={user_id}&after={after}', token=token)



def inbox(token):
    code, result = request('/v1/notifications/list', token=token)
    assert code == 200, (code, result)
    return result


def kinds(token):
    return [n['kind'] for n in inbox(token)['notifications']]


def feed_ids(token):
    return [p['id'] for p in request('/v1/activity/feed', token=token)[1]['activities']]


settings = directory / 'module-config.json'
settings.write_text(json.dumps({'messenger': {'sends_per_minute': 60}, 'notifications': {'max_per_player': 10}}))
ENV = {'BOOTSTRAP_ADMIN': 'root', 'MODULE_CONFIG': str(settings)}

try:
    start(ENV)
    ann, ann_id = register('ann')
    bob, bob_id = register('bob')
    cat, cat_id = register('cat')
    register('root')
    stop()
    start(ENV)

    # --- friend request and answer ---------------------------------------------------------
    assert inbox(ann)['notifications'] == [] and inbox(ann)['unread'] == 0
    expect(200, '/v1/friends/request', {'user_id': bob_id}, ann)
    first = inbox(bob)
    assert [n['kind'] for n in first['notifications']] == ['friend_request'] and first['unread'] == 1, first
    assert first['notifications'][0]['actor'] == 'ann' and 'ann' in first['notifications'][0]['text']
    assert first['notifications'][0]['target'] == 'friends'
    assert inbox(ann)['notifications'] == [], 'the sender is not notified of their own request'
    expect(200, '/v1/friends/respond', {'user_id': ann_id, 'accept': True}, bob)
    assert kinds(ann) == ['friend_accept']

    # --- several messages become one entry ---------------------------------------------------
    for i in range(3):
        expect(200, '/v1/messages/send', {'user_id': ann_id, 'body': 'hello %d' % i}, bob)
    mine = [n for n in inbox(ann)['notifications'] if n['kind'] == 'message']
    assert len(mine) == 1 and mine[0]['count'] == 3 and '3 messages' in mine[0]['text'], mine
    assert mine[0]['target'] == 'chat:bob'
    assert inbox(bob)['unread'] == 1, 'bob only has the friend request'

    # --- comments and reactions -----------------------------------------------------------
    expect(200, '/v1/activity/posts', {'body': 'My first post', 'visibility': 'public'}, ann)
    post_id = feed_ids(ann)[0]
    expect(200, '/v1/activity/comment', {'id': post_id, 'body': 'Nice'}, bob)
    expect(200, '/v1/activity/react', {'id': post_id, 'reaction': 'like'}, bob)
    expect(200, '/v1/activity/react', {'id': post_id}, bob)   # removing the reaction is silent
    expect(200, '/v1/activity/react', {'id': post_id}, bob)   # adding it again joins the first entry
    expect(200, '/v1/activity/comment', {'id': post_id, 'body': 'My own comment'}, ann)
    seen = kinds(ann)
    assert seen.count('comment') == 1 and seen.count('reaction') == 1, seen
    reaction = [n for n in inbox(ann)['notifications'] if n['kind'] == 'reaction'][0]
    assert reaction['target'] == 'post:' + post_id

    # --- reading, clearing ------------------------------------------------------------------
    before = inbox(ann)
    assert before['unread'] == len(before['notifications'])
    ids = [n['id'] for n in before['notifications']]
    expect(200, '/v1/notifications/read', {'ids': [ids[0]]}, ann)
    assert inbox(ann)['unread'] == before['unread'] - 1
    assert inbox(bob)['unread'] == 1, 'reading your own list changes nobody else\'s'
    expect(200, '/v1/notifications/read', {'ids': [ids[1]]}, bob)
    assert inbox(bob)['unread'] == 1, "another player's id changes nothing"
    expect(200, '/v1/notifications/read', {'all': True}, ann)
    assert inbox(ann)['unread'] == 0
    expect(200, '/v1/notifications/clear', {'ids': [ids[0]]}, ann)
    assert ids[0] not in [n['id'] for n in inbox(ann)['notifications']]
    expect(200, '/v1/notifications/clear', {'all': True}, ann)
    assert inbox(ann)['notifications'] == []

    # --- muting ---------------------------------------------------------------------------
    expect(200, '/v1/notifications/settings', {'muted': ['message', 'message']}, ann)
    assert inbox(ann)['muted'] == ['message']
    expect(200, '/v1/messages/send', {'user_id': ann_id, 'body': 'muted'}, bob)
    assert kinds(ann) == [], 'a muted kind is not created'
    expect(200, '/v1/activity/comment', {'id': post_id, 'body': 'Still comments'}, bob)
    assert kinds(ann) == ['comment']
    expect(200, '/v1/notifications/settings', {'muted': []}, ann)

    # --- blocks ---------------------------------------------------------------------------
    expect(200, '/v1/friends/request', {'user_id': ann_id}, cat)
    assert kinds(ann) == ['friend_request', 'comment']
    expect(200, '/v1/friends/block', {'user_id': cat_id}, ann)
    expect(200, '/v1/notifications/clear', {'all': True}, ann)
    assert request('/v1/friends/request', {'user_id': ann_id}, cat)[0] == 404
    assert kinds(ann) == [], 'a blocked player creates nothing'

    # --- the list is capped ----------------------------------------------------------------
    for i in range(14):
        expect(200, '/v1/activity/comment', {'id': post_id, 'body': 'comment %d' % i}, bob)
    assert len(inbox(ann)['notifications']) == 10, 'max_per_player is enforced'

    # --- malformed input -------------------------------------------------------------------
    for path, bad in [
        ('/v1/notifications/read', {}), ('/v1/notifications/read', {'ids': 'x'}),
        ('/v1/notifications/read', {'ids': []}), ('/v1/notifications/read', {'ids': ['1']}),
        ('/v1/notifications/read', {'ids': [1.5]}), ('/v1/notifications/read', {'ids': list(range(101))}),
        ('/v1/notifications/read', {'all': 'yes'}), ('/v1/notifications/clear', {'ids': [None]}),
        ('/v1/notifications/settings', {'muted': 'message'}), ('/v1/notifications/settings', {'muted': ['nonsense']}),
        ('/v1/notifications/settings', {'muted': [['message']]}), ('/v1/notifications/settings', {}),
    ]:
        code, result = request(path, bad, ann)
        assert code == 400, (path, bad, code, result)
    assert request('/v1/notifications/list')[0] == 401, 'signing in is required'
    assert request('/v1/notifications/nothing', {}, ann)[0] == 404

    # --- limits ---------------------------------------------------------------------------
    codes = [request('/v1/notifications/list', token=cat)[0] for _ in range(40)]
    assert codes[0] == 200 and 429 in codes, codes

    # --- restart, module off -----------------------------------------------------------------
    saved = [n['id'] for n in inbox(ann)['notifications']]
    stop()
    start(ENV)
    assert [n['id'] for n in inbox(ann)['notifications']] == saved, 'notifications survive a restart'
    stop()
    catalog = directory / 'catalog.json'
    catalog.write_text('[]')
    start(dict(ENV, HTTP_MODULE_CATALOG=str(catalog)))
    assert request('/v1/notifications/list', token=ann)[0] == 404
    expect(200, '/v1/friends/request', {'user_id': cat_id}, bob)  # core still works, silently
    stop()
    start(ENV)
    assert [n['id'] for n in inbox(ann)['notifications']] == saved, 'notifications return with the module'
    assert kinds(cat) == [], 'nothing was created while the module was off'
    print('PASS: notifications from friends, messages, comments, reactions; combining, muting, read/clear, privacy, cap, limits, malformed input, restart, module off')
finally:
    stop()
