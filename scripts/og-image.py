#!/usr/bin/env python3
"""v0.40.0: the picture that chats and search engines show for a link to the game: public/og.jpg, 1200 x 630.
Cut from the painting of the login page, with the name of the game on it.   python3 scripts/og-image.py"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
W, H = 1200, 630
im = Image.open(ROOT / 'src/assets/art/login.webp').convert('RGB')
k = max(W / im.width, H / im.height)
im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
x, y = (im.width - W) // 2, (im.height - H) // 2
im = im.crop((x, y, x + W, y + H))
shade = Image.new('L', (1, H), 0)
for i in range(H):
    shade.putpixel((0, i), int(215 * max(0, (i - H * 0.5) / (H * 0.5)) ** 0.8))
im.paste(Image.new('RGB', (W, H), (20, 18, 15)), (0, 0), shade.resize((W, H)))


def font(size, bold=True):
    for f in (f"DejaVuSerif{'-Bold' if bold else ''}.ttf", f"LiberationSerif-{'Bold' if bold else 'Regular'}.ttf"):
        try:
            return ImageFont.truetype(f, size)
        except OSError:
            pass
    return ImageFont.load_default(size)


d = ImageDraw.Draw(im)
d.text((W / 2, H - 118), 'Thornvale', font=font(92), fill=(240, 201, 106), anchor='mm')
d.text((W / 2, H - 45), 'A free online fantasy RPG in your browser', font=font(32, False), fill=(232, 223, 204), anchor='mm')
im.save(ROOT / 'public/og.jpg', quality=84, optimize=True, progressive=True)
