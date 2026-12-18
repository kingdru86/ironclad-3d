#!/usr/bin/env python3
"""P6 over real HTTP: posts. Edit, delete, report, replies, moderator reports, blocks,
spam limits, malformed input, screenshots in their own documents, restart persistence and
migration of inline screenshots. Requires `sh godot/build.sh server`."""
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
directory = Path(tempfile.mkdtemp(prefix='posts-http-', dir=WORK))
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


def feed(token):
    code, result = request('/v1/activity/feed?filter=all', token=token)
    assert code == 200, result
    return result['activities']


def post(token, text, visibility='public'):
    expect(200, '/v1/activity/posts', {'body': text, 'visibility': visibility}, token)
    return [p for p in feed(token) if p['body'] == text][0]


settings = directory / 'module-config.json'
ENV = {'BOOTSTRAP_ADMIN': 'root'}

try:
    start(ENV)
    ann, ann_id = register('ann')
    bob, bob_id = register('bob')
    cat, cat_id = register('cat')
    root_token, root_id = register('root')
    stop()
    start(ENV)
    friend_up(ann, bob, bob_id, ann_id)

    # --- edit -----------------------------------------------------------------
    first = post(ann, 'First post')
    expect(200, '/v1/activity/edit', {'id': first['id'], 'body': 'First post (edited)'}, ann)
    edited = [p for p in feed(bob) if p['id'] == first['id']][0]
    assert edited['body'] == 'First post (edited)' and edited['edited_at'] > 0
    expect(404, '/v1/activity/edit', {'id': first['id'], 'body': 'Hijack'}, bob)
    expect(400, '/v1/activity/edit', {'id': first['id'], 'body': ''}, ann)
    expect(400, '/v1/activity/edit', {'id': first['id'], 'body': 'x' * 4001}, ann)
    expect(400, '/v1/activity/edit', {'id': first['id'], 'visibility': 'everyone'}, ann)
    expect(200, '/v1/activity/edit', {'id': first['id'], 'visibility': 'friends'}, ann)
    assert feed(cat) == [], 'a post made friends-only disappears for strangers'
    expect(200, '/v1/activity/edit', {'id': first['id'], 'visibility': 'public'}, ann)

    # --- replies --------------------------------------------------------------
    expect(200, '/v1/activity/comment', {'id': first['id'], 'body': 'Nice!'}, bob)
    top = [c for c in feed(ann)[0]['comments']][0]
    assert top['parent'] == '' and top['id']
    expect(200, '/v1/activity/comment', {'id': first['id'], 'body': 'Thanks', 'parent': top['id']}, ann)
    reply = feed(ann)[0]['comments'][-1]
    assert reply['parent'] == top['id']
    expect(200, '/v1/activity/comment', {'id': first['id'], 'body': 'Anytime', 'parent': reply['id']}, bob)
    assert feed(ann)[0]['comments'][-1]['parent'] == top['id'], 'replies stay one level deep'
    expect(404, '/v1/activity/comment', {'id': first['id'], 'body': 'x', 'parent': 'nonsense'}, bob)
    expect(404, '/v1/activity/comment', {'id': first['id'], 'body': 'x', 'parent': 5}, bob)

    # --- deleting comments ----------------------------------------------------
    expect(404, '/v1/activity/comment/delete', {'id': first['id'], 'comment_id': top['id']}, cat)
    expect(200, '/v1/activity/comment', {'id': first['id'], 'body': 'Cat says hi'}, cat)
    cat_comment = feed(ann)[0]['comments'][-1]
    expect(200, '/v1/activity/comment/delete', {'id': first['id'], 'comment_id': cat_comment['id']}, ann)  # post author
    gone = [c for c in feed(ann)[0]['comments'] if c['id'] == cat_comment['id']][0]
    assert gone['deleted'] and gone['body'] == ''
    expect(404, '/v1/activity/comment/delete', {'id': first['id'], 'comment_id': cat_comment['id']}, ann)
    expect(404, '/v1/activity/comment', {'id': first['id'], 'body': 'x', 'parent': cat_comment['id']}, bob)

    # --- report and moderation -------------------------------------------------
    rude = post(bob, 'Something rude', 'public')
    expect(400, '/v1/activity/report', {'id': rude['id']}, bob)  # own content
    expect(200, '/v1/activity/report', {'id': rude['id'], 'reason': 'rude'}, ann)
    expect(200, '/v1/activity/report', {'id': rude['id'], 'reason': 'rude again'}, ann)  # duplicate is a no-op
    expect(200, '/v1/activity/comment', {'id': first['id'], 'body': 'Spam link'}, cat)
    spam = feed(ann)[1]['comments'][-1] if feed(ann)[0]['id'] != first['id'] else feed(ann)[0]['comments'][-1]
    expect(200, '/v1/activity/report', {'id': first['id'], 'comment_id': spam['id'], 'reason': 'spam'}, ann)
    assert request('/v1/activity/reports', token=ann)[0] == 403
    code, result = request('/v1/activity/reports', token=root_token)
    assert code == 200 and len(result['reports']) == 2, result
    by_body = {r['body']: r for r in result['reports']}
    assert by_body['Something rude']['accused'] == 'bob' and by_body['Spam link']['comment_id'] == spam['id']
    expect(403, '/v1/activity/reports/resolve', {'report_id': by_body['Something rude']['id']}, ann)
    expect(200, '/v1/activity/reports/resolve', {'report_id': by_body['Something rude']['id'], 'remove_content': True}, root_token)
    assert all(p['id'] != rude['id'] for p in feed(ann)), 'moderator removal deletes the post'
    expect(200, '/v1/activity/reports/resolve', {'report_id': by_body['Spam link']['id']}, root_token)  # dismiss
    assert request('/v1/activity/reports', token=root_token)[1]['reports'] == []
    expect(404, '/v1/activity/reports/resolve', {'report_id': 'nope'}, root_token)

    # --- delete posts ---------------------------------------------------------
    doomed = post(ann, 'Delete me')
    expect(404, '/v1/activity/delete', {'id': doomed['id']}, bob)
    expect(200, '/v1/activity/delete', {'id': doomed['id']}, ann)
    assert all(p['id'] != doomed['id'] for p in feed(bob))
    expect(404, '/v1/activity/delete', {'id': doomed['id']}, ann)
    mod_target = post(bob, 'Moderator will delete this')
    expect(200, '/v1/activity/delete', {'id': mod_target['id']}, root_token)

    # --- control characters are rejected; Windows line breaks are fine --------------------------
    expect(400, '/v1/activity/posts', {'body': 'bell \x07 here', 'visibility': 'public'}, root_token)
    expect(400, '/v1/activity/comment', {'id': first['id'], 'body': 'bell \x07 here'}, bob)
    expect(400, '/v1/activity/edit', {'id': first['id'], 'body': 'bell \x07 here'}, ann)
    assert post(root_token, 'two\r\nlines')['body'] == 'two\r\nlines'
    expect(400, '/v1/activity/posts', {'body': 'spoof ‮ txet', 'visibility': 'public'}, root_token)
    expect(400, '/v1/activity/comment', {'id': first['id'], 'body': 'spoof ⁦ here'}, bob)
    expect(400, '/v1/activity/report', {'id': first['id'], 'reason': 'bell \x07'}, cat)
    assert post(root_token, 'Hebrew שלום')['body'] == 'Hebrew שלום'

    # --- a screenshot may not contain stray characters -----------------------------------------
    import base64, struct, zlib
    def png(width=2, height=2):
        def chunk(kind, data):
            return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)
        raw = b''.join(b'\x00' + b'\xff\x00\x00' * width for _ in range(height))
        return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0))
                + chunk(b'IDAT', zlib.compress(raw)) + chunk(b'IEND', b''))
    good = base64.b64encode(png()).decode()
    while len(good) % 4:
        good += '='
    expect(200, '/v1/activity/posts', {'body': 'with picture', 'image': good, 'visibility': 'public'}, root_token)
    expect(400, '/v1/activity/posts', {'body': 'newline picture', 'image': good[:8] + '\n' + good[9:], 'visibility': 'public'}, root_token)

    # --- each screenshot has its own document; the feed only says that a post has one ---------
    store = next(p for p in directory.rglob('activity-center') if p.is_dir() and (p / 'feed.json').exists())

    def saved_feed():
        return json.loads((store / 'feed.json').read_text(encoding='utf-8'))

    def image_file(post_id):
        return store / ('img_' + post_id + '.json')

    pictured = [p for p in feed(cat) if p['body'] == 'with picture'][0]
    assert pictured['has_image'] and 'image' not in pictured, pictured
    code, shot = request('/v1/activity/image?id=' + pictured['id'], token=cat)
    assert code == 200 and shot['image']['data'] == good, (code, shot)
    assert image_file(pictured['id']).exists()
    assert all('image' not in p for p in saved_feed()['posts']), 'the feed document holds no picture data'
    expect(200, '/v1/activity/react', {'id': pictured['id']}, cat)
    assert all('image' not in p for p in saved_feed()['posts']), 'a reaction does not write picture data'
    expect(200, '/v1/activity/posts', {'body': 'picture to delete', 'image': good, 'visibility': 'public'}, root_token)
    doomed_shot = [p for p in feed(root_token) if p['body'] == 'picture to delete'][0]
    assert image_file(doomed_shot['id']).exists()
    expect(200, '/v1/activity/delete', {'id': doomed_shot['id']}, root_token)
    assert request('/v1/activity/image?id=' + doomed_shot['id'], token=root_token)[0] == 404
    assert not image_file(doomed_shot['id']).exists(), 'deleting a post removes its screenshot document'
    assert saved_feed()['image_removals'] == []

    # --- a moderator can delete a friends-only post they cannot see ------------------------------
    hidden = post(cat, 'Friends only secret', 'friends')
    assert all(p['body'] != 'Friends only secret' for p in feed(root_token))
    expect(404, '/v1/activity/delete', {'id': hidden['id']}, bob)
    expect(200, '/v1/activity/delete', {'id': hidden['id']}, root_token)
    assert all(p['body'] != 'Friends only secret' for p in feed(cat))

    # --- blocks hide content both ways -----------------------------------------
    shared = post(ann, 'Before the block')
    expect(200, '/v1/activity/comment', {'id': shared['id'], 'body': 'Bob was here'}, bob)
    expect(200, '/v1/activity/react', {'id': shared['id']}, bob)
    expect(200, '/v1/friends/block', {'user_id': bob_id}, ann)
    seen_by_ann = [p for p in feed(ann) if p['id'] == shared['id']][0]
    assert 'bob' not in seen_by_ann['reactions'], 'the blocker no longer sees the blocked reaction'
    assert 'bob' in [p for p in feed(cat) if p['id'] == shared['id']][0]['reactions'], 'a third player still sees it'
    assert all(p['author'] != 'bob' for p in feed(ann)) and all(p['author'] != 'ann' for p in feed(bob))
    expect(404, '/v1/activity/comment', {'id': shared['id'], 'body': 'still there?'}, bob)
    assert [c for p in feed(cat) for c in p['comments'] if c['author'] == 'bob'], 'a third player still sees the comment'
    assert not [c for p in feed(ann) for c in p['comments'] if c['author'] == 'bob'], 'the blocker no longer sees the blocked comment'
    expect(200, '/v1/friends/unblock', {'user_id': bob_id}, ann)

    # --- malformed input ------------------------------------------------------
    for bad in (None, 5, True, ['x'], {'a': 1}):
        for path in ('posts', 'edit', 'delete', 'react', 'comment', 'comment/delete', 'report'):
            code, _ = request('/v1/activity/' + path, {'id': bad, 'body': bad, 'comment_id': bad, 'parent': bad, 'visibility': bad}, ann)
            assert code in (400, 404), (path, repr(bad), code)
    assert request('/v1/activity/posts', {'body': 'x' * 4001, 'visibility': 'public'}, cat)[0] == 400
    assert request('/v1/activity/posts', {'body': 'Unicode \u2728 \u4f60\u597d \U0001F600', 'visibility': 'public'}, cat)[0] == 200
    assert request('/v1/activity/posts', {'body': 5, 'visibility': 'public'}, cat)[0] == 400, 'numbers are not text'
    assert request('/v1/activity/nothing', {}, ann)[0] == 404

    # --- limits ---------------------------------------------------------------
    codes = [request('/v1/activity/posts', {'body': 'spam %d' % i, 'visibility': 'public'}, bob)[0] for i in range(12)]
    assert codes.count(200) == 8 and codes.count(429) == 4  # bob already posted twice, codes
    # Each sharing change rewrites the whole feed, so it is limited to 30 an hour.
    codes = [request('/v1/activity/preferences', {'visibility': 'friends', 'automatic': i % 2 == 0}, cat)[0] for i in range(31)]
    assert codes.count(200) == 30 and codes[-1] == 429, codes

    # --- restart ----------------------------------------------------------------
    before = [(p['id'], p['body'], len(p['comments'])) for p in feed(ann)]
    stop()
    start(ENV)
    assert [(p['id'], p['body'], len(p['comments'])) for p in feed(ann)] == before
    code, shot = request('/v1/activity/image?id=' + pictured['id'], token=ann)
    assert code == 200 and shot['image']['data'] == good, 'a screenshot survives restart'

    # --- a feed saved with inline screenshots is migrated on start ------------------------------
    stop()
    legacy = saved_feed()
    for item in legacy['posts']:
        if item['id'] == pictured['id']:
            item['image'] = good
    legacy.pop('image_removals', None)
    (store / 'feed.json').write_text(json.dumps(legacy), encoding='utf-8')
    image_file(pictured['id']).unlink()
    start(ENV)
    assert [(p['id'], p['body'], len(p['comments'])) for p in feed(ann)] == before
    code, shot = request('/v1/activity/image?id=' + pictured['id'], token=ann)
    assert code == 200 and shot['image']['data'] == good, 'the inline screenshot moved to its own document'
    assert image_file(pictured['id']).exists()
    migrated = saved_feed()
    assert all('image' not in p for p in migrated['posts']) and migrated['image_removals'] == [], migrated.keys()
    print('PASS: posts edit, delete, replies, comment delete, reports, moderation, blocks, limits, malformed input, '
          'screenshot documents, restart, inline screenshot migration')
finally:
    stop()
