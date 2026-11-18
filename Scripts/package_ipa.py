"""Validate an unsigned arm64 iOS device app and package Payload/Hexfrontier.app.

Standard library only. No signing, provisioning, Apple credentials or IPA export service.
The Mach-O platform check rejects ARM64 simulator binaries, not just Intel binaries.
"""
import argparse
import json
import os
from pathlib import Path
import plistlib
import stat
import struct
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]


def validate_device_executable(binary):
    if len(binary) < 32:
        raise ValueError('Executable is missing its Mach-O header.')
    magic, cpu, _, filetype, commands, command_bytes, _, _ = struct.unpack_from('<8I', binary)
    if magic != 0xFEEDFACF or cpu != 0x0100000C or filetype != 2:
        raise ValueError('Expected a thin arm64 Mach-O executable from the iphoneos build.')
    end = 32 + command_bytes
    if end > len(binary):
        raise ValueError('Truncated Mach-O load commands.')
    offset = 32
    platforms = []
    for _ in range(commands):
        if offset + 8 > end:
            raise ValueError('Truncated Mach-O load command.')
        command, size = struct.unpack_from('<2I', binary, offset)
        if size < 8 or offset + size > end:
            raise ValueError('Invalid Mach-O load command size.')
        if command == 0x32:  # LC_BUILD_VERSION; PLATFORM_IOS = 2, IOSSIMULATOR = 7
            if size < 24:
                raise ValueError('Truncated LC_BUILD_VERSION.')
            platforms.append(struct.unpack_from('<I', binary, offset + 8)[0])
        if command == 0x1D:  # LC_CODE_SIGNATURE
            raise ValueError('Executable is already signed; build with CODE_SIGNING_ALLOWED=NO.')
        offset += size
    if offset != end or platforms != [2]:
        raise ValueError('Executable must target physical iOS (LC_BUILD_VERSION platform 2), not a simulator.')


def validate_app(app, expected_identifier):
    app = Path(app)
    if not app.is_dir() or app.name != 'Hexfrontier.app':
        raise ValueError('Expected the device build directory Hexfrontier.app.')
    info = plistlib.loads((app / 'Info.plist').read_bytes())
    if info.get('CFBundleIdentifier') != expected_identifier:
        raise ValueError('Bundle identifier differs from Config/AppIdentity.json; refusing an update with a different identity.')
    if info.get('CFBundlePackageType') != 'APPL':
        raise ValueError('The bundle is not an iOS application.')
    if info.get('DTPlatformName') != 'iphoneos' or info.get('CFBundleSupportedPlatforms') != ['iPhoneOS']:
        raise ValueError('Info.plist does not identify a physical iPhoneOS build.')
    executable = info.get('CFBundleExecutable', '')
    if not executable or '/' in executable or '\\' in executable or executable in ('.', '..'):
        raise ValueError('Invalid app executable name.')
    if (app / 'embedded.mobileprovision').exists() or (app / '_CodeSignature').exists():
        raise ValueError('Expected an unsigned app without a provisioning profile or signature directory.')
    validate_device_executable((app / executable).read_bytes())
    return info


def package_ipa(app, output, expected_identifier):
    app, output = Path(app).resolve(), Path(output).resolve()
    info = validate_app(app, expected_identifier)
    if output.is_relative_to(app):
        raise ValueError('IPA output must be outside the app bundle.')
    output.parent.mkdir(parents=True, exist_ok=True)
    descriptor, temporary = tempfile.mkstemp(suffix='.ipa', dir=output.parent)
    os.close(descriptor)
    try:
        with zipfile.ZipFile(temporary, 'w', compression=zipfile.ZIP_DEFLATED) as archive:
            # POSIX metadata matters: the executable must remain executable after extraction.
            for path in sorted(app.rglob('*')):
                name = 'Payload/Hexfrontier.app/' + path.relative_to(app).as_posix()
                if path.is_symlink():
                    if not path.resolve().is_relative_to(app):
                        raise ValueError(f'Symlink escapes app bundle: {path.name}')
                    entry = zipfile.ZipInfo(name)
                    entry.create_system = 3
                    entry.external_attr = (stat.S_IFLNK | 0o777) << 16
                    archive.writestr(entry, os.readlink(path).encode('utf-8'))
                elif path.is_file():
                    entry = zipfile.ZipInfo.from_file(path, name)
                    entry.create_system = 3
                    mode = stat.S_IMODE(path.stat().st_mode)
                    if path == app / info['CFBundleExecutable']:
                        mode = 0o755
                    entry.external_attr = (stat.S_IFREG | mode) << 16
                    entry.compress_type = zipfile.ZIP_DEFLATED
                    archive.writestr(entry, path.read_bytes())
                elif path.is_dir():
                    entry = zipfile.ZipInfo(name + '/')
                    entry.create_system = 3
                    entry.external_attr = ((stat.S_IFDIR | 0o755) << 16) | 0x10
                    archive.writestr(entry, b'')
        with zipfile.ZipFile(temporary) as archive:
            if archive.testzip() is not None:
                raise ValueError('IPA archive CRC validation failed.')
            required = {'Payload/Hexfrontier.app/Info.plist', 'Payload/Hexfrontier.app/' + info['CFBundleExecutable']}
            if not required.issubset(archive.namelist()):
                raise ValueError('IPA Payload structure is incomplete.')
            if not all(name.startswith('Payload/Hexfrontier.app/') for name in archive.namelist()):
                raise ValueError('Unexpected archive contents outside the app Payload.')
        os.replace(temporary, output)
    finally:
        Path(temporary).unlink(missing_ok=True)
    return info


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--app', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    identity = json.loads((ROOT / 'Config/AppIdentity.json').read_text())['bundleIdentifier']
    try:
        info = package_ipa(args.app, args.output, identity)
    except (OSError, ValueError, plistlib.InvalidFileException, zipfile.BadZipFile) as error:
        parser.exit(1, f'IPA packaging failed: {error}\n')
    print(f'Validated unsigned arm64 iphoneos app: {identity}, build {info.get("CFBundleVersion", "unknown")}')
    print(f'Created {args.output} with Payload/Hexfrontier.app; local signing is still required.')


if __name__ == '__main__':
    main()
