import importlib.util
import json
from pathlib import Path
import plistlib
import stat
import struct
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('package_ipa', ROOT / 'Scripts/package_ipa.py')
packager = importlib.util.module_from_spec(spec)
spec.loader.exec_module(packager)
IDENTITY = json.loads((ROOT / 'Config/AppIdentity.json').read_text())['bundleIdentifier']


def macho(platform=2, cpu=0x0100000C, signed=False):
    commands = struct.pack('<6I', 0x32, 24, platform, 0x110000, 0x120000, 0)
    if signed:
        commands += struct.pack('<4I', 0x1D, 16, 0, 0)
    return struct.pack('<8I', 0xFEEDFACF, cpu, 0, 2, 2 if signed else 1, len(commands), 0, 0) + commands


class IPAPackagingTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.app = self.root / 'Hexfrontier.app'
        self.app.mkdir()
        self.output = self.root / 'dist/Hexfrontier-Unsigned.ipa'
        self.info = dict(CFBundleIdentifier=IDENTITY, CFBundlePackageType='APPL',
                         CFBundleExecutable='Hexfrontier', CFBundleVersion='42',
                         DTPlatformName='iphoneos', CFBundleSupportedPlatforms=['iPhoneOS'])
        self.write_info()
        (self.app / 'Hexfrontier').write_bytes(macho())

    def write_info(self):
        (self.app / 'Info.plist').write_bytes(plistlib.dumps(self.info, fmt=plistlib.FMT_BINARY))

    def package(self):
        return packager.package_ipa(self.app, self.output, IDENTITY)

    def test_payload_assets_and_executable_permissions(self):
        (self.app / 'Assets.car').write_bytes(b'test asset')
        (self.app / 'Resources').mkdir()
        (self.app / 'Resources/data.json').write_text('{}')
        self.package()
        with zipfile.ZipFile(self.output) as archive:
            self.assertIsNone(archive.testzip())
            self.assertEqual(archive.read('Payload/Hexfrontier.app/Assets.car'), b'test asset')
            self.assertIn('Payload/Hexfrontier.app/Resources/data.json', archive.namelist())
            executable = archive.getinfo('Payload/Hexfrontier.app/Hexfrontier')
            self.assertEqual(executable.create_system, 3)
            self.assertEqual(stat.S_IMODE(executable.external_attr >> 16), 0o755)
            self.assertEqual(plistlib.loads(archive.read('Payload/Hexfrontier.app/Info.plist'))['CFBundleIdentifier'], IDENTITY)

    def test_arm64_simulator_binary_rejected_even_with_device_plist(self):
        (self.app / 'Hexfrontier').write_bytes(macho(platform=7))
        with self.assertRaisesRegex(ValueError, 'physical iOS'):
            self.package()
        self.assertFalse(self.output.exists())

    def test_intel_binary_rejected(self):
        (self.app / 'Hexfrontier').write_bytes(macho(cpu=0x01000007))
        with self.assertRaisesRegex(ValueError, 'arm64'):
            self.package()

    def test_simulator_plist_rejected(self):
        self.info.update(DTPlatformName='iphonesimulator', CFBundleSupportedPlatforms=['iPhoneSimulator'])
        self.write_info()
        with self.assertRaisesRegex(ValueError, 'iPhoneOS'):
            self.package()

    def test_changed_identity_preserves_existing_output(self):
        self.output.parent.mkdir()
        self.output.write_bytes(b'previous artifact')
        self.info['CFBundleIdentifier'] = 'com.somewhere.else'
        self.write_info()
        with self.assertRaisesRegex(ValueError, 'identifier'):
            self.package()
        self.assertEqual(self.output.read_bytes(), b'previous artifact')

    def test_missing_executable_rejected(self):
        (self.app / 'Hexfrontier').unlink()
        with self.assertRaises(OSError):
            self.package()

    def test_truncated_or_invalid_load_commands_rejected(self):
        for binary in [b'invalid', macho()[:-4], macho()[:32] + struct.pack('<2I', 0x32, 0) + b'\0' * 16]:
            with self.subTest(binary=binary), self.assertRaises(ValueError):
                packager.validate_device_executable(binary)

    def test_signed_executable_or_provisioned_bundle_rejected(self):
        (self.app / 'Hexfrontier').write_bytes(macho(signed=True))
        with self.assertRaisesRegex(ValueError, 'already signed'):
            self.package()
        (self.app / 'Hexfrontier').write_bytes(macho())
        (self.app / 'embedded.mobileprovision').write_bytes(b'profile')
        with self.assertRaisesRegex(ValueError, 'unsigned app'):
            self.package()

    def test_invalid_executable_path_rejected(self):
        self.info['CFBundleExecutable'] = '../outside'
        self.write_info()
        with self.assertRaisesRegex(ValueError, 'executable name'):
            self.package()

    def test_output_inside_app_rejected(self):
        with self.assertRaisesRegex(ValueError, 'outside the app'):
            packager.package_ipa(self.app, self.app / 'bad.ipa', IDENTITY)

    def test_generated_project_uses_central_identity(self):
        project = (ROOT / 'Hexfrontier.xcodeproj/project.pbxproj').read_text()
        self.assertEqual(project.count(f'PRODUCT_BUNDLE_IDENTIFIER = "{IDENTITY}";'), 2)
        self.assertEqual(project.count(f'PRODUCT_BUNDLE_IDENTIFIER = "{IDENTITY}.uitests";'), 2)
        self.assertNotIn('com.hexfrontier.game', project)


if __name__ == '__main__':
    unittest.main()
