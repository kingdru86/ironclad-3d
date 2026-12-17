#!/usr/bin/env python3
"""Export content and a server-relative manifest; never publish private GitHub URLs."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

parser=argparse.ArgumentParser()
parser.add_argument('--output',required=True,type=Path)
parser.add_argument('--version',required=True)
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
output=args.output.resolve(); output.mkdir(parents=True,exist_ok=True)
result=subprocess.run(['godot','--headless','--path',str(root/'godot/next'),'--export-pack','Windows',str(output/'content.pck')],capture_output=True,text=True)
if result.returncode or 'ERROR:' in result.stderr: raise SystemExit(result.stdout+result.stderr)
manifest={'product':'ironclad-new-world','version':args.version,'minimum_client_version':'0.1.0',
          'apk_url':'/v1/updates/android.apk','content_url':'/v1/updates/content.pck',
          'sha256':hashlib.sha256((output/'content.pck').read_bytes()).hexdigest()}
(output/'update.json').write_text(json.dumps(manifest,indent=2)+'\n')
print('Built verified content pack:',manifest['sha256'])
