import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]

DOCKER = '''#!/usr/bin/env python3
import json, os, pathlib, sys
p=pathlib.Path(os.environ['DOCKER_TEST_STATE'])
s=json.loads(p.read_text()); a=sys.argv[1:]; s['calls'].append(a)
code=0
if a[:2]==['compose','-f']:
    if s.get('fail'): code=1
    else: s['built']=True
elif a[:2]==['image','inspect']:
    tag=a[2]
    if tag.endswith(':latest'): print(s['current'] if s.get('built') else s['previous'])
    elif s.get('rollback'): print(s['rollback'])
    else: code=1
elif a[:2]==['image','tag']: s['rollback']=a[2]
elif a[:2]==['image','ls']: print('\\n'.join(s['images']))
elif a[:2]==['ps','-a']:
    if a[-1].split('=',1)[1] in s.get('in_use',[]): print('protected-container')
elif a[:2]==['image','rm']: s.setdefault('removed',[]).append(a[2])
p.write_text(json.dumps(s)); sys.exit(code)
'''


class ImageRetention(unittest.TestCase):
    def run_build(self, **overrides):
        (ROOT / 'work').mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(prefix='retention-', dir=ROOT / 'work') as folder:
            folder=Path(folder)
            state={'calls':[], 'previous':'previous', 'current':'current', 'rollback':'ancient',
                   'images':['current','previous','ancient','very-old']}
            state.update(overrides)
            file=folder/'state.json'; file.write_text(json.dumps(state))
            binary=folder/'docker'; binary.write_text(DOCKER); binary.chmod(0o700)
            result=subprocess.run(['sh',str(ROOT/'godot/build-server.sh')],
                env=dict(os.environ, PATH=str(folder)+os.pathsep+os.environ['PATH'], DOCKER_TEST_STATE=str(file)),
                text=True,capture_output=True)
            return result,json.loads(file.read_text())

    def test_success_keeps_current_and_previous(self):
        result,state=self.run_build()
        self.assertEqual(result.returncode,0,result.stderr)
        self.assertEqual(state['rollback'],'previous')
        self.assertEqual(state['removed'],['ancient','very-old'])

    def test_failed_build_never_removes_images(self):
        result,state=self.run_build(fail=True)
        self.assertNotEqual(result.returncode,0)
        self.assertNotIn('removed',state)
        self.assertEqual(state['rollback'],'ancient')

    def test_noop_preserves_existing_rollback(self):
        result,state=self.run_build(previous='current')
        self.assertEqual(result.returncode,0)
        self.assertEqual(state['rollback'],'ancient')
        self.assertNotIn('ancient',state['removed'])

    def test_container_referenced_image_preserved(self):
        result,state=self.run_build(in_use=['ancient'])
        self.assertEqual(result.returncode,0)
        self.assertEqual(state['removed'],['very-old'])


if __name__=='__main__': unittest.main()
