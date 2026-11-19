"""Optional development-only preview renderer: pip install --target .validation-tools resvg-py."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '.validation-tools'))
import resvg_py


def contents(name):
    path = ROOT / 'Hexfrontier/Assets.xcassets' / (name + '.imageset') / (name + '.svg')
    svg = path.read_text(encoding='utf-8')
    return svg[svg.index('>') + 1:svg.rindex('</svg>')].replace('"hex"', f'"hex-{name}"').replace('#hex)', f'#hex-{name})')


def render(filename, width, height, body):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}">' + ''.join(body) + '</svg>'
    (ROOT / 'Docs' / filename).write_bytes(resvg_py.svg_to_bytes(svg_string=svg))


names = ['wood', 'brick', 'wool', 'wheat', 'ore']
body = ['<rect width="700" height="360" fill="#102d38"/><rect y="180" width="700" height="180" fill="#f5eddb"/>']
for row, foreground in [(0, '#fff7df'), (1, '#302f2a')]:
    body.append(f'<text x="20" y="{23 + row * 180}" fill="{foreground}" font-size="15">Simple inventory icons — 48px and 24px, {"dark" if row == 0 else "light"} background</text>')
    for i, name in enumerate(names):
        x, y = 34 + i * 138, row * 180 + 42
        art = contents('resource-' + name)
        body += [f'<g transform="translate({x} {y}) scale(.75)">{art}</g>',
                 f'<g transform="translate({x+12} {y+61}) scale(.375)">{art}</g>',
                 f'<text x="{x+24}" y="{y+108}" text-anchor="middle" fill="{foreground}" font-size="15">{name.title()}</text>']
render('ResourceArtwork.png', 700, 360, body)

body = ['<rect width="720" height="520" fill="#102d38"/>', '<text x="20" y="25" fill="#fff7df" font-size="17">Terrain illustrations — original vectors, hex clipping, central token clearance</text>']
for i, name in enumerate(names + ['desert']):
    x, y = 28 + (i % 3) * 236, 44 + (i // 3) * 232
    body.append(f'<g transform="translate({x} {y})">{contents("terrain-" + name)}')
    if name != 'desert':
        body.append('<circle cx="92" cy="106" r="29" fill="#f8ecd0" stroke="#866c4a" stroke-width="3"/><text x="92" y="116" text-anchor="middle" font-size="32" fill="#183038">8</text>')
    body.append(f'<text x="92" y="224" fill="#fff7df" text-anchor="middle" font-size="15">{name.title()}</text></g>')
render('TerrainArtwork.png', 720, 520, body)
print('Rendered inventory and terrain asset review sheets; these are not iOS screenshots.')
