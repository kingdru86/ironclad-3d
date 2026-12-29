#!/usr/bin/env python3
"""Repeatable source, dependency and regression checks for the migrated project."""
import hashlib
import json
import os
import sys
from pathlib import Path
import re
import subprocess
import tempfile

ROOT=Path(__file__).resolve().parents[1]
WORK=ROOT/'work'; WORK.mkdir(exist_ok=True)
TESTS=sorted((ROOT/'godot/next/tests').glob('*_test.gd'))


def run(args,env=None):
    result=subprocess.run(args,cwd=ROOT,env=env,text=True,capture_output=True,timeout=180)
    if result.returncode or re.search(r'SCRIPT ERROR|Assertion failed|Parse Error|FAIL:',result.stdout+result.stderr):
        raise RuntimeError(' '.join(map(str,args))+'\n'+result.stdout+result.stderr)
    print('PASS:', ' '.join(map(str,args)))


run(['sh','godot/build.sh','server'])
run(['sh','godot/build.sh','client'])
run(['sh','tools/import_project.sh'])
for project in [ROOT/'godot/next',ROOT/'godot/build/server']:
    missing=[]
    for path in project.rglob('*'):
        if '.godot' in path.parts or path.suffix not in ['.gd','.tscn','.tres']: continue
        text=path.read_text()
        for resource in re.findall(r'(?:preload\(|path=)"(res://[^"\n]+)"',text):
            if not (project/resource.removeprefix('res://')).exists(): missing.append((str(path),resource))
    if missing: raise RuntimeError('Missing resource dependencies: '+repr(missing))
    print('PASS: resource paths',project.relative_to(ROOT))
for path in TESTS:
    directory=tempfile.mkdtemp(prefix=path.stem+'-',dir=WORK)
    env=dict(os.environ,XDG_DATA_HOME=directory)
    run(['godot','--headless','--path','godot/next','--script','tests/'+path.name],env)
directory=tempfile.mkdtemp(prefix='auth-',dir=WORK)
run(['godot','--headless','--path','godot/server','--script','tests/auth_test.gd'],dict(os.environ,AUTH_TEST_DIR=directory,AUTH_STORAGE='json'))
directory=tempfile.mkdtemp(prefix='auth-sessions-',dir=WORK)
run(['godot','--headless','--path','godot/server','--script','tests/auth_sessions_test.gd'],dict(os.environ,AUTH_TEST_DIR=directory,AUTH_STORAGE='json'))
run(['godot','--headless','--path','godot/server','--script','tests/permissions_test.gd'],dict(os.environ,AUTH_TEST_DIR=directory,AUTH_STORAGE='json'))
directory=tempfile.mkdtemp(prefix='core-services-',dir=WORK)
run(['godot','--headless','--path','godot/server','--script','tests/core_services_test.gd'],dict(os.environ,AUTH_TEST_DIR=directory,AUTH_STORAGE='json'))
for project in ['godot/server','godot/next']:
    run(['godot','--headless','--path',project,'--script','modkit/tests/modkit_test.gd'],dict(os.environ,AUTH_TEST_DIR=directory))
directory=tempfile.mkdtemp(prefix='activity-',dir=WORK)
run(['godot','--headless','--path','godot/server','--script','tests/activity_module_test.gd'],dict(os.environ,AUTH_TEST_DIR=directory,AUTH_STORAGE='json'))
directory=tempfile.mkdtemp(prefix='world-network-',dir=WORK)
run(['godot','--headless','--path','godot/server','--script','tests/world_network_test.gd'],dict(os.environ,AUTH_TEST_DIR=directory,AUTH_STORAGE='json'))
run(['godot','--headless','--path','godot/server','--script','tests/combat_test.gd'])
run(['godot','--headless','--path','godot/server','--script','tests/items_test.gd'])
run(['godot','--headless','--path','godot/server','--script','tests/economy_test.gd'])
run(['godot','--headless','--path','godot/server','--script','tests/guild_test.gd'])
run(['godot','--headless','--path','godot/server','--script','tests/versions_test.gd'])
run(['godot','--headless','--path','godot/server','--script','tests/appearance_test.gd'])
run(['godot','--headless','--path','godot/server','--script','tests/world_map_test.gd'])
for name in ['identity_test','presence_test','party_test','hub_status_test','town_test','search_test','village_test','camps_test','spellbook_test']:
    run(['godot','--headless','--path','godot/server','--script','tests/%s.gd' % name])
run(['godot','--headless','--path','godot/next','--script','modules/actor-motion/test.gd'])
run(['godot','--headless','--path','godot/build/server','--script',str(ROOT/'godot/tests/unit.gd')])
run(['python','godot/tests/image_retention_test.py'])
run([sys.executable,'tools/modules.py','validate'])
run([sys.executable,'tools/test_modules_cli.py'])
run(['godot','--headless','--path','godot/next','--quit-after','3'])
headers=list((ROOT/'godot/next/assets/headers').glob('*.webp'))
if len(headers)!=12: raise RuntimeError('Expected all 12 approved Zodiac images')
if any((ROOT/name).exists() for name in ['app','components','lib','package.json','drizzle','godot/client']):
    raise RuntimeError('Browser app or obsolete client migrated')
print('PASS: all migrated regression checks; 12 Zodiac headers preserved')
