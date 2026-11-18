"""Deterministically regenerate the checked-in Xcode project. Python standard library only."""
from pathlib import Path
import hashlib
import json
import struct
import zlib

ROOT = Path(__file__).resolve().parents[1]
BUNDLE_ID = json.loads((ROOT / 'Config' / 'AppIdentity.json').read_text())['bundleIdentifier']
def uid(label):
    return hashlib.sha256(label.encode()).hexdigest()[:24].upper()
def quote(value):
    return json.dumps(str(value))
objects = {}
def add(label, text):
    key = uid(label)
    objects[key] = text
    return key
def arr(values):
    return '(' + ', '.join(values) + (',' if values else '') + ')'

project = uid('project')
app = uid('app-target')
tests = uid('ui-target')
app_product = add('app-product', 'isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Hexfrontier.app; sourceTree = BUILT_PRODUCTS_DIR;')
test_product = add('test-product', 'isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = HexfrontierUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR;')
sources, test_sources, references = [], [], []
for file in sorted(list((ROOT / 'Hexfrontier').rglob('*.swift')) + list((ROOT / 'HexfrontierUITests').rglob('*.swift'))):
    relative = file.relative_to(ROOT).as_posix()
    ref = add(relative, f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {quote(relative)}; sourceTree = "<group>";')
    build = add(relative + ':build', f'isa = PBXBuildFile; fileRef = {ref};')
    references.append(ref)
    (test_sources if relative.startswith('HexfrontierUITests/') else sources).append(build)
asset = add('assets', 'isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Hexfrontier/Assets.xcassets; sourceTree = "<group>";')
references.append(asset)
asset_build = add('asset-build', f'isa = PBXBuildFile; fileRef = {asset};')
package = add('local-package', 'isa = XCLocalSwiftPackageReference; relativePath = .;')
core = add('core-product', f'isa = XCSwiftPackageProductDependency; package = {package}; productName = HexfrontierCore;')
core_build = add('core-build', f'isa = PBXBuildFile; productRef = {core};')
def phase(name, kind, files):
    return add(name, f'isa = {kind}; buildActionMask = 2147483647; files = {arr(files)}; runOnlyForDeploymentPostprocessing = 0;')
app_phases = [phase('app-sources', 'PBXSourcesBuildPhase', sources), phase('app-frameworks', 'PBXFrameworksBuildPhase', [core_build]), phase('app-resources', 'PBXResourcesBuildPhase', [asset_build])]
test_phases = [phase('ui-sources', 'PBXSourcesBuildPhase', test_sources), phase('ui-frameworks', 'PBXFrameworksBuildPhase', []), phase('ui-resources', 'PBXResourcesBuildPhase', [])]
proxy = add('proxy', f'isa = PBXContainerItemProxy; containerPortal = {project}; proxyType = 1; remoteGlobalIDString = {app}; remoteInfo = Hexfrontier;')
dependency = add('dependency', f'isa = PBXTargetDependency; target = {app}; targetProxy = {proxy};')
def configurations(name, common):
    configs = []
    for mode in ['Debug', 'Release']:
        settings = dict(common)
        settings['SWIFT_OPTIMIZATION_LEVEL'] = '-Onone' if mode == 'Debug' else '-O'
        settings['DEBUG_INFORMATION_FORMAT'] = 'dwarf' if mode == 'Debug' else 'dwarf-with-dsym'
        if mode == 'Debug':
            settings['ENABLE_TESTABILITY'] = 'YES'
            settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = 'DEBUG $(inherited)'
        body = ' '.join(f'{k} = {quote(v)};' for k, v in settings.items())
        configs.append(add(f'{name}:{mode}', f'isa = XCBuildConfiguration; buildSettings = {{ {body} }}; name = {mode};'))
    return add(f'{name}:config-list', f'isa = XCConfigurationList; buildConfigurations = {arr(configs)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
base = {'SWIFT_VERSION': '5.0', 'IPHONEOS_DEPLOYMENT_TARGET': '17.0', 'CLANG_ENABLE_MODULES': 'YES', 'SDKROOT': 'iphoneos', 'TARGETED_DEVICE_FAMILY': '1,2', 'CODE_SIGN_STYLE': 'Automatic'}
project_config = configurations('project', base)
app_config = configurations('app', {
    'PRODUCT_BUNDLE_IDENTIFIER': BUNDLE_ID, 'PRODUCT_NAME': '$(TARGET_NAME)',
    'GENERATE_INFOPLIST_FILE': 'YES', 'MARKETING_VERSION': '0.1.0', 'CURRENT_PROJECT_VERSION': '1',
    'INFOPLIST_KEY_CFBundleDisplayName': 'Hexfrontier',
    'INFOPLIST_KEY_UILaunchScreen_Generation': 'YES',
    'INFOPLIST_KEY_UIApplicationSceneManifest_Generation': 'YES',
    'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone': 'UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight',
    'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad': 'UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight',
    'ASSETCATALOG_COMPILER_APPICON_NAME': 'AppIcon', 'SUPPORTED_PLATFORMS': 'iphoneos iphonesimulator',
    'SUPPORTS_MACCATALYST': 'NO', 'LD_RUNPATH_SEARCH_PATHS': '$(inherited) @executable_path/Frameworks'
})
test_config = configurations('ui', {'PRODUCT_BUNDLE_IDENTIFIER': BUNDLE_ID + '.uitests', 'PRODUCT_NAME': '$(TARGET_NAME)', 'GENERATE_INFOPLIST_FILE': 'YES', 'TEST_TARGET_NAME': 'Hexfrontier', 'SUPPORTED_PLATFORMS': 'iphoneos iphonesimulator', 'LD_RUNPATH_SEARCH_PATHS': '$(inherited) @executable_path/Frameworks @loader_path/Frameworks'})
add('app-target', f'isa = PBXNativeTarget; buildConfigurationList = {app_config}; buildPhases = {arr(app_phases)}; buildRules = (); dependencies = (); name = Hexfrontier; packageProductDependencies = ({core},); productName = Hexfrontier; productReference = {app_product}; productType = "com.apple.product-type.application";')
add('ui-target', f'isa = PBXNativeTarget; buildConfigurationList = {test_config}; buildPhases = {arr(test_phases)}; buildRules = (); dependencies = ({dependency},); name = HexfrontierUITests; productName = HexfrontierUITests; productReference = {test_product}; productType = "com.apple.product-type.bundle.ui-testing";')
products = add('products', f'isa = PBXGroup; children = ({app_product}, {test_product},); name = Products; sourceTree = "<group>";')
group = add('root-group', f'isa = PBXGroup; children = {arr(references + [products])}; sourceTree = "<group>";')
add('project', f'isa = PBXProject; attributes = {{ BuildIndependentTargetsInParallel = YES; LastUpgradeCheck = 1600; TargetAttributes = {{ {app} = {{ CreatedOnToolsVersion = 16.0; }}; {tests} = {{ CreatedOnToolsVersion = 16.0; TestTargetID = {app}; }}; }}; }}; buildConfigurationList = {project_config}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en, Base,); mainGroup = {group}; productRefGroup = {products}; projectDirPath = ""; projectRoot = ""; packageReferences = ({package},); targets = ({app}, {tests},);')
folder = ROOT / 'Hexfrontier.xcodeproj'
folder.mkdir(exist_ok=True)
content = '// !$*UTF8*$!\n{\n archiveVersion = 1;\n classes = {};\n objectVersion = 56;\n objects = {\n'
content += ''.join(f'  {key} = {{ {body} }};\n' for key, body in sorted(objects.items()))
content += f' }};\n rootObject = {project};\n}}\n'
(folder / 'project.pbxproj').write_text(content, encoding='utf-8', newline='\n')
schemes = folder / 'xcshareddata' / 'xcschemes'
schemes.mkdir(parents=True, exist_ok=True)
def buildref(identifier, name, product):
    return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{identifier}" BuildableName="{product}" BlueprintName="{name}" ReferencedContainer="container:Hexfrontier.xcodeproj"/>'
scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
 <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{buildref(app, 'Hexfrontier', 'Hexfrontier.app')}</BuildActionEntry></BuildActionEntries></BuildAction>
 <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{buildref(tests, 'HexfrontierUITests', 'HexfrontierUITests.xctest')}</TestableReference></Testables></TestAction>
 <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildref(app, 'Hexfrontier', 'Hexfrontier.app')}</BuildableProductRunnable></LaunchAction>
 <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildref(app, 'Hexfrontier', 'Hexfrontier.app')}</BuildableProductRunnable></ProfileAction>
 <AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
'''
(schemes / 'Hexfrontier.xcscheme').write_text(scheme, encoding='utf-8', newline='\n')

# Original geometric app icon, with no external artwork or dependencies.
assets = ROOT / 'Hexfrontier' / 'Assets.xcassets'
(assets / 'Contents.json').write_text(json.dumps({'info': {'author': 'xcode', 'version': 1}}, indent=2))
icon = assets / 'AppIcon.appiconset'
icon.mkdir(exist_ok=True)
(icon / 'Contents.json').write_text(json.dumps({'images': [{'filename': 'AppIcon.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'}], 'info': {'author': 'xcode', 'version': 1}}, indent=2))
raw = bytearray()
for y in range(1024):
    raw.append(0)
    for x in range(1024):
        dx, dy = abs(x-512), abs(y-512)
        inside = dx < 345 and dy < 395 and dy + dx * 0.577 < 395
        inner = dx < 317 and dy < 362 and dy + dx * 0.577 < 362
        color = (12, 37 + y//80, 48 + y//70)
        if inside: color = (226, 182, 105)
        if inner: color = (34, 76 + y//55, 77)
        mountain = 260 < y < 720 and abs(x-480) < (y-260)*0.65
        mountain2 = 390 < y < 720 and abs(x-680) < (y-390)*0.55
        if inner and (mountain or mountain2): color = (239, 221, 176) if x < 480 else (177, 164, 131)
        if inner and 735 < y < 753 and 330 < x < 695: color = (226,182,105)
        raw.extend(color)
def chunk(kind, data):
    return struct.pack('>I',len(data)) + kind + data + struct.pack('>I',zlib.crc32(kind+data))
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR',struct.pack('>IIBBBBB',1024,1024,8,2,0,0,0)) + chunk(b'IDAT',zlib.compress(bytes(raw),9)) + chunk(b'IEND',b'')
(icon / 'AppIcon.png').write_bytes(png)
print(f'Generated {folder.name}: {len(sources)} app source files, {len(test_sources)} UI test source files; local Swift package linked.')
