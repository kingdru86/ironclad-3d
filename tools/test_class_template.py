#!/usr/bin/env python3
"""Class template: a good file is added, every kind of bad answer is reported and nothing is written."""
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
TOOL = ROOT / 'tools/class_template.py'
work = Path(tempfile.mkdtemp(prefix='class-', dir=ROOT / 'work' if (ROOT / 'work').exists() else None))
folder = work / 'classes'
GOOD = """name: Ranger
id: ranger
description: Fast bow fighter who kites enemies.
life: 190
armor: 100
resistance: 80
damage: 15, 21
damage_type: physical
hits_per_swing: 1
range: 24
interval: 0.9
crit: 0.12
dodge: 0.1
element: wind
unlock: any
"""


def run(*args):
    result = subprocess.run([sys.executable, str(TOOL), '--folder', str(folder), *args], capture_output=True, text=True)
    return result.returncode, result.stdout + result.stderr


def write(name, text):
    path = work / name
    path.write_text(text, encoding='utf-8')
    return str(path)


code, out = run('check', write('good.txt', GOOD))
assert code == 0 and 'OK' in out, out
code, out = run('add', write('good.txt', GOOD))
assert code == 0 and (folder / 'ranger.json').is_file(), out
assert run('add', write('good.txt', GOOD))[0] != 0, 'a second add of the same id is refused'
assert 'ranger' in run('list')[1]
bad = [
    ('life: 190', 'life: lots', 'life'),
    ('life: 190', 'life: 99999', 'life'),
    ('id: ranger', 'id: Bad Id!', 'id'),
    ('name: Ranger', 'name: ' + 'x' * 40, 'name'),
    ('damage: 15, 21', 'damage: 30, 10', 'damage'),
    ('damage: 15, 21', 'damage: 5', 'damage'),
    ('damage_type: physical', 'damage_type: holy', 'damage_type'),
    ('crit: 0.12', 'crit: 0.9', 'crit'),
    ('crit: 0.12', 'crit: nan', 'crit'),
    ('element: wind', 'element: plasma', 'element'),
    ('unlock: any', 'unlock: Has Spaces', 'unlock'),
    ('life: 190', 'life: 190\nlife: 200', 'twice'),
    ('life: 190', 'life 190', 'expected'),
    ('life: 190', 'life: 190\nsecret: 1', 'not a question'),
]
for index, (old, new, expect) in enumerate(bad):
    code, out = run('add', write(f'bad{index}.txt', GOOD.replace(old, new).replace('id: ranger', 'id: other') if 'id:' not in new else GOOD.replace(old, new)))
    assert code != 0 and expect in out, (new, out)
assert not (folder / 'other.json').exists(), 'nothing is written for a bad file'
assert run('add', write('empty.txt', ''))[0] != 0
assert run('check', write('binary.txt', ''))[0] != 0
(work / 'bin.txt').write_bytes(b'\xff\xfe\x00bad')
assert run('check', str(work / 'bin.txt'))[0] != 0
(work / 'big.txt').write_text('# ' + 'x' * 9000)
assert 'larger' in run('check', str(work / 'big.txt'))[1]
assert run('check', str(work / 'missing.txt'))[0] != 0
assert run('remove', '../etc')[0] != 0
assert run('remove', 'ranger')[0] == 0 and not (folder / 'ranger.json').exists()
tmpl = ROOT / 'docs/classes/CLASS-TEMPLATE.txt'
assert run('check', str(tmpl))[0] == 1, 'the blank template is not a valid class'
print('PASS: class template adds good classes, reports every bad answer, writes nothing for bad files')
