#!/usr/bin/env python3
"""v0.39.4: the figures of the battle scene (src/assets/stage/<family>.webp, see src/lib/stage.ts).

The portraits src/assets/art/mob-*.webp are cut out of their painted background. Two steps:
  1. python3 scripts/art/cutouts.py masks <birefnet.onnx> <dir>   one gray mask per portrait (about 8 s each on a CPU);
     the model is BiRefNet in ONNX form, 1024x1024 input. Masks drawn by hand work just as well.
  2. python3 scripts/art/cutouts.py cut <dir>                      clean the masks and write the figures.
Both take names at the end to do only those: `... cut <dir> thorn-rabbit`.
Needs Pillow and numpy; step 1 also onnxruntime. Run step 2 for a new family as well and add it to TALL in stage.ts.
"""
import glob, os, sys
from collections import deque
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')
ART, OUT = os.path.join(ROOT, 'src/assets/art'), os.path.join(ROOT, 'src/assets/stage')
# Portraits that end at the chest melt into the mist at their feet instead of being cut straight.
BUSTS = {'demon', 'undead', 'beast', 'wolf', 'stag', 'bandit', 'horror'}


def portraits(only: tuple) -> list:
    return [f for f in sorted(glob.glob(f'{ART}/mob-*.webp')) if not only or os.path.basename(f)[4:-5] in only]


def masks(model: str, out: str, *only: str) -> None:
    import onnxruntime as ort
    net = ort.InferenceSession(model)
    os.makedirs(out, exist_ok=True)
    mean, sd = np.array([.485, .456, .406], np.float32), np.array([.229, .224, .225], np.float32)
    for f in portraits(only):
        im = Image.open(f).convert('RGB')
        a = (np.asarray(im.resize((1024, 1024), Image.LANCZOS), np.float32) / 255 - mean) / sd
        m = 1 / (1 + np.exp(-net.run(None, {net.get_inputs()[0].name: a.transpose(2, 0, 1)[None]})[0][0, 0]))
        Image.fromarray((m * 255).astype('uint8')).resize(im.size, Image.LANCZOS).save(f'{out}/{os.path.basename(f)[4:-5]}.png')


def parts(on: np.ndarray):
    """The connected pieces of a mask, each as an array of its pixels."""
    seen, (h, w) = ~on, on.shape
    for y0, x0 in np.argwhere(on):
        if seen[y0, x0]:
            continue
        seen[y0, x0] = True
        q, px = deque([(y0, x0)]), []
        while q:
            y, x = q.popleft()
            px.append((y, x))
            for v, u in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
                if 0 <= v < h and 0 <= u < w and not seen[v, u]:
                    seen[v, u] = True
                    q.append((v, u))
        yield np.array(px)


def cut(src: str, *only: str) -> None:
    os.makedirs(OUT, exist_ok=True)
    for f in portraits(only):
        k = os.path.basename(f)[4:-5]
        im = Image.open(f).convert('RGB')
        a = np.asarray(Image.open(f'{src}/{k}.png').convert('L').resize(im.size)).astype(np.float32)
        h, w = a.shape
        # The thorn frame grows out of the corners: cut the corners off, then drop every piece that touches the border.
        yy, xx = np.mgrid[0:h, 0:w]
        corner = np.minimum(xx, w - 1 - xx) + np.minimum(yy, h - 1 - yy)
        a[corner < 0.25 * w] = 0
        ps = sorted(parts(a > 24), key=len, reverse=True)
        keep = np.zeros_like(a, bool)
        for i, p in enumerate(ps):
            edge = min(p[:, 0].min(), p[:, 1].min(), h - 1 - p[:, 0].max(), w - 1 - p[:, 1].max())
            if i == 0 or (len(p) > 6 and edge > 0.1 * w):
                keep[p[:, 0], p[:, 1]] = True
        a[~keep] = 0
        y, x = np.where(a > 24)
        t, b, l, r = y.min(), y.max() + 1, x.min(), x.max() + 1
        if k in BUSTS:
            b = min(b, int(0.97 * h))
            fade = np.clip((b - yy) / (0.24 * (b - t)), 0, 1) ** 0.8
            a *= fade
        Image.merge('RGBA', (*im.split(), Image.fromarray(a.astype('uint8')))).crop((l, t, r, b)).save(f'{OUT}/{k}.webp', quality=84, alpha_quality=90, method=6)


if __name__ == '__main__':
    {'masks': masks, 'cut': cut}[sys.argv[1]](*sys.argv[2:])
