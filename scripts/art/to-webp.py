"""Turn generated PNGs into game WebP files and a contact sheet to check them.

python scripts/art/to-webp.py comfy/out --list scripts/art/tier5-mobs.json [--sheet comfy/sheet.jpg] [--write]
Without --write it only makes the contact sheet. With --write it saves src/assets/art/<slot>.webp at the
list's "save" width (banners 1200, portraits 256). Variants named <slot>~2.png are only put on the sheet.
Needs Pillow (pip install pillow).
"""
import argparse, json, os
from PIL import Image, ImageDraw

ap = argparse.ArgumentParser()
ap.add_argument('src'); ap.add_argument('--list', required=True)
ap.add_argument('--sheet', default='comfy/sheet.jpg'); ap.add_argument('--write', action='store_true')
a = ap.parse_args()
entries = {e['slot']: e for e in json.load(open(a.list, encoding='utf-8'))}
files = sorted(f for f in os.listdir(a.src) if f.endswith('.png') and f.split('~')[0].removesuffix('.png') in entries)
W = 256; cols = 6; rows = (len(files) + cols - 1) // cols or 1
sheet = Image.new('RGB', (W * cols, W * rows), 'black')
for i, f in enumerate(files):
    slot = f.split('~')[0].removesuffix('.png'); e = entries[slot]
    im = Image.open(os.path.join(a.src, f)).convert('RGB')
    th = im.copy(); th.thumbnail((W, W))
    d = ImageDraw.Draw(th); d.rectangle([0, 0, W, 16], fill='black'); d.text((3, 2), f"{e['n']} {f[:-4]}", fill='yellow')
    sheet.paste(th, ((i % cols) * W, (i // cols) * W))
    if a.write and '~' not in f:
        sw = e.get('save', 1200); out = im.resize((sw, round(im.height * sw / im.width)), Image.LANCZOS)
        out.save(f'src/assets/art/{slot}.webp', 'WEBP', quality=74, method=5)
os.makedirs(os.path.dirname(a.sheet) or '.', exist_ok=True); sheet.save(a.sheet, quality=80)
print(f'{len(files)} picture(s); sheet {a.sheet}' + ('; WebP written' if a.write else ''))
