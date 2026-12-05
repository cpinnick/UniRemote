"""Render the original KrisKontroller monogram, iPhone icons and launch images."""
import json
from math import hypot
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / 'ios/Runner/Assets.xcassets'

# The clipped terminals and forward rake are drawn once for both letters.
OUTLINE = [
    (12, 0), (78, 0), (78, 147), (202, 10), (223, 0), (290, 0),
    (290, 10), (144, 179), (292, 383), (292, 392), (206, 392),
    (91, 239), (78, 253), (78, 378), (64, 392), (0, 392), (0, 13),
]
SILVER = [
    (0, (168, 188, 211)), (.19, (244, 250, 255)), (.37, (176, 198, 218)),
    (.47, (96, 122, 150)), (.51, (68, 89, 117)), (.65, (137, 164, 191)),
    (.82, (209, 224, 239)), (1, (85, 114, 144)),
]


def gradient(size, stops, tilt=.18):
    """A tilted 8-bit ramp with a piecewise RGB finish."""
    ramp = Image.linear_gradient('L').resize((size, size))
    ramp = ramp.transform(ramp.size, Image.Transform.AFFINE,
                          (1, 0, 0, tilt, .73, size * (.5 - (tilt + .73) / 2)),
                          resample=Image.Resampling.BILINEAR)
    palette = []
    for i in range(256):
        t = i / 255
        right = next(j for j in range(1, len(stops)) if t <= stops[j][0])
        a, left_color = stops[right - 1]
        b, right_color = stops[right]
        f = (t - a) / (b - a)
        palette.extend(round(l + (r - l) * f) for l, r in zip(left_color, right_color))
    ramp.putpalette(palette)
    return ramp.convert('RGBA')


def inset(points, amount):
    """Intersect adjacent inset edges to form the machined face of a letter."""
    normals = []
    for i, (x, y) in enumerate(points):
        nx, ny = points[(i + 1) % len(points)]
        dx, dy = nx - x, ny - y
        length = hypot(dx, dy)
        normals.append((-dy / length, dx / length))
    result = []
    for i, (x, y) in enumerate(points):
        a, b = normals[i - 1], normals[i]
        step = amount / (1 + a[0] * b[0] + a[1] * b[1])
        result.append((x + (a[0] + b[0]) * step, y + (a[1] + b[1]) * step))
    return result, normals


def monogram(size):
    unit = size / 700

    def coords(points, origin, offset=(0, 0)):
        return [((x + (392 - y) * .115 + origin + 30 + offset[0]) * unit,
                 (y + 149 + offset[1]) * unit) for x, y in points]

    letters = [coords(OUTLINE, origin) for origin in (0, 304)]
    mask = Image.new('L', (size, size))
    for letter in letters:
        ImageDraw.Draw(mask).polygon(letter, fill=255)
    glow = Image.new('RGBA', mask.size, (16, 117, 255, 0))
    glow.putalpha(mask.filter(ImageFilter.GaussianBlur(10 * unit)).point(lambda p: p * .58))
    shadow = ImageDraw.Draw(glow)
    for depth in range(7, 0, -1):
        for origin in (0, 304):
            shadow.polygon(coords(OUTLINE, origin, (depth * .45, depth)),
                           fill=(16, 75 + depth * 10, 125 + depth * 16, 255))

    metal = gradient(size, SILVER)
    glow.paste(metal, (0, 0), mask)
    draw = ImageDraw.Draw(glow)
    for letter in letters:
        face, normals = inset(letter, 4.4 * unit)
        for i, (nx, ny) in enumerate(normals):
            j = (i + 1) % len(letter)
            exposure = max(0, min(1, .48 + .45 * nx + .63 * ny))
            shade = tuple(round(v + (w - v) * exposure)
                          for v, w in zip((40, 62, 86), (239, 249, 255)))
            draw.polygon([letter[i], letter[j], face[j], face[i]], fill=(*shade, 255))
            if exposure > .8:
                draw.line([letter[i], letter[j]], fill=(237, 250, 255, 255),
                          width=max(1, round(unit * .9)))

    # Two inlaid light pipes follow opposing diagonal arms.
    pipes = [coords([(97, 148), (210, 22), (228, 16)], 0),
             coords([(156, 216), (258, 361), (275, 373)], 304)]
    emission = Image.new('L', mask.size)
    for path in pipes:
        ImageDraw.Draw(emission).line(path, fill=255, width=round(4 * unit), joint='curve')
    bloom = Image.new('RGBA', mask.size, (1, 126, 255, 0))
    bloom.putalpha(emission.filter(ImageFilter.GaussianBlur(4 * unit)))
    glow = Image.alpha_composite(glow, bloom)
    draw = ImageDraw.Draw(glow)
    for path in pipes:
        draw.line(path, fill=(13, 80, 150), width=round(5 * unit), joint='curve')
        draw.line(path, fill=(60, 189, 255), width=round(3 * unit), joint='curve')
        draw.line(path, fill=(202, 246, 255), width=max(1, round(unit)), joint='curve')
    return glow


def generate_brand():
    size = 1400
    mark = monogram(size)
    resize = Image.Resampling.LANCZOS
    mark.resize((512, 512), resize).save(ROOT / 'assets/kk-monogram.png', optimize=True)

    face = gradient(size, [(0, (35, 47, 63)), (.46, (16, 23, 34)),
                           (.73, (9, 15, 26)), (1, (5, 8, 15))])
    # Light falls across the graphite from the upper left and beneath the metal.
    radial = ImageOps.invert(Image.radial_gradient('L')).resize((size, size))
    wash = Image.new('RGBA', face.size, (11, 93, 176, 0))
    wash.putalpha(radial.point(lambda v: round(68 * (v / 255) ** 2)))
    face = Image.alpha_composite(face, wash)
    edge = ImageDraw.Draw(face)
    edge.rounded_rectangle((44, 44, size - 45, size - 45), radius=255,
                           outline=(48, 63, 80), width=2)
    edge.rounded_rectangle((47, 47, size - 48, size - 48), radius=253,
                           outline=(10, 16, 25), width=3)
    badge = mark.resize((1260, 1260), resize)
    face.alpha_composite(badge, (70, 70))
    icon = face.convert('RGB')
    icons = CATALOG / 'AppIcon.appiconset'
    for item in json.loads((icons / 'Contents.json').read_text())['images']:
        if 'filename' in item:
            width = round(float(item['size'].split('x')[0]) * int(item['scale'][0]))
            icon.resize((width, width), resize).save(icons / item['filename'], optimize=True)
    icon.resize((192, 192), resize).save(ROOT / 'web/icon.png', optimize=True)
    for scale, suffix in [(1, ''), (2, '@2x'), (3, '@3x')]:
        mark.resize((88 * scale, 88 * scale), resize).save(
            CATALOG / 'LaunchImage.imageset' / f'LaunchImage{suffix}.png', optimize=True)


if __name__ == '__main__':
    generate_brand()
