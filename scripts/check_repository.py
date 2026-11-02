"""Offline repository inventory and hygiene checks. Never imports project code.

Usage: python -B scripts/check_repository.py --output <workspace JSON path>
Includes ignored files; excludes Git internals. Reports paths/hashes, never contents.
"""
import argparse
import ast
from collections import Counter, defaultdict
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
TEXT = {'.md', '.py', '.ps1', '.psm1', '.sh', '.yaml', '.yml', '.json', '.toml', '.plist', '.cmd', '.lua'}
SCRATCH = ('runner-control-', 'budget-control-', 'ceiling-control-')


def category(name):
    p = Path(name)
    if p.name.lower() == 'agents.md':
        return 'ACTIVE', 'Immutable agent instructions; retain exact path and bytes'
    if '__pycache__' in p.parts or p.suffix == '.pyc' or any(part.startswith(SCRATCH) for part in p.parts):
        return 'GENERATED', 'Reproducible local test/cache output; preserve bytes, ignore new output'
    if name in ('scripts/update_task_robust.ps1', 'templates/vram-guard-win-aux.ps1', 'templates/guards/vram-guard-win-aux.ps1'):
        return 'HISTORICAL', 'Legacy manual/archived-node utility; retain path because external use is unverified'
    if name.startswith(('docs/archive/', 'backups/', 'inventory/archive/', 'config/profiles/archive/')):
        return 'HISTORICAL', 'Historical reference or rollback material; retain'
    if name.startswith(('overnight/', 'archive/overnight/')):
        return 'HISTORICAL', 'Completed investigation, reproduction or recovery evidence; paths remain stable'
    return 'ACTIVE', 'Current source/configuration/documentation; no runtime usage inferred'


def collect():
    def git(*args):
        return subprocess.check_output(['git', *args], cwd=ROOT).decode('utf-8', errors='replace')
    tracked = set(git('ls-files', '-z').split('\0')) - {''}
    tracked_keys = {x.casefold() if os.name == 'nt' else x for x in tracked}
    try:
        names = subprocess.check_output(['rg', '--files', '--hidden', '--no-ignore', '-g', '!.git'], cwd=ROOT, text=True).splitlines()
    except (FileNotFoundError, subprocess.CalledProcessError):
        names = []
        for root, dirs, files in os.walk(ROOT):
            if '.git' in dirs:
                dirs.remove('.git')
            for f in files:
                rel = os.path.relpath(os.path.join(root, f), ROOT)
                names.append(rel)
    records = []
    duplicates = defaultdict(list)
    syntax = []
    for name in sorted(x.replace('\\', '/') for x in names):
        p = ROOT / name
        if os.path.islink(p) or p.is_symlink():
            records.append({'path': name, 'symlink': True, 'classification': 'ACTIVE', 'reason': 'Retain; target not followed'})
            continue
        try:
            data = p.read_bytes()
        except OSError:
            records.append({'path': name, 'symlink': True, 'classification': 'HISTORICAL', 'reason': 'Unreachable target or broken link; retain'})
            continue
        digest = hashlib.sha256(data).hexdigest()
        kind, reason = category(name)
        records.append({'path': name, 'bytes': len(data), 'sha256': digest, 'tracked': (name.casefold() if os.name == 'nt' else name) in tracked_keys,
                        'classification': kind, 'reason': reason})
        if data:
            duplicates[digest].append(name)
        # Generated/model-produced fixture Python is evidence, not repository source.
        fixture = name.startswith(('overnight/final-evaluation/', 'archive/overnight/final-evaluation/')) and (
            any(part.startswith(('fixtures', *SCRATCH)) for part in p.relative_to(ROOT).parts)
            or '/runs/' in name or '/oracle-work/' in name)
        if p.suffix == '.py' and kind != 'GENERATED' and not fixture:
            try:
                ast.parse(data.decode('utf-8-sig'), filename=name)
            except (SyntaxError, UnicodeError) as error:
                syntax.append({'path': name, 'line': getattr(error, 'lineno', None), 'error': type(error).__name__})
    # Static mentions establish references, not proof of active runtime usage.
    candidates = [r['path'] for r in records if r.get('classification') in ('ACTIVE', 'HISTORICAL')
                  and Path(r['path']).suffix in ('.py', '.ps1', '.sh', '.psm1')
                  and not any(part.startswith(('fixtures', *SCRATCH)) for part in Path(r['path']).parts)
                  and '/runs/' not in r['path'] and '/oracle-work/' not in r['path']]
    references = []
    links = []
    for r in records:
        name = r['path']; p = ROOT / name
        if p.suffix not in TEXT or r.get('bytes', 0) > 1_000_000:
            continue
        if name.startswith(('overnight/', 'archive/overnight/')) and p.suffix not in ('.py', '.md'):
            continue
        if any(part.startswith(('fixtures', *SCRATCH)) for part in p.parts) or '/runs/' in name or '/oracle-work/' in name:
            continue
        text = p.read_text(encoding='utf-8-sig', errors='replace')
        for i, line in enumerate(text.splitlines(), 1):
            for target in candidates:
                if Path(target).name in line and target != name:
                    references.append({'source': name, 'line': i, 'target': target})
            if p.suffix == '.md':
                for raw in re.findall(r'\]\(([^)]+)\)', line):
                    target, _, anchor = raw.strip('<>').partition('#')
                    if not target or re.match(r'[a-z]+://', target):
                        continue
                    target = re.sub(r':\d+$', '', target)
                    destination = p.parent / target
                    exists = destination.exists()
                    anchor_exists = True
                    if exists and anchor and destination.suffix == '.md':
                        headings = re.findall(r'^#{1,6}\s+(.+?)\s*#*$', destination.read_text(encoding='utf-8-sig'), re.M)
                        slugs = [re.sub(r'[^\w\- ]', '', h.lower()).replace(' ', '-') for h in headings]
                        anchor_exists = anchor in slugs
                    links.append({'source': name, 'line': i, 'target': raw,
                                  'exists': exists and anchor_exists, 'historical': name.startswith('docs/archive/')})
    return {'git_head': git('rev-parse', 'HEAD').strip(), 'git_status': git('status', '--short'),
            'files': records, 'counts': dict(Counter(r['classification'] for r in records)),
            'extensions': dict(Counter(Path(r['path']).suffix or '(none)' for r in records)),
            'duplicate_groups': [v for v in duplicates.values() if len(v) > 1],
            'static_references': references, 'markdown_links': links, 'python_syntax_errors': syntax}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    if not output.is_relative_to(ROOT) or output.name.lower() == 'agents.md':
        parser.error('Output must be a workspace JSON file, never AGENTS.md')
    if output.suffix != '.json':
        parser.error('Output must have .json extension')
    if output.exists():
        parser.error('Refusing to overwrite an existing inventory; choose a new path')
    result = collect()
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(result, indent=2), encoding='utf-8')
    print(json.dumps({'files': len(result['files']), 'counts': result['counts'],
                      'python_syntax_errors': result['python_syntax_errors'],
                      'broken_active_links': [x for x in result['markdown_links'] if not x['exists'] and not x['historical']]}))
    if result['python_syntax_errors'] or any(not x['exists'] and not x['historical'] for x in result['markdown_links']):
        raise SystemExit(1)


if __name__ == '__main__':
    main()
