#!/usr/bin/env node
// Writes the rows of a new class, and the Ukrainian for them, into its migration (between the two "data" marks).
//
//   node scripts/newclass/build.mjs mimic supabase/migrations/0260_mimic.sql
//
// The database (every migration before this one) is read to refuse ids and names that are taken and effects nobody knows.
import pg from 'pg';
import { readFileSync, writeFileSync } from 'node:fs';
import { SKILL_COLS, PERK_COLS, arr, buildTree, describe, js, perkRow, q, r3, skillCost, skillRow, slug, upsert } from './lib.mjs';

const [which, file] = process.argv.slice(2);
const C = await import(`./${which}.mjs`);
const ID = C.CLASS.id;
const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const db = new pg.Client({ connectionString: url });
await db.connect();
const all = async (sql, p = []) => (await db.query(sql, p)).rows;
const problems = [], uk = new Map(), out = [];
/** Remembers the Ukrainian of a text; null means it is in the dictionary already. */
const T = ([en, ua]) => {
  if (ua === undefined) problems.push(`no Ukrainian: "${en}"`);
  if (ua) { if (uk.has(en) && uk.get(en) !== ua) problems.push(`two translations of "${en}": ${uk.get(en)} / ${ua}`); uk.set(en, ua); }
  else if (ua === null && !uk.has(en)) old.add(en);
  return en;
};
const old = new Set();   // texts that must already be in the dictionary
const head = (s, n) => out.push(`-- ${s}${n === undefined ? '' : ` (${n})`}`);

// ---- what is taken
const mine = (await all('select id from public.skills where class = $1 or subclass = any($2) or role = any($3)', [ID, C.SPECS.map((s) => s.id), C.ROLES.map((r) => r.id)])).map((r) => r.id);
const takenSkill = new Map((await all('select id, name from public.skills')).filter((r) => !mine.includes(r.id)).flatMap((r) => [[r.id, 1], [r.name.toLowerCase(), 1]]));
const effects = new Set([...(await all(`select distinct k from (select jsonb_object_keys(fx) k from public.perks where jsonb_typeof(fx) = 'object' union select jsonb_object_keys(ring_fx) from public.perks where jsonb_typeof(ring_fx) = 'object'
  union select jsonb_object_keys(effects) from public.masteries where class <> $1) x`, [ID])).map((r) => r.k), ...(C.NEW_EFFECTS ?? [])]);
// A subclass has its own short list of bonuses (role_fx on the server, ROLE_FX_LABEL on the client): anything else would do nothing.
const roleKeys = new Set((await all('select distinct jsonb_object_keys(effects) k from public.class_roles')).map((r) => r.k));
for (const r of C.ROLES) for (const k of Object.keys(r.effects)) if (!roleKeys.has(k)) problems.push(`${r.id}: a subclass cannot give ${k}`);
const checkFx = (where, fx) => { for (const k of Object.keys(fx)) if (!effects.has(k)) problems.push(`${where}: unknown effect ${k}`); };

// ---- skills
const skills = [], ids = new Set(), names = new Set();
const skill = (sk, o, res) => {
  const id = o.id ?? slug(sk[0]);
  if (takenSkill.has(id) || takenSkill.has(sk[0].toLowerCase())) problems.push(`skill taken: ${sk[0]}`);
  if (ids.has(id) || names.has(sk[0])) problems.push(`skill twice: ${sk[0]}`);
  ids.add(id); names.add(sk[0]);
  T([sk[0], sk[1]]); T(describe(sk, res)); if (sk[6].summon) T(sk[6].summon);
  skills.push(skillRow(sk, { cls: null, tome: false, ...o, id }, res));
};
C.CLASS_SKILLS.forEach((sk, i) => {
  const [lvl, mana, cd, tome, gold, points] = C.CLASS_SLOTS[i];
  skill(sk, { cls: ID, scope: 'class', sort: i < 7 ? lvl : 40 + i, lvl, mana, cd, tome, gold: gold ?? skillCost(lvl), points: points ?? (tome ? 2 : 1) }, C.RES.class);
});
for (const r of C.ROLES) r.skills.forEach((sk, i) => {
  const [lvl, mana, cd] = C.ROLE_SLOTS[i];
  skill(sk, { cls: ID, scope: 'role', role: r.id, sort: 60 + lvl, lvl, mana, cd, gold: skillCost(lvl), points: 1 }, C.RES[r.id]);
});
for (const s of C.SPECS) s.skills.forEach((sk, i) => {
  const [lvl, mana, cd, tome] = C.SPEC_SLOTS[i];
  skill(sk, { scope: 'subclass', sub: s.id, sort: 100 + lvl, lvl, mana, cd, tome, gold: skillCost(lvl), points: tome ? 2 : 1 }, C.RES[s.role]);
});

// ---- the empty pages of an Unwritten: what stands on them is the hero's own (table hero_pages)
(C.PAGES ?? []).forEach((lvl, i) => skill([`Page ${i + 1}`, `Сторінка ${i + 1}`, 'magic', 'arcane', 'It is empty. It is waiting for you to begin.', 'Вона порожня. Вона чекає, коли ви почнете.', { fx: { page: i + 1 } }],
  { id: `wr_${i + 1}`, cls: ID, scope: 'page', sort: 20 + i, lvl, mana: 0, cd: 5, gold: 0, points: 0 }, C.RES.class));

// ---- Echoes
if (C.ECHOES) {
  const dg = new Map((await all('select id, name, floors, min_level from public.dungeons')).map((d) => [d.id, d]));
  const r2 = (v) => Math.round(v * 100) / 100, x = (l, k) => (l ? [r2(l[0] * k), ...l.slice(1)] : l);   // whole percents read better
  let n = 0;
  for (const [mv, [en, ua, kind, dt, fe, fu, f, mana, cd]] of Object.entries(C.ECHOES))
    skill([`Echo: ${en}`, `Відлуння: ${ua}`, kind, dt, fe, fu, { ...f, fx: { ...f.fx, echo: mv } }], { id: `ec_${mv}`, cls: ID, scope: 'echo', sort: 200 + n++, lvl: 1, mana, cd, gold: 0, points: 0 }, C.RES.class);
  for (const [d, mv, dt, en, ua, fe, fu] of C.GREAT) {
    const [, , kind, , , , f, mana, cd] = C.ECHOES[mv], g = dg.get(d);
    if (!g) { problems.push(`no dungeon ${d}`); continue; }
    const up = { ...f, fx: { ...f.fx, echo: mv, of: `dg_${d}_${g.floors}_g` } };
    if (f.mult) up.mult = r2(f.mult * 1.5);
    if (f.dot) up.dot = x(f.dot, 1.5);
    for (const k of ['heal', 'shield', 'mana']) if (f[k]) up[k] = r2(f[k] * 1.4);
    if (f.weak) up.weak = x(f.weak, 1.35);
    if (f.buff) up.buff = [f.buff[0], r2(f.buff[1] * 1.4), f.buff[2]];
    if (f.fx?.mark) up.fx.mark = x(f.fx.mark, 1.4);
    if (f.fx?.counter) up.fx.counter = r2(f.fx.counter * 1.4);
    if (f.fx?.seal) up.fx.seal = f.fx.seal + 1;
    skill([en, ua, kind, dt, fe, fu, up], { id: `ec_g_${d}`, cls: ID, scope: 'echo', sort: 300 + n++, lvl: g.min_level, mana: Math.round(mana * 1.5), cd: cd + 1, gold: 0, points: 0 }, C.RES.class);
  }
}

// ---- what is always at hand, in no slot of its own: a button of the class, and the mixtures of a Flaskmaster
if (C.KIT) {
  C.KIT.forEach((k, i) => skill(k.sk, { id: k.id, cls: ID, scope: 'kit', role: k.role ?? null, sort: 190 + i, lvl: k.level, mana: k.mana, cd: k.cd, gold: 0, points: 0 }, C.RES.class));
  (C.MIXES ?? []).forEach(([m, sk], i) => skill([...sk.slice(0, 6), { ...sk[6], fx: { ...sk[6].fx, mix: m } }],
    { id: `mix_${m}`, cls: ID, scope: 'kit', role: 'flaskmaster', sort: 200 + i, lvl: 10, mana: 0, cd: 0, gold: 0, points: 0 }, C.RES.class));
}

if (C.MANNERS) {
  head('How a written skill is said, and what a draft is called', C.MANNERS.length + C.DRAFTS.length);
  out.push(upsert('page_words', 'id, sort, words, m', [...C.MANNERS.map(([id, en, ua, m], i) => `(${[q(id), i + 1, q(T([en, ua])), js(m)].join(', ')})`),
    ...C.DRAFTS.map((d, i) => `(${[q(`draft_${i + 1}`), 100 + i, q(T(d)), 'null'].join(', ')})`)], 'id'));
}

// ---- subclasses, specializations, masteries
head('Subclasses and specializations');
const roleSort = Number((await all('select max(sort) m from public.class_roles where class <> $1', [ID]))[0].m) + 1;
out.push(upsert('class_roles', 'id, class, name, role, blurb, effects, sort', C.ROLES.map((r, i) => {
  return `(${[q(r.id), q(ID), q(T(r.name)), q(T(r.role)), q(T(r.blurb)), js(r.effects), roleSort + i].join(', ')})`;
}), 'id'));
const takenSpec = new Set((await all('select id, name from public.subclasses where class <> $1', [ID])).flatMap((r) => [r.id, r.name.toLowerCase()]));
for (const s of C.SPECS) if (takenSpec.has(s.id) || takenSpec.has(s.name[0].toLowerCase())) problems.push(`specialization taken: ${s.id}`);
out.push(upsert('subclasses', 'id, class, name, description, sort, role', C.SPECS.map((s, i) => `(${[q(s.id), q(ID), q(T(s.name)), q(T(s.desc)), (i % 5) + 1, q(s.role)].join(', ')})`), 'id'));
head('Skills', skills.length); out.push(upsert('skills', SKILL_COLS, skills, 'id'));
const mast = {}, mastRows = [];
const mastery = (m, sub) => {
  const id = `m_${slug(m[0])}`;
  if (mast[id]) problems.push(`mastery twice: ${m[0]}`);
  checkFx(id, m[2]); mast[id] = { name: T([m[0], m[1]]), effects: m[2] };
  mastRows.push(`(${[q(id), q(ID), q(sub), q(m[0]), js(m[2]), mastRows.length].join(', ')})`);
  return id;
};
const general = C.MASTERIES.map((m) => mastery(m, null));
for (const s of C.SPECS) s.masteries.forEach((m) => mastery(m, s.id));
const takenM = await all('select id from public.masteries where class <> $1 and id = any($2)', [ID, Object.keys(mast)]);
if (takenM.length) problems.push(`mastery taken: ${takenM.map((r) => r.id)}`);
head('Masteries', mastRows.length); out.push(upsert('masteries', 'id, class, subclass, name, effects, sort', mastRows, 'id'));

// ---- oaths: the great ones lie behind the keystone of a crown
if (C.OATHS) {
  head('Oaths', C.OATHS.length);
  out.push(upsert('oaths', 'id, class, sort, name, words, rule, breaks, seals, min_level, subclass, perk', C.OATHS.map(([id, en, ua, we, wu, re, ru, breaks, seals, lvl, spec], i) => {
    const s = C.SPECS.find((x) => x.id === spec);
    if (spec && (!s || s.crown.cap[0] !== en)) problems.push(`${id}: the keystone of ${spec} is not called ${en}`);
    if (s) s.capLine = T([`It gives you a great oath. "${we}"`, `Він дає вам велику клятву. «${wu}»`]);
    return `(${[q(id), q(ID), i + 1, q(T([en, ua])), q(T([we, wu])), q(T([re, ru])), js(breaks), seals, lvl, q(spec ?? null), q(spec ? `${spec}_cap` : null)].join(', ')})`;
  }), 'id'));
}

// ---- the two trees
const gr = (await all("select name, rule, flavor from public.perks where kind = 'graft' limit 1"))[0];
const nodes = [];
for (const r of C.ROLES) {
  const t = r.trunk, spec = C.SPECS.filter((s) => s.role === r.id);
  T(t.fork[0]); T(t.fork[2]); T(t.fork[3]); T(t.fork[5]); T(t.combo[0]); T(t.combo[2]); T(t.curse[0]); T(t.curse[2]);
  for (const s of spec) {
    const c = s.crown; T(c.fork[0]); T(c.fork[2]); T(c.grow[0]); T(c.grow[5]); T(c.cap); T(c.high[0]); T(c.high[1]); T(c.last[0]); T(c.last[2]);
  }
  nodes.push(...buildTree({ role: r.id, name: r.name[0], blurb: r.blurb[0], lead: r.lead, ...C.TRUNK_MASTERIES, fork: t.fork, combo: t.combo, curse: t.curse }, spec, mast, [gr.name, gr.rule, gr.flavor]));
}
for (const n of nodes) { checkFx(n.id, n.fx); if (n.ring_fx) checkFx(n.id, n.ring_fx); }
const takenP = await all("select id from public.perks where id = any($1) and coalesce(req_role, '') <> all($2)", [nodes.map((n) => n.id), C.ROLES.map((r) => r.id)]);
if (takenP.length) problems.push(`tree node taken: ${takenP.map((r) => r.id)}`);
head('The trees', nodes.length); out.push(upsert('perks', PERK_COLS, nodes.map(perkRow), 'id'));
for (const [id, fx, name] of C.WEB_TRAVEL ?? []) out.push(`update public.perks set fx = ${js(fx)}, name = ${q(name)} where id = ${q(id)};`);

// ---- answers, training, companion tree, a hired one
head('Answers');
out.push(upsert('answers', 'id, class, sort, name, when_text, what, line, trig, ally, min_level, cd, dtype, fx', C.ANSWERS.map((a, i) =>
  `(${[q(a.id), q(ID), i + 1, q(T(a.name)), q(T(a.when)), q(T(a.what)), q(T(a.line)), arr(a.trig), !!a.ally, a.level, a.cd, q(a.dtype), js(a.fx)].join(', ')})`), 'id'));
head('Lessons of the trainer: the general ones are everybody\'s, two belong to a subclass, four to a mastery');
out.push(`insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'bard_', '${ID}_'), '${ID}', t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, null, null, t.sort
  from public.trainings t where t.master = 'bard' and t.role is null and t.mastery is null
on conflict (id) do nothing;`);
out.push(upsert('trainings', 'id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort', [
  ...C.ROLES.map((r, i) => { const [n, b, e, per] = r.drill; return `(${[q(`${ID}_role_${r.id}`), q(ID), q('class'), q(T(n)), q(T(b)), q(e), per, 8, 450, 10, 4, q(r.id), 'null', 19 + i].join(', ')})`; }),
  ...general.map((id, i) => { const [en, ua] = C.MASTERIES[i];
    return `(${[q(`study_${id}`), q(ID), q('class'), q(T([`Study: ${en}`, `Вивчення: ${ua}`])), q(T([`The bonuses of the ${en} mastery grow while you wear it.`, `Бонуси майстерності «${ua}» зростають, поки ви її носите.`])), q('mastery_one'), 0.1, 5, 400, 12, 6, 'null', q(id), 20 + i].join(', ')})`; }),
], 'id'));
const K = C.COMPANION, node = (br, l) => l.map(([n, d, max, kind, fx], i) => `(${[q(`cls_${ID}_${br}_${i}`), q(br === 'a' ? 'class' : 'class2'), q(ID), i, q(T(n)), q(T(d)), max, q(kind), js(fx)].join(', ')})`);
head('What a companion learns from a hero of this class');
out.push(upsert('companion_branches', 'cls, branch, title', [`(${q(ID)}, 'class', ${q(K.titles[0])})`, `(${q(ID)}, 'class2', ${q(K.titles[1])})`], 'cls, branch'));
out.push(upsert('companion_skills', C.COMPANION_SKILLS.cols, C.COMPANION_SKILLS.rows.map((r) => `(${r.map((v) => (typeof v === 'string' ? q(v) : v ?? 'null')).join(', ')})`), 'id'));
out.push(upsert('companion_nodes', 'id, branch, cls, depth, name, descr, max_rank, kind, fx', [...node('a', K.a), ...node('b', K.b)], 'id'));
const H = C.MERCENARY;
out.push(upsert('mercenaries', 'id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort, cls',
  [`(${[q(H.id), q(T(H.name)), q(H.icon), q(H.role), q(H.dmg_type), q(H.verb), H.hp_share, H.atk_share, H.def_share, H.heal_pct, H.taunt, H.min_level, H.base_cost, H.level_cost, q(T(H.blurb)), H.sort, q(ID)].join(', ')})`], 'id'));

// ---- the trainer and the first task (a hidden class has none: nobody is taught it)
const N = C.TRAINER;
head('The trainer stands in every city, and can be built in a new one');
out.push(`insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select regexp_replace(s.id, '_bard$', '_${ID}'), s.city, ${q(T(N.spot))}, s.kind, '${ID}', s.area, s.x + ${N.at[0]}, s.y + ${N.at[1]}, null, s.sort + ${N.at[2]}, null
  from public.city_spots s where s.npc = 'bard' and s.kind = 'trainer'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, sort = excluded.sort;`);
out.push(`insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort, build_secs, needs)
select '${ID}', ${q(N.spot[0])}, f.kind, '${ID}', f.area, ${N.fac_at[0]}, ${N.fac_at[1]}, ${q(T(N.fac))}, f.leader, f.cost, f.res, f.inv_pop, f.inv_stab, ${N.fac_at[2]}, f.build_secs, f.needs
  from public.city_facilities f where f.id = 'bard'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;`);
if (N.quest) out.push(upsert('quests', 'id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, reward_class',
  [`(${[q(`init_${ID}`), q(ID), q(T(N.quest.title)), q(T(N.quest.intro)), 1, q(N.quest.kind), q(N.quest.target), N.quest.need, 1, 15, 30, true, 1, q(ID)].join(', ')})`], 'id'));

// ---- the weapon and the head piece
const W = C.WEAPON, A = C.HEADGEAR;
head('The weapon of the class: what it is, the ten that are sold and forged, and the ones that have a name');
out.push(upsert('weapon_types', 'id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting',
  [`(${[q(W.wtype), q(T(W.name)), q(W.wtype), W.hands, true, W.magic ?? false, W.crit ?? 0, W.dbl ?? 0, W.dodge ?? 0, W.pierce ?? 0, W.stun ?? 0, W.speed ?? 1, W.reach, q(T(W.blurb)), W.sort, q(W.scale), W.far ?? 0, W.near ?? 0, W.brace ?? 0, W.opening ?? 0, W.parting ?? 0].join(', ')})`], 'id'));
out.push(upsert('proficiencies', 'id, name, kind, blurb, sort', [`(${[q(W.prof), q(T(W.profName)), q('weapon'), q(T(W.profBlurb)), W.profSort].join(', ')})`], 'id'));
/** Ten tiers copied from a line that exists: the same numbers, the class's own attributes (main, second). */
const copy = (from, to, tiers, name, attrs, over) => {
  const [req, part] = over.req ?? [attrs[0], 1];   // the attribute it asks for: its own, unless there is no such requirement (Resolve)
  const cols = 'id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power';
  const [main, second] = attrs, pick = (c, m, s) => (c === main ? m : c === second ? s : '0');
  return `insert into public.item_templates (${cols})
select '${to}_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, ${over.flavor ? q(over.flavor) : 't.flavor'}, ${over.wtype ? q(over.wtype) : 't.wtype'}, t.armor_type, ${over.prof ? q(over.prof) : 't.prof'}, t.prof_level,
       ${['str', 'agi', 'intellect', 'dex', 'vit', 'spirit', 'resolve'].map((c) => pick(c, 't.dex', 't.spirit')).join(', ')}, ${['str', 'agi', 'intellect', 'dex'].map((c) => (c !== req ? '0' : part === 1 ? 't.req_dex' : `round(t.req_dex * ${part})::int`)).join(', ')}, t.spell_power
  from (values ${tiers.map((x, i) => `(${i + 1}, ${q(T(name(x)))})`).join(', ')}) v(n, name)
  join public.item_templates t on t.id = '${from}_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, ${['str', 'agi', 'intellect', 'dex', 'vit', 'spirit', 'resolve'].map((c) => `${c} = excluded.${c}`).join(', ')};`;
};
out.push(copy('shop_lute', `shop_${W.wtype}`, W.tiers, W.tierName, W.attrs, { wtype: W.wtype, prof: W.prof, req: W.req }));
out.push(copy('shop_featherhat', `shop_${A.id}`, A.tiers, A.tierName, A.attrs, { flavor: T(A.flavor), req: A.req }));
out.push(`insert into public.item_templates (id, name, slot, rarity, min_level, atk, ${W.attrs[0]}, value, flavor, wtype, prof) values
(${q(W.starter)}, ${q(T(W.starterName))}, 'weapon', 'trash', 1, 4, 1, 2, ${q(T(W.starterFlavor))}, ${q(W.wtype)}, ${q(W.prof)}) on conflict (id) do nothing;`);
const lute = (await all("select min_level l, atk a from public.item_templates where id like 'shop_lute\\_%' order by min_level")).map((r) => [r.l, r.a]);
const atk = (L) => { let i = lute.findIndex(([l]) => l > L); if (i < 1) i = lute.length - 1; const [[a, x], [b, y]] = [lute[i - 1], lute[i]]; return x + ((y - x) * (L - a)) / (b - a); };
const profOf = (L) => [[62, 80], [52, 70], [42, 60], [30, 50], [25, 40], [20, 30], [15, 20], [10, 10], [5, 5]].find(([l]) => L >= l)?.[1] ?? 0;
const RAR = { common: [1, 2, 7.5, 1], uncommon: [1.06, 3, 6, 1.13], rare: [1.14, 5, 5.5, 1.8] };
const takenI = await all("select id from public.item_templates where id = any($1) and wtype is distinct from $2", [C.NAMED.map((n) => slug(n[2])), W.wtype]);
if (takenI.length) problems.push(`item taken: ${takenI.map((r) => r.id)}`);
const mons = new Map((await all('select id, level, zone_id from public.monsters where id = any($1)', [C.NAMED.map((n) => n[6])])).map((r) => [r.id, r]));
const own = C.NAMED.map(([L, rar, en, ua, fe, fu, mon]) => {
  if (Math.abs((mons.get(mon)?.level ?? 99) - L) > 2) problems.push(`${en}: monster ${mon} is level ${mons.get(mon)?.level}`);
  const [k, a0, per, val] = RAR[rar];
  return `(${[q(slug(en)), q(T([en, ua])), q('weapon'), q(rar), L, Math.round(atk(L) * k), Math.round(a0 + L / per), Math.round(L / 25), Math.round((0.75 + 2 / L) * L * L * val), q(T([fe, fu])), q(W.wtype), q(W.prof), profOf(L), Math.round(L * (W.req ? 0.55 : 1.08))].join(', ')})`;
});
out.push(upsert('item_templates', `id, name, slot, rarity, min_level, atk, ${W.attrs[0]}, ${W.attrs[1]}, value, flavor, wtype, prof, prof_level, req_${W.req?.[0] ?? W.attrs[0]}`, own, 'id'));
// An ordinary monster has one piece of its own already, so a named weapon belongs to the place where that monster lives.
out.push(upsert('zone_loot', 'zone_id, item_id, chance', C.NAMED.map((n) => `(${q(mons.get(n[6])?.zone_id)}, ${q(slug(n[2]))}, 0.02)`), 'zone_id, item_id'));

head('Sold, forged and found like every other line of gear');
out.push(`insert into public.shop_stock (npc, item_id, price, sort)
select case when s.item_id like 'shop\\_lute%' then '${W.shop}' else s.npc end, replace(replace(s.item_id, 'shop_lute', 'shop_${W.wtype}'), 'shop_featherhat', 'shop_${A.id}'), s.price, s.sort + ${C.SHOP_SORT}
  from public.shop_stock s where s.item_id like 'shop\\_lute\\_%' or s.item_id like 'shop\\_featherhat\\_%'
on conflict do nothing;`);
out.push(`insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, ${W.inputs}, r.gold, r.tier, ${W.recipeSort} + r.tier, '${W.craft}', r.prof_level, '${W.station}'
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_lute', 'shop_${W.wtype}') where r.id like 'r\\_shop\\_lute\\_%'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, r.inputs, r.gold, r.tier, r.sort + ${A.recipeSort}, r.prof, r.prof_level, r.station
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_featherhat', 'shop_${A.id}') where r.id like 'r\\_shop\\_featherhat\\_%'
on conflict (id) do nothing;`);
out.push(`-- A place gives as much loot as before: what is new takes its share from the market-made gear that was there.
with n as (
  select z.zone_id, replace(replace(z.item_id, 'shop_lute', 'shop_${W.wtype}'), 'shop_featherhat', 'shop_${A.id}') item_id, z.chance
    from public.zone_loot z where z.item_id like 'shop\\_lute\\_%' or z.item_id like 'shop\\_featherhat\\_%'
), fresh as (
  select n.* from n where not exists (select 1 from public.zone_loot z where z.zone_id = n.zone_id and z.item_id = n.item_id)
), k as (
  select f.zone_id, s.t / (s.t + sum(f.chance)) k from fresh f
    join (select zone_id, sum(chance) t from public.zone_loot where item_id like 'shop\\_%' group by 1) s using (zone_id) group by f.zone_id, s.t
), cut as (
  update public.zone_loot z set chance = round(z.chance * k.k, 5) from k where k.zone_id = z.zone_id and z.item_id like 'shop\\_%' returning 1
)
insert into public.zone_loot (zone_id, item_id, chance) select f.zone_id, f.item_id, round(f.chance * k.k, 5) from fresh f join k using (zone_id);
insert into public.monster_loot (monster_id, item_id, chance)
select m.monster_id, replace(replace(m.item_id, 'shop_lute', 'shop_${W.wtype}'), 'shop_featherhat', 'shop_${A.id}'), m.chance
  from public.monster_loot m where m.item_id like 'shop\\_lute\\_%' or m.item_id like 'shop\\_featherhat\\_%'
on conflict do nothing;`);

if (C.HIDES) {
  const tr = new Set((await all('select id from public.monster_traits')).map((r) => r.id));
  head('Hides', C.HIDES.length);
  out.push(upsert('hides', 'trait, sort, effects, flavor', C.HIDES.map(([id, , , fx, fe, fu], i) => {
    if (!tr.has(id)) problems.push(`no trait ${id}`); checkFx(`hide ${id}`, fx);
    return `(${[q(id), i + 1, js(fx), q(T([fe, fu]))].join(', ')})`;
  }), 'trait'));
  for (const t of tr) if (!C.HIDES.some((h) => h[0] === t)) problems.push(`no hide for ${t}`);
}
await db.end();
if (problems.length) { console.error(problems.join('\n')); process.exit(1); }

const A0 = '-- ---- data (written by scripts/newclass/build.mjs) ----', A1 = '-- ---- end of data ----';
let sql = readFileSync(file, 'utf8');
const i = sql.indexOf(A0), j = sql.indexOf(A1);
if (i < 0 || j < i) throw new Error('the migration has no data marks');
sql = `${sql.slice(0, i)}${A0}\n${out.join('\n\n')}\n${sql.slice(j)}`;
writeFileSync(file, sql);
for (const [en, t] of C.WEB_UK ?? []) uk.set(en, t);   // the nodes around the crest are written by hand in the migration
writeFileSync(new URL(`./${which}.uk.json`, import.meta.url), JSON.stringify([...uk], null, 0).replace(/\],\[/g, '],\n['));
console.log(`${skills.length} skills, ${mastRows.length} masteries, ${nodes.length} tree nodes, ${uk.size} texts with Ukrainian, ${old.size} known before:`);
console.log([...old].filter((s) => !uk.has(s)).join('\n'));
