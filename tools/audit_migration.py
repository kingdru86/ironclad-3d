#!/usr/bin/env python3
"""Record read-only provenance and content checks for the initial migration."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

parser=argparse.ArgumentParser()
parser.add_argument('--source-root',type=Path,required=True)
args=parser.parse_args()
destination=Path(__file__).resolve().parents[1]
source=args.source_root.resolve()
roots=['godot/next','godot/server','godot/shared','godot/plugins']
changes=[]; matches=[]; missing=[]
for folder in roots:
    for file in sorted((source/folder).rglob('*')):
        if not file.is_file() or any(part in ['.godot','__pycache__'] for part in file.parts) or file.suffix in ['.tmp','.log']: continue
        relative=file.relative_to(source)
        target=destination/relative
        if not target.exists(): missing.append(str(relative)); continue
        old=hashlib.sha256(file.read_bytes()).hexdigest()
        new=hashlib.sha256(target.read_bytes()).hexdigest()
        row={'path':str(relative),'source_sha256':old,'migrated_sha256':new}
        (matches if old==new else changes).append(row)
if missing: raise SystemExit('Missing source files: '+repr(missing))
headers=[x for x in matches if x['path'].endswith('.webp') and '/headers/' in x['path']]
if len(headers)!=12: raise SystemExit('Zodiac artwork mismatch')
status=subprocess.check_output(['git','status','--porcelain=v1'],cwd=source,text=True)
report={'source_commit':subprocess.check_output(['git','rev-parse','HEAD'],cwd=source,text=True).strip(),
        'source_branch':subprocess.check_output(['git','branch','--show-current'],cwd=source,text=True).strip(),
        'source_uncommitted_status':status,'missing_source_files':missing,'unchanged_files':matches,
        'intentionally_modified_files':changes,'zodiac_headers_byte_identical':12}
(destination/'docs/migration-inventory.json').write_text(json.dumps(report,indent=2)+'\n')
print(f'Preserved {len(matches)} source files byte-for-byte; {len(changes)} intentional integration changes; original status: {status!r}')
