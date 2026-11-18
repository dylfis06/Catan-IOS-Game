"""Summarize raw simulator JSON without treating capped/failed matches as completed games."""
import collections
import json
import statistics
import sys
from pathlib import Path

path = Path(sys.argv[1] if len(sys.argv) > 1 else 'simulation-results.json')
results = json.loads(path.read_text())
completed = [r for r in results if r.get('winner') is not None and not r.get('failure')]
failed = [r for r in results if r not in completed]
by_difficulty = collections.Counter(r['configuration'][r['winner']] for r in completed)
by_seat = collections.Counter(r['winner'] + 1 for r in completed)
seats = collections.Counter(d for r in results for d in r['configuration'])
summary = {
    'games': len(results), 'completed': len(completed), 'failed_or_stalled': len(failed),
    'illegal_actions': sum('Illegal action' in (r.get('failure') or '') for r in results),
    'average_turns': statistics.mean(r['turns'] for r in results),
    'average_score_all_seats': statistics.mean(s for r in results for s in r['scores']),
    'median_game_seconds': statistics.median(r['seconds'] for r in results),
    'total_game_seconds': sum(r['seconds'] for r in results),
    'wins_by_difficulty': dict(by_difficulty), 'seats_by_difficulty': dict(seats),
    'wins_by_seat': dict(by_seat),
    'failures': [{'seed': r['seed'], 'failure': r.get('failure')} for r in failed]
}
print(json.dumps(summary, indent=2))
