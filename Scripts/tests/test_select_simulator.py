import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('select_simulator', Path(__file__).resolve().parents[1] / 'select_simulator.py')
selector = importlib.util.module_from_spec(spec)
spec.loader.exec_module(selector)

PHONE = '11111111-1111-1111-1111-111111111111'
NEWER = '22222222-2222-2222-2222-222222222222'
OTHER = '33333333-3333-3333-3333-333333333333'
RUNTIME = 'com.apple.CoreSimulator.SimRuntime.iOS-18-5'


def destination(udid=PHONE, arch='arm64'):
    return f'{{ platform:iOS Simulator, arch:{arch}, id:{udid}, OS:18.5, name:iPhone 16 }}'


class SimulatorSelectionTests(unittest.TestCase):
    def setUp(self):
        self.devices = {'devices': {RUNTIME: [dict(udid=PHONE, name='iPhone 16', isAvailable=True, state='Shutdown')]}}
        self.runtimes = {'runtimes': [dict(identifier=RUNTIME, version='18.5', isAvailable=True)]}
        self.heading = 'Available destinations for the "Hexfrontier" scheme:\n'

    def select(self, output):
        return selector.select_simulator(self.devices, self.runtimes, self.heading + output)

    def test_second_display_size_preserves_arm64_eligibility(self):
        self.devices['devices'][RUNTIME].append(dict(udid=OTHER, name='iPhone 16 Pro Max', isAvailable=True))
        output = self.heading + destination() + '\n' + destination(OTHER)
        primary = selector.select_simulator(self.devices, self.runtimes, output)
        second = selector.select_second_size(self.devices, self.runtimes, output, primary)
        self.assertNotEqual(primary[2], second[2])
        self.assertNotEqual('Max' in primary[3], 'Max' in second[3])

    def test_missing_second_size_fails_clearly(self):
        output = self.heading + destination()
        primary = selector.select_simulator(self.devices, self.runtimes, output)
        with self.assertRaisesRegex(ValueError, 'second ARM64 iPhone display size'):
            selector.select_second_size(self.devices, self.runtimes, output, primary)

    def test_dual_architecture_uuid_uses_arm64_entry(self):
        self.assertEqual(self.select(destination(arch='x86_64') + '\n' + destination())[2], PHONE)

    def test_x86_only_fails_instead_of_falling_back(self):
        with self.assertRaisesRegex(ValueError, 'No installed.*ARM64'):
            self.select(destination(arch='x86_64'))

    def test_newer_installed_but_xcode_ineligible_runtime_is_not_chosen(self):
        identifier = 'com.apple.CoreSimulator.SimRuntime.iOS-26-0'
        self.devices['devices'][identifier] = [dict(udid=NEWER, name='iPhone 17', isAvailable=True)]
        self.runtimes['runtimes'].append(dict(identifier=identifier, version='26.0', isAvailable=True))
        output = destination() + '\nIneligible destinations for the "Hexfrontier" scheme:\n' + destination(NEWER)
        self.assertEqual(self.select(output)[2], PHONE)

    def test_missing_runtime_or_unavailable_device_is_rejected(self):
        self.runtimes['runtimes'] = []
        with self.assertRaises(ValueError):
            self.select(destination())
        self.setUp()
        self.devices['devices'][RUNTIME][0]['isAvailable'] = False
        with self.assertRaises(ValueError):
            self.select(destination())

    def test_unavailable_runtime_is_rejected(self):
        self.runtimes['runtimes'][0]['isAvailable'] = False
        with self.assertRaises(ValueError):
            self.select(destination())

    def test_explicit_x86_runtime_is_rejected(self):
        self.runtimes['runtimes'][0]['supportedArchitectures'] = ['x86_64']
        with self.assertRaises(ValueError):
            self.select(destination())

    def test_ipad_and_placeholder_are_not_selected(self):
        self.devices['devices'][RUNTIME][0]['name'] = 'iPad Pro'
        with self.assertRaises(ValueError):
            self.select(destination() + '\n{ platform:iOS Simulator, id:placeholder, name:Any iOS Simulator Device }')

    def test_below_deployment_target_is_rejected(self):
        self.runtimes['runtimes'][0]['version'] = '16.4'
        with self.assertRaises(ValueError):
            self.select(destination())

    def test_latest_eligible_runtime_then_booted_device_are_preferred(self):
        self.devices['devices'][RUNTIME].append(dict(udid=OTHER, name='iPhone 16 Pro', isAvailable=True, state='Booted'))
        self.assertEqual(self.select(destination() + '\n' + destination(OTHER))[2], OTHER)
        identifier = 'com.apple.CoreSimulator.SimRuntime.iOS-18-6'
        self.devices['devices'][identifier] = [dict(udid=NEWER, name='iPhone 16', isAvailable=True, state='Shutdown')]
        self.runtimes['runtimes'].append(dict(identifier=identifier, version='18.6', isAvailable=True, supportedArchitectures=['arm64']))
        self.assertEqual(self.select(destination() + '\n' + destination(OTHER) + '\n' + destination(NEWER))[2], NEWER)

    def test_missing_xcode_available_section_fails_clearly(self):
        with self.assertRaisesRegex(ValueError, 'Available destinations section'):
            selector.arm64_destinations('xcodebuild: error: Scheme not found')


if __name__ == '__main__':
    unittest.main()
