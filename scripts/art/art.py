#!/usr/bin/env python3
"""Pictures for Thornvale, from the order list to the game. Meant as scripts/art/art.py.

  python art.py gen   --workflow workflow_api.json --list order-1.json [--out out] [--wave 1] [--only a,b] [--host http://127.0.0.1:8188] [--dry]
  python art.py sheet --list order-1.json [--out out] [--sheets sheets] [--wave 1]
  python art.py pick  --list order-1.json --choice choice.txt [--out out] [--picked picked] [--write <folder of the game>]

gen    paints every picture of the list twice, with its two seeds, through a running ComfyUI: out/<slot>.png and out/<slot>~2.png.
       Needs nothing but Python 3.8+. Pictures that are there already are skipped, so it can be stopped and started again.
       workflow_api.json is the workflow that works on this PC, saved with Workflow > Export (API). Its prompt, size and seed are replaced;
       steps, LoRA and the rest stay as they are. If it holds more than one text, write PROMPT into the one that is meant.
sheet  contact sheets with both versions, each also at 48 px and as in the monster list, and the warnings a program can see (needs Pillow, numpy).
pick   choice.txt says which version is good, one line per picture:  mob-gull 2   |   mob-mole 1 flip   |   mob-king redo crown too small
       It copies the good ones to picked/ (turned if asked) and, with --write, saves src/assets/art/<slot>.webp in the size the list asks for.
       stage-* pictures are never written there: they and the mob-* with "cut": true go on to cutouts.py --from picked.
"""
import argparse, json, os, sys, time, urllib.error, urllib.parse, urllib.request, uuid


def entries(a):
    rows = [e for f in a.list for e in json.load(open(f, encoding='utf-8'))]
    if a.wave: rows = [e for e in rows if e.get('wave') in a.wave]
    if a.only: rows = [e for e in rows if e['slot'] in a.only.split(',')]
    return rows


# ------------------------------------------------------------------ gen
def ends(graph):
    """The nodes of an exported workflow that change from picture to picture: text, size, seeds, saver."""
    text = lambda n: next((k for k, v in n['inputs'].items() if isinstance(v, str) and k in ('text', 'prompt', 'clip_l', 't5xxl', 'string', 'value')), None)
    texts = [i for i, n in graph.items() if text(n)]
    pos = [i for i in texts if any(isinstance(v, str) and 'PROMPT' in v for v in graph[i]['inputs'].values())]
    if not pos:
        # walk up from the sampler: positive, conditioning, guider ... until a node with a text of its own
        todo = [str(n['inputs'][k][0]) for n in graph.values() for k in ('positive', 'conditioning', 'guider') if isinstance(n['inputs'].get(k), list)]
        done = set()
        while todo and not pos:
            i = todo.pop(0)
            if i in done or i not in graph: continue
            done.add(i)
            if text(graph[i]): pos = [i]
            else: todo += [str(v[0]) for k, v in graph[i]['inputs'].items() if isinstance(v, list) and k != 'negative']
    if not pos and len(texts) == 1: pos = texts
    size = [i for i, n in graph.items() if isinstance(n['inputs'].get('width'), int) and isinstance(n['inputs'].get('height'), int) and 'latent' in n['class_type'].lower()]
    seeds = [(i, k) for i, n in graph.items() for k in ('seed', 'noise_seed') if isinstance(n['inputs'].get(k), int)]
    save = [i for i, n in graph.items() if n['class_type'] in ('SaveImage', 'PreviewImage')]
    lack = [w for w, x in (('the text of the picture (write PROMPT into it)', pos), ('an empty latent with width and height', size), ('a seed', seeds), ('SaveImage', save)) if not x]
    if lack: sys.exit('This workflow has no node for: ' + '; '.join(lack))
    keys = [k for k, v in graph[pos[0]]['inputs'].items() if isinstance(v, str) and k in ('text', 'prompt', 'clip_l', 't5xxl', 'string', 'value')]
    return pos[0], keys, size, seeds, save


def gen(a):
    graph = json.load(open(a.workflow, encoding='utf-8'))
    pos, keys, size, seeds, save = ends(graph)
    print(f'prompt: node {pos} {keys}; size: {size}; seed: {seeds}; save: {save}')
    jobs = [(e, v) for v in range(a.versions) for e in entries(a)]          # first one version of everything, then the second
    os.makedirs(a.out, exist_ok=True)
    name = lambda e, v: os.path.join(a.out, e['slot'] + ('' if v == 0 else f'~{v + 1}') + '.png')
    todo = [(e, v) for e, v in jobs if not os.path.exists(name(e, v))]
    print(f'{len(todo)} to paint, {len(jobs) - len(todo)} are there already')
    ask = lambda path, body=None: urllib.request.urlopen(urllib.request.Request(a.host.rstrip('/') + path, json.dumps(body).encode() if body else None, {'content-type': 'application/json'}), timeout=60).read()
    t0, bad = time.time(), []
    for i, (e, v) in enumerate(todo):
        g = json.loads(json.dumps(graph))
        for k in keys: g[pos]['inputs'][k] = e['prompt']
        for s in size: g[s]['inputs'].update(width=e['size'][0], height=e['size'][1])
        for s, k in seeds: g[s]['inputs'][k] = e['seeds'][v] if v < len(e.get('seeds', [])) else abs(hash((e['slot'], v))) % 2**31
        for s in save:
            if 'filename_prefix' in g[s]['inputs']: g[s]['inputs']['filename_prefix'] = f"thornvale/{e['slot']}"
        if a.dry: print(f"#{e['n']} {e['slot']} version {v + 1} seed {[g[s]['inputs'][k] for s, k in seeds][0]} {e['size'][0]}x{e['size'][1]}"); continue
        try:
            pid = json.loads(ask('/prompt', {'prompt': g, 'client_id': uuid.uuid4().hex}))['prompt_id']
            while True:
                time.sleep(a.wait)
                run = json.loads(ask(f'/history/{pid}')).get(pid)
                if run and (run.get('status', {}).get('completed') or run.get('status', {}).get('status_str') == 'error' or any(o.get('images') for o in run.get('outputs', {}).values())): break
            img = next(p for o in run.get('outputs', {}).values() for p in o.get('images', []))
            data = ask('/view?' + urllib.parse.urlencode({'filename': img['filename'], 'subfolder': img.get('subfolder', ''), 'type': img.get('type', 'output')}))
            if data[:8] != b'\x89PNG\r\n\x1a\n': raise ValueError('not a PNG')
            with open(name(e, v) + '.part', 'wb') as f: f.write(data)
            os.replace(name(e, v) + '.part', name(e, v))
            each = (time.time() - t0) / (i + 1)
            print(f"#{e['n']} {e['slot']} version {v + 1}: {len(data) // 1024} kB, {each:.0f} s each, {each * (len(todo) - i - 1) / 60:.0f} min to go", flush=True)
        except urllib.error.HTTPError as x: bad.append(e['slot']); print(f"#{e['n']} {e['slot']}: ComfyUI said {x.code} {x.read()[:300]!r}", flush=True)
        except (urllib.error.URLError, StopIteration, ValueError, KeyError) as x: bad.append(e['slot']); print(f"#{e['n']} {e['slot']}: {x!r}", flush=True)
        if len(bad) >= 5 and len(bad) > i: sys.exit('Nothing works. Is ComfyUI running, and does the workflow run there by hand?')
    print('done' + (f', without {len(bad)}: {", ".join(bad)}. Start it again to try them once more' if bad else ''))


# ------------------------------------------------------------------ sheet
def lum(im):
    import numpy as np
    return np.asarray(im.convert('RGB'), np.float32) @ np.array([.299, .587, .114], np.float32)


def warnings(e, im):
    """What a program can see; the limits are just outside of what the 305 pictures of v0.41.6 have. Everything else is for the eye."""
    from PIL import Image
    out, wide = [], im.width > im.height * 1.2
    if abs(im.width / im.height - e['size'][0] / e['size'][1]) > 0.02: out.append(f'shape {im.width}x{im.height}')
    L = lum(im.resize((160, 90) if wide else (96, 96), Image.LANCZOS)); h, w = L.shape
    mid = L[h // 5:-h // 5, w // 5:-w // 5]
    ring = [L[:5].mean(), L[:, :5].mean(), L[:, -5:].mean(), L[-5:].mean()]
    if wide:
        if L[int(h * .86):].mean() > 105: out.append('bright empty band below')
        if mid.mean() < 48: out.append('too dark')
    else:
        if min(ring) > 95: out.append('bright paper frame')
        if mid.mean() < 40: out.append('too dark')
        small = lum(im.resize((48, 48), Image.LANCZOS))[10:-10, 10:-10]
        if small.std() < 15: out.append('flat at 48 px')
    return out


def sheet(a):
    from PIL import Image, ImageDraw
    os.makedirs(a.sheets, exist_ok=True)
    rows = [(e, [p for p in (os.path.join(a.out, e['slot'] + x + '.png') for x in ('', '~2')) if os.path.exists(p)]) for e in entries(a)]
    print(f'{sum(len(p) for _, p in rows)} pictures of {len(rows)} orders' + (f"; none yet: {', '.join(e['slot'] for e, p in rows if not p)}" if any(not p for _, p in rows) else ''))
    rows = [r for r in rows if r[1]]
    W, H, COLS, PER = 640, 330, 3, 12
    for s in range(0, len(rows), PER):
        part = rows[s:s + PER]
        big = Image.new('RGB', (W * COLS, H * ((len(part) + COLS - 1) // COLS)), '#1b1916'); d = ImageDraw.Draw(big)
        for i, (e, paths) in enumerate(part):
            x0, y0 = i % COLS * W, i // COLS * H
            d.text((x0 + 6, y0 + 2), f"{e['n']} {e['slot']}   {e.get('check', '')}"[:108], fill='#e8d8a0')
            for v, p in enumerate(paths):
                im = Image.open(p).convert('RGB'); w = warnings(e, im); x, y = x0 + 6 + v * 316, y0 + 18
                th = im.copy(); th.thumbnail((250, 250)); big.paste(th, (x, y))
                if im.width < im.height * 1.2:
                    big.paste(im.resize((48, 48), Image.LANCZOS), (x + 256, y))                                  # 48 px
                    k = 42 * 1.3; z = im.resize((round(k), round(k)), Image.LANCZOS); o = round((k - 42) / 2)
                    big.paste(z.crop((o, o, o + 42, o + 42)), (x + 256, y + 56))                                  # the monster list
                    big.paste(im.resize((96, 96), Image.LANCZOS).crop((20, 0, 76, 96)), (x + 256, y + 106))       # a slice of the info card
                d.text((x, y + 252), f"version {v + 1}  " + (', '.join(w).upper() if w else 'ok'), fill='#ff8866' if w else '#88aa77')
                if w: print(f"{e['slot']} version {v + 1}: {', '.join(w)}")
        f = os.path.join(a.sheets, f'sheet-{s // PER + 1:02d}.jpg'); big.save(f, quality=86); print(f)
    with open(os.path.join(a.sheets, 'choice.txt'), 'w') as f: f.write('\n'.join(f"{e['slot']} 1" for e, _ in rows) + '\n')
    print(f"{a.sheets}/choice.txt: change the number, add flip, or write redo")


# ------------------------------------------------------------------ pick
LIMIT = {128: 8, 192: 12, 256: 14, 1200: 110, 1280: 90}   # kB; what the pictures of the game weigh today, with a little room


def pick(a):
    from io import BytesIO
    from PIL import Image, ImageOps
    os.makedirs(a.picked, exist_ok=True)
    want = {e['slot']: e for e in entries(a)}; total = n = 0; redo = []
    for line in open(a.choice, encoding='utf-8'):
        slot, how, *rest = (line.split('#')[0].split() + ['', ''])[:2] + line.split()[2:]
        if not slot: continue
        if slot not in want: print(f'{slot}: not in the list'); continue
        if how not in ('1', '2'): redo.append(f"{slot} ({' '.join(rest) or how})"); continue
        e = want[slot]; p = os.path.join(a.out, slot + ('' if how == '1' else '~2') + '.png')
        if not os.path.exists(p): print(f'{slot}: {p} is missing'); continue
        im = Image.open(p).convert('RGB')
        if 'flip' in rest: im = ImageOps.mirror(im)
        im.save(os.path.join(a.picked, slot + '.png')); n += 1
        if slot.startswith('stage-') or not a.write: continue
        w = e['save']; small = im.resize((w, round(im.height * w / im.width)), Image.LANCZOS)
        for q in (74, 68, 62, 56, 50):
            b = BytesIO(); small.save(b, 'WEBP', quality=q, method=6)
            if b.tell() <= LIMIT.get(w, 110) * 1000: break
        with open(os.path.join(a.write, 'src/assets/art', slot + '.webp'), 'wb') as f: f.write(b.getvalue())
        total += b.tell(); print(f'{slot}.webp {small.width}x{small.height} {b.tell() / 1000:.1f} kB' + (f' (quality {q})' if q != 74 else ''))
    print(f"{n} picked" + (f', {total / 1000:.0f} kB written' if a.write else '') + (f"; paint again: {', '.join(redo)}" if redo else ''))
    cut = [s.replace('mob-', '').replace('stage-', '') for s in want if want[s].get('cut') and os.path.exists(os.path.join(a.picked, s + '.png'))]
    if cut: print(f"figures for the fight: python3 scripts/art/cutouts.py masks <model.onnx> masks --from {a.picked} {' '.join(cut)}")


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter); sub = p.add_subparsers(dest='do', required=True)
    for name, f in (('gen', gen), ('sheet', sheet), ('pick', pick)):
        s = sub.add_parser(name); s.set_defaults(f=f)
        s.add_argument('--list', action='append', required=True); s.add_argument('--out', default='out'); s.add_argument('--wave', type=int, action='append'); s.add_argument('--only')
        if name == 'gen': s.add_argument('--workflow', required=True); s.add_argument('--host', default='http://127.0.0.1:8188'); s.add_argument('--versions', type=int, default=2); s.add_argument('--wait', type=float, default=0.5); s.add_argument('--dry', action='store_true')
        if name == 'sheet': s.add_argument('--sheets', default='sheets')
        if name == 'pick': s.add_argument('--choice', required=True); s.add_argument('--picked', default='picked'); s.add_argument('--write')
    a = p.parse_args(); a.f(a)
