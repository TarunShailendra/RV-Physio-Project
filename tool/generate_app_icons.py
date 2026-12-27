"""Draws the RV Physio launcher icons for Android, iOS and the web.

    pip install cairosvg pillow
    python tool/generate_app_icons.py

The petal is the one in lib/core/brand/rv_physio_logo.dart. Android 8 and
later use the vector drawables in android/app/src/main/res/drawable instead of
the PNGs written here.
"""

import io
import json
from pathlib import Path

import cairosvg
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
FOREST = '#143E32'
PETALS = ['#FFFFFF'] * 5 + ['#4D8A76'] * 3
PETAL = 'M100 82C79 66 80 40 100 20C120 40 121 66 100 82Z'


def icon(size, radius=0.0, fill=0.66):
    """An icon [size] px square. [fill] is the flower's share of its width."""
    s = fill * 200 / 160
    petals = ''.join(
        f'<path transform="rotate({i * 45} 100 100)" d="{PETAL}" fill="{c}"/>'
        for i, c in enumerate(PETALS)
    )
    svg = (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200">'
        f'<rect width="200" height="200" rx="{radius * 200}" fill="{FOREST}"/>'
        f'<g transform="translate(100 100) scale({s}) translate(-100 -100)">'
        f'{petals}</g></svg>'
    )
    png = cairosvg.svg2png(svg.encode(), output_width=size, output_height=size)
    return Image.open(io.BytesIO(png))


def main():
    res = ROOT / 'android/app/src/main/res'
    for density, size in {
        'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192,
    }.items():
        icon(size, radius=0.22).save(res / f'mipmap-{density}/ic_launcher.png')

    # iOS rounds the corners itself and refuses an alpha channel.
    ios = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
    for image in json.loads((ios / 'Contents.json').read_text())['images']:
        points = float(image['size'].split('x')[0])
        size = round(points * int(image['scale'][0]))
        icon(size).convert('RGB').save(ios / image['filename'])

    web = ROOT / 'web'
    icon(32, radius=0.22, fill=0.8).save(web / 'favicon.png')
    for size in (192, 512):
        icon(size, radius=0.22).save(web / f'icons/Icon-{size}.png')
        # The outer fifth of a maskable icon may be cut away.
        icon(size, fill=0.54).save(web / f'icons/Icon-maskable-{size}.png')


if __name__ == '__main__':
    main()
