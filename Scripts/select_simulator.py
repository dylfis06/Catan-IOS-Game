"""Select an installed iPhone advertised as an eligible ARM64 destination by selected Xcode.

simctl devices have no reliable architecture field: the architecture belongs to the
Xcode destination/runtime. Intersect both inventories rather than guessing from a
device model, a runtime's version, or the host's CPU alone.
"""
import json
import re
import sys
from pathlib import Path


def version(value):
    if not re.fullmatch(r'\d+(?:\.\d+){0,2}', value):
        return ()
    parts = tuple(int(part) for part in value.split('.'))
    return parts + (0,) * (3 - len(parts))


def arm64_destinations(output):
    marker = 'Available destinations for'
    if marker not in output:
        raise ValueError('Xcode did not report an Available destinations section; inspect simulator-destinations.log.')
    available = output.split(marker, 1)[1].split('Ineligible destinations', 1)[0]
    eligible = set()
    for record in re.findall(r'\{([^{}]+)\}', available):
        fields = dict(re.findall(r'(?:^|,)\s*(\w+)\s*:\s*([^,}]+)', record))
        fields = {key: value.strip() for key, value in fields.items()}
        if fields.get('platform') == 'iOS Simulator' and fields.get('arch') == 'arm64':
            udid = fields.get('id', '')
            if re.fullmatch(r'[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}', udid):
                eligible.add(udid.upper())
    return eligible


def select_simulator(devices, runtimes, destinations):
    eligible = arm64_destinations(destinations)
    runtime_by_id = {r['identifier']: r for r in runtimes['runtimes']}
    choices = []
    for identifier, entries in devices['devices'].items():
        runtime = runtime_by_id.get(identifier)
        if not runtime or not identifier.startswith('com.apple.CoreSimulator.SimRuntime.iOS-'):
            continue
        runtime_version = version(runtime.get('version', ''))
        if not runtime.get('isAvailable') or runtime_version < (17, 0, 0):
            continue
        architectures = runtime.get('supportedArchitectures')
        if architectures is not None and 'arm64' not in architectures:
            continue
        for device in entries:
            udid = device.get('udid', '').upper()
            if device.get('isAvailable') and device.get('name', '').startswith('iPhone') and udid in eligible:
                choices.append((runtime_version, device.get('state') == 'Booted', udid, device['name']))
    if not choices:
        raise ValueError('No installed iOS 17+ iPhone is an eligible ARM64 destination for the selected Xcode. '
                         'Inspect simulator-destinations.log, simulators.json and runtimes.json; '
                         'install a compatible runtime or select the matching Xcode. No x86_64 fallback is used.')
    return max(choices)


def select_second_size(devices, runtimes, destinations, primary):
    """Use a different display class, retaining all existing Xcode/ARM64 eligibility checks."""
    primary_large = any(word in primary[3] for word in ('Max', 'Plus'))
    filtered = {'devices': {runtime: [device for device in entries
        if any(word in device.get('name', '') for word in ('Max', 'Plus')) != primary_large]
        for runtime, entries in devices['devices'].items()}}
    try:
        return select_simulator(filtered, runtimes, destinations)
    except ValueError as error:
        raise ValueError('A second ARM64 iPhone display size is required (standard/SE and Plus/Max). '
                         'Install an eligible second iPhone simulator; no size test is silently skipped.') from error


def main():
    try:
        devices = json.loads(Path('simulators.json').read_text())
        runtimes = json.loads(Path('runtimes.json').read_text())
        destinations = Path('simulator-destinations.log').read_text()
        selected = select_simulator(devices, runtimes, destinations)
        secondary = select_second_size(devices, runtimes, destinations, selected) if '--two-sizes' in sys.argv else None
    except (ValueError, KeyError, OSError) as error:
        print(f'Simulator selection failed: {error}', file=sys.stderr)
        return 1
    runtime, _, udid, name = selected
    print(f'Selected {name}, iOS {".".join(map(str, runtime))}, arch=arm64, id={udid}', file=sys.stderr)
    # stdout is redirected to GITHUB_ENV; keep diagnostics on stderr.
    print(f'SIMULATOR_ID={udid}')
    if secondary:
        print(f'Second display size: {secondary[3]}, arm64, {secondary[2]}', file=sys.stderr)
        print(f'SIMULATOR_SECOND_ID={secondary[2]}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
