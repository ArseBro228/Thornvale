// v0.39.0: the mannequin. A hero of any people wears the very drawings of their gear (lib/forgeart.ts): every piece keeps its shape, the color of its material, of its temper and of its heart.
// The figure stands on a canvas of 400 by 640. A drawing of gear is 400 by 400; WEAR says where on the figure a point of it lies, and how big it gets.
import { inked, mixed, type Ink, type Picture } from './artkit';
import { drawing } from './gearart.svelte';
import type { EquipSlot } from './types';

/** One worn piece: the key of its drawing, its colors, how ornate it is. */
export interface Dressed { key: string; slot: string; wtype?: string | null; ink: Ink; heart?: string | null; rich?: number }
export type Outfit = Partial<Record<EquipSlot, Dressed>>;
export interface Figure { race?: string | null; look?: string | null }

/** Point of the drawing, point of the figure, scale, turn. */
type Spot = [cx: number, cy: number, x: number, y: number, s: number, turn?: number];
const HAND = { l: [92, 346], r: [308, 346] } as const;

// ---- what a hero looks like without gear
interface Folk { skin: string; hair: string; sx: number; sy: number; ears: 'round' | 'long' | 'small'; beard?: boolean; eye: string }
const FOLK: Record<string, Folk> = {
  human: { skin: '#dba985', hair: '#5a3a26', sx: 1, sy: 1, ears: 'round', eye: '#3d5a6b' },
  sylvan: { skin: '#cfc19a', hair: '#7d8f4a', sx: 0.95, sy: 1.03, ears: 'long', eye: '#4f7a3a' },
  stonekin: { skin: '#b98769', hair: '#9a4a2a', sx: 1.12, sy: 0.88, ears: 'round', beard: true, eye: '#c77a2a' },
  hrim: { skin: '#b7c9d4', hair: '#eef2f4', sx: 1.08, sy: 1.04, ears: 'round', beard: true, eye: '#5aa0cf' },
  pell: { skin: '#c98f63', hair: '#33251f', sx: 0.94, sy: 0.88, ears: 'small', eye: '#6b4a2a' },
  thornblood: { skin: '#a98a9c', hair: '#2a1f2e', sx: 0.98, sy: 1, ears: 'long', eye: '#c24a5e' },
};
const SHIRT = '#b9aa88', CLOTH = '#5d4c3c';


const mix = mixed;
const dark = (c: string, p = 0.72) => mix(c, '#000000', p), light = (c: string, p = 0.66) => mix(c, '#ffffff', p);
const F = (c: string, d: string) => `<path d="${d}" fill="${c}"/>`;
const L = (c: string, w: number, d: string) => `<path d="${d}" fill="none" stroke="${c}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`;
/** The same on the other side. */

/** sleeve: what the arms wear under a chest piece, down to the wrist when it is long. */
function bodyArt(k: Folk, sleeve: string | null, long: boolean): string {
  const LINEN = sleeve ?? SHIRT, s = k.skin, sd = dark(s, 0.76), sl = light(s, 0.72);
  const arm = (right: boolean) => {
    const a = right ? sd : s;
    const one = L(dark(LINEN, right ? 0.62 : 0.8), 36, 'M136 178L112 252') + L(a, 25, 'M110 258L94 330') + (long ? L(right ? dark(LINEN, 0.8) : LINEN, 28, 'M111 254L97 316') : '') + L(right ? LINEN : light(LINEN, 0.8), 30, right ? 'M136 178L112 252' : 'M133 178L109 250')
      + F(a, 'M80 330Q82 320 95 320Q108 322 107 336L105 358Q103 374 92 375Q80 374 79 358Z') + L(dark(s, 0.6), 2, 'M87 356V368M94 358V370');
    return right ? `<g transform="translate(400 0) scale(-1 1)">${one}</g>` : one;
  };
  return [
    // legs: trousers, then bare feet
    L(s, 26, 'M165 540L164 584'), L(sd, 26, 'M235 540L236 584'), F(s, 'M150 578H178V602H132Q134 588 150 578Z'), F(sd, 'M250 578H222V602H268Q266 588 250 578Z'),
    F(CLOTH, 'M138 318H262L264 420L254 556H214L203 372H197L186 556H146L136 420Z'), F(dark(CLOTH), 'M200 318H262L264 420L254 556H214L203 372H200Z'), F(light(CLOTH, 0.85), 'M138 318L136 420L146 556H155L147 420L150 318Z'),
    arm(false), arm(true),
    // neck and shirt
    F(sd, 'M184 112H216V158H184Z'), F(s, 'M184 112H204V158H184Z'),
    F(LINEN, 'M172 146Q200 168 228 146Q262 152 274 172L262 238L262 334H138L138 238L126 172Q138 152 172 146Z'), F(dark(LINEN, 0.8), 'M200 158Q216 156 228 146Q262 152 274 172L262 238V334H200Z'), F(light(LINEN, 0.75), 'M126 172L138 238V334H147V238L137 168Z'),
    L(dark(LINEN, 0.55), 2.5, 'M200 162V214M193 176L207 184M193 190L207 198'),
    sl ? '' : '',
  ].join('');
}
/** Hair behind the head, only where no closed helmet sits on it. */
const LONG = 'M200 46Q246 48 244 104Q246 146 254 176Q230 190 200 188Q170 190 146 176Q154 146 156 104Q154 48 200 46Z';
function headArt(race: string, k: Folk, look: string | null | undefined, hat: 'none' | 'hat' | 'helm'): { back: string; head: string; hair: string } {
  const s = k.skin, sd = dark(s, 0.8), h = k.hair, woman = look === 'f', ink = dark(s, 0.34);
  const ears = k.ears === 'long' ? F(s, 'M170 92L140 70Q146 98 170 110Z') + `<g transform="translate(400 0) scale(-1 1)">${F(sd, 'M170 92L140 70Q146 98 170 110Z')}</g>`
    : k.ears === 'small' ? F(s, 'M169 90L154 82Q155 102 170 108Z') + `<g transform="translate(400 0) scale(-1 1)">${F(sd, 'M169 90L154 82Q155 102 170 108Z')}</g>`
      : F(s, 'M170 88Q158 86 160 98Q162 110 171 110Z') + `<g transform="translate(400 0) scale(-1 1)">${F(sd, 'M170 88Q158 86 160 98Q162 110 171 110Z')}</g>`;
  const face = [
    ears, F(s, 'M200 52Q234 54 232 96Q231 116 216 128Q208 136 200 136Q192 136 184 128Q169 116 168 96Q166 54 200 52Z'), F(sd, 'M200 52Q234 54 232 96Q231 116 216 128Q208 136 200 136V108L206 104L200 88Z'),
    // eyes, brows, nose, mouth
    F('#f5efe2', 'M178 95Q185 88 193 95Q185 101 178 95Z'), F('#e6dcc8', 'M207 95Q215 88 222 95Q215 101 207 95Z'), `<circle cx="186" cy="95" r="3.4" fill="${k.eye}"/><circle cx="214" cy="95" r="3.4" fill="${k.eye}"/><circle cx="186" cy="95" r="1.6" fill="#120d0a"/><circle cx="214" cy="95" r="1.6" fill="#120d0a"/>`,
    L(ink, woman ? 2 : 1.6, 'M177 94Q185 87 194 95M206 95Q215 87 223 94'), L(dark(h, 0.7), woman ? 2.4 : 3.6, woman ? 'M176 85Q184 79 193 84M207 84Q216 79 224 85' : 'M175 85Q184 81 194 86M206 86Q216 81 225 85'),
    L(mix(s, ink, 0.55), 2, 'M200 96L204 109L198 111'), L(woman ? mix('#a8434a', s, 0.75) : mix(ink, s, 0.7), woman ? 3.2 : 2.4, 'M191 121Q200 125 209 121'),
  ];
  if (race === 'thornblood') face.push(L('#5b2f4a', 2, 'M172 104L180 112L176 120M228 104L220 112L224 120M200 60V70M193 64L200 72L207 64'));
  if (race === 'hrim') face.push(L(mix('#4f86a8', s, 0.7), 2.4, 'M176 106L184 112M224 106L216 112'));
  if (race === 'pell') face.push(...[[182, 106], [188, 109], [178, 110], [218, 106], [212, 109], [222, 110]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r="1.1" fill="${dark(s, 0.62)}"/>`));
  const beard = k.beard && !woman ? F(h, race === 'stonekin' ? 'M168 100Q174 118 188 116Q200 112 212 116Q226 118 232 100Q236 140 222 170L212 196L200 180L188 196L178 170Q164 140 168 100Z' : 'M168 102Q176 120 188 117Q200 113 212 117Q224 120 232 102Q234 132 216 152Q200 164 184 152Q166 132 168 102Z') + F(dark(h, 0.8), race === 'stonekin' ? 'M200 114Q206 114 212 116Q226 118 232 100Q236 140 222 170L212 196L200 180Z' : 'M200 115Q206 115 212 117Q224 120 232 102Q234 132 216 152Q208 158 200 159Z') + L(mix('#7a3a35', s, 0.6), 3, 'M193 123Q200 126 207 123') : '';
  // hair on top: the cap of a hat hides it
  const top = woman ? F(h, 'M200 42Q240 44 240 92Q240 116 246 134Q230 122 229 92Q222 74 200 66Q178 74 171 92Q170 122 154 134Q160 116 160 92Q160 44 200 42Z') + F(dark(h, 0.8), 'M200 42Q240 44 240 92Q240 116 246 134Q230 122 229 92Q222 74 200 66Z')
    : F(h, 'M200 42Q240 42 236 92L230 82Q226 66 210 64Q188 70 174 64Q170 74 170 84L164 92Q160 42 200 42Z') + F(dark(h, 0.8), 'M200 42Q240 42 236 92L230 82Q226 66 210 64L200 66Z');
  const back = woman && hat !== 'helm' ? F(dark(h, 0.66), LONG) : '';
  return { back, head: face.join('') + beard, hair: hat === 'none' ? top : hat === 'hat' ? `<g clip-path="inset(0)">${woman ? F(h, 'M162 88Q160 120 154 134Q170 124 171 92Z') + `<g transform="translate(400 0) scale(-1 1)">${F(dark(h, 0.8), 'M162 88Q160 120 154 134Q170 124 171 92Z')}</g>` : F(h, 'M166 84L168 104L172 86Z') + F(dark(h, 0.8), 'M234 84L232 104L228 86Z')}</g>` : '' };
}

// ---- where the pieces go
/** Heads: the point of the drawing that lies between the eyes (200, 94), the scale; open: the face shows in the dark opening; hat: the hair shows under it. */
const HEAD: Record<string, { at: [number, number, number]; open?: boolean; hat?: boolean }> = {
  helm: { at: [200, 214, 0.33] }, plume: { at: [200, 214, 0.33] }, hood: { at: [200, 200, 0.36], open: true }, band: { at: [194, 200, 0.29], hat: true }, hat: { at: [200, 318, 0.35], hat: true }, crown: { at: [200, 290, 0.33], hat: true }, mask: { at: [200, 190, 0.3], hat: true },
  bascinet: { at: [200, 190, 0.34] }, greathelm: { at: [200, 192, 0.35] }, hornedhelm: { at: [200, 230, 0.36] }, wingedhelm: { at: [200, 230, 0.36] }, kettlehat: { at: [200, 270, 0.36], open: true }, shishak: { at: [200, 270, 0.36], open: true }, wolfhead: { at: [200, 290, 0.38], open: true },
  bandana: { at: [200, 272, 0.35], hat: true }, cowl: { at: [204, 200, 0.36] }, tricorn: { at: [200, 300, 0.36], hat: true }, furhat: { at: [200, 280, 0.36], hat: true }, wizardhat: { at: [200, 336, 0.38], hat: true }, turban: { at: [200, 300, 0.35], hat: true }, mitre: { at: [200, 350, 0.33], hat: true }, hornedhood: { at: [200, 220, 0.36] },
};
/** Long shoulder pieces: the cloth falls behind the hero, the collar lies in front. */
const CLOAK: Record<string, { cut: number; s: number; top: number }> = { cape: { cut: 146, s: 1.2, top: 64 }, starcloak: { cut: 142, s: 1.2, top: 52 } };
const SHOULDERS: Record<string, Spot> = {
  cape: [200, 84, 200, 156, 0.58], starcloak: [200, 72, 200, 156, 0.58], shawl: [200, 104, 200, 150, 0.6], furcollar: [200, 150, 200, 158, 0.62], pelerine: [200, 116, 200, 152, 0.62], feathermantle: [200, 130, 200, 154, 0.62], highcollar: [200, 250, 200, 176, 0.62],
};
/** Chest pieces that leave the arms bare. */
const BARE = ['vest', 'knifeharness'];
/** Robes and long coats stand out so far that a long weapon has to lean away from them. */
const WIDE = ['chest_robe', 'kaftan', 'battlerobe', 'vestment', 'runerobe', 'starrobe', 'longcoat'];
const HANDS_PAIR = ['vambraces', 'widesleeves'];
interface Hold { y: number; x?: number; s: number; turn?: number; /** swings away from the hero */ flip?: boolean }
const GRIP: Record<string, Hold> = {
  slash1: { y: 305, s: 0.7, turn: -12 }, slash2: { y: 318, s: 0.92, turn: -10 }, pierce1: { y: 294, s: 0.6, turn: -14 }, pierce2: { y: 300, s: 0.82, turn: -9 }, blunt1: { y: 318, s: 0.68, turn: -12 }, blunt2: { y: 320, s: 0.92, turn: -9 },
  pole1: { y: 262, s: 1.28, turn: -7 }, pole2: { y: 280, s: 1.28, turn: -7 }, chain: { y: 300, x: 140, s: 0.7, flip: true }, clockhand: { y: 316, s: 0.8, turn: -8 }, gravespade: { y: 150, s: 0.9, turn: -3 }, trident: { y: 270, s: 1.25, turn: -7 }, twinblade: { y: 200, s: 1, turn: -8 },
  vowblade: { y: 318, s: 0.92, turn: -10 }, bannerspear: { y: 270, x: 170, s: 1.25, turn: -7 }, scythe: { y: 239, x: 240, s: 1.08, turn: -5 }, quill: { y: 330, s: 0.7, turn: -14 }, bow: { y: 200, x: 248, s: 0.98, turn: 3 }, crossbow: { y: 290, s: 0.72, turn: -6 }, pistol: { y: 328, s: 0.44, turn: -30 }, musket: { y: 320, s: 0.98, turn: -4 }, blunderbuss: { y: 318, s: 0.74, turn: -10 },
  qstaff: { y: 210, s: 1.25, turn: -6 }, staff: { y: 262, s: 1.12, turn: -8 }, wand: { y: 292, s: 0.56, turn: -16 }, totem: { y: 330, s: 0.72, turn: -9 }, deck: { y: 300, s: 0.27, turn: -6 }, grimoire: { y: 210, s: 0.3, turn: -8 }, lute: { y: 250, s: 0.62, turn: 0 },
};
/** Drawings that are held in another way than the rest of their kind. */
const GRIP_OF: Record<string, Partial<Hold>> = { flail: { flip: true }, greatflail: { flip: true, s: 0.8 }, threestaff: { x: 200, y: 212, s: 0.72, turn: 30 }, pennonlance: { s: 0.95, flip: true }, horsetail: { flip: true }, bannerspear: { flip: true }, warstandard: { s: 1.05 }, bardiche: { flip: true }, pole2: { flip: true }, axe: { flip: true } };
/** Long weapons stand behind the hero, so that they hide neither face nor gear; the hand closes around them in front. */
const LONG_ONES = ['slash2', 'blunt2', 'pierce2', 'pole1', 'pole2', 'gravespade', 'trident', 'twinblade', 'vowblade', 'bannerspear', 'scythe', 'qstaff', 'staff', 'totem', 'bow', 'musket'];
/** The grip of a drawing: the middle of its wrapping, if it has one. */
function gripOf(p: Picture, d: { x?: number; y: number }): [number, number] {
  const at = p.shapes.filter((s) => !s.turn && s.line === 't' && s.width === 4).map((s) => /^M(-?[\d.]+) (-?[\d.]+)l(\d+(?:\.\d+)?) -8$/.exec(s.d)).filter(Boolean).map((m) => [+m![1] + +m![3] / 2, +m![2] - 4]);
  if (!at.length) return [d.x ?? 200, d.y];
  const mid = (i: number) => at.reduce((a, v) => a + v[i], 0) / at.length;
  return [mid(0), mid(1)];
}

/** A belt without the loop that goes around the back. */
const frontOf = (p: Picture): Picture => ({ ...p, shapes: p.shapes.filter((x, i) => i > 0 || x.fill !== 'b--') });

/** Where to look: a hero with one long weapon steps aside a little, so that the weapon is seen whole. */
export const figureBox = (worn: Outfit): string => `${LONG_ONES.includes(worn.hand1?.wtype ?? '') && !worn.hand2 ? (WIDE.includes(worn.chest?.key ?? '') ? -128 : -112) : LONG_ONES.includes(worn.hand2?.wtype ?? '') && !worn.hand1 ? -28 : -70} -40 540 665`;
const num = (v: number) => Math.round(v * 10) / 10;
let n = 0;
/** The figure with everything it wears, as SVG of 400 by 640. */
export function figureArt(who: Figure, worn: Outfit, uid = `d${n++}`): string {
  const race = who.race && FOLK[who.race] ? who.race : 'human', folk = FOLK[race];
  const out: string[] = [], defs: string[] = [];
  let c = 0;
  const art = (d: Dressed, s: number, m: { flat?: boolean; front?: boolean } = {}) => inked(m.front ? frontOf(drawing(d.key)) : drawing(d.key), d.ink, { rich: d.rich ?? 0, uid: `${uid}${c++}`, tilt: !m.flat, rim: 3 / s });
  const spot = ([cx, cy, x, y, s, turn = 0]: Spot, mx = 1, my = 1) => `translate(${x} ${y}) rotate(${turn}) scale(${s * mx} ${s * my}) translate(${-cx} ${-cy})`;
  /** A piece with a heart shines in its color. */
  const glow = (d: Dressed, s: number) => { if (!d.heart) return ''; const id = `${uid}h${c++}`; defs.push(`<filter id="${id}" x="-40%" y="-40%" width="180%" height="180%"><feDropShadow dx="0" dy="0" stdDeviation="${num(7 / s)}" flood-color="${d.heart}" flood-opacity=".95"/></filter>`); return ` filter="url(#${id})"`; };
  const place = (d: Dressed, at: Spot, o: { mx?: number; my?: number; flat?: boolean; front?: boolean } = {}) => `<g transform="${spot(at, o.mx, o.my)}"${glow(d, at[4])}>${art(d, at[4], o)}</g>`;
  const mirror = (s: string) => `<g transform="translate(400 0) scale(-1 1)">${s}</g>`;
  const part = (slot: EquipSlot, s: string) => out.push(`<g data-slot="${slot}">${s}</g>`);

  /** A weapon by its grip in the left hand of the picture. */
  const inHand = (w: Dressed) => { const g = { ...(GRIP[w.wtype ?? ''] ?? GRIP.slash1), ...GRIP_OF[w.key] }, [gx, gy] = GRIP_OF[w.key]?.y ? [g.x ?? 200, g.y] : gripOf(drawing(w.key), g); return place(w, [gx, gy, HAND.l[0] + 1, HAND.l[1], g.s, (g.turn ?? 0) - (WIDE.includes(worn.chest?.key ?? '') && LONG_ONES.includes(w.wtype ?? '') ? 3 : 0)], { flat: true, mx: g.flip ? -1 : 1 }); };

  const h = worn.head, hd = h ? HEAD[h.key] ?? { at: [200, 214, 0.34] as [number, number, number] } : null;
  const head = headArt(race, folk, who.look, !hd ? 'none' : hd.hat ? 'hat' : 'helm');
  const sh = worn.shoulders, cloak = sh ? CLOAK[sh.key] : undefined;

  // behind the hero
  if (worn.backpack) part('backpack', place(worn.backpack, [200, 220, 200, 222, 0.62]));
  if (sh && cloak) part('shoulders', place(sh, [200, cloak.top, 200, 146, cloak.s], { flat: true }));
  for (const [slot, left] of [['hand1', true], ['hand2', false]] as const) if (LONG_ONES.includes(worn[slot]?.wtype ?? '')) part(slot, left ? inHand(worn[slot]!) : mirror(inHand(worn[slot]!)));
  const ch = worn.chest;
  out.push(head.back, bodyArt(folk, ch ? (ch.key.startsWith('chest_heavy') || ch.ink.metal ? '#5a4c40' : mixed(ch.ink.b, '#1a1410', 0.72)) : null, !!ch && !BARE.includes(ch.key)));
  if (worn.legs) part('legs', place(worn.legs, [200, 40, 200, 316, 0.7], { flat: true }));
  if (worn.feet) { const s = place(worn.feet, [187, 350, 166, 604, 0.385], { mx: -0.9, flat: true }); part('feet', s + mirror(s)); }
  if (worn.chest) part('chest', place(worn.chest, chestSpot(worn.chest.key), { flat: true }));
  if (worn.belt) part('belt', place(worn.belt, [200, 226, 200, 320, 0.38], { flat: true, front: true }));
  if (worn.artifact) part('artifact', L('#3b2c20', 3, 'M246 322Q262 330 262 344') + place(worn.artifact, [200, 200, 262, 372, 0.17], { flat: true }));
  if (sh && !cloak) part('shoulders', place(sh, SHOULDERS[sh.key] ?? [200, 97, 200, 152, 0.56], { flat: true }));
  if (sh && cloak) { defs.push(`<clipPath id="${uid}cl"><rect x="0" y="-40" width="400" height="${cloak.cut + 40}"/></clipPath>`); part('shoulders', `<g transform="${spot(SHOULDERS[sh.key])}"><g clip-path="url(#${uid}cl)">${art(sh, SHOULDERS[sh.key][4], { flat: true })}</g></g>`); }
  if (worn.necklace) part('necklace', place(worn.necklace, [200, 60, 200, 146, 0.24], { flat: true }));

  // the head
  out.push(head.head, head.hair);
  if (h && hd) {
    const at: Spot = [hd.at[0], hd.at[1], 200, 94, hd.at[2]], hole = hd.open ? drawing(h.key).shapes.find((s) => s.fill === 'k') : undefined;
    part('head', place(h, at, { flat: true }));
    if (hole) { defs.push(`<clipPath id="${uid}fc"><path d="${hole.d}" transform="${spot(at)}"/></clipPath>`); out.push(`<g clip-path="url(#${uid}fc)">${head.head}</g>`); }
  }

  // the hands: weapon first, the glove closes over it
  const FIST = ['knuckles', 'gauntlet'];
  const hold = (slot: 'hand1' | 'hand2', left: boolean) => {
    const w = worn[slot]; if (!w || LONG_ONES.includes(w.wtype ?? '')) return;
    const [x] = HAND.l, wrap = (s: string) => part(slot, left ? s : mirror(s));
    if (w.slot === 'shield') return wrap(place(w, [200, 200, 100, 312, 0.5], { flat: true }));
    if (FIST.includes(w.wtype ?? '')) return wrap(place(w, [200, 300, x, 330, 0.24], { my: -1, flat: true }));
    if (w.wtype === 'lute') return out.push(`<g data-slot="${slot}">${place(w, [200, 280, 196, 292, 0.62, -58], { flat: true })}</g>`);
    wrap(inHand(w));
  };
  const fist = (slot: 'hand1' | 'hand2') => FIST.includes(worn[slot]?.wtype ?? '');
  if (!fist('hand1')) hold('hand1', true);
  if (worn.hand2 && worn.hand2.slot !== 'shield' && !fist('hand2')) hold('hand2', false);
  // fingers around what is held
  const thumb = (c1: string) => F(c1, 'M80 338Q78 330 88 330H100Q108 330 106 340L105 362Q103 374 92 375Q80 374 79 360Z') + L(dark(c1, 0.6), 2, 'M81 344H104M80 354H104M81 364H102');
  if (worn.hand1 && !fist('hand1')) out.push(thumb(folk.skin));
  if (worn.hand2 && worn.hand2.slot !== 'shield' && !fist('hand2')) out.push(mirror(thumb(dark(folk.skin, 0.8))));
  const gl = worn.hands;
  if (gl) {
    if (gl.key === 'archerbracers') { const s = place(gl, [200, 200, 101, 290, 0.25, 12], { flat: true }); part('hands', s + mirror(s)); }
    else if (HANDS_PAIR.includes(gl.key)) {
      defs.push(`<clipPath id="${uid}hl"><rect x="-40" y="-40" width="240" height="480"/></clipPath>`);
      const s = `<g transform="${spot([100, 200, 101, 292, gl.key === 'widesleeves' ? 0.36 : 0.3, 12])}"><g clip-path="url(#${uid}hl)">${art(gl, 0.33, { flat: true })}</g></g>`;
      part('hands', s + mirror(s));
    } else { const s = place(gl, [198, 200, 93, 334, 0.25, 10], { my: -1, flat: true }); part('hands', s + mirror(s)); }
  }
  if (fist('hand1')) hold('hand1', true);
  if (fist('hand2')) hold('hand2', false);
  if (worn.hand2?.slot === 'shield') hold('hand2', false);
  // rings: a stone on the finger
  for (const [slot, left] of [['ring1', true], ['ring2', false]] as const) {
    const r = worn[slot]; if (!r) continue;
    const s = `<circle cx="86" cy="352" r="7" fill="${r.ink.w}"/><path d="M86 344L93 352L86 360L79 352Z" fill="${r.ink.b}"/><path d="M86 344L86 352L79 352Z" fill="${light(r.ink.b, 0.5)}"/>`;
    part(slot, left ? s : mirror(s));
  }
  return `<defs>${defs.join('')}</defs><ellipse cx="200" cy="606" rx="${Math.round(118 * folk.sx)}" ry="13" fill="#000" opacity=".45"/><g transform="translate(200 604) scale(${folk.sx} ${folk.sy}) translate(-200 -604)">${out.join('')}</g>`;
}
const chestSpot = (key: string): Spot => (WIDE.includes(key) && key !== 'longcoat' ? [200, 50, 200, 148, 0.82] : key === 'longcoat' ? [200, 60, 200, 146, 0.86] : [200, 78, 200, 150, 0.73]);
