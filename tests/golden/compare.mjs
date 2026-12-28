// Finds the differences between two answers or two tables, sorts out the ones that are meant (allowed.mjs), and tells the rest.
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const isId = (v) => typeof v === 'string' ? UUID.test(v) : Number.isInteger(v) && v >= 1e9; // every sequence of the world begins above a billion (world.mjs)
const isObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
/** The value as text, whatever the order of the keys. */
const stable = (v) => (Array.isArray(v) ? `[${v.map(stable)}]` : isObject(v) ? `{${Object.keys(v).sort().map((k) => `${k}:${stable(v[k])}`)}}` : JSON.stringify(v));
const short = (v, n = 150) => {
  const s = v === undefined ? '(nothing)' : JSON.stringify(v);
  return s.length > n ? `${s.slice(0, n)}… (${s.length} characters)` : s;
};

const OURS = /^(_test_migrations|migration_log|play_gucs_mark)$/; // different by nature: the lists of migrations, and a mark made of the numbers of transactions

/** A difference: { scenario, step, hero, fn, args, path, kind, a, b }, or with { table, row } for { step, hero, args }. kind: 'other', 'new' (only after), 'gone' (only before), 'order', 'refused'. */
export class Compare {
  /** `heroes`: who is who before and after. Only they may be numbered differently at the start (when both sides made their own world). */
  constructor(heroes, shared = { known: new Set() }) {
    Object.assign(this, { heroes, shared, found: [], notes: [], ab: new Map(), ba: new Map() });
    this.#walk(...heroes, '', []);
  }

  /** A comparison for one scenario, which begins on fresh databases. `add` takes in what it found. */
  part() { return new Compare(this.heroes, this.shared); }

  add({ found, notes }) {
    this.found.push(...found);
    for (const n of notes) this.note(n);
  }

  note(text) { if (!this.notes.includes(text)) this.notes.push(text); }

  /** The arguments of a call for the other side: what is numbered differently there gets the number it has there. */
  translated(args) { return this.ab.size ? JSON.parse(JSON.stringify(args), (_, v) => this.ab.get(v) ?? v) : args; }

  /** The numbers of two rows may differ, as long as it is the same pair everywhere. */
  #samePair(a, b) {
    if (typeof a !== typeof b || !isId(a) || !isId(b)) return false;
    if (this.ab.has(a) || this.ba.has(b)) return this.ab.get(a) === b;
    this.ab.set(a, b);
    this.ba.set(b, a);
    return true;
  }

  #walk(a, b, path, out) {
    if (out.length > 80 || Object.is(a, b) || this.#samePair(a, b)) return;
    if (Array.isArray(a) && Array.isArray(b)) {
      if (a.length > 1 && a.length === b.length) {
        const [x, y] = [a.map(stable), b.map(stable)];
        if (x.join() !== y.join() && x.sort().join('\n') === y.sort().join('\n')) return void out.push({ path, kind: 'order', a, b });
      }
      if (a.length !== b.length) out.push({ path: `${path}.length`, kind: 'other', a: a.length, b: b.length });
      for (let i = 0; i < Math.min(a.length, b.length); i++) this.#walk(a[i], b[i], `${path}[${i}]`, out);
    } else if (isObject(a) && isObject(b)) {
      for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) {
        const at = path ? `${path}.${k}` : k;
        if (!(k in a)) out.push({ path: at, kind: 'new', b: b[k] });
        else if (!(k in b)) out.push({ path: at, kind: 'gone', a: a[k] });
        else this.#walk(a[k], b[k], at, out);
      }
    } else out.push({ path: path || '(the answer)', kind: 'other', a, b });
  }

  /** x, y: { r: answer } or { e: [message, code] }. */
  answers(x, y, where) {
    const out = [];
    if (!x.e && !y.e) this.#walk(x.r, y.r, '', out);
    else if (x.e && y.e) { if (stable(x.e) !== stable(y.e)) out.push({ path: 'refused with other words', kind: 'refused', a: x.e, b: y.e }); }
    else out.push({ path: x.e ? 'refused before, answered now' : 'answered before, refused now', kind: 'refused', a: x.e ?? x.r, b: y.e ?? y.r });
    for (const d of out) this.found.push({ ...where, ...d });
  }

  /** Compares the tables that somebody has written in; `all`: every table. */
  async tables(A, B, scenario, { all = false } = {}) {
    const sides = [A, B];
    const [a, b] = await Promise.all(sides.map(async (S) => {
      await S.sql('select pg_stat_force_next_flush(), pg_stat_clear_snapshot()');
      return new Map((await S.sql(`select relname t, (n_tup_ins + n_tup_upd + n_tup_del)::int n from pg_stat_user_tables where schemaname = 'public'`)).map((r) => [r.t, r.n]));
    }));
    this.shared.columns ??= await Promise.all(sides.map(async (S) => new Map((await S.sql(`select table_name t, array_agg(column_name::text order by column_name) c from information_schema.columns where table_schema = 'public' group by 1`)).map((r) => [r.t, r.c]))));
    this.shared.keys ??= new Map((await A.sql(`select c.relname t, array(select a.attname::text from unnest(x.conkey) k join pg_attribute a on a.attrelid = x.conrelid and a.attnum = k) k
      from pg_constraint x join pg_class c on c.oid = x.conrelid where x.contype = 'p' and x.connamespace = 'public'::regnamespace`)).map((r) => [r.t, r.k]));
    const [ca, cb] = this.shared.columns;
    if (all) {
      for (const t of new Set([...a.keys(), ...b.keys()])) {
        if (!a.has(t) || !b.has(t)) { this.note(`table ${t} is only there ${a.has(t) ? 'before' : 'after'}`); continue; }
        const fresh = cb.get(t).filter((c) => !ca.get(t).includes(c)), gone = ca.get(t).filter((c) => !cb.get(t).includes(c));
        if (fresh.length) this.note(`table ${t} has new columns (not compared): ${fresh.join(', ')}`);
        if (gone.length) this.note(`table ${t} has lost columns: ${gone.join(', ')}`);
      }
    }
    const look = [...a.keys()].filter((t) => b.has(t) && !OURS.test(t) && (all || a.get(t) || b.get(t)));
    if (!look.length) return;
    const common = (t) => ca.get(t).filter((c) => cb.get(t).includes(c)).map((c) => `"${c}"`).join(', ');
    const sums = await Promise.all(sides.map((S) => S.sql(look.map((t) => `select '${t}' t, md5(coalesce(string_agg(h, '' order by h), '')) h from (select md5(row(${common(t)})::text) h from public."${t}") q`).join(' union all '))));
    const other = new Map(sums[1].map((r) => [r.t, r.h]));
    for (const { t, h } of sums[0]) if (other.get(t) !== h) await this.#rows(A, B, scenario, t, common(t), all);
  }

  async #rows(A, B, scenario, table, columns, all) {
    const [x, y] = await Promise.all([A, B].map(async (S) => (await S.sql(`select to_jsonb(q) r from (select ${columns} from public."${table}") q`)).map((r) => r.r)));
    const key = this.shared.keys.get(table) ?? Object.keys(x[0] ?? y[0] ?? {});
    const name = (row, ids) => key.map((c) => ids?.get(row[c]) ?? row[c]).join(' / ');
    const mine = new Map(x.map((r) => [name(r), r])), theirs = new Map(y.map((r) => [name(r, this.ba), r]));
    const differ = (id, d) => {
      const what = `${table} ${id} ${d.path} ${stable(d.a)} ${stable(d.b)}`;
      if (this.shared.known.has(what)) return; // the change itself did this, before anybody played
      if (all) this.shared.known.add(what);
      this.found.push({ scenario, table, fn: table, row: id, ...d });
    };
    for (const [id, row] of mine) {
      const at = [];
      if (theirs.has(id)) this.#walk(row, theirs.get(id), '', at);
      else at.push({ path: '', kind: 'gone', a: row });
      for (const d of at) differ(id, d);
    }
    for (const [id, row] of theirs) if (!mine.has(id)) differ(id, { path: '', kind: 'new', b: row });
  }

  /** Takes out what `rules` allow. Answers [the rest, [rule, how often]]. */
  sort(rules) {
    const used = rules.map((rule) => ({ rule, n: 0 }));
    const rest = this.found.filter((d) => {
      const u = used.find(({ rule: r }) => (!r.in || (r.in instanceof RegExp ? r.in.test(d.fn) : [r.in].flat().includes(d.fn))) && (!r.path || r.path.test(general(d.path))) && (!r.kind || [r.kind].flat().includes(d.kind)) && (!r.scenario || [r.scenario].flat().includes(d.scenario)));
      if (u) u.n++;
      return !u;
    });
    return [rest, used];
  }
}

/** The path without the numbers of places, so that alike differences look alike. */
const general = (path) => path.replace(/\[\d+\]/g, '[*]');

const WORDS = { other: '', new: '   (only after)', gone: '   (only before)', order: '   (the same things in another order)', refused: '' };
/** Prints the differences, alike ones together, in the order they came. */
export function show(found, most) {
  const kinds = new Map();
  for (const d of found) {
    const k = `${d.table ? 'table ' : ''}${d.fn} ${general(d.path)} ${d.kind}`;
    if (!kinds.has(k)) kinds.set(k, { d, n: 0, who: new Set(), scenarios: new Set() });
    const g = kinds.get(k);
    g.n++;
    if (d.hero) g.who.add(d.hero);
    g.scenarios.add(d.scenario);
  }
  console.log(`${found.length} differences of ${kinds.size} kinds:\n`);
  let i = 0;
  for (const { d, n, who, scenarios } of kinds.values()) {
    if (++i > most) break;
    const args = d.args && Object.keys(d.args).length ? short(d.args, 160) : '';
    const list = d.kind === 'order' ? (v) => short(v.map((x) => x?.id ?? x?.name ?? x), 200) : (v) => short(v, 200);
    console.log(`${String(i).padStart(3)}. ${d.scenario}${d.table ? `, at the end: table ${d.table}` : `, step ${d.step}: ${d.hero} → ${d.fn}(${args})`}`);
    console.log(`     ${d.table ? `row ${d.row.length > 60 ? `${d.row.slice(0, 60)}…` : d.row}${d.path && ': '}` : ''}${d.path}${WORDS[d.kind]}`);
    if (d.kind !== 'new') console.log(`       before: ${list(d.a)}`);
    if (d.kind !== 'gone') console.log(`       after : ${list(d.b)}`);
    if (n > 1) console.log(`       and ${n - 1} more like this${scenarios.size > 1 ? ` in ${[...scenarios].join(', ')}` : ''}${who.size > 1 ? ` (${[...who].slice(0, 8).join(', ')}${who.size > 8 ? '…' : ''})` : ''}`);
  }
  if (kinds.size > most) console.log(`\n… and ${kinds.size - most} more kinds: --most ${kinds.size} shows all.`);
}
