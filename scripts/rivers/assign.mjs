// Which family of monsters lives in which new land: the ones written for its level, the least used first, never the same as a new neighbour if that can be helped.
import { FAMILIES } from '../lib/kingdomfauna.mjs';
export const NEW_BAND = [6, 14];
export function assign(layout, sideOf) {
  const used = {}, out = new Map();
  const list = [...layout.news].filter((n) => n.kind !== 'isle').sort((a, b) => a.level - b.level || a.id.localeCompare(b.id));
  for (const n of list) {
    const side = n.side ?? 'thornwild', fams = [...(side in { thornwild: 1, ashcross: 1 } ? [] : [{ id: `r_${side}`, lv: NEW_BAND }]), ...FAMILIES[side]];
    let fit = fams.filter((f) => n.level >= f.lv[0] && n.level <= f.lv[1]);
    if (!fit.length) fit = fams;
    const near = (id) => [...out].filter(([m, f]) => f === id && Math.hypot(m.p[0] - n.p[0], m.p[1] - n.p[1]) < 3).length;
    const f = fit.map((x) => [x.id, (used[x.id] ?? 0) + near(x.id) * 1.5]).sort((a, b) => a[1] - b[1] || a[0].localeCompare(b[0]))[0][0];
    used[f] = (used[f] ?? 0) + 1; out.set(n, f);
  }
  return out;
}
