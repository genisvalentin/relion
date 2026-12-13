#!/usr/bin/env python3
"""Offline contributor-document checks; never downloads data or launches RELION."""
import argparse
import json
import math
from pathlib import Path
import re
import sys
from urllib.parse import unquote, urlsplit

TOOL_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(TOOL_ROOT / 'docs/development/tools'))
from relopt.schema import validate  # stdlib-only validator already in this repository


def reject_nonfinite(value):
    raise ValueError(f'non-finite JSON constant {value}')


def finite_float(value):
    number = float(value)
    if not math.isfinite(number):
        raise ValueError(f'non-finite JSON number {value}')
    return number


def read_json(path):
    return json.loads(path.read_text(encoding='utf-8'), parse_constant=reject_nonfinite, parse_float=finite_float)


def inside_repository(path, root):
    try:
        path.resolve().relative_to(root.resolve())
        return True
    except ValueError:
        return False


def check_links(root, paths):
    errors = []
    for name in paths:
        path = root / name
        if not path.is_file():
            errors.append(f'{name}: missing document')
            continue
        text = re.sub(r'^```.*?^```[^\n]*', '', path.read_text(encoding='utf-8'), flags=re.M | re.S)
        for target in re.findall(r'\[[^\]\n]+\]\(([^)\n]*)\)', text):
            target = target.strip().split(' "', 1)[0].strip('<>')
            if not target:
                errors.append(f'{name}: empty target')
                continue
            url = urlsplit(target)
            if url.scheme in ('https', 'http', 'mailto') or not url.path:
                continue
            resolved = (path.parent / unquote(url.path)).resolve()
            if not inside_repository(resolved, root) or not resolved.exists():
                errors.append(f'{name}: missing or outside-repository target {target}')
    return errors


def check_catalog(root, name):
    errors = []
    catalog = read_json(root / name)
    errors += validate(catalog, read_json(TOOL_ROOT / 'benchmarks/fixtures.schema.json'))
    seen = set()
    for fixture in catalog['fixtures']:
        identity = fixture['id']
        if identity in seen:
            errors.append(f'duplicate fixture ID {identity}')
        seen.add(identity)
        for target in [fixture.get('source_note', ''), *fixture.get('recipes', [])]:
            path = (root / target).resolve()
            if not target or not inside_repository(path, root) or not path.is_file():
                errors.append(f'{identity}: missing or outside-repository recipe/source {target}')
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument('--links-only', action='store_true')
    parser.add_argument('--catalog', default='benchmarks/fixtures.json')
    parser.add_argument('--receipt', type=Path, help='Check receipt structure only; never certifies results')
    parser.add_argument('paths', nargs='*')
    args = parser.parse_args()
    if args.links_only and not args.paths and not args.receipt:
        print('no checks selected: name documents or a receipt')
        return 1
    try:
        paths = args.paths
        if not paths and not args.links_only:
            paths = ['CONTRIBUTING.md', 'AGENTS.md', 'SECURITY.md',
                     'docs/contributing/WORKFLOW.md', 'docs/contributing/TESTING.md',
                     'docs/contributing/EVIDENCE.md', 'docs/contributing/REVIEW-AND-RELEASE.md',
                     'docs/contributing/MAINTAINERS.md', 'benchmarks/README.md',
                     'benchmarks/legacy/README.md']
        errors = check_links(args.root, paths)
        if not args.links_only:
            errors += check_catalog(args.root, args.catalog)
        if args.receipt:
            schema = read_json(TOOL_ROOT / 'benchmarks/receipt.schema.json')
            errors += validate(read_json(args.receipt), schema)
    except (OSError, ValueError, KeyError, TypeError) as error:
        errors = [f'Invalid collaboration input: {error}']
    for error in errors:
        print(error)
    if not errors:
        print('Collaboration document checks PASS (not scientific validation).')
    return 1 if errors else 0


if __name__ == '__main__':
    raise SystemExit(main())
