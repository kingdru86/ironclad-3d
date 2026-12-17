#!/usr/bin/env python3
"""Keep current + one previous successful build artifact for this product."""
import json
import os
import subprocess
import sys

prefix=sys.argv[1]
if prefix not in ['ironclad-content-','ironclad-windows-client-']: raise SystemExit('Unknown artifact prefix')
repository=os.environ['GITHUB_REPOSITORY']
if repository!='kingdru86/ironclad-3d': raise SystemExit('Unexpected repository')
result=subprocess.run(['gh','api',f'repos/{repository}/actions/artifacts','--paginate','--slurp'],check=True,capture_output=True,text=True)
artifacts=[a for page in json.loads(result.stdout) for a in page['artifacts'] if a['name'].startswith(prefix) and not a['expired']]
for artifact in sorted(artifacts,key=lambda a:(a['created_at'],a['id']),reverse=True)[2:]:
    subprocess.run(['gh','api','--method','DELETE',f'repos/{repository}/actions/artifacts/{artifact["id"]}'],check=True)
    print('Removed older build artifact:',artifact['name'])
