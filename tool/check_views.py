"""Validate the Flutter review matrix, optionally against the supplied map."""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
COUNTS = {
    'login': 2, 'register': 3, 'forgot-password': 1, 'legal': 1,
    'devices': 9, 'bind': 2, 'device-sharing': 4, 'device-share': 1,
    'account': 2, 'contacts': 4, 'room': 4, 'history': 3, 'playback': 6,
    'recognition': 4, 'notifications': 1, 'recognition-records': 2,
    'recognition-record': 4, 'roles': 24,
}


def matrix():
    lines = (ROOT / 'docs/parity/views.md').read_text(encoding='utf-8').splitlines()
    rows = [line.strip('|').split('|') for line in lines if line.startswith('|')][2:]
    expected = [(f'{name}{i}', f'pages/{name}/index')
                for name, count in COUNTS.items() for i in range(count)]
    if [(r[0], r[1]) for r in rows] != expected:
        raise ValueError('Missing, repeated, reordered or misrouted view')
    for key, route, title, page, anchor, note, test, evidence in rows:
        if not all([title, anchor, note, evidence]):
            raise ValueError(f'Incomplete evidence for {key}')
        if anchor not in (ROOT / 'lib/features' / page).read_text(encoding='utf-8'):
            raise ValueError(f'Stale implementation reference for {key}')
        if not (ROOT / 'test' / test).is_file():
            raise ValueError(f'Missing test file for {key}')
    return rows


def validate_source(folder, rows):
    source = json.loads((folder / 'features.json').read_text(encoding='utf-8'))
    coverage = json.loads((folder / 'coverage.json').read_text(encoding='utf-8'))
    if source['sha'] != coverage['sha'] or source['sha'] != '0d44c5b3b3b263cdfba31f6bee0130fdf643574c':
        raise ValueError('Different baseline')
    routes = [r['route'] for r in coverage['routes']]
    if sorted(routes) != sorted({r[1] for r in rows}) or coverage['uncovered']:
        raise ValueError('Coverage mismatch')
    expected = [(v['id'], p['route'], v['title'], v['evidence'][0])
                for p in source['pages'] for v in p['views']]
    if expected != [(r[0], r[1], r[2], r[7]) for r in rows]:
        raise ValueError('Feature map mismatch')


if __name__ == '__main__':
    entries = matrix()
    if len(sys.argv) > 1:
        validate_source(Path(sys.argv[1]), entries)
    print(f'{len(COUNTS)} routes, {len(entries)} unique views, {COUNTS["roles"]} role states')
