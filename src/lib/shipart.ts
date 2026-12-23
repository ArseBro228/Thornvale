// v0.37.2: draws a ship as SVG text. Every ship stands on the water line y = 0, has its middle at x = 0 and looks to the right. What it is made of gives it its colours:
// planks the hull, leather the sails, metal the fittings, the gem the eye of its figurehead, and the herb the paint of its rail and its flag.
export interface ShipLook {
  /** of the clip path: must be different for every ship on the page */ id: string;
  len: number; masts: number; /** sails on a mast */ tiers: number; guns?: number; /** how high the hull stands */ tall?: number;
  hull: string; trim: string; sail: string; flag?: string; iron?: string; gem?: string;
  /** 0 to 1: how whole the hull and the sails are */ hp?: number; rig?: number; /** figures on deck */ crew?: number;
}

const HULLS: Record<string, { len: number; masts: number; tiers: number; crew: number }> = {
  skiff: { len: 80, masts: 1, tiers: 1, crew: 2 }, cutter: { len: 108, masts: 1, tiers: 2, crew: 4 }, brig: { len: 142, masts: 2, tiers: 2, crew: 6 },
  frigate: { len: 172, masts: 3, tiers: 3, crew: 8 }, galleon: { len: 196, masts: 3, tiers: 3, crew: 10 },
};
const TALL: Record<string, number> = { even: 1, slim: 0.84, broad: 1.24, deep: 1.12 };
// By the number at the end of the material's id (which is not its tier).
const COLORS: Record<string, string[]> = {
  plank: ['#dccca8', '#a8743c', '#c4aa79', '#b7632f', '#68625c', '#c6552d', '#71803f', '#cdd2cf', '#5e94aa', '#ab3c4b', '#b3c3c2', '#8797bd', '#d39c3c', '#86332f', '#4a5333', '#e6dcc0', '#4d5a86', '#2b2730'],
  ingot: ['#c97c49', '#8d9398', '#d3dbe0', '#50535e', '#a4c2ea', '#dc5430', '#6f9d59', '#745f9b', '#67b4d6', '#da4a6c', '#a9d3e6', '#93a0d8', '#e0b03f', '#f0c94a', '#46567e', '#efe3c4', '#747a94', '#b03a2e'],
  leather: ['#b89a74', '#dcc8a2', '#b28a5e', '#8a6646', '#7f9a78', '#b4472f', '#6f7d48', '#665e80', '#a3a5a8', '#b75a6a', '#cfe0e6', '#474a70', '#c99a4c', '#7d5b45', '#7e2b2b', '#4b7f88', '#5b4a75', '#5d5b5e'],
  cutgem: ['#eef0ee', '#eda93b', '#58b98a', '#b1304a', '#3f73d6', '#cfd8f2', '#b7e3a0', '#7a6cd0', '#ff5a4a', '#ff7d9a', '#bfe8f5', '#5a5fd0', '#ffb347', '#9b4fd0', '#3b3f55', '#e6f0ea', '#5d3f8c', '#ff3b5c'],
  herb: ['#f1e7c8', '#b5382f', '#f4f1f7', '#8d8580', '#9fd4dc', '#4c5f92', '#c04a78', '#6a4a94', '#5aa7d6', '#3f8a4f', '#cfd9df', '#a7b0cf', '#e8b73a', '#6b2a86', '#26242a', '#e9e2cf', '#1f2a55', '#8e1414'],
};
/** The colour a material gives to its part of a ship. */
export const partColor = (res: string | undefined): string => {
  const [kind, n] = (res ?? '').split('_');
  return COLORS[kind]?.[Number(n) - 1] ?? '#8a7a62';
};

/** How a ship of this hull, build and these materials looks. */
export function shipLook(s: { hull: string; build: string; parts: Record<string, string> }, more: { id: string; hp?: number; rig?: number; crew?: number; guns?: number }): ShipLook {
  const h = HULLS[s.hull] ?? HULLS.skiff;
  return {
    len: h.len * (s.build === 'slim' ? 1.08 : 1), masts: h.masts, tiers: h.tiers, tall: TALL[s.build] ?? 1, hull: partColor(s.parts.plank),
    sail: `color-mix(in srgb,${partColor(s.parts.leather)} 62%,#f3ead2)`, trim: partColor(s.parts.herb), iron: partColor(s.parts.ingot), gem: partColor(s.parts.cutgem), crew: h.crew, ...more,
  };
}

export function shipSvg(o: ShipLook): string {
  const { len: L, masts, tiers, guns = 0, hull, trim, sail, hp = 1, rig = 1, crew = 0, flag = trim, iron = '#454b4d' } = o;
  const h = (10 + L * 0.13) * (o.tall || 1), x0 = -L / 2, x1 = L / 2,
    dk = (c: string, k: number) => `color-mix(in srgb,${c} ${100 - k}%,#120b05)`, lt = (c: string, k: number) => `color-mix(in srgb,${c} ${100 - k}%,#fff)`;
  const n = (v: number) => v.toFixed(1), body = `M${n(x0)} ${n(-h * 1.62)}Q${n(x0 + L * 0.03)} ${n(-h * 1.18)} ${n(x0 + L * 0.24)} ${n(-h * 1.1)}L${n(x1 - L * 0.2)} ${n(-h)}Q${n(x1 - L * 0.05)} ${n(-h * 1.05)} ${n(x1 + L * 0.03)} ${n(-h * 1.42)}Q${n(x1 - L * 0.03)} ${n(-h * 0.1)} ${n(x1 - L * 0.17)} ${n(h * 0.3)}L${n(x0 + L * 0.12)} ${n(h * 0.3)}Q${n(x0 + L * 0.01)} ${n(-h * 0.4)} ${n(x0)} ${n(-h * 1.62)}Z`;
  let s = '', id = `ship-${o.id}`;
  // Masts, yards and sails, from the stern to the bow. Torn sails go first from the top.
  let left = Math.ceil(masts * tiers * rig - 0.001);
  for (let m = 0; m < masts; m++) {
    const x = masts === 1 ? x0 + L * 0.5 : x0 + L * (0.22 + (0.52 * m) / (masts - 1)), H = L * (masts === 1 ? 0.92 : 0.74 + (m === Math.floor(masts / 2) ? 0.12 : 0)), top = -h - H;
    s += `<path d="M${n(x)} ${n(-h)}V${n(top)}" stroke="#3b2715" stroke-width="${n(L * 0.018 + 1)}"/><path d="M${n(x)} ${n(top + 4)}L${n(x - L * 0.17)} ${n(-h)}M${n(x)} ${n(top + 4)}L${n(x + L * 0.15)} ${n(-h)}" stroke="#2a1d10" stroke-width=".7" opacity=".6"/>`;
    for (const y of [-h - 5, -h - H * 0.52]) s += `<rect x="${n(x - L * 0.017 - 1)}" y="${n(y)}" width="${n(L * 0.034 + 2)}" height="${n(1.6 + L * 0.008)}" rx="1" fill="${iron}"/>`;
    const each = (H * 0.86) / tiers;
    for (let t = 0; t < tiers; t++) {
      const y = -h - H * 0.1 - each * (t + 1), w = L * (masts === 1 ? 0.2 : 0.135) * (1 - t * 0.17), hh = each * 0.9, b = w * 0.55, ok = left-- > 0;
      s += `<path d="M${n(x - w - 3)} ${n(y)}H${n(x + w + 3)}" stroke="#3b2715" stroke-width="2"/>`;
      if (ok) s += `<path d="M${n(x - w)} ${n(y)}Q${n(x - w + b)} ${n(y + hh / 2)} ${n(x - w - 1)} ${n(y + hh)}Q${n(x)} ${n(y + hh * 0.9)} ${n(x + w + 1)} ${n(y + hh)}Q${n(x + w + b)} ${n(y + hh / 2)} ${n(x + w)} ${n(y)}Z" fill="${sail}"/><path d="M${n(x + w * 0.35)} ${n(y)}Q${n(x + w * 0.35 + b)} ${n(y + hh / 2)} ${n(x + w * 0.35)} ${n(y + hh * 0.94)}L${n(x + w + 1)} ${n(y + hh)}Q${n(x + w + b)} ${n(y + hh / 2)} ${n(x + w)} ${n(y)}Z" fill="${dk(sail, 26)}"/>`;
      else s += `<path d="M${n(x - w)} ${n(y)}l${n(w * 0.3)} ${n(hh * 0.5)}l${n(w * 0.2)} ${n(-hh * 0.3)}l${n(w * 0.25)} ${n(hh * 0.45)}l${n(w * 0.3)} ${n(-hh * 0.65)}Z" fill="${dk(sail, 34)}"/>`;
    }
    s += `<path d="M${n(x)} ${n(top)}q${n(L * 0.05)} -5 ${n(L * 0.09)} 0t${n(L * 0.07)} 0v${n(L * 0.045)}q${n(-L * 0.035)} 5 ${n(-L * 0.07)} 0t${n(-L * 0.09)} 0Z" fill="${flag}"/>`;
  }
  const bow = `<path d="M${n(x1 - L * 0.06)} ${n(-h * 1.15)}L${n(x1 + L * 0.17)} ${n(-h * 1.75)}" stroke="#3b2715" stroke-width="${n(L * 0.014 + 1)}"/>` + (rig > 0.35 ? `<path d="M${n(x1 + L * 0.15)} ${n(-h * 1.72)}L${n(x1 - L * 0.13)} ${n(-h - L * 0.52)}Q${n(x1 - L * 0.02)} ${n(-h - L * 0.2)} ${n(x1 - L * 0.1)} ${n(-h * 1.2)}Z" fill="${lt(sail, 14)}"/>` : '');
  let men = '';
  for (let i = 0; i < crew; i++) {
    const x = x0 + L * (0.13 + (0.68 * (i + 0.5)) / Math.max(crew, 5)), y = -h * (x < x0 + L * 0.22 ? 1.28 : 1.06);
    men += `<path d="M${n(x - 2.4)} ${n(y)}v-7q2.4 -3 4.8 0v7Z" fill="${['#8c3b2b', '#3f5d6b', '#7d7444', '#51415f'][i % 4]}"/><circle cx="${n(x)}" cy="${n(y - 10.5)}" r="2.6" fill="#dcb48c"/>`;
  }
  let ports = '';
  for (let i = 0; i < guns; i++) {
    const x = x0 + L * (0.24 + (0.52 * (i + 0.5)) / guns), y = -h * 0.55;
    ports += `<rect x="${n(x - 4)}" y="${n(y - 3.5)}" width="8" height="7" fill="#160d06"/><rect x="${n(x - 5)}" y="${n(y - 6)}" width="10" height="2.4" fill="${trim}"/><rect x="${n(x - 1.6)}" y="${n(y - 1.6)}" width="9" height="3.4" fill="${iron}"/>`;
  }
  let holes = '';
  for (let i = 0; i < Math.round((1 - hp) * 8); i++) {
    const x = x0 + L * (0.18 + ((i * 37) % 62) / 100), y = -h * (0.2 + ((i * 53) % 60) / 100);
    holes += `<path d="M${n(x - 5)} ${n(y)}l3 -5l4 1l4 -2l1 6l-4 4l-5 -1Z" fill="#0d0703"/>`;
  }
  const ax = x1 - L * 0.15, ay = -h * 0.62, a = 0.7 + L / 190;
  const anchor = `<path d="M${n(ax)} ${n(ay - 6 * a)}V${n(ay + 5 * a)}M${n(ax - 3 * a)} ${n(ay - 3 * a)}h${n(6 * a)}M${n(ax - 5 * a)} ${n(ay + a)}q${n(a * 0.5)} ${n(4.5 * a)} ${n(5 * a)} ${n(4.5 * a)}t${n(5 * a)} ${n(-4.5 * a)}" fill="none" stroke="${iron}" stroke-width="${n(1.5 * a)}" stroke-linecap="round"/>`;
  return `<g fill="none" stroke-linecap="round">${s}</g>${bow}${men}<path d="${body}" fill="${hull}"/><clipPath id="${id}"><path d="${body}"/></clipPath><g clip-path="url(#${id})"><path d="M${n(x0)} ${n(-h * 0.2)}H${n(x1 + 9)}V${n(h)}H${n(x0)}Z" fill="${dk(hull, 42)}"/><path d="M${n(x0)} ${n(-h * 0.86)}Q0 ${n(-h * 0.62)} ${n(x1 + 9)} ${n(-h)}M${n(x0)} ${n(-h * 0.36)}Q0 ${n(-h * 0.16)} ${n(x1 + 9)} ${n(-h * 0.5)}" fill="none" stroke="${dk(hull, 48)}" stroke-width="1.4"/><path d="M${n(x0)} ${n(-h * 1.5)}Q${n(x0 + L * 0.05)} ${n(-h * 1.08)} ${n(x0 + L * 0.24)} ${n(-h * 1.0)}L${n(x1 - L * 0.2)} ${n(-h * 0.9)}Q${n(x1 - L * 0.05)} ${n(-h * 0.95)} ${n(x1 + L * 0.03)} ${n(-h * 1.3)}" fill="none" stroke="${trim}" stroke-width="${n(1.5 + L * 0.008)}"/><path d="M${n(x0 + L * 0.03)} ${n(-h * 1.12)}h${n(L * 0.035)}v${n(h * 0.24)}h${n(-L * 0.035)}ZM${n(x0 + L * 0.09)} ${n(-h * 1.02)}h${n(L * 0.035)}v${n(h * 0.24)}h${n(-L * 0.035)}Z" fill="#ffd98a"/>${ports}${anchor}${holes}</g>${o.gem ? `<circle cx="${n(x1 + L * 0.035)}" cy="${n(-h * 1.36)}" r="${n(L * 0.05)}" fill="${o.gem}" opacity=".28"/><path d="M${n(x1 + L * 0.005)} ${n(-h * 1.5)}q${n(L * 0.05)} ${n(-L * 0.03)} ${n(L * 0.06)} ${n(L * 0.02)}q${n(-L * 0.005)} ${n(L * 0.05)} ${n(-L * 0.045)} ${n(L * 0.075)}Z" fill="#d9b25c" stroke="#3a2612" stroke-width=".8"/><circle cx="${n(x1 + L * 0.042)}" cy="${n(-h * 1.5 + L * 0.012)}" r="${n(1.3 + L * 0.007)}" fill="${o.gem}" stroke="#3a2612" stroke-width=".7"/>` : ''}`;
}

// ---- the beasts of the sea ("Battles at Sea") ----
/** `body`, `limbs`: 0 to 1, how whole they are. `held`: it has its arms round the ship on its left. A beast stands on y = 0 and looks to the left. */
export interface BeastLook { body?: number; limbs?: number; held?: boolean }
const wounds = (body: number, x0: number, x1: number, y0: number, y1: number, c = '#3a0f14') => {
  let s = '';
  for (let i = 0; i < Math.round((1 - body) * 7); i++) s += `<path d="M${(x0 + ((i * 41) % 97) / 97 * (x1 - x0)).toFixed(0)} ${(y0 + ((i * 59) % 89) / 89 * (y1 - y0)).toFixed(0)}l9 5l-3 7l-10 -3Z" fill="${c}"/>`;
  return s;
};
const BEASTS: Record<string, (o: Required<BeastLook>) => string> = {
  kraken({ body, limbs, held }) {
    const A: [number, number, number, number][] = [[-74, -96, -40, 0], [-108, -58, 24, 1], [70, -104, 40, 0], [104, -66, -22, 1], [-140, -34, -30, 1], [140, -40, 30, 1]];
    let s = '';
    for (const [x, y, c, thin] of A.slice(0, Math.ceil(limbs * 6 - 0.001))) {
      const r = held && x < 0 ? -56 : 0, root = `M${x * 0.6} 14Q${x * 0.6 + c} ${y * 0.5} ${x + r} ${y}`, tip = `q${x < 0 ? -22 : 22} -26 ${x < 0 ? 4 : -4} -38q${x < 0 ? 20 : -20} 2 ${x < 0 ? 12 : -12} 22`;
      s += `<path d="${root}${tip}" fill="none" stroke="#3a1f33" stroke-width="${thin ? 17 : 22}" stroke-linecap="round"/><path d="${root}${tip}" fill="none" stroke="#8d4a62" stroke-width="${thin ? 11 : 15}" stroke-linecap="round"/><path d="${root}" fill="none" stroke="#dba7a0" stroke-width="4" stroke-dasharray="1 11" stroke-linecap="round"/>`;
    }
    return `${s}<path d="M-58 22Q-72 -30 -44 -84Q-20 -132 10 -132Q46 -126 54 -76Q68 -28 58 22Z" fill="#8d4a62"/><path d="M10 -132Q46 -126 54 -76Q68 -28 58 22H22Q44 -50 10 -132Z" fill="#6a3450"/><path d="M-44 -84Q-20 -132 10 -132Q-14 -108 -26 -62Z" fill="#b7717c"/><g fill="#6a3450"><circle cx="-6" cy="-96" r="6"/><circle cx="14" cy="-108" r="4"/><circle cx="-20" cy="-78" r="4"/><circle cx="22" cy="-86" r="5"/></g><ellipse cx="-28" cy="-22" rx="15" ry="12" fill="#ffd36b"/><ellipse cx="-31" cy="-22" rx="4" ry="11" fill="#150808"/><ellipse cx="24" cy="-20" rx="13" ry="11" fill="#eebb52"/><ellipse cx="21" cy="-20" rx="4" ry="10" fill="#150808"/><path d="M-46 -38L-12 -28M42 -36L12 -27" stroke="#3a1f33" stroke-width="7" stroke-linecap="round"/>${wounds(body, -40, 46, -100, -40)}`;
  },
  long_serpent({ body, limbs, held }) {
    // Coils out of the water from the neck to the tail; the first ones go when it is hurt.
    const n = Math.ceil(limbs * 3 - 0.001), coil = (x: number, w: number, h: number) => `<path d="M${x - w} 24V-6Q${x - w} ${-h} ${x} ${-h}T${x + w} -6V24" fill="none" stroke="#173b38" stroke-width="31"/><path d="M${x - w} 24V-6Q${x - w} ${-h} ${x} ${-h}T${x + w} -6V24" fill="none" stroke="#3f8276" stroke-width="25"/><path d="M${x - w - 6} 24V-6Q${x - w - 6} ${-h - 7} ${x} ${-h - 7}T${x + w + 6} -6V24" fill="none" stroke="#7fc0a4" stroke-width="5" stroke-dasharray="3 9"/><path d="M${x - w * 0.5} ${-h - 12}l5 -13l7 11M${x - 5} ${-h - 17}l6 -14l7 14M${x + w * 0.4} ${-h - 13}l8 -11l4 13" fill="#c9573f" stroke="#5c2118" stroke-width="1.5"/>`;
    let s = '';
    if (n > 2) s += `<path d="M150 24Q168 -14 148 -44Q176 -34 186 -58Q194 -20 176 24Z" fill="#2f6b62" stroke="#173b38" stroke-width="3"/>`;
    if (n > 1) s += coil(104, 26, 44);
    if (n > 0) s += coil(26, 34, 66);
    const x = held ? -34 : 0;
    return `${s}<path d="M${-34 + x} 26Q${-74 + x * 0.5} -44 ${-34 + x} -88Q${-6 + x} -112 ${-30 + x} -130" fill="none" stroke="#173b38" stroke-width="37"/><path d="M${-34 + x} 26Q${-74 + x * 0.5} -44 ${-34 + x} -88Q${-6 + x} -112 ${-30 + x} -130" fill="none" stroke="#3f8276" stroke-width="30"/><path d="M${-46 + x} 22Q${-84 + x * 0.5} -44 ${-45 + x} -92" fill="none" stroke="#d8cf9a" stroke-width="8" stroke-dasharray="6 3"/><g transform="translate(${x} 0)"><path d="M-8 -150Q-14 -118 -48 -112Q-84 -108 -112 -122Q-96 -128 -84 -127Q-104 -134 -116 -146Q-84 -160 -52 -162Q-20 -166 -8 -150Z" fill="#3f8276" stroke="#173b38" stroke-width="3"/><path d="M-116 -146Q-100 -133 -78 -130L-62 -133L-66 -125L-52 -129L-48 -120Q-84 -108 -112 -122Q-100 -128 -88 -127Q-106 -136 -116 -146Z" fill="#7c2a2f"/><path d="M-104 -138l3 8l5 -5M-88 -132l2 8l6 -6" fill="#f3ead2"/><circle cx="-54" cy="-146" r="7" fill="#ffd36b"/><path d="M-57 -152v12" stroke="#150808" stroke-width="4"/><path d="M-66 -158L-42 -152" stroke="#173b38" stroke-width="5" stroke-linecap="round"/><path d="M-22 -160L4 -186L0 -158L26 -168L8 -146L26 -136L-6 -134Z" fill="#c9573f" stroke="#5c2118" stroke-width="2"/></g>${wounds(body, -62, 44, -84, -34)}`;
  },
  saltback({ body, limbs }) {
    const f = limbs > 0.5, b = limbs > 0.05;
    return `${b ? `<path d="M74 18Q118 6 146 -14Q154 14 116 26Z" fill="#5e7050" stroke="#26301f" stroke-width="3"/>` : ''}<path d="M-124 20Q-118 -62 -34 -92Q34 -108 92 -62Q124 -34 126 20Z" fill="#6d6247" stroke="#2b2517" stroke-width="4"/><path d="M-124 20Q-122 -4 -112 -24Q0 -2 118 -20Q126 0 126 20Z" fill="#8d8160"/><g fill="none" stroke="#2b2517" stroke-width="3" opacity=".75"><path d="M-68 -74L-46 -14M-14 -97L-8 -8M44 -91L38 -10M92 -62L78 -16M-100 -44Q0 -66 108 -44"/></g><g fill="#eef1ea"><path d="M-54 -83q12 -14 26 -9q8 -12 22 -6q10 -4 14 5q-32 6 -62 10Z"/><path d="M50 -89q12 -8 20 3q10 0 14 10Z" opacity=".9"/></g><path d="M8 -97Q4 -128 16 -148" fill="none" stroke="#5b3d22" stroke-width="6"/><path d="M16 -148Q-12 -156 -20 -136Q-2 -142 14 -146Q0 -132 4 -120Q14 -134 17 -146Q30 -138 34 -122Q42 -146 17 -148Q34 -164 50 -152Q36 -168 16 -148Z" fill="#6f8d49" stroke="#2f401d" stroke-width="1.5"/><path d="M58 -84h22v-18h-22Z" fill="#a8743c"/><path d="M54 -101L69 -115L84 -101Z" fill="#7a3a26"/>
      <path d="M-104 16Q-122 -34 -158 -46Q-190 -52 -196 -30Q-200 -14 -178 -12Q-152 -8 -146 18Z" fill="#7f9468" stroke="#26301f" stroke-width="3"/><path d="M-196 -30Q-212 -22 -206 -10Q-196 -16 -178 -14" fill="#c9b36a" stroke="#26301f" stroke-width="2"/><ellipse cx="-172" cy="-34" rx="7" ry="6" fill="#ffd36b"/><path d="M-174 -39v10" stroke="#150808" stroke-width="3.500"/><path d="M-184 -44L-162 -41" stroke="#26301f" stroke-width="5" stroke-linecap="round"/><path d="M-150 -26l12 8M-144 -10l12 6" stroke="#5e7050" stroke-width="3"/>${f ? `<path d="M-84 14Q-112 30 -142 26Q-128 -2 -78 -4Z" fill="#7f9468" stroke="#26301f" stroke-width="3"/>` : ''}${wounds(body, -88, 90, -70, -20)}`;
  },
  lantern_whale({ body, limbs }) {
    return `${limbs > 0.05 ? `<path d="M128 ${20}Q150 -30 138 -62Q112 -72 104 ${limbs > 0.5 ? -100 : -78}Q136 -92 148 -74Q162 -98 196 ${limbs > 0.5 ? -104 : -80}Q188 -74 158 -62Q172 -24 160 20Z" fill="#33415e" stroke="#131a2b" stroke-width="3"/>` : ''}<path d="M-168 20Q-186 -52 -128 -96Q-64 -134 16 -108Q92 -82 134 20Z" fill="#3d4d6e" stroke="#131a2b" stroke-width="4"/><path d="M-168 20Q-178 -16 -164 -46Q-96 -16 -34 -30Q30 -30 92 20Z" fill="#a9b7c4"/><g fill="none" stroke="#5f7189" stroke-width="2.500"><path d="M-150 -26Q-98 2 -40 -8M-146 -8Q-96 14 -44 6M-120 14Q-80 22 -30 16"/></g><path d="M-164 -46Q-96 -16 -34 -30" fill="none" stroke="#131a2b" stroke-width="5"/><path d="M-160 -42Q-98 -14 -44 -26L-54 -34Q-104 -26 -156 -50Z" fill="#ffd98a"/><circle cx="-112" cy="-34" r="26" fill="#ffd36b" opacity=".3"/><circle cx="-112" cy="-33" r="8" fill="#fff3c4"/><ellipse cx="-62" cy="-52" rx="7" ry="6" fill="#ffd36b"/><path d="M-64 -57v10" stroke="#131a2b" stroke-width="3.500"/><g fill="#7d8ea6"><circle cx="-108" cy="-82" r="4"/><circle cx="-88" cy="-94" r="3"/><circle cx="-124" cy="-68" r="3"/><circle cx="14" cy="-86" r="4"/><circle cx="34" cy="-74" r="3"/></g><path d="M-26 -118q-10 -28 -30 -32M-22 -118q0 -30 -4 -42M-18 -118q12 -26 30 -30" fill="none" stroke="#dcecf0" stroke-width="4" stroke-linecap="round"/><path d="M-18 14Q-2 -10 26 -8Q22 18 -4 28Z" fill="#33415e" stroke="#131a2b" stroke-width="3"/>${wounds(body, -50, 92, -84, -36)}`;
  },
  leviathan({ body, limbs, held }) {
    // An open mouth with a sea behind it. The lighthouse it swallowed still burns, deep in its throat; the fins on its back go one after the other.
    const n = Math.ceil(limbs * 4 - 0.001), jaw = held ? 16 : 0;
    const fin = (x: number, y: number, h: number) => `<path d="M${x - 24} ${y + 14}Q${x - 6} ${y - h * 0.5} ${x + 22} ${y - h}Q${x + 20} ${y - h * 0.4} ${x + 34} ${y + 18}Z" fill="#4c6f78" stroke="#101d24" stroke-width="3"/><path d="M${x - 8} ${y + 8}Q${x + 4} ${y - h * 0.4} ${x + 18} ${y - h * 0.82}M${x + 8} ${y + 10}Q${x + 14} ${y - h * 0.3} ${x + 20} ${y - h * 0.7}" fill="none" stroke="#7fa3a4" stroke-width="2.500"/>`;
    const spots: [number, number, number][] = [[4, -186, 52], [72, -174, 46], [132, -138, 38], [182, -88, 30]];
    const teeth = (x0: number, y0: number, x1: number, y1: number, k: number, len: number) => Array.from({ length: k }, (_, i) => {
      const t = (i + 0.5) / k, x = x0 + (x1 - x0) * t, y = y0 + (y1 - y0) * t, l = len * (1 - t * 0.45);
      return `<path d="M${(x - 8).toFixed(0)} ${y.toFixed(0)}L${(x - 3).toFixed(0)} ${(y + l).toFixed(0)}L${(x + 8).toFixed(0)} ${y.toFixed(0)}Z"/>`;
    }).join('');
    return `${spots.slice(0, n).map(([x, y, h]) => fin(x, y, h)).join('')}<path d="M-196 ${-128 + jaw}Q-150 -196 -50 -204Q90 -208 170 -120Q214 -66 226 26H-216Q-214 8 -196 2Z" fill="#2c4a55" stroke="#101d24" stroke-width="5"/>
      <path d="M-50 -204Q90 -208 170 -120Q214 -66 226 26H150Q150 -110 -50 -204Z" fill="#1d343e"/><path d="M-196 ${-128 + jaw}Q-110 ${-120 + jaw} -44 -64Q-18 -34 -44 -14Q-120 0 -204 8Z" fill="#3d0f18" stroke="#101d24" stroke-width="4"/>
      <path d="M-120 ${-104 + jaw}Q-60 -76 -40 -48Q-34 -26 -66 -14L-130 -6Q-96 -50 -120 ${-104 + jaw}Z" fill="#1c060b"/><circle cx="-72" cy="-52" r="30" fill="#ffd36b" opacity=".28"/><path d="M-78 -12L-75 -46H-69L-66 -12Z" fill="#e8e0c8"/><path d="M-77 -24h10M-76 -36h8" stroke="#a33a26" stroke-width="5"/><rect x="-77" y="-55" width="10" height="9" fill="#fff3c4"/><path d="M-79 -55L-72 -62L-65 -55Z" fill="#7a3a26"/><path d="M-78 -51L-196 -66V-34Z" fill="#ffe9a3" opacity=".3"/>
      <g fill="#f3ead2" stroke="#6b5f45" stroke-width="1.5">${teeth(-192, -126 + jaw, -56, -72, 7, 34)}${teeth(-200, 7, -64, -10, 7, -27)}</g>
      <path d="M-206 10Q-150 -8 -100 2T-40 -8L-44 24H-214Z" fill="#8fc1c0" opacity=".75"/>
      <ellipse cx="-66" cy="-146" rx="17" ry="12" fill="#ffd36b"/><ellipse cx="-71" cy="-146" rx="4.500" ry="11" fill="#150808"/><path d="M-94 -168L-42 -154" stroke="#101d24" stroke-width="8" stroke-linecap="round"/>
      <g fill="#c9c4ac" opacity=".8"><circle cx="24" cy="-150" r="6"/><circle cx="42" cy="-138" r="4"/><circle cx="12" cy="-134" r="4"/><circle cx="96" cy="-96" r="7"/><circle cx="116" cy="-82" r="4"/><circle cx="70" cy="-60" r="5"/><circle cx="146" cy="-40" r="5"/></g>
      <path d="M36 -204v-34M36 -230h26M52 -201l8 -29" stroke="#5b3d22" stroke-width="5"/><path d="M38 -230Q58 -226 62 -212L38 -208Z" fill="#b9ad8c"/><path d="M10 -40Q60 -60 120 -30M0 -16Q60 -36 140 -6" fill="none" stroke="#47707a" stroke-width="4"/>${wounds(body, -30, 160, -150, -20)}`;
  },
};
export const beastSvg = (id: string, o: BeastLook = {}): string => (BEASTS[id] ?? BEASTS.kraken)({ body: 1, limbs: 1, held: false, ...o });

/** The ships of the corsairs: dark wood, rust-red sails, a black flag. */
export function corsairLook(id: string, more: { id: string; hp?: number; rig?: number; crew?: number }): ShipLook {
  const h = HULLS[id === 'corsair_frigate' ? 'frigate' : id === 'corsair_brig' ? 'brig' : 'cutter'];
  return { len: h.len, masts: h.masts, tiers: h.tiers, guns: { cutter: 3, brig: 5, frigate: 7 }[id === 'corsair_frigate' ? 'frigate' : id === 'corsair_brig' ? 'brig' : 'cutter'], hull: '#352c2b', trim: '#a33a26', sail: '#a8573f', flag: '#17120f', crew: h.crew, ...more };
}
/** Gun ports that are drawn on one side of a hull. */
export const gunsDrawn = (hull: string, n: number) => Math.min({ skiff: 1, cutter: 3, brig: 5, frigate: 7, galleon: 8 }[hull] ?? 3, Math.ceil(n / 2));
