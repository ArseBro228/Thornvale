"""v0.39.5: the painted sea behind a battle of ships (SeaScene.svelte).

Cut out of our own paintings: the sky of scene-sky-day / scene-sky-night, the open water of terrain-coast.
  python3 scripts/art/seas.py        writes src/assets/stage/{sea-day,sea-night,sea-water}.webp
"""
from pathlib import Path
from PIL import Image, ImageEnhance, ImageFilter, ImageOps

ART = Path(__file__).resolve().parents[2] / 'src/assets/art'
OUT = ART.parent / 'stage'
W, HORIZON, H = 1200, 282, 400  # the horizon lies at 0.705 of the picture


def seamless(im: Image.Image) -> Image.Image:
    """The picture and its mirror side by side: it can be repeated without an edge."""
    out = Image.new('RGB', (im.width * 2, im.height))
    out.paste(im, (0, 0))
    out.paste(ImageOps.mirror(im), (im.width, 0))
    return out


def tint(im: Image.Image, color: tuple[int, int, int], k: float) -> Image.Image:
    return Image.blend(im, Image.new('RGB', im.size, color), k)


coast = Image.open(ART / 'terrain-coast.webp').convert('RGB')
far = seamless(coast.crop((90, 240, 390, 306)))          # calm water up to the horizon
near = seamless(coast.crop((60, 262, 300, 352)))         # with waves in it

for name, box, sea, k, light in [('day', (242, 0, 962, 300), (52, 84, 96), 0.28, 0.92), ('night', (150, 60, 1050, 235), (16, 26, 44), 0.62, 0.8)]:
    sky = Image.open(ART / f'scene-sky-{name}.webp').convert('RGB').crop(box).resize((W, HORIZON), Image.LANCZOS)
    if name == 'night':
        sky = tint(sky, (30, 46, 84), 0.34)
    out = Image.new('RGB', (W, H))
    out.paste(sky, (0, 0))
    out.paste(tint(far.resize((W, H - HORIZON), Image.LANCZOS), sea, k), (0, HORIZON))
    # Haze where the sky meets the water.
    band = out.crop((0, HORIZON - 16, W, HORIZON + 12)).filter(ImageFilter.GaussianBlur(5))
    mask = Image.new('L', band.size, 0)
    for y in range(band.height):
        mask.paste(int(200 * (1 - abs(y - 16) / 16)) if abs(y - 16) < 16 else 0, (0, y, W, y + 1))
    out.paste(band, (0, HORIZON - 16), mask)
    ImageEnhance.Brightness(out).enhance(light).save(OUT / f'sea-{name}.webp', quality=80, method=6)

ImageEnhance.Contrast(tint(near, (30, 62, 72), 0.35)).enhance(1.1).resize((520, 98), Image.LANCZOS).save(OUT / 'sea-water.webp', quality=78, method=6)
