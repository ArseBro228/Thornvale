#!/usr/bin/env python3
"""v0.39.4: the figures of the battle scene (src/assets/stage/<family>.webp, see src/lib/stage.ts).

The portraits src/assets/art/mob-*.webp are cut out of their painted background. Two steps:
  1. python3 scripts/art/cutouts.py masks <birefnet.onnx> <dir>   one gray mask per portrait (about 8 s each on a CPU);
     the model is BiRefNet in ONNX form, 1024x1024 input. Masks drawn by hand work just as well.
  2. python3 scripts/art/cutouts.py cut <dir>                      clean the masks and write the figures.
Both take names at the end to do only those: `... cut <dir> thorn-rabbit`.
`--from <folder>`: take the big picture mob-<name>.png (or stage-<name>.png, a figure without a portrait of its own) from there, as
scripts/art/art.py pick leaves them, instead of the 256 px portrait: a better mask, and a figure with room for sharp phone screens.
Needs Pillow and numpy; step 1 also onnxruntime. Run step 2 for a new family as well and add it to TALL in stage.ts.
"""
import glob, os, re, sys
from collections import deque
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')
ART, OUT = os.path.join(ROOT, 'src/assets/art'), os.path.join(ROOT, 'src/assets/stage')
# Portraits that end at the chest melt into the mist at their feet instead of being cut straight.
BUSTS = {'demon', 'undead', 'beast', 'wolf', 'stag', 'bandit', 'horror'}
BIG = ''        # --from
TALLEST = 420   # px, a figure from a big picture (the scene is up to 240 px high, phones draw it with 2 to 3 dots per px)


def key(f: str) -> str:
    return re.sub(r'^(mob|stage)-', '', os.path.basename(f).rsplit('.', 1)[0])


def portraits(only: tuple) -> list:
    if not BIG:
        return [f for f in sorted(glob.glob(f'{ART}/mob-*.webp')) if not only or key(f) in only]
    found = {key(f): f for f in sorted(glob.glob(f'{BIG}/mob-*.png')) + sorted(glob.glob(f'{BIG}/stage-*.png'))}   # a stage- picture wins
    return [f for k, f in found.items() if not only or k in only]


def masks(model: str, out: str, *only: str) -> None:
    import onnxruntime as ort
    few = ort.SessionOptions()
    few.enable_cpu_mem_arena = few.enable_mem_pattern = False   # slower, but it asks for much less memory
    net = ort.InferenceSession(model, few)
    os.makedirs(out, exist_ok=True)
    mean, sd = np.array([.485, .456, .406], np.float32), np.array([.229, .224, .225], np.float32)
    for f in portraits(only):
        im = Image.open(f).convert('RGB')
        a = (np.asarray(im.resize((1024, 1024), Image.LANCZOS), np.float32) / 255 - mean) / sd
        m = 1 / (1 + np.exp(-net.run(None, {net.get_inputs()[0].name: a.transpose(2, 0, 1)[None]})[0][0, 0]))
        Image.fromarray((m * 255).astype('uint8')).resize(im.size, Image.LANCZOS).save(f'{out}/{key(f)}.png')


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
        k = key(f)
        im = Image.open(f).convert('RGB')
        if BIG:
            im = im.resize((TALLEST + 100, round(im.height * (TALLEST + 100) / im.width)), Image.LANCZOS)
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
        share, hits = (a > 128).mean(), [s for s, on in (('left', l < 3), ('right', r > w - 3), ('top', t < 3), ('bottom', b > h - 3)) if on]
        note = [f'only {share:.0%} of the picture' if share < 0.07 else '', f'{share:.0%} of the picture, background left in?' if share > 0.62 else '', f"cut off at the {' and '.join(hits)}" if hits else '',
                'soft: many half-clear dots' if ((a > 40) & (a < 215)).sum() > 0.22 * (a > 24).sum() else '']
        print(k, f'{r - l}x{b - t}', '; '.join(n for n in note if n) or 'ok')
        if k in BUSTS and not os.path.basename(f).startswith('stage-'):
            b = min(b, int(0.97 * h))
            fade = np.clip((b - yy) / (0.24 * (b - t)), 0, 1) ** 0.8
            a *= fade
        Image.merge('RGBA', (*im.split(), Image.fromarray(a.astype('uint8')))).crop((l, t, r, b)).save(f'{OUT}/{k}.webp', quality=74 if BIG else 84, alpha_quality=80 if BIG else 90, method=6)


if __name__ == '__main__':
    if '--from' in sys.argv:
        i = sys.argv.index('--from')
        BIG = sys.argv[i + 1]
        del sys.argv[i:i + 2]
    {'masks': masks, 'cut': cut}[sys.argv[1]](*sys.argv[2:])
