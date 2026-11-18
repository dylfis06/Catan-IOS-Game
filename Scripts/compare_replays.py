"""Compare deterministic gameplay fields while explicitly excluding wall-clock duration."""
import json
import sys
from pathlib import Path

left = Path(sys.argv[1] if len(sys.argv) > 1 else 'simulation-results.json')
right = Path(sys.argv[2] if len(sys.argv) > 2 else 'determinism-results.json')
a, b = json.loads(left.read_text()), json.loads(right.read_text())
fields = ['seed', 'configuration', 'winner', 'turns', 'actions', 'scores', 'failure']
assert len(a) == len(b), 'Replay game counts differ'
for first, second in zip(a, b):
    for field in fields:
        assert first.get(field) == second.get(field), f"Seed {first.get('seed')}, field {field}: {first.get(field)} != {second.get(field)}"
print(f'PASS: {len(a)} separate-process replays match seed, configuration, winner, turns, actions, scores and failure status. Wall-clock durations are excluded.')
