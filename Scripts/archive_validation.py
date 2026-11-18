"""Preserve real local validation output and associate it with source hashes."""
from pathlib import Path
import hashlib
import json
import re
import shutil
import statistics

root = Path(__file__).resolve().parents[1]
destination = root / 'Docs' / 'Validation'
destination.mkdir(parents=True, exist_ok=True)
summary = {}
for source, target in [('simulation-results.json', 'windows-games-1000.json'), ('benchmark-results.json', 'windows-benchmark-300.json')]:
    values = json.loads((root / source).read_text())
    shutil.copyfile(root / source, destination / target)
    wins = {}
    for game in values:
        if game.get('winner') is not None and not game.get('failure'):
            difficulty = game['configuration'][game['winner']]
            wins[difficulty] = wins.get(difficulty, 0) + 1
    summary[target] = {
        'games': len(values),
        'completed': sum(g.get('winner') is not None and not g.get('failure') for g in values),
        'illegal_actions': sum('Illegal action' in (g.get('failure') or '') for g in values),
        'failures': [g['seed'] for g in values if g.get('failure') or g.get('winner') is None],
        'average_turns': statistics.mean(g['turns'] for g in values),
        'average_score': statistics.mean(s for g in values for s in g['scores']),
        'median_seconds': statistics.median(g['seconds'] for g in values),
        'total_seconds': sum(g['seconds'] for g in values),
        'wins': wins,
    }
log_bytes = (root / 'windows-tests.log').read_bytes()
log = log_bytes.decode('utf-16' if log_bytes.startswith((b'\xff\xfe', b'\xfe\xff')) else 'utf-8-sig')
lines = [line.strip() for line in log.splitlines() if 'Test Suite ' in line or 'Executed ' in line or "Test Case '" in line]
(destination / 'windows-xctest.txt').write_text('\n'.join(lines) + '\n', encoding='utf-8')
matches = re.findall(r'Executed (\d+) tests, with (\d+) failures', log)
summary['xctest'] = {'tests': int(matches[-1][0]), 'failures': int(matches[-1][1])} if matches else {'error': 'No XCTest summary found'}
summary['toolchain'] = 'Swift 6.4.2, x86_64-unknown-windows-msvc'
summary['ios_build'] = 'NOT RUN: macOS Xcode unavailable'
replay_path = root / 'determinism-results.json'
if replay_path.exists():
    original = json.loads((root / 'simulation-results.json').read_text())
    replay = json.loads(replay_path.read_text())
    fields = ['seed', 'configuration', 'winner', 'turns', 'actions', 'scores', 'failure']
    assert len(original) == len(replay)
    assert all(all(a.get(field) == b.get(field) for field in fields) for a, b in zip(original, replay)), 'Replay differs'
    shutil.copyfile(replay_path, destination / 'windows-replay-1000.json')
    summary['determinism'] = {'matching_games': len(replay), 'fields': fields, 'wall_clock_excluded': True}
summary['source_sha256'] = {file.relative_to(root).as_posix(): hashlib.sha256(file.read_bytes()).hexdigest() for file in sorted((root / 'Sources').rglob('*.swift'))}
(destination / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n', encoding='utf-8')
print(json.dumps({key: value for key, value in summary.items() if key != 'source_sha256'}, indent=2))
