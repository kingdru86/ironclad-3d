#!/usr/bin/env python3
"""Module management for Ironclad: validate, list, install, remove, enable, disable.

  python3 tools/modules.py validate                 check every manifest and dependency
  python3 tools/modules.py list [--data-dir DIR]    show modules and operator switches
  python3 tools/modules.py install PATH [--side S]  copy a module in and register it
  python3 tools/modules.py remove ID [--side S]     unregister a module (its data is kept)
  python3 tools/modules.py disable ID --data-dir D  switch off; enable ID switches on
  python3 tools/modules.py remove ID --purge-data --data-dir D --yes   also delete its stored data

Changes take effect when the server restarts (clients: next launch). Removing or
disabling a module never deletes player data; only --purge-data does, and only
for the folder of that one module. Database-backed data needs a manual DELETE
(see docs/MODULE-ARCHITECTURE.md)."""
import argparse
import json
from pathlib import Path
import re
import shutil
import sys

ROOT=Path(__file__).resolve().parents[1]
SIDES={
    'server':{'folder':'godot/server/modules','catalog':'catalog.json'},
    'client':{'folder':'godot/next/modules','catalog':'modules.json'},
}
CORE_API=1
ID=re.compile(r'^[a-z][a-z0-9-]*[a-z0-9]$')
VERSION=re.compile(r'^\d{1,6}\.\d{1,6}\.\d{1,6}$')

def version_tuple(text): return tuple(int(part) for part in text.split('.'))

def satisfies(version,constraint):
    for clause in constraint.split(','):
        clause=clause.strip()
        if clause=='*': continue
        match=re.match(r'^(>=|<=|>|<|\^|~)?\s*(\d+\.\d+\.\d+)$',clause)
        if not match: return False
        op,target=match.group(1) or '=',match.group(2)
        have,want=version_tuple(version),version_tuple(target)
        ok={'=':have==want,'>=':have>=want,'<=':have<=want,'>':have>want,'<':have<want,
            '^':have>=want and have[0]==want[0],'~':have>=want and have[:2]==want[:2]}[op]
        if not ok: return False
    return True

def valid_constraint(text):
    return isinstance(text,str) and all(c.strip()=='*' or re.match(r'^(>=|<=|>|<|\^|~)?\s*\d+\.\d+\.\d+$',c.strip()) for c in text.split(','))

def load(root,side):
    base=root/SIDES[side]['folder']; catalog=base/SIDES[side]['catalog']
    entries=json.loads(catalog.read_text()) if catalog.exists() else []
    modules=[]
    for entry in entries:
        relative=str(entry).replace('res://modules/','',1)
        manifest_path=base/relative
        record={'entry':entry,'path':manifest_path,'errors':[],'manifest':None}
        try: record['manifest']=json.loads(manifest_path.read_text())
        except (OSError,ValueError) as error: record['errors'].append(f'unreadable manifest: {error}')
        modules.append(record)
    return modules

def requires_of(manifest):
    declared=manifest.get('requires',manifest.get('dependencies',{}))
    return {item:'*' for item in declared} if isinstance(declared,list) else dict(declared)

def check(modules,side):
    """Returns every problem found, per module id."""
    problems={}; ids={}; prefixes={}
    def add(label,message): problems.setdefault(label,[]).append(message)
    for record in modules:
        manifest=record['manifest']; label=record['entry']
        for error in record['errors']: add(label,error)
        if not isinstance(manifest,dict): continue
        mid=manifest.get('id'); label=mid if isinstance(mid,str) else label
        if not isinstance(mid,str) or not ID.match(mid): add(label,'invalid id')
        elif mid in ids: add(label,'duplicate id')
        else: ids[mid]=manifest
        if not VERSION.match(str(manifest.get('version',''))): add(label,'version must be x.y.z')
        api=manifest.get('core_api',{'min':manifest.get('core_api_min',1),'max':manifest.get('core_api_max',manifest.get('core_api',1)) if not isinstance(manifest.get('core_api'),dict) else 1})
        low,high=(api.get('min',1),api.get('max',api.get('min',1))) if isinstance(api,dict) else (api,api)
        if not (isinstance(low,int) and isinstance(high,int) and 1<=low<=high): add(label,'invalid core_api range')
        elif not low<=CORE_API<=high: add(label,f'needs core API {low}-{high}, this build is {CORE_API}')
        entry=manifest.get('entrypoint',manifest.get(f'{side}_entrypoint',''))
        if entry:
            project=ROOT_OVERRIDE[0]/('godot/next' if side=='client' else 'godot/server')
            location=project/entry[len('res://'):] if entry.startswith('res://') else record['path'].parent/entry
            if not location.exists(): add(label,f'entrypoint missing: {entry}')
        prefix=manifest.get('routes',{}).get('prefix',manifest.get('route_prefix',''))
        if prefix:
            if not (prefix.startswith('/v1/') and prefix.endswith('/')): add(label,'route prefix must start with /v1/ and end with /')
            for other,owner in prefixes.items():
                if other.startswith(prefix) or prefix.startswith(other): add(label,f'route prefix overlaps {owner}')
            prefixes[prefix]=label
            limit=manifest.get('routes',{}).get('max_request_bytes',60000)
            # The server refuses to start a module outside this range (modkit manifest rules).
            if not isinstance(limit,int) or not 60000<=limit<=1000000: add(label,'routes.max_request_bytes must be 60000..1000000')
        for key in ('requires','optional','remote'):
            declared=manifest.get(key,manifest.get('dependencies') if key=='requires' else {})
            for item,constraint in ({i:'*' for i in declared} if isinstance(declared,list) else (declared or {})).items():
                if not valid_constraint(constraint): add(label,f'{key}: bad constraint for {item}')
    for mid,manifest in ids.items():
        for dependency,constraint in requires_of(manifest).items():
            if dependency not in ids and not (side=='client' and dependency.startswith('core-')): add(mid,f'requires missing module {dependency}')
            elif dependency in ids and valid_constraint(constraint) and not satisfies(str(ids[dependency].get('version','0.0.0')),constraint):
                add(mid,f'requires {dependency} {constraint}, found {ids[dependency].get("version")}')
        for rival in manifest.get('conflicts',[]):
            if rival in ids: add(mid,f'conflicts with {rival}')
    state={}
    def visit(mid,trail):
        if state.get(mid)==2 or mid not in ids: return
        if state.get(mid)==1: add(mid,'dependency cycle: '+' -> '.join(trail+[mid])); return
        state[mid]=1
        for dependency in requires_of(ids[mid]): visit(dependency,trail+[mid])
        state[mid]=2
    for mid in ids: visit(mid,[])
    return problems

ROOT_OVERRIDE=[ROOT]

def read_state(data_dir):
    path=Path(data_dir)/'modules_state.json'
    if path.exists():
        try: return json.loads(path.read_text()).get('modules',{})
        except ValueError: sys.exit(f'{path} is not valid JSON; refusing to touch it')
    return {}

def write_state(data_dir,modules):
    directory=Path(data_dir); directory.mkdir(parents=True,exist_ok=True)
    temporary=directory/'modules_state.json.tmp'
    temporary.write_text(json.dumps({'schema':1,'modules':modules},indent='\t'))
    temporary.replace(directory/'modules_state.json')

def cmd_validate(args):
    failed=False
    for side in ([args.side] if args.side else SIDES):
        modules=load(ROOT_OVERRIDE[0],side); problems=check(modules,side)
        print(f'{side}: {len(modules)} modules')
        for label,messages in problems.items():
            failed=True
            for message in messages: print(f'  PROBLEM {label}: {message}')
    print('FAILED' if failed else 'OK: all manifests, versions and dependencies are consistent')
    return 1 if failed else 0

def cmd_list(args):
    switches=read_state(args.data_dir) if args.data_dir else {}
    for side in SIDES:
        print(side)
        for record in load(ROOT_OVERRIDE[0],side):
            manifest=record['manifest'] or {}
            mid=manifest.get('id','?'); enabled=switches.get(mid,{}).get('enabled',True)
            print(f"  {mid:<24} {manifest.get('version','?'):<8} {'on' if enabled else 'OFF (operator)'}")
    return 0

def cmd_switch(args,enabled):
    if not args.data_dir: sys.exit('--data-dir is required (the server DATA_DIR)')
    known={r['manifest'].get('id') for side in SIDES for r in load(ROOT_OVERRIDE[0],side) if r['manifest']}
    if args.id not in known: sys.exit(f'unknown module {args.id}')
    state=read_state(args.data_dir)
    entry=state.get(args.id,{'enabled':True,'version':'','migrations':[]}); entry['enabled']=enabled
    state[args.id]=entry; write_state(args.data_dir,state)
    print(f"{args.id} {'enabled' if enabled else 'disabled'}; restart the server to apply (data kept).")
    return 0

def cmd_install(args):
    source=Path(args.path)
    manifest_path=source/'manifest.json'
    if not manifest_path.exists(): sys.exit('manifest.json not found in the module folder')
    manifest=json.loads(manifest_path.read_text()); mid=manifest.get('id','')
    if not ID.match(str(mid)): sys.exit('manifest has an invalid id')
    sides=[args.side] if args.side else [s for s in SIDES if manifest.get(f'{s}_entrypoint') or manifest.get('entrypoint') and s=='server']
    sides=sides or ['server']
    for side in sides:
        destination=ROOT_OVERRIDE[0]/SIDES[side]['folder']/mid
        if destination.exists(): sys.exit(f'{destination} already exists; remove it first')
    for side in sides:
        base=ROOT_OVERRIDE[0]/SIDES[side]['folder']; destination=base/mid
        shutil.copytree(source,destination)
        catalog=base/SIDES[side]['catalog']
        entries=json.loads(catalog.read_text()) if catalog.exists() else []
        reference=f'res://modules/{mid}/manifest.json'
        if reference not in entries: entries.append(reference)
        catalog.write_text(json.dumps(entries,indent=2)+'\n')
        print(f'installed {mid} on the {side} side')
    problems=check(load(ROOT_OVERRIDE[0],sides[0]),sides[0])
    for label,messages in problems.items():
        for message in messages: print(f'  WARNING {label}: {message}')
    return 0

def catalog_reference(base,entries,module_id):
    """The catalog entry of the module with this id, wherever its folder is (a module may live inside a family folder)."""
    for entry in entries:
        manifest=base/str(entry).replace('res://modules/','',1)
        try:
            if json.loads(manifest.read_text()).get('id')==module_id: return entry
        except (OSError,ValueError): continue
    return None

def cmd_remove(args):
    if args.purge_data and (not args.data_dir or not args.yes): sys.exit('--purge-data needs --data-dir and --yes; nothing was changed')
    removed=False
    for side in ([args.side] if args.side else SIDES):
        base=ROOT_OVERRIDE[0]/SIDES[side]['folder']; catalog=base/SIDES[side]['catalog']
        if not catalog.exists(): continue
        entries=json.loads(catalog.read_text()); reference=catalog_reference(base,entries,args.id)
        if reference:
            entries.remove(reference); catalog.write_text(json.dumps(entries,indent=2)+'\n'); removed=True
            print(f'unregistered {args.id} from the {side} catalog (module files and data kept)')
    if not removed: sys.exit(f'{args.id} is not in any catalog')
    if args.purge_data:
        folder=Path(args.data_dir)/'modules'/args.id
        if folder.exists() and folder.resolve().parent==(Path(args.data_dir)/'modules').resolve(): shutil.rmtree(folder); print(f'deleted stored data {folder}')
        state=read_state(args.data_dir)
        if state.pop(args.id,None) is not None: write_state(args.data_dir,state)
    return 0

def main():
    parser=argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--root',default=str(ROOT),help='repository root (for tests)')
    sub=parser.add_subparsers(dest='command',required=True)
    for name in ('validate','list'):
        item=sub.add_parser(name); item.add_argument('--side',choices=SIDES); item.add_argument('--data-dir')
    item=sub.add_parser('install'); item.add_argument('path'); item.add_argument('--side',choices=SIDES)
    for name in ('enable','disable'):
        item=sub.add_parser(name); item.add_argument('id'); item.add_argument('--data-dir')
    item=sub.add_parser('remove'); item.add_argument('id'); item.add_argument('--side',choices=SIDES); item.add_argument('--purge-data',action='store_true'); item.add_argument('--data-dir'); item.add_argument('--yes',action='store_true')
    args=parser.parse_args()
    ROOT_OVERRIDE[0]=Path(args.root)
    handler={'validate':cmd_validate,'list':cmd_list,'install':cmd_install,'remove':cmd_remove,
             'enable':lambda a:cmd_switch(a,True),'disable':lambda a:cmd_switch(a,False)}[args.command]
    sys.exit(handler(args))

if __name__=='__main__': main()
