#!/usr/bin/env python3
"""Checks a filled-in class template (docs/classes/CLASS-TEMPLATE.txt) and turns it into a class file.

  python tools/class_template.py check FILE   report every problem, change nothing
  python tools/class_template.py add FILE     check, then write godot/server/classes/<id>.json
  python tools/class_template.py list         list the classes that are installed
  python tools/class_template.py remove ID    delete the class file (saved characters keep their class name)

The class file is plain data. The combat module reads the folder when it starts, so adding or removing a class never
edits code. A character whose class is missing fights as the default class."""
import argparse
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
FOLDER = ROOT / 'godot/server/classes'
ELEMENTS = ('none', 'light', 'dark', 'death', 'fire', 'ice', 'lightning', 'water', 'earth', 'wind', 'poison')
MAX_FILE_BYTES = 8000
ID = re.compile(r'^[a-z0-9][a-z0-9-]{1,31}$')
NAME = re.compile(r'^[A-Za-z0-9][A-Za-z0-9 ]{0,23}$')


def read_answers(path):
    """The `key: value` answers of a template file. Raises ValueError with a readable message for a bad file."""
    path = Path(path)
    if not path.is_file():
        raise ValueError(f'{path} is not a file')
    if path.stat().st_size > MAX_FILE_BYTES:
        raise ValueError(f'{path} is larger than {MAX_FILE_BYTES} bytes')
    try:
        text = path.read_text(encoding='utf-8')
    except UnicodeDecodeError:
        raise ValueError(f'{path} is not plain UTF-8 text')
    answers = {}
    for number, line in enumerate(text.splitlines(), 1):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        key, separator, value = line.partition(':')
        key = key.strip()
        if not separator or not re.fullmatch(r'[a-z_]+', key):
            raise ValueError(f'line {number}: expected "question_name: answer"')
        if key in answers:
            raise ValueError(f'line {number}: "{key}" is answered twice')
        answers[key] = value.strip()
    return answers


def number(answers, key, low, high, whole, problems):
    raw = answers.get(key, '')
    try:
        value = int(raw) if whole else float(raw)
    except ValueError:
        problems.append(f'{key}: needs {"a whole number" if whole else "a number"}, found "{raw}"')
        return None
    if not low <= value <= high or value != value:
        problems.append(f'{key}: must be between {low} and {high}, found {raw}')
        return None
    return value


def build(answers):
    """Returns (class dictionary, problems). The dictionary is None when there is any problem."""
    problems = []
    known = {'name', 'id', 'description', 'life', 'armor', 'resistance', 'damage', 'damage_type', 'hits_per_swing',
             'range', 'interval', 'crit', 'dodge', 'element', 'unlock'}
    for key in answers:
        if key not in known:
            problems.append(f'{key}: not a question in the template')
    name = answers.get('name', '')
    if not NAME.match(name):
        problems.append('name: 1 to 24 letters, digits or spaces')
    class_id = answers.get('id', '')
    if not ID.match(class_id):
        problems.append('id: lower-case letters, digits and dashes, 2 to 32 characters')
    description = answers.get('description', '')
    if not description or len(description) > 140 or any(ord(c) < 32 for c in description):
        problems.append('description: 1 to 140 characters')
    life = number(answers, 'life', 50, 2000, True, problems)
    armor = number(answers, 'armor', 0, 1000, True, problems)
    resistance = number(answers, 'resistance', 0, 1000, True, problems)
    parts = [p.strip() for p in answers.get('damage', '').split(',')]
    damage = None
    try:
        low, high = (float(p) for p in parts) if len(parts) == 2 else (None, None)
        if low is None or not 1 <= low <= high <= 500:
            raise ValueError
        damage = [low, high]
    except (ValueError, TypeError):
        problems.append('damage: two numbers, lowest then highest, from 1 to 500 (example: 22, 30)')
    damage_type = answers.get('damage_type', '')
    if damage_type not in ('physical', 'magic'):
        problems.append('damage_type: physical or magic')
    hits = number(answers, 'hits_per_swing', 1, 4, True, problems)
    reach = number(answers, 'range', 1.5, 40, False, problems)
    interval = number(answers, 'interval', 0.3, 4, False, problems)
    crit = number(answers, 'crit', 0, 0.75, False, problems)
    dodge = number(answers, 'dodge', 0, 0.5, False, problems)
    element = answers.get('element', 'none') or 'none'
    if element not in ELEMENTS:
        problems.append('element: one of ' + ', '.join(ELEMENTS))
    unlock = answers.get('unlock', 'any') or 'any'
    if not re.fullmatch(r'[a-z0-9-]{1,32}', unlock):
        problems.append('unlock: any, or lower-case letters, digits and dashes')
    if problems:
        return None, problems
    return {'format': 1, 'id': class_id, 'name': name, 'description': description, 'life': life, 'armor': armor,
            'resistance': resistance, 'damage': damage, 'type': damage_type, 'hits': hits, 'range': reach,
            'interval': interval, 'crit': crit, 'dodge': dodge, 'element': element, 'unlock': unlock}, []


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--folder', default=str(FOLDER), help='where class files live (for tests)')
    sub = parser.add_subparsers(dest='command', required=True)
    for name in ('check', 'add'):
        sub.add_parser(name).add_argument('file')
    sub.add_parser('list')
    sub.add_parser('remove').add_argument('id')
    args = parser.parse_args()
    folder = Path(args.folder)
    if args.command == 'list':
        for path in sorted(folder.glob('*.json')):
            item = json.loads(path.read_text())
            print(f'{item["id"]}: {item["name"]} ({item["type"]}, {item["life"]} life)')
        return 0
    if args.command == 'remove':
        if not ID.match(args.id):
            sys.exit('not a valid class id')
        target = folder / f'{args.id}.json'
        if not target.is_file():
            sys.exit(f'no class {args.id}')
        target.unlink()
        print(f'removed {args.id}')
        return 0
    try:
        answers = read_answers(args.file)
    except ValueError as error:
        sys.exit(str(error))
    item, problems = build(answers)
    if problems:
        print('Not added. Fix these answers:')
        for problem in problems:
            print('  -', problem)
        return 1
    if args.command == 'add':
        target = folder / f'{item["id"]}.json'
        if target.exists():
            sys.exit(f'class {item["id"]} already exists; remove it first')
        folder.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(item, indent=2) + '\n')
        print(f'added {item["name"]} as {target}')
    else:
        print(f'OK: {item["name"]} is a valid class')
    return 0


if __name__ == '__main__':
    sys.exit(main())
