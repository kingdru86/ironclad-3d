#!/usr/bin/env python3
"""P5 over real HTTP: the messenger module. Friends-only messaging, blocks, deleting,
reporting, unread counts, limits, malformed input, restart persistence and module
independence. Requires `sh godot/build.sh server`."""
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
directory = Path(tempfile.mkdtemp(prefix='messenger-http-', dir=WORK))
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


def friend_up(first, second, second_id, first_id):
    expect(200, '/v1/friends/request', {'user_id': second_id}, first)
    expect(200, '/v1/friends/respond', {'user_id': first_id, 'accept': True}, second)


def send(token, user_id, text):
    return request('/v1/messages/send', {'user_id': user_id, 'body': text}, token)


def thread(token, user_id, after=0):
    return request(f'/v1/messages/thread?user_id={user_id}&after={after}', token=token)


settings = directory / 'module-config.json'
settings.write_text(json.dumps({'messenger': {'sends_per_minute': 60}}))
ENV = {'BOOTSTRAP_ADMIN': 'root', 'MODULE_CONFIG': str(settings)}

try:
    start(ENV)
    ann, ann_id = register('ann')
    bob, bob_id = register('bob')
    cat, cat_id = register('cat')
    root_token, root_id = register('root')
    stop()
    start(ENV)  # an administrator can only be named once the account exists
    friend_up(ann, bob, bob_id, ann_id)

    # --- friends only ---------------------------------------------------------
    code, result = send(ann, cat_id, 'hello stranger')
    assert code == 404, (code, result)
    code, result = send(ann, '0000000', 'hello nobody')
    assert code == 404 and result == send(ann, cat_id, 'x')[1]
    code, result = send(ann, ann_id, 'note to self')
    assert code == 404

    # --- send, read, unread ---------------------------------------------------
    code, result = send(ann, bob_id, '  Hello Bob \u2728 \u4f60\u597d  ')
    assert code == 200 and result['message']['body'] == 'Hello Bob \u2728 \u4f60\u597d' and result['message']['mine'], result
    send(ann, bob_id, 'second')
    code, result = request('/v1/messages/conversations', token=bob)
    assert code == 200 and result['unread'] == 2, result
    assert result['conversations'][0]['peer']['username'] == 'ann' and result['conversations'][0]['unread'] == 2
    code, result = thread(bob, ann_id)
    assert [m['body'] for m in result['messages']] == ['Hello Bob \u2728 \u4f60\u597d', 'second']
    assert not any(m['mine'] for m in result['messages'])
    assert request('/v1/messages/conversations', token=bob)[1]['unread'] == 0
    code, result = thread(ann, bob_id)
    assert all(m['mine'] for m in result['messages'])
    last_id = result['messages'][-1]['id']
    send(bob, ann_id, 'reply')
    assert [m['body'] for m in thread(ann, bob_id, after=last_id)[1]['messages']] == ['reply']
    assert 'from' not in result['messages'][0], 'internal sender IDs must not leak'

    # --- delete ---------------------------------------------------------------
    sent = send(ann, bob_id, 'oops')[1]['message']
    code, _ = request('/v1/messages/delete', {'user_id': ann_id, 'id': sent['id']}, bob)
    assert code == 404, 'cannot delete someone else\'s message'
    expect(200, '/v1/messages/delete', {'user_id': bob_id, 'id': sent['id']}, ann)
    shown = [m for m in thread(bob, ann_id)[1]['messages'] if m['id'] == sent['id']][0]
    assert shown['deleted'] and shown['body'] == ''
    code, _ = request('/v1/messages/delete', {'user_id': bob_id, 'id': sent['id']}, ann)
    assert code == 404, 'deleting twice finds nothing the second time'

    # --- report ---------------------------------------------------------------
    offensive = send(bob, ann_id, 'something rude')[1]['message']
    code, _ = request('/v1/messages/report', {'user_id': bob_id, 'id': offensive['id'], 'reason': 'x'}, bob)
    assert code == 404, 'cannot report your own message'
    expect(200, '/v1/messages/report', {'user_id': bob_id, 'id': offensive['id'], 'reason': 'rude'}, ann)
    assert request('/v1/messages/reports', token=ann)[0] == 403
    code, result = request('/v1/messages/reports', token=root_token)
    assert code == 200 and result['reports'][-1]['body'] == 'something rude' and result['reports'][-1]['reporter'] == 'ann', result
    report_id = result['reports'][-1]['id']
    assert request('/v1/messages/reports/resolve', {'report_id': report_id}, ann)[0] == 403
    assert request('/v1/messages/reports/resolve', {'report_id': 7}, root_token)[0] == 400
    assert request('/v1/messages/reports/resolve', {'report_id': 'nope'}, root_token)[0] == 404
    count = len(result['reports'])
    assert request('/v1/messages/reports/resolve', {'report_id': report_id}, root_token)[0] == 200
    assert len(request('/v1/messages/reports', token=root_token)[1]['reports']) == count - 1
    assert request('/v1/messages/reports/resolve', {'report_id': report_id}, root_token)[0] == 404

    # --- blocks ---------------------------------------------------------------
    expect(200, '/v1/friends/block', {'user_id': ann_id}, bob)
    assert send(ann, bob_id, 'still there?')[0] == 404
    assert send(bob, ann_id, 'hi')[0] == 404
    assert thread(ann, bob_id)[0] == 404 and thread(bob, ann_id)[0] == 404
    assert request('/v1/messages/conversations', token=ann)[1]['conversations'] == []
    expect(200, '/v1/friends/unblock', {'user_id': ann_id}, bob)
    assert send(ann, bob_id, 'after unblock')[0] == 404, 'unblocking does not restore the friendship'
    friend_up(ann, bob, bob_id, ann_id)
    assert send(ann, bob_id, 'friends again')[0] == 200
    assert len(thread(ann, bob_id)[1]['messages']) >= 5, 'history survives a block'

    # --- malformed input ------------------------------------------------------
    for bad in (None, 5, True, ['hi'], {'a': 1}, '', '   ', 'a' * 1001, 'esc\x1b[31m', 'be\x07ll'):
        code, _ = send(ann, bob_id, bad)
        assert code == 400, (repr(bad)[:30], code)
    for bad in (None, 5, ['x'], {}, 'a' * 5000):
        assert send(ann, bad, 'hi')[0] == 404, repr(bad)[:30]
    for bad in (None, 'one', [1], {}, 99999, -1):
        assert request('/v1/messages/delete', {'user_id': bob_id, 'id': bad}, ann)[0] == 404, repr(bad)
        assert request('/v1/messages/report', {'user_id': bob_id, 'id': bad}, ann)[0] == 404, repr(bad)
    assert thread(ann, 'x' * 5000)[0] == 404
    assert request('/v1/messages/thread', token=ann)[0] == 404
    assert request('/v1/messages/conversations')[0] == 401
    assert request('/v1/messages/nothing', {}, ann)[0] == 404

    # --- forbidden characters are rejected, never silently cleaned ---------------------------
    assert send(ann, bob_id, 'spoof \u202e txet')[0] == 400
    assert send(ann, bob_id, 'bell \x07 sound')[0] == 400
    assert send(ann, bob_id, 'Arabic \u0645\u0631\u062d\u0628\u0627')[0] == 200
    for fake_line in ('hi\nYou: fake', 'hi\x85You: fake', 'hi\u2029You: fake'):
        assert send(ann, bob_id, fake_line)[0] == 400, 'messages are one line: ' + repr(fake_line)
    code, _ = request('/v1/messages/report', {'user_id': bob_id, 'id': offensive['id'], 'reason': 'rude \u202e'}, ann)
    assert code == 400, 'a report reason follows the message rules'

    # --- after unfriending: history stays readable, sending stops ------------------------------
    friend_up(ann, cat, cat_id, ann_id)
    assert send(ann, cat_id, 'while we are friends')[0] == 200
    expect(200, '/v1/friends/remove', {'user_id': cat_id}, ann)
    assert send(ann, cat_id, 'after the break')[0] == 404
    assert send(cat, ann_id, 'after the break')[0] == 404
    assert [m['body'] for m in thread(cat, ann_id)[1]['messages']] == ['while we are friends']

    # --- limits ---------------------------------------------------------------
    codes = [send(bob, ann_id, 'spam %d' % i)[0] for i in range(70)]
    assert codes.count(429) >= 5 and codes[0] == 200, codes

    # --- restart, history cap, module off ---------------------------------------
    before = [m['body'] for m in thread(ann, bob_id)[1]['messages']]
    stop()
    start(ENV)
    assert [m['body'] for m in thread(ann, bob_id)[1]['messages']] == before
    assert request('/v1/messages/conversations', token=bob)[1]['unread'] > 0
    stop()
    catalog = directory / 'catalog.json'
    catalog.write_text('[]')
    start(dict(ENV, HTTP_MODULE_CATALOG=str(catalog)))
    assert request('/v1/messages/conversations', token=ann)[0] == 404
    assert names(friends(ann), 'friends') == ['bob'], 'friends work with messenger off'
    stop()
    start(ENV)
    assert [m['body'] for m in thread(ann, bob_id)[1]['messages']] == before, 'messages return with the module'
    print('PASS: messenger friends-only rules, blocks, delete, report, unread, limits, malformed input, restart, module off')
finally:
    stop()
