"""Original simple inventory vectors and richer, hex-clipped terrain. Standard library only."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / 'Hexfrontier/Assets.xcassets'


def asset(name, artwork, width, height):
    directory = ASSETS / (name + '.imageset')
    directory.mkdir(exist_ok=True)
    filename = name + '.svg'
    # Replace the previous illustration, keeping the public asset name stable.
    for old in directory.glob('*.svg'):
        if old.name != filename:
            old.unlink()
    (directory / filename).write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
        f'viewBox="0 0 {width} {height}">{artwork}</svg>\n', encoding='utf-8', newline='\n')
    (directory / 'Contents.json').write_text(json.dumps({
        'images': [{'filename': filename, 'idiom': 'universal'}],
        'info': {'author': 'xcode', 'version': 1},
        'properties': {'preserves-vector-representation': True}
    }, indent=2) + '\n', encoding='utf-8', newline='\n')


def icons():
    # Two logs below, one above. Each has one cut end and a single growth ring.
    logs = ''
    for x, y in [(15, 42), (38, 42), (27, 24)]:
        logs += f'<g id="log-{x}-{y}"><path d="M{x-9} {y}v-8l12-8 10 8v8l-12 8z" fill="#885032"/>'
        logs += f'<path d="m{x-9} {y-8} 12-8 10 8-12 8z" fill="#ab7041"/>'
        logs += f'<ellipse cx="{x}" cy="{y}" rx="10" ry="9" fill="#dfb77c"/><path d="M{x+4} {y-3}a5 5 0 1 0 0 6" fill="none" stroke="#986137" stroke-width="2"/></g>'
    bricks = ''
    for x, y in [(3, 36), (27, 36), (15, 21)]:
        bricks += f'<g><path d="m{x} {y} 13-7 22 5-13 8z" fill="#e6a071"/><path d="M{x} {y}v12l22 6V{y+6}z" fill="#b95f46"/><path d="m{x+22} {y+6} 13-8v12l-13 8z" fill="#934b3d"/></g>'
    wool = '<path d="M11 43C1 39 4 26 13 25 10 14 23 10 30 16 36 6 49 12 49 22 62 22 64 38 54 43 57 53 42 57 35 51 26 58 14 54 13 47Z" fill="#e3dfd4"/><path d="M12 37C6 34 9 26 17 27 14 18 24 15 31 22 37 13 46 16 45 26 54 23 60 33 53 39 45 36 39 45 31 40 25 47 18 42 12 37Z" fill="#fffdf2" stroke="none"/>'
    wheat = '<path d="M31 57V10" fill="none" stroke="#a7782d" stroke-width="4"/><path d="M31 12Q22 6 31 3 40 6 31 12Z" fill="#f8cf64"/><g fill="#edbd4e"><path d="M30 26Q14 24 15 13 27 13 30 26ZM33 26Q49 24 48 13 36 13 33 26ZM30 39Q14 37 15 26 27 26 30 39ZM33 39Q49 37 48 26 36 26 33 39ZM30 51Q17 50 18 40 28 40 30 51ZM33 51Q46 50 45 40 35 40 33 51Z"/></g>'
    ore = '<g id="large-rock"><path d="M6 47 8 27 18 16 35 18 44 31 43 49 30 54 13 53Z" fill="#82939f"/><path d="M8 27 18 16 35 18 27 34 6 47Z" fill="#b4c1c8"/><path d="M27 34 44 31 43 49 30 54 13 53 6 47Z" fill="#637783"/></g><g id="small-rock"><path d="m40 51 3-14 10-2 8 10-4 9-12 3z" fill="#9cabb5"/><path d="m43 37 10-2 8 10-12 1-9 5z" fill="#c4cdd0"/></g>'
    for name, body in [('wood', logs), ('brick', bricks), ('wool', wool), ('wheat', wheat), ('ore', ore)]:
        asset('resource-' + name, '<g stroke="#463e36" stroke-width="2" stroke-linejoin="round" stroke-linecap="round">' + body + '</g>', 64, 64)


def terrain(name, base, content):
    clip = '<defs><clipPath id="hex"><path d="M92 0 184 53V159L92 212 0 159V53Z"/></clipPath></defs>'
    artwork = clip + f'<g clip-path="url(#hex)"><path d="M0 0H184V212H0Z" fill="{base}"/>' + content
    # Low-contrast central clearing under the opaque game token.
    artwork += '<ellipse cx="92" cy="106" rx="32" ry="30" fill="#e6d7a0" opacity=".12"/></g>'
    asset('terrain-' + name, artwork, 184, 212)


def terrains():
    trees = '<path d="M65 215Q103 163 74 115T110-5" fill="none" stroke="#9a9a60" stroke-width="13" opacity=".5"/>'
    for x, y, scale in [(33, 57, 1), (74, 45, .8), (124, 49, 1.1), (154, 81, .85), (30, 116, .9), (143, 133, 1.05), (47, 167, 1.05), (105, 172, 1), (147, 180, .7)]:
        trees += f'<g transform="translate({x} {y}) scale({scale})"><ellipse cx="8" cy="16" rx="19" ry="7" fill="#214c39" opacity=".35"/><path d="M-3 2H3V19H-3Z" fill="#785739"/><path d="M0-27-18 3H-10L-23 13H22L10 3H18Z" fill="#285c43"/><path d="M0-27-18 3H-10L-23 13H0Z" fill="#4c8250"/></g>'
    terrain('wood', '#729362', trees)
    hills = '<path d="M-15 88Q24 11 81 57T204 58V220H-10Z" fill="#c4835d"/><path d="M-16 124Q42 33 104 102T200 95V220H-10Z" fill="#ad684e"/><path d="M-10 149Q46 88 91 145T205 121V220H-10Z" fill="#cf9168"/><path d="M-10 180Q70 120 119 173T210 160V220H-10Z" fill="#b87452"/>'
    hills += '<g fill="none" stroke="#e1ac7b" stroke-width="4" opacity=".6"><path d="M6 92Q36 53 66 65M108 96Q136 82 170 97M19 160Q47 140 69 150M117 181Q145 166 169 177"/></g>'
    for x, y in [(37, 90), (148, 70), (22, 150), (131, 159), (86, 181)]:
        hills += f'<path d="m{x} {y} 3-5 8 1 4 6-12 2Z" fill="#8d6450"/>'
    terrain('brick', '#d29a73', hills)
    mountains = ''
    for x, y, scale in [(35, 75, .95), (103, 68, 1.2), (156, 100, 1), (38, 159, 1.15), (115, 165, 1.35)]:
        mountains += f'<g transform="translate({x} {y}) scale({scale})"><path d="m-33 24 34-68 40 71Z" fill="#576b72"/><path d="m-33 24 34-68-2 39 13 18Z" fill="#a1adb0"/><path d="m1-44-12 24 12-8 10 9Z" fill="#d2d8d2"/><path d="m12 13 6-16 14 25Z" fill="#71858b"/></g>'
    terrain('ore', '#88958e', mountains)
    fields = '<path d="M-10 57 98 13 199 86 92 142Z" fill="#dfbd61"/><path d="M-5 125 90 91 198 157 92 217Z" fill="#b9903e"/>'
    for i in range(8):
        fields += f'<path d="M{-26+i*20} 76l112 76M{-32+i*24} 134l116 77" stroke="#f2d47a" stroke-width="6" opacity=".8"/>'
    fields += '<path d="M-10 113 89 73 197 139" fill="none" stroke="#91753f" stroke-width="7"/>'
    for x, y in [(38, 64), (125, 70), (36, 159), (131, 164)]:
        fields += f'<g transform="translate({x} {y})" stroke="#967032" stroke-width="2"><path d="M0 15V-13"/><path d="M0-3Q-12-4-9-13 0-12 0-3ZM1-3Q13-4 10-13 1-12 1-3ZM0 7Q-12 6-9-3 0-2 0 7ZM1 7Q13 6 10-3 1-2 1 7Z" fill="#f8df87"/></g>'
    terrain('wheat', '#d3ab50', fields)
    meadow = '<path d="M-10 87Q44 39 102 75T200 61V220H-10Z" fill="#9fbd75"/><path d="M-10 142Q49 94 108 133T200 116V220H-10Z" fill="#77a76b"/><path d="M-10 192Q65 143 123 183T200 164V220H-10Z" fill="#a4be7b"/>'
    for x, y in [(31, 65), (130, 54), (148, 103), (30, 123), (55, 174), (130, 165), (94, 45)]:
        meadow += f'<path d="m{x} {y} -4-9 5 6 3-11 1 12 5-5" fill="none" stroke="#528352" stroke-width="2"/>'
    for x, y in [(45, 77), (133, 141), (140, 146), (61, 158), (63, 165)]:
        meadow += f'<circle cx="{x}" cy="{y}" r="2.8" fill="#efe6bd"/><circle cx="{x}" cy="{y}" r="1" fill="#c79742"/>'
    terrain('wool', '#8eaf70', meadow)
    dunes = '<path d="M-10 82Q69 11 195 65V213H-10Z" fill="#dfbe85"/><path d="M-10 126Q79 58 196 116V213H-10Z" fill="#cba56c"/><path d="M-10 166Q90 105 197 151V213H-10Z" fill="#e7ca95"/>'
    dunes += '<g fill="none" stroke="#f2dba8" stroke-width="3"><path d="M17 70Q64 37 127 51M30 121Q96 93 154 111M33 168Q105 141 164 158"/></g>'
    for x, y in [(40, 85), (142, 127), (68, 176)]:
        dunes += f'<path d="m{x} {y} 4-5 8 2 3 5Z" fill="#aa8d68"/>'
    terrain('desert', '#d0ae77', dunes)


if __name__ == '__main__':
    icons()
    terrains()
    print('Generated 5 simple resource icons and 6 clipped terrain illustrations.')
