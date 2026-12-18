#!/usr/bin/env python3
"""World clock over real HTTP: signed-in players get the same shared time of day, it follows the
server's real time, survives a restart without drifting, and the route is gone when the
module is off. Requires `sh godot/build.sh server`."""
import gzip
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
directory = Path(tempfile.mkdtemp(prefix='clock-http-', dir=WORK))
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



def clock(token):
    return request('/v1/world/clock', token=token)


try:
    start()
    code, result = request('/v1/auth/register', {'username': 'ann', 'password': 'Clock-test-pass-1', 'device': 'a'})
    token = result['token']
    code, result = request('/v1/auth/register', {'username': 'bob', 'password': 'Clock-test-pass-1', 'device': 'b'})
    other = result['token']
    assert request('/v1/world/clock')[0] == 401, 'signed-out players cannot read it'
    code, first = clock(token)
    assert code == 200 and first['ok'] and first['cycle_seconds'] == 500 * 60, first
    code, second = clock(other)
    assert abs(second['hour'] - first['hour']) < 0.5 and second['day'] == first['day'], 'every player sees the same time'
    expected = ((first['server_time'] - 1767225600) % first['cycle_seconds']) / first['cycle_seconds'] * 24
    assert abs(expected - first['hour']) < 1e-3, (expected, first['hour'])
    assert abs(first['server_time'] - time.time()) < 5, 'it follows real time'
    assert first['phase'] in ('morning', 'mid_morning', 'afternoon', 'late_afternoon', 'evening', 'late_evening', 'midnight', 'pre_dawn')
    assert first['is_night'] == (first['phase_index'] >= 4) and 0 <= first['phase_progress'] < 1 and first['seconds_to_next_phase'] > 0
    assert first['mode'] == 'accelerated'
    assert first['period'] in ('dawn', 'day', 'dusk', 'night') and first['seconds_to_next'] > 0
    assert request('/v1/world/clock', {'x': 1}, token)[0] == 404, 'only GET exists'
    assert request('/v1/world/other', token=token)[0] == 404
    # The parent Realistic Adaptations module answers too, with its shared settings.
    code, hub = request('/v1/realism/status', token=token)
    assert code == 200 and hub['strength'] == 100, hub
    # Realistic Spawns reads the clock service: day and night decide which creatures are out.
    code, out = request('/v1/spawns/active', token=token)
    assert code == 200 and out['clock'] and out['phase'] in ('morning', 'mid_morning', 'afternoon', 'late_afternoon', 'evening', 'late_evening', 'midnight', 'pre_dawn'), out
    assert 'undead_walker' in out['active'] and ('undead_stalker' in out['active']) == (out['phase'] in ('evening', 'late_evening', 'midnight', 'pre_dawn')), out
    night = out['phase'] in ('evening', 'late_evening', 'midnight', 'pre_dawn')
    assert ('rust_hound' in out['active']) == night and ('scrap_raider' in out['active']) == night, out
    assert ('undead_flier' in out['active']) == (out['phase'] in ('morning', 'mid_morning', 'afternoon', 'late_afternoon')), out
    assert request('/v1/spawns/active')[0] == 401 and request('/v1/spawns/active', {'x': 1}, token)[0] == 404
    assert request('/v1/realism/status')[0] == 401 and request('/v1/realism/other', token=token)[0] == 404
    stop()
    start()
    code, again = clock(token)
    # A restart changes nothing: the clock keeps no state, so the elapsed time is just real time.
    drift = (again['hour'] - first['hour']) % 24
    elapsed = again['server_time'] - first['server_time']
    assert abs(drift - (elapsed / first['cycle_seconds'] * 24) % 24) < 0.01, 'no drift across a restart'
    stop()
    # Real-time mode: the in-game hour is the real hour of the day (UTC plus the offset).
    config = directory / 'modules.json'
    config.write_text(json.dumps({'realistic-time': {'mode': 'real_time', 'utc_offset_hours': -5}}))
    start({'MODULE_CONFIG': str(config)})
    code, real = clock(token)
    now = time.gmtime(real['server_time'])
    expected_hour = ((now.tm_hour - 5) % 24) + now.tm_min / 60 + now.tm_sec / 3600
    assert real['mode'] == 'real_time' and real['cycle_seconds'] == 86400, real
    assert abs(real['hour'] - expected_hour) < 0.05 or abs(abs(real['hour'] - expected_hour) - 24) < 0.05, (real['hour'], expected_hour)
    stop()
    # A bad setting stops only this module: the server still runs.
    config.write_text(json.dumps({'realistic-time': {'mode': 'sideways'}}))
    start({'MODULE_CONFIG': str(config)})
    assert request('/v1/world/clock', token=token)[0] in (404, 503), 'a misconfigured module is not served'
    assert request('/v1/profile', token=token)[0] == 200, 'core still works'
    stop()
    # A sub-module cannot run without its parent: with only Realistic Time installed it is not served.
    catalog = directory / 'catalog.json'
    catalog.write_text('["res://modules/realistic-time/manifest.json"]')
    start({'HTTP_MODULE_CATALOG': str(catalog)})
    assert request('/v1/world/clock', token=token)[0] in (404, 503), 'no parent, no sub-module'
    assert request('/v1/profile', token=token)[0] == 200, 'core still works without the parent'
    stop()
    catalog.write_text('[]')
    start({'HTTP_MODULE_CATALOG': str(catalog)})
    assert request('/v1/world/clock', token=token)[0] == 404, 'the route is gone when the module is off'
    assert request('/v1/profile', token=token)[0] == 200, 'core still works with the module off'
    print('PASS: shared world clock follows real time, same for every player, stateless across restart')
finally:
    stop()
