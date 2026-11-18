"""Select an installed iOS 17+ iPhone, without hardcoding a device model or OS version."""
import json
import re
from pathlib import Path
devices = json.loads(Path('simulators.json').read_text())['devices']
choices = []
for runtime, entries in devices.items():
    match = re.search(r'iOS-(\d+)-(\d+)', runtime)
    if not match or int(match[1]) < 17:
        continue
    for device in entries:
        if device.get('isAvailable') and device['name'].startswith('iPhone'):
            choices.append(((int(match[1]), int(match[2])), device['udid']))
if not choices:
    raise SystemExit('No available iOS 17+ iPhone simulator. Inspect xcrun simctl list; install an iOS runtime in Xcode.')
print('SIMULATOR_ID=' + sorted(choices, reverse=True)[0][1])
