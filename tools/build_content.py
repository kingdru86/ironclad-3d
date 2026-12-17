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
parser.add_argument('--base-url',default='',help='Publish absolute URLs under this base (for example a GitHub release download URL). Default keeps server-relative /v1/updates paths.')
parser.add_argument('--minimum-client-version',default='0.1.0')
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
output=args.output.resolve(); output.mkdir(parents=True,exist_ok=True)
result=subprocess.run(['godot','--headless','--path',str(root/'godot/next'),'--export-pack','Windows',str(output/'content.pck')],capture_output=True,text=True)
if result.returncode or 'ERROR:' in result.stderr: raise SystemExit(result.stdout+result.stderr)
base=args.base_url.rstrip('/')
urls={'apk_url':base+'/Ironclad-New-World.apk','content_url':base+'/content.pck'} if base else {'apk_url':'/v1/updates/android.apk','content_url':'/v1/updates/content.pck'}
manifest={'product':'ironclad-new-world','version':args.version,'minimum_client_version':args.minimum_client_version,
          **urls,
          'sha256':hashlib.sha256((output/'content.pck').read_bytes()).hexdigest()}
(output/'update.json').write_text(json.dumps(manifest,indent=2)+'\n')
print('Built verified content pack:',manifest['sha256'])
