#!/usr/bin/env python3
"""P7 over real HTTP: the showcase, groups and events modules. Visibility and block rules, ownership,
limits, malformed input, notifications to other players, restart persistence and module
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
directory = Path(tempfile.mkdtemp(prefix='p7-modules-http-', dir=WORK))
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




def friend_up(first, second, second_id, first_id):
    expect(200, '/v1/friends/request', {'user_id': second_id}, first)
    expect(200, '/v1/friends/respond', {'user_id': first_id, 'accept': True}, second)


def inbox(token):
    return request('/v1/notifications/list', token=token)[1]['notifications']


settings = directory / 'module-config.json'
settings.write_text(json.dumps({
    'events': {'max_active_per_player': 3},
}))
ENV = {'BOOTSTRAP_ADMIN': 'root', 'MODULE_CONFIG': str(settings)}
HOUR = 3600

try:
    start(ENV)
    ann, ann_id = register('ann')
    bob, bob_id = register('bob')
    cat, cat_id = register('cat')
    root_token, root_id = register('root')
    stop()
    start(ENV)

    # ===================== SHOWCASE =====================
    expect(200, '/v1/characters', {'name': 'Ironhide', 'class': 'Warrior', 'payload': {'secret': 'gear'}}, ann)
    own = request('/v1/showcase/view', token=ann)[1]
    assert own['showcase'] == {} and own['characters'] == [{'name': 'Ironhide', 'class': 'Warrior'}] and own['modes'] == ['standard'], own
    good = {'character': 'Ironhide', 'mode': 'standard', 'tagline': 'Hold the line', 'highlights': ['Level 10', 'First kill'], 'visibility': 'public'}
    saved = expect(200, '/v1/showcase/save', good, ann)['showcase']
    assert saved['character'] == {'name': 'Ironhide', 'class': 'Warrior'} and 'secret' not in json.dumps(saved)
    seen = request(f'/v1/showcase/view?user_id={ann_id}', token=bob)[1]
    assert seen['showcase']['tagline'] == 'Hold the line' and 'characters' not in seen, seen
    expect(200, '/v1/showcase/save', dict(good, visibility='friends'), ann)
    assert request(f'/v1/showcase/view?user_id={ann_id}', token=bob)[0] == 404
    friend_up(ann, bob, bob_id, ann_id)
    assert request(f'/v1/showcase/view?user_id={ann_id}', token=bob)[0] == 200
    expect(200, '/v1/showcase/save', dict(good, visibility='private'), ann)
    assert request(f'/v1/showcase/view?user_id={ann_id}', token=bob)[0] == 404
    assert request('/v1/showcase/view', token=ann)[1]['showcase']['visibility'] == 'private'
    expect(200, '/v1/showcase/save', good, ann)
    for bad in [dict(good, character='Nobody'), dict(good, character=['Ironhide']), dict(good, mode='fancy'), dict(good, mode=3),
                dict(good, visibility='everyone'), dict(good, tagline='x' * 81), dict(good, tagline=5),
                dict(good, tagline='be\x07ll'), dict(good, tagline='fl\u202eip'),
                dict(good, highlights=['a'] * 6), dict(good, highlights='text'), dict(good, highlights=[1]), dict(good, highlights=['y' * 41])]:
        assert request('/v1/showcase/save', bad, ann)[0] == 400, bad
    assert request('/v1/showcase/save', good, bob)[0] == 400, "another player's character cannot be shown"
    expect(200, '/v1/friends/block', {'user_id': bob_id}, ann)
    assert request(f'/v1/showcase/view?user_id={ann_id}', token=bob)[0] == 404, 'a block hides the showcase'
    expect(200, '/v1/friends/unblock', {'user_id': bob_id}, ann)
    friend_up(ann, bob, bob_id, ann_id)  # a block also ends the friendship
    assert request('/v1/showcase/modes', token=bob)[1]['modes'] == ['standard']

    # ===================== GROUPS =====================
    public = expect(200, '/v1/groups/create', {'name': 'Raid Team', 'description': 'Weekly raids', 'visibility': 'public'}, ann)['group']
    assert public['is_owner'] and public['member_count'] == 1
    listing = request('/v1/groups/list', token=bob)[1]
    assert [g['name'] for g in listing['discover']] == ['Raid Team'] and listing['mine'] == []
    expect(200, '/v1/groups/join', {'id': public['id']}, bob)
    detail = request(f"/v1/groups/detail?id={public['id']}", token=bob)[1]['group']
    assert detail['member_count'] == 2 and sorted(m['username'] for m in detail['members']) == ['ann', 'bob']
    private = expect(200, '/v1/groups/create', {'name': 'Inner Circle', 'visibility': 'invite'}, ann)['group']
    assert request(f"/v1/groups/detail?id={private['id']}", token=cat)[0] == 404
    assert request('/v1/groups/join', {'id': private['id']}, cat)[0] == 404
    assert 'Inner Circle' not in json.dumps(request('/v1/groups/list', token=cat)[1])
    expect(200, '/v1/groups/invite', {'id': private['id'], 'user_id': bob_id}, ann)
    assert request('/v1/groups/list', token=bob)[1]['invitations'][0]['name'] == 'Inner Circle'
    assert [n['kind'] for n in inbox(bob)].count('group') == 1, 'the invitation arrives as a notification'
    assert request('/v1/groups/invite', {'id': private['id'], 'user_id': cat_id}, bob)[0] == 404, 'only the owner invites'
    assert request('/v1/groups/invite', {'id': private['id'], 'user_id': root_id}, ann)[0] == 403, 'only friends can be invited'
    expect(200, '/v1/groups/join', {'id': private['id']}, bob)
    assert request('/v1/groups/create', {'name': 'raid team'}, bob)[0] == 409, 'names are unique ignoring case'
    for bad in [{'name': 'ab'}, {'name': 'x' * 33}, {'name': 5}, {'name': 'ok name', 'visibility': 'secret'}, {'name': 'bell \x07 name'},
                {'name': 'fine name', 'description': 'd' * 201}, {'name': 'fine name', 'description': ['x']}]:
        assert request('/v1/groups/create', bad, cat)[0] == 400, bad
    assert request('/v1/groups/leave', {'id': public['id']}, ann)[0] == 409, 'the owner cannot leave'
    assert request('/v1/groups/describe', {'id': public['id'], 'description': 'hijack'}, bob)[0] == 404
    expect(200, '/v1/groups/describe', {'id': public['id'], 'description': 'Raids on Friday'}, ann)
    assert request('/v1/groups/remove', {'id': public['id'], 'user_id': ann_id}, bob)[0] == 404
    expect(200, '/v1/groups/remove', {'id': public['id'], 'user_id': bob_id}, ann)
    assert request('/v1/groups/join', {'id': public['id']}, bob)[0] == 403, 'a removed player cannot rejoin alone'
    expect(200, '/v1/groups/invite', {'id': public['id'], 'user_id': bob_id}, ann)
    expect(200, '/v1/groups/join', {'id': public['id']}, bob)
    expect(200, '/v1/groups/leave', {'id': public['id']}, bob)
    assert request('/v1/groups/delete', {'id': public['id']}, bob)[0] == 404
    third = expect(200, '/v1/groups/create', {'name': 'Third Group'}, ann)['group']
    assert request('/v1/groups/create', {'name': 'Fourth Group'}, ann)[0] == 409, 'at most 3 owned groups'
    expect(200, '/v1/groups/delete', {'id': third['id']}, root_token)
    assert request(f"/v1/groups/detail?id={third['id']}", token=ann)[0] == 404, 'a moderator can delete any group'
    expect(200, '/v1/groups/delete', {'id': private['id']}, ann)
    expect(200, '/v1/friends/request', {'user_id': cat_id}, ann)
    expect(200, '/v1/friends/block', {'user_id': cat_id}, ann)
    assert request('/v1/groups/join', {'id': public['id']}, cat)[0] == 404, 'a block hides the group'

    # ===================== EVENTS =====================
    soon = time.time() + 2 * HOUR
    event = expect(200, '/v1/events/create', {'title': 'Raid night', 'description': 'Bring snacks', 'starts_at': soon, 'visibility': 'public'}, ann)['event']
    assert event['going'] == 1 and event['mine'] == 'going'
    expect(200, '/v1/events/answer', {'id': event['id'], 'answer': 'going'}, bob)
    assert [n['kind'] for n in inbox(ann)].count('event') == 1, 'the creator is told when someone is going'
    expect(200, '/v1/events/answer', {'id': event['id'], 'answer': 'going'}, bob)
    assert [n['kind'] for n in inbox(ann)].count('event') == 1, 'answering going twice tells nobody twice'
    row = request('/v1/events/list', token=bob)[1]['events'][0]
    assert row['going'] == 2 and row['mine'] == 'going'
    expect(200, '/v1/events/answer', {'id': event['id'], 'answer': 'maybe'}, bob)
    assert request('/v1/events/list', token=bob)[1]['events'][0]['maybe'] == 1
    expect(200, '/v1/events/answer', {'id': event['id'], 'answer': 'no'}, bob)
    assert request('/v1/events/list', token=bob)[1]['events'][0]['mine'] == ''
    friends_only = expect(200, '/v1/events/create', {'title': 'Friends only', 'starts_at': soon + 60, 'visibility': 'friends'}, ann)['event']
    assert [e['title'] for e in request('/v1/events/list', token=bob)[1]['events']] == ['Raid night', 'Friends only']
    assert [e['title'] for e in request('/v1/events/list', token=root_token)[1]['events']] == ['Raid night']
    assert request('/v1/events/answer', {'id': friends_only['id'], 'answer': 'going'}, root_token)[0] == 404
    for bad in [{'title': '', 'starts_at': soon}, {'title': 5, 'starts_at': soon}, {'title': 'x' * 61, 'starts_at': soon},
                {'title': 'be\x07ll', 'starts_at': soon}, {'title': 'ok', 'starts_at': time.time() - 100},
                {'title': 'ok', 'starts_at': time.time() + 400 * 86400}, {'title': 'ok', 'starts_at': '2030-01-01'},
                {'title': 'ok', 'starts_at': True}, {'title': 'ok', 'starts_at': soon, 'visibility': 'secret'},
                {'title': 'ok', 'starts_at': soon, 'description': 'd' * 301}]:
        assert request('/v1/events/create', bad, bob)[0] == 400, bad
    assert request('/v1/events/answer', {'id': event['id'], 'answer': 'sure'}, bob)[0] == 400
    assert request('/v1/events/cancel', {'id': event['id']}, bob)[0] == 404, 'only the creator cancels'
    expect(200, '/v1/events/create', {'title': 'Third', 'starts_at': soon + 120}, ann)
    assert request('/v1/events/create', {'title': 'Fourth', 'starts_at': soon + 180}, ann)[0] == 409, 'active events are capped'
    expect(200, '/v1/events/cancel', {'id': friends_only['id']}, root_token)
    expect(200, '/v1/events/cancel', {'id': event['id']}, ann)
    assert [e['title'] for e in request('/v1/events/list', token=ann)[1]['events']] == ['Third']
    expect(200, '/v1/friends/block', {'user_id': bob_id}, ann)
    assert request('/v1/events/list', token=bob)[1]['events'] == [], 'a block hides events'
    expect(200, '/v1/friends/unblock', {'user_id': bob_id}, ann)

    # ===================== IDENTITY (routes on the real server) =====================
    mine = request('/v1/identity/view', token=ann)[1]
    assert mine['ok'] and mine['owner']['username'] and mine['badges'] == [] and mine['title'] == '' and 'character' not in mine, mine
    expect(200, '/v1/identity/privacy', {'guild': 'friends', 'gear': 'private'}, ann)
    assert request('/v1/identity/view', token=ann)[1]['privacy'] == {'guild': 'friends', 'gear': 'private'}
    assert request('/v1/identity/privacy', {'guild': 'everyone'}, ann)[0] == 400
    assert request('/v1/identity/title', {'title': 'level_140'}, ann)[0] == 400, 'titles cannot be claimed'
    assert 'privacy' not in request('/v1/identity/view?user_id=' + mine['owner']['user_id'], token=bob)[1], 'others never see the settings'
    assert request('/v1/identity/view')[0] == 401
    assert request('/v1/identity/featured', token=ann)[1]['featured'] == []

    # ===================== PARTY, SERVER STATUS, PRESENCE (real server) =====================
    friend_up(ann, bob, bob_id, ann_id)
    assert request('/v1/party/invite', {'username': 'cat'}, ann)[0] == 400, 'only friends are invited'
    expect(200, '/v1/party/invite', {'username': 'bob'}, ann)
    invite = request('/v1/party/state', token=bob)[1]['invites'][0]
    expect(200, '/v1/party/answer', {'party': invite['party'], 'accept': True}, bob)
    assert [m['username'] for m in request('/v1/party/state', token=ann)[1]['party']['members']] == ['ann', 'bob']
    assert request('/v1/party/kick', {'username': 'ann'}, bob)[0] == 403
    expect(200, '/v1/party/leave', {}, bob)
    assert request('/v1/party/state', token=ann)[1]['party'] is None, 'a party of one ends'
    status = request('/v1/status/summary', token=ann)[1]
    assert status['ok'] and status['status'] == 'online' and status['population']['total'] == 0 and status['maintenance'] is None, status
    assert request('/v1/status/maintenance', {'message': 'Patch'}, ann)[0] == 403, 'only server staff post notices'
    expect(200, '/v1/presence/heartbeat', {'state': 'busy'}, bob)
    assert request('/v1/presence/friends', token=ann)[1]['friends'] == [{'username': 'bob', 'state': 'busy'}]
    found = request('/v1/search/find?q=bob', token=ann)[1]
    assert found['ok'] and found['results'][0]['kind'] == 'player' and found['results'][0]['id'] == 'bob', found
    assert request('/v1/search/find?q=b', token=ann)[0] == 400
    assert request('/v1/search/find?q=bo', token=ann)[1]['results'] == [], 'part of a name finds nobody'
    for path in ['/v1/party/state', '/v1/status/summary', '/v1/search/find?q=bob']:
        assert request(path)[0] == 401, path

    # ===================== all three: auth, limits, restart, module off =====================
    for path in ['/v1/showcase/view', '/v1/groups/list', '/v1/events/list']:
        assert request(path)[0] == 401, path
    for path in ['/v1/showcase/nothing', '/v1/groups/nothing', '/v1/events/nothing']:
        assert request(path, {}, ann)[0] == 404, path
    for path in ['/v1/groups/list', '/v1/events/list', '/v1/showcase/view']:
        codes = [request(path, token=cat)[0] for _ in range(70)]
        assert 429 in codes, path
    before = (request('/v1/showcase/view', token=ann)[1]['showcase'],
              [e['title'] for e in request('/v1/events/list', token=ann)[1]['events']])
    stop()
    start(ENV)
    after = (request('/v1/showcase/view', token=ann)[1]['showcase'],
             [e['title'] for e in request('/v1/events/list', token=ann)[1]['events']])
    assert before == after, (before, after)
    assert request('/v1/groups/list', token=bob)[1]['invitations'] == [] and request('/v1/groups/list', token=ann)[1]['mine'][0]['name'] == 'Raid Team'
    stop()
    catalog = directory / 'catalog.json'
    catalog.write_text('[]')
    start(dict(ENV, HTTP_MODULE_CATALOG=str(catalog)))
    for path in ['/v1/showcase/view', '/v1/groups/list', '/v1/events/list']:
        assert request(path, token=ann)[0] == 404, path
    assert request('/v1/characters', token=ann)[1]['characters'][0]['name'] == 'Ironhide', 'core characters work with the modules off'
    stop()
    start(ENV)
    assert request('/v1/showcase/view', token=ann)[1]['showcase'] == before[0], 'data returns with the modules'
    print('PASS: showcase, groups and events: visibility, blocks, ownership, caps, notifications, limits, malformed input, restart, modules off')
finally:
    stop()
