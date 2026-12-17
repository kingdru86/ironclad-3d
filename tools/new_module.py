#!/usr/bin/env python3
"""Create a module from godot/templates/example-module.

  python3 tools/new_module.py my-module [--side server|client|both] [--name "My Module"]

The server part goes to godot/server/modules/<id>/ and the client part to
godot/next/modules/<id>/. The module is added to the matching catalog. No core
file is edited, and an existing module is never overwritten."""
import argparse
import json
from pathlib import Path
import re
import shutil
import sys

ROOT=Path(__file__).resolve().parents[1]
TEMPLATE=ROOT/'godot/templates/example-module'
TARGETS={'server':ROOT/'godot/server/modules','client':ROOT/'godot/next/modules'}
CATALOGS={'server':('catalog.json','res://modules/{id}/manifest.json'),'client':('modules.json',None)}

def fill(text,tokens):
    for key,value in tokens.items(): text=text.replace(key,value)
    return text

def copy_tree(source,destination,tokens):
    for item in source.rglob('*'):
        if item.is_dir(): continue
        target=destination/item.relative_to(source)
        target.parent.mkdir(parents=True,exist_ok=True)
        if item.suffix in ('.gd','.json','.md'): target.write_text(fill(item.read_text(),tokens))
        else: shutil.copyfile(item,target)

def main():
    parser=argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('id'); parser.add_argument('--side',choices=['server','client','both'],default='both'); parser.add_argument('--name')
    args=parser.parse_args()
    if not re.fullmatch(r'[a-z][a-z0-9-]*[a-z0-9]',args.id) or len(args.id)>41: sys.exit('id must be lowercase letters, digits and dashes (2-41 chars)')
    tokens={'__MODULE_ID__':args.id,'__MODULE_KEY__':args.id.replace('-','_'),'__MODULE_NAME__':args.name or args.id.replace('-',' ').title()}
    sides=['server','client'] if args.side=='both' else [args.side]
    for side in sides:
        if (TARGETS[side]/args.id).exists(): sys.exit(f'{TARGETS[side]/args.id} already exists; nothing was changed')
    for side in sides:
        destination=TARGETS[side]/args.id
        shared=['manifest.json','config.json','README.md','migrations','assets','tests','shared']
        for name in shared:
            source=TEMPLATE/name
            if name in ('README.md','migrations','assets','tests','shared') and side!=sides[0]: continue
            if source.is_dir(): copy_tree(source,destination/name,tokens)
            else:
                destination.mkdir(parents=True,exist_ok=True); (destination/name).write_text(fill(source.read_text(),tokens))
        part=TEMPLATE/side
        copy_tree(part,destination,tokens)
        catalog_name,entry=CATALOGS[side]
        catalog=TARGETS[side]/catalog_name
        entries=json.loads(catalog.read_text()) if catalog.exists() else []
        manifest_ref=entry.format(id=args.id) if entry else f'res://modules/{args.id}/manifest.json'
        if manifest_ref not in entries: entries.append(manifest_ref)
        catalog.write_text(json.dumps(entries,indent=2)+'\n')
        print('created',destination.relative_to(ROOT),'and registered it in',catalog.relative_to(ROOT))
main()
