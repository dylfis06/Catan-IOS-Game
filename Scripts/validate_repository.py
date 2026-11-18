"""Windows-friendly structural checks. These do not replace swift test or xcodebuild."""
from pathlib import Path
import json
import re
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '.validation-tools'))
passed = 0
def check(condition, message):
    global passed
    if not condition:
        raise AssertionError(message)
    passed += 1

core = list((ROOT / 'Sources').rglob('*.swift'))
for file in core:
    imports = re.findall(r'^import (\w+)', file.read_text(), re.M)
    check(not set(imports) & {'SwiftUI', 'SpriteKit', 'UIKit', 'AppKit', 'GameplayKit'}, f'Apple UI dependency in {file}')
project = (ROOT / 'Hexfrontier.xcodeproj/project.pbxproj').read_text()
ids = re.findall(r'^  ([A-F0-9]{24}) =', project, re.M)
check(len(ids) == len(set(ids)), 'Duplicate project object identifiers')
for reference in re.findall(r'\b[A-F0-9]{24}\b', project):
    check(reference in ids, f'Unresolved project identifier {reference}')
for file in (ROOT / 'Hexfrontier').rglob('*.swift'):
    check(file.relative_to(ROOT).as_posix() in project, f'Missing Xcode source {file}')
scheme = ET.parse(ROOT / 'Hexfrontier.xcodeproj/xcshareddata/xcschemes/Hexfrontier.xcscheme')
for reference in scheme.findall('.//BuildableReference'):
    check(reference.attrib['BlueprintIdentifier'] in ids, 'Unresolved scheme target')
check('CODE_SIGNING_ALLOWED=NO' in (ROOT / '.github/workflows/ci.yml').read_text(), 'CI requires signing')
check('case .victoryPoint' in (ROOT / 'Sources/HexfrontierCore/GameEngine.swift').read_text(), 'Missing development-card branch')
for file in (ROOT / 'Hexfrontier/Assets.xcassets').rglob('Contents.json'):
    value = json.loads(file.read_text())
    for image in value.get('images', []):
        if 'filename' in image:
            check((file.parent / image['filename']).exists(), 'Missing app icon image')

# Independent integer-lattice audit of the geometric construction, not execution of Swift.
coords = [(q,r) for r in range(-2,3) for q in range(-2,3) if max(abs(q),abs(r),abs(q+r)) <= 2]
vertices, edges = set(), {}
corners = [(1,1),(0,2),(-1,1),(-1,-1),(0,-2),(1,-1)]
for h,(q,r) in enumerate(coords):
    vs = [(2*q+r+dx,3*r+dy) for dx,dy in corners]
    vertices.update(vs)
    for i in range(6):
        edge = tuple(sorted((vs[i],vs[(i+1)%6])))
        edges.setdefault(edge,[]).append(h)
check(len(vertices)==54 and len(edges)==72, 'Lattice topology does not match base island')
coastal = [e for e, hs in edges.items() if len(hs)==1]
check(len(coastal)==30, 'Incorrect coastline')
coast, v, previous = [], coastal[0][0], None
for _ in range(30):
    edge = next(e for e in coastal if v in e and e != previous)
    coast.append(edge)
    v = next(p for p in edge if p != v)
    previous = edge
for offset in range(30):
    pairs = [coast[(p+offset)%30] for p in [0,3,6,10,13,16,20,23,26]]
    check(len(set(p for pair in pairs for p in pair))==18, 'Overlapping harbor endpoints')
directions = [(0,1),(-1,1),(-1,0),(0,-1),(1,-1),(1,0)]
sequence = [5,2,6,3,8,10,9,12,11,4,8,10,9,4,5,6,3,11]
for rotation in range(6):
    spiral=[]
    for radius in [2,1]:
        q,r=radius,-radius
        for dq,dr in directions:
            for _ in range(radius):
                a,b=q,r
                for _ in range(rotation): a,b=-b,a+b
                spiral.append((a,b));q+=dq;r+=dr
    spiral.append((0,0))
    check(set(spiral)==set(coords), 'Spiral does not visit all hexes')
    for desert in coords:
        tokens=dict(zip([c for c in spiral if c!=desert],sequence))
        reds=[c for c,n in tokens.items() if n in (6,8)]
        for a in reds:
            check(all(a==b or max(abs(a[0]-b[0]),abs(a[1]-b[1]),abs(sum(a)-sum(b)))>1 for b in reds), 'Adjacent red tokens')
try:
    from tree_sitter import Language, Parser
    import tree_sitter_swift
    parser = Parser(Language(tree_sitter_swift.language()))
    files = [ROOT / 'Package.swift'] + list((ROOT / 'Sources').rglob('*.swift')) + list((ROOT / 'Tests').rglob('*.swift')) + list((ROOT / 'Hexfrontier').rglob('*.swift')) + list((ROOT / 'HexfrontierUITests').rglob('*.swift'))
    for file in files:
        data=file.read_bytes()
        tree=parser.parse(data)
        def inspect(node):
            check(node.type!='ERROR' and not node.is_missing, f'Swift syntax error: {file}:{node.start_point}: {data[node.start_byte:node.end_byte][:160]}')
            for child in node.children: inspect(child)
        inspect(tree.root_node)
    print(f'Swift grammar parsing: {len(files)} files passed (not compiler type checking).')
except ImportError:
    print('Optional Swift grammar parser unavailable. Install tree-sitter and tree-sitter-swift to enable it.')
try:
    import yaml
    workflow=yaml.safe_load((ROOT / '.github/workflows/ci.yml').read_text())
    check('ios' in workflow['jobs'] and 'core-linux' in workflow['jobs'], 'Missing CI jobs')
except ImportError:
    print('Optional YAML parser unavailable.')
print(f'PASS: {passed} structural and grammar assertions. No Swift compilation, XCTest, simulation, or iOS runtime result is implied.')
