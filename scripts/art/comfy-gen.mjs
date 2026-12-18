#!/usr/bin/env node
// Generate Thornvale art through a local ComfyUI (its HTTP API, default http://127.0.0.1:8188).
// Node 18+, no packages needed.
//
// 1. In ComfyUI, build a text-to-image workflow, then Workflow > Export (API) -> comfy/workflow_api.json
// 2. node scripts/art/comfy-gen.mjs --workflow comfy/workflow_api.json --list scripts/art/tier5-mobs.json
//
// Options: --out comfy/out  --host http://127.0.0.1:8188  --only mob-wolf,mob-bat  --from 110 --to 115
//          --seed 123 (else random)  --steps 30  --cfg 4.5  --negative "text"  --count 1 (variants per slot)
//          --skip-existing  --dry (print what would be sent)
// Each picture is saved as <out>/<slot>.png (variants: <slot>~2.png ...). Convert to WebP afterwards with
// scripts/art/to-webp.py, which also makes a contact sheet to check them.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const args = Object.fromEntries(process.argv.slice(2).reduce((a, x, i, all) => {
  if (x.startsWith('--')) a.push([x.slice(2), all[i + 1] && !all[i + 1].startsWith('--') ? all[i + 1] : true]);
  return a;
}, []));
const host = String(args.host ?? 'http://127.0.0.1:8188').replace(/\/$/, '');
const out = String(args.out ?? 'comfy/out');
if (!args.workflow || !args.list) { console.error('Need --workflow <api json> and --list <prompt list json>'); process.exit(1); }
const template = JSON.parse(fs.readFileSync(String(args.workflow), 'utf8'));
let list = JSON.parse(fs.readFileSync(String(args.list), 'utf8'));
if (args.only) { const want = new Set(String(args.only).split(',')); list = list.filter((e) => want.has(e.slot) || want.has(String(e.n))); }
if (args.from) list = list.filter((e) => e.n >= +args.from);
if (args.to) list = list.filter((e) => e.n <= +args.to);
fs.mkdirSync(out, { recursive: true });

// Find the nodes to change in the exported graph.
const nodes = Object.entries(template);
const samplers = nodes.filter(([, n]) => /KSampler|SamplerCustom/i.test(n.class_type));
if (!samplers.length) { console.error('No KSampler in the workflow.'); process.exit(1); }
const ref = (v) => (Array.isArray(v) ? String(v[0]) : null);
const posId = ref(samplers[0][1].inputs.positive) ?? nodes.find(([, n]) => n.class_type === 'CLIPTextEncode')?.[0];
const negId = ref(samplers[0][1].inputs.negative);
const textKey = (n) => ('text' in n.inputs ? 'text' : Object.keys(n.inputs).find((k) => typeof n.inputs[k] === 'string' && /text|prompt/i.test(k)));
const latent = nodes.find(([, n]) => 'width' in n.inputs && 'height' in n.inputs && /Latent/i.test(n.class_type));
const savers = nodes.filter(([, n]) => /SaveImage|PreviewImage/i.test(n.class_type));
console.log(`positive node ${posId}, negative ${negId ?? '-'}, latent ${latent?.[0] ?? '-'}, ${samplers.length} sampler(s), ${list.length} picture(s)`);

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const clientId = crypto.randomUUID();
const count = Math.max(1, +(args.count ?? 1));

for (const e of list) {
  for (let v = 1; v <= count; v++) {
    const file = path.join(out, `${e.slot}${v > 1 ? '~' + v : ''}.png`);
    if (args['skip-existing'] && fs.existsSync(file)) { console.log(`skip ${file}`); continue; }
    const g = structuredClone(template);
    const pos = g[posId]; pos.inputs[textKey(pos)] = e.prompt;
    if (negId && args.negative) { const neg = g[negId]; neg.inputs[textKey(neg)] = String(args.negative); }
    if (latent && e.size) { g[latent[0]].inputs.width = e.size[0]; g[latent[0]].inputs.height = e.size[1]; }
    const seed = args.seed != null ? +args.seed + v - 1 : Math.floor(Math.random() * 2 ** 48);
    for (const [id] of samplers) {
      const s = g[id].inputs;
      if ('seed' in s) s.seed = seed; if ('noise_seed' in s) s.noise_seed = seed;
      if (args.steps && 'steps' in s) s.steps = +args.steps; if (args.cfg && 'cfg' in s) s.cfg = +args.cfg;
    }
    for (const [id] of savers) if ('filename_prefix' in g[id].inputs) g[id].inputs.filename_prefix = `thornvale/${e.slot}`;
    if (args.dry) { console.log(`#${e.n} ${e.slot} seed ${seed}`); continue; }
    const t0 = Date.now();
    const r = await fetch(`${host}/prompt`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ prompt: g, client_id: clientId }) });
    if (!r.ok) { console.error(`#${e.n} ${e.slot}: ComfyUI said ${r.status} ${await r.text()}`); continue; }
    const { prompt_id } = await r.json();
    let img = null;
    for (;;) {
      await sleep(1500);
      const h = await (await fetch(`${host}/history/${prompt_id}`)).json();
      const run = h[prompt_id];
      if (!run) continue;
      if (run.status?.status_str === 'error') { console.error(`#${e.n} ${e.slot}: generation failed`); break; }
      img = Object.values(run.outputs ?? {}).flatMap((o) => o.images ?? [])[0];
      if (img || run.status?.completed) break;
    }
    if (!img) continue;
    const q = new URLSearchParams({ filename: img.filename, subfolder: img.subfolder ?? '', type: img.type ?? 'output' });
    fs.writeFileSync(file, Buffer.from(await (await fetch(`${host}/view?${q}`)).arrayBuffer()));
    console.log(`#${e.n} ${e.slot} -> ${file} (seed ${seed}, ${((Date.now() - t0) / 1000).toFixed(0)} s)`);
  }
}
