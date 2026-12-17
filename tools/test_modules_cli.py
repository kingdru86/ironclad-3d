#!/usr/bin/env python3
"""tools/modules.py against a throwaway copy of the server modules: validation, install,
remove, disable/enable and data purge, including the refusals that protect player data."""
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[1]
WORK=ROOT/'work'; WORK.mkdir(exist_ok=True)
sandbox=Path(tempfile.mkdtemp(prefix='modules-cli-',dir=WORK))
shutil.copytree(ROOT/'godot/server/modules',sandbox/'godot/server/modules')
(sandbox/'godot/next/modules').mkdir(parents=True)
(sandbox/'godot/next/modules/modules.json').write_text('[]')
data=sandbox/'data'; (data/'modules/profile-media').mkdir(parents=True); (data/'modules/activity-center').mkdir(parents=True)
(data/'modules/profile-media/avatar_alice.json').write_text('{}'); (data/'modules/activity-center/feed.json').write_text('{}')

def cli(*args):
    result=subprocess.run([sys.executable,str(ROOT/'tools/modules.py'),'--root',str(sandbox),*args],capture_output=True,text=True)
    return result.returncode,result.stdout+result.stderr

code,out=cli('validate'); assert code==0,out
print('PASS: shipped modules validate')

# Disable and enable are persisted for the server and keep unrelated entries.
code,out=cli('disable','profile-media','--data-dir',str(data)); assert code==0,out
state=json.loads((data/'modules_state.json').read_text())['modules']; assert state['profile-media']['enabled'] is False
code,out=cli('disable','ghost','--data-dir',str(data)); assert code!=0
code,out=cli('enable','profile-media','--data-dir',str(data)); assert code==0
assert json.loads((data/'modules_state.json').read_text())['modules']['profile-media']['enabled'] is True
assert 'OFF' not in cli('list','--data-dir',str(data))[1]
cli('disable','activity-center','--data-dir',str(data)); assert 'OFF' in cli('list','--data-dir',str(data))[1]
print('PASS: operator switches are written and listed')

# A broken module is caught before it reaches a server.
broken=sandbox/'incoming/needs-ghost'; broken.mkdir(parents=True)
(broken/'manifest.json').write_text(json.dumps({'manifest_version':2,'id':'needs-ghost','version':'1.0.0','requires':{'ghost':'>=1.0.0'},'routes':{'prefix':'/v1/ghost/'}}))
code,out=cli('install',str(broken),'--side','server'); assert code==0 and 'requires missing module ghost' in out,out
code,out=cli('validate','--side','server'); assert code==1 and 'needs-ghost' in out,out
code,out=cli('install',str(broken),'--side','server'); assert code!=0 and 'already exists' in out
print('PASS: install registers, warns about missing dependencies, refuses duplicates')

# Removal keeps files and data; purge needs explicit consent and touches only one module.
code,out=cli('remove','needs-ghost','--side','server'); assert code==0
assert (sandbox/'godot/server/modules/needs-ghost/manifest.json').exists()
assert 'needs-ghost' not in (sandbox/'godot/server/modules/catalog.json').read_text()
assert cli('validate','--side','server')[0]==0
code,out=cli('remove','profile-media','--purge-data','--data-dir',str(data)); assert code!=0 and (data/'modules/profile-media/avatar_alice.json').exists()
assert 'profile-media' in (sandbox/'godot/server/modules/catalog.json').read_text(),'a refused purge must change nothing'
code,out=cli('remove','profile-media','--data-dir',str(data)); assert code==0
assert (data/'modules/profile-media/avatar_alice.json').exists(),'plain removal must keep data'
code,out=cli('remove','profile-media','--purge-data','--data-dir',str(data),'--yes'); assert code!=0,'already unregistered'
(sandbox/'godot/server/modules/catalog.json').write_text(json.dumps(['res://modules/profile-media/manifest.json','res://modules/activity-center/manifest.json']))
code,out=cli('remove','profile-media','--purge-data','--data-dir',str(data),'--yes'); assert code==0,out
assert not (data/'modules/profile-media').exists() and (data/'modules/activity-center/feed.json').exists(),'purge must touch only the named module'
print('PASS: removal keeps data; purge needs --yes and only deletes that module')

code,out=cli('install','/nonexistent'); assert code!=0
bad=sandbox/'incoming/Bad..Id'; bad.mkdir(); (bad/'manifest.json').write_text(json.dumps({'id':'../escape','version':'1.0.0'}))
code,out=cli('install',str(bad)); assert code!=0 and not (sandbox/'escape').exists()
print('PASS: hostile ids are refused')
print('PASS: modules CLI')
