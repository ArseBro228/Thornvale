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
export function shipLook(s: { hull: string; build: string; parts: Record<string, string> }, more: { id: string; hp?: number; crew?: number }): ShipLook {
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
