<script module lang="ts">
  // v0.42.9: what this tab has loaded stays for as long as the page is open. Every visit used to fetch all of it again,
  // some twenty requests and 5 MB, while the server works on only two requests at once for everybody.
  type Section = 'ui' | 'code' | 'content';
  interface Row { s: Section; k: string; t: string; src: string | null; by: string | null; at: string }
  type Content = [category: string, english: string, where: string][];
  type Catalog = { ui: [string, string, string][]; code: [string, string, string][] };

  /** `rows`: the translations of a language, good for as long as the language has this revision. */
  const cache: { content: Content | null; catalog: Catalog | null; synced: number; rows: Map<string, { rev: number; rows: Row[] }> } =
    { content: null, catalog: null, synced: 0, rows: new Map() };
  /** Loads on their way: somebody who leaves the tab and comes back waits for these instead of starting again. */
  let contentJob: Promise<Content> | null = null;
  const rowJobs = new Map<string, Promise<Row[]>>();
</script>

<script lang="ts">
  // v0.19.2: admins manage the game's languages: add one, translate it, see what is missing or outdated,
  // export / import files, and publish it for players (Settings > Language).
  import Fold from './Fold.svelte';
  import Info from './Info.svelte';
  import { onMount } from 'svelte';
  import { supabase } from '../lib/supabase';
  import { adminCall, game, toast } from '../lib/game.svelte';
  import { errText } from '../lib/logtext.svelte';
  import { i18n, pluralCategories, announcementTemplate, loadPhrases, setLang, type LangInfo } from '../lib/i18n/index.svelte';
  import { store } from '../lib/store';

  type Status = 'missing' | 'outdated' | 'done' | 'unused';
  interface Entry {
    id: string; // section + key
    s: Section;
    k: string;
    en: string; // English text today
    cat: string;
    where: string;
    tr: string; // saved translation ('' = none)
    src: string | null; // English it was translated from
    by: string | null;
    status: Status;
  }

  const CATS = ['Interface', 'Guide', 'Admin panel', 'NPC dialogue', 'Fight log', 'Errors', 'Server messages', 'Items', 'Skills',
    'Skill tree', 'Hero & races', 'Monsters', 'Places', 'NPCs & quests', 'Announcements', 'Patch notes'];
  const PAGE = 40;
  const LS_ADMIN_LANG = 'tv_admin_lang';
  const STATUS_TABS: [Status | 'all', string][] = [['missing', 'Missing'], ['outdated', 'Outdated'], ['done', 'Translated'], ['all', 'All'], ['unused', 'Not in game']];

  let langs = $state<LangInfo[]>([]);
  let lang = $state<string>('');
  // v0.22.18: big lists that are only ever replaced whole, so they are kept raw (no deep reactivity over
  // 45,000 rows).
  let catalog = $state.raw<Catalog | null>(cache.catalog);
  let content = $state.raw<Content | null>(cache.content);
  let rows = $state.raw<Row[]>([]);
  let loading = $state(false);
  let loadErr = $state('');
  /** The texts could not be loaded (after retries): shown with a Try again button. */
  let loadFail = $state('');
  /** Rows received so far and how many there are, while the texts load in pages. */
  let got = $state(0);
  let total = $state(0);
  /** How many lists are loading and how many of them have said their size (numbers show once all have). */
  let lists = $state(0);
  let sized = $state(0);

  let status = $state<Status | 'all'>('missing');
  let cat = $state<string>('');
  let search = $state('');
  let shown = $state(PAGE);
  let edits = $state<Record<string, string>>({});
  let saving = $state(false);

  let addOpen = $state(false);
  let addCode = $state('');
  let addName = $state('');
  let addNative = $state('');
  let renameName = $state('');
  let renameNative = $state('');
  let delArmed = $state(false);
  let importNote = $state('');
  let importRows = $state<{ s: Section; k: string; t: string; src: string }[]>([]);

  const cur = $derived(langs.find((l) => l.code === lang) ?? null);
  const plurals = $derived(lang ? pluralCategories(lang) : ['one', 'other']);

  const entries = $derived.by<Entry[]>(() => {
    if (!catalog || !content) return [];
    const have = new Map(rows.map((r) => [`${r.s}\u0001${r.k}`, r]));
    const used = new Set<string>();
    const out: Entry[] = [];
    const push = (s: Section, k: string, en: string, c: string, where: string) => {
      const id = `${s}\u0001${k}`;
      if (used.has(id)) return;
      used.add(id);
      const r = have.get(id);
      const st: Status = !r ? 'missing' : s === 'code' && r.src && r.src !== en ? 'outdated' : 'done';
      out.push({ id, s, k, en, cat: c, where, tr: r?.t ?? '', src: r?.src ?? null, by: r?.by ?? null, status: st });
    };
    for (const [k, c, f] of catalog.ui) push('ui', k, k, c, f);
    for (const [k, c, tpl] of catalog.code) push('code', k, tpl, c, k);
    for (const [c, txt, where] of content) {
      // v0.22.14: an announcement built from a server template ("Bardensen reached level 5!") is translated through
      // that template (Server messages: "{0} reached level {1}!"), so each new hero name is not a new text here.
      // A translation saved for the exact message still works and stays out of "Not in game".
      if (c === 'Announcements' && announcementTemplate(txt)) { used.add(`content\u0001${txt}`); continue; }
      push('content', txt, txt, c, where);
    }
    // Saved translations whose English is gone (the text changed or was removed). Kept for players, shown here.
    for (const r of rows) {
      const id = `${r.s}\u0001${r.k}`;
      if (used.has(id)) continue;
      out.push({ id, s: r.s, k: r.k, en: r.src ?? r.k, cat: 'Not in the game now', where: r.s, tr: r.t, src: r.src, by: r.by, status: 'unused' });
    }
    return out;
  });

  const stats = $derived.by(() => {
    const m = new Map<string, { total: number; done: number; outdated: number }>();
    for (const e of entries) {
      if (e.status === 'unused') continue;
      const x = m.get(e.cat) ?? { total: 0, done: 0, outdated: 0 };
      x.total++;
      if (e.status !== 'missing') x.done++;
      if (e.status === 'outdated') x.outdated++;
      m.set(e.cat, x);
    }
    const all = { total: 0, done: 0, outdated: 0 };
    for (const x of m.values()) { all.total += x.total; all.done += x.done; all.outdated += x.outdated; }
    const order = [...CATS.filter((c) => m.has(c)), ...[...m.keys()].filter((c) => !CATS.includes(c))];
    return { all, cats: order.map((c) => ({ cat: c, ...m.get(c)! })) };
  });
  const unusedCount = $derived(entries.filter((e) => e.status === 'unused').length);

  const filtered = $derived.by(() => {
    const q = search.trim().toLowerCase();
    return entries.filter((e) =>
      (status === 'all' ? e.status !== 'unused' : e.status === status) &&
      (!cat || e.cat === cat) &&
      (!q || e.en.toLowerCase().includes(q) || e.tr.toLowerCase().includes(q) || e.k.toLowerCase().includes(q)));
  });
  const page = $derived(filtered.slice(0, shown));
  const byId = $derived(new Map(entries.map((e) => [e.id, e])));
  const dirty = $derived(Object.keys(edits).filter((id) => (edits[id] ?? '') !== (byId.get(id)?.tr ?? '')));

  const pct = (a: number, b: number) => (b ? Math.floor((a / b) * 100) : 100);
  const slots = (s: string) => [...new Set(s.match(/\{\d+\}/g) ?? [])].sort().join(' ');

  /** Problems with a translation: lost or extra {0} slots, wrong number of plural forms. */
  function check(e: Entry, text: string): string | null {
    if (!text.trim()) return null;
    if (/^[^ |]+\|[^ |]+$/.test(e.k)) {
      const n = text.split('|').length;
      if (n < 2) return `Plural forms: write ${plurals.join(' | ')} separated by |`;
      return null;
    }
    const tags = (x: string) => (x.match(/<\/?(strong|em|b|i)>|<br>/g) ?? []).sort().join(' ');
    if (tags(e.en) !== tags(text)) return `Keep the same tags: ${tags(e.en) || '(none)'}`;
    if (slots(e.en) !== slots(text)) return `Keep the slots ${slots(e.en) || '(none)'} — they are filled with numbers and names`;
    return null;
  }
  function hint(e: Entry): string | null {
    if (e.k.startsWith('unit:')) return `Short word after a number of ${{ 'unit:d': 'days', 'unit:h': 'hours', 'unit:m': 'minutes', 'unit:s': 'seconds' }[e.k] ?? 'units'}, e.g. "5 min". Leave empty for 5d / 5h / 5m / 5s.`;
    if (/^[^ |]+\|[^ |]+$/.test(e.k)) return `Plural forms in this order: ${plurals.join(' | ')}`;
    return null;
  }

  async function loadLangs() {
    const { data, error } = await supabase.rpc('tr_languages');
    if (error) { loadErr = error.message; return; }
    langs = (data as LangInfo[]) ?? [];
    // The language worked on last, else the one this admin plays in (not simply the first of the list).
    if (!lang && langs.length) lang = [store.get(LS_ADMIN_LANG), i18n.lang].find((w) => langs.some((l) => l.code === w)) ?? langs[0].code;
  }

  // v0.22.18: the texts come in pages (admin_tr_content_page / admin_tr_rows_page), a few thousand rows per
  // request, instead of two huge answers that a busy server could not finish within its 8 second limit.
  type RpcError = { message: string; code?: string; details?: string | null };
  /** The server does not have this function yet (the migration of v0.22.18 has not run): use the old call. */
  const missingFn = (e: RpcError) => e.code === 'PGRST202' || /could not find the function/i.test(e.message ?? '');
  /** Worth another try: the statement ran out of time, or the request never got an answer. */
  const passing = (e: RpcError) => e.code === '57014' || !e.code || /timeout|fetch|network/i.test(e.message ?? '');

  /**
   * One read from the server, tried up to three times, after a wait: a server that had no answer is busy.
   * A page that ran out of time is asked for again at half the size (`size` is shared by the pages of one list).
   */
  async function read<T>(fn: string, args: Record<string, unknown> = {}, tries = 3, size?: { n: number }): Promise<T> {
    for (let i = 1; ; i++) {
      const { data, error } = await supabase.rpc(fn, size ? { ...args, p_limit: size.n } : args);
      if (!error) return data as T;
      if (i >= tries || !passing(error)) throw error;
      if (size && error.code === '57014') size.n = Math.max(600, Math.ceil(size.n / 2));
      await new Promise((r) => setTimeout(r, 3000 * i));
    }
  }
  /** Counts rows for the loading line; a load that was given up (Try again started a new one) no longer counts. */
  let loadNo = 0;
  const counter = () => {
    const mine = loadNo;
    return (n: number, all?: number) => {
      if (mine !== loadNo) return;
      got += n;
      if (all != null) { total += all; sized++; }
    };
  };

  /** Every text of the game's data tables: [category, English, where it is used], sorted. */
  async function fetchContent(count = true): Promise<Content> {
    let out: Content = [];
    const bump = counter();
    try {
      let after: string | null = null;
      const size = { n: 3000 };
      do {
        const p: { rows: [string, string, string][]; next: string | null; total?: number } =
          await read('admin_tr_content_page', { p_after: after }, 3, size);
        for (const r of p.rows) out.push(r);
        if (count) bump(p.rows.length, p.total);
        after = p.next;
      } while (after);
    } catch (e) {
      if (!missingFn(e as RpcError)) throw e;
      out = (await read<[string, string, string][]>('admin_tr_content')) ?? [];
    }
    return byCatText(out);
  }

  /** Every saved translation of one language. */
  async function fetchRows(code: string): Promise<Row[]> {
    const bump = counter();
    try {
      const out: Row[] = [];
      let after: [string, string] | null = null;
      const size = { n: 2500 };
      do {
        const p: { rows: [Section, string, string, string | null, string | null, string][]; next: [string, string] | null; total?: number } =
          await read('admin_tr_rows_page', { p_lang: code, p_after_s: after?.[0] ?? null, p_after_k: after?.[1] ?? null }, 3, size);
        // The English a translation was made from is left out when it is the key itself (interface and game texts).
        for (const [sec, k, t, src, by, at] of p.rows) out.push({ s: sec, k, t, src: src ?? (sec === 'code' ? null : k), by, at });
        bump(p.rows.length, p.total);
        after = p.next;
      } while (after);
      return out;
    } catch (e) {
      if (!missingFn(e as RpcError)) throw e;
      return (await read<Row[]>('admin_tr_rows', { p_lang: code })) ?? [];
    }
  }

  const contentList = (): Promise<Content> => (cache.content
    ? Promise.resolve(cache.content)
    : (contentJob ??= fetchContent().then((c) => (cache.content = c)).finally(() => (contentJob = null))));

  /** The translations of a language, from this page's copy while the language has not changed since. */
  function rowsOf(code: string, rev: number | undefined): Promise<Row[]> {
    const have = cache.rows.get(code);
    if (have && have.rev === rev) return Promise.resolve(have.rows);
    let job = rowJobs.get(code);
    if (!job) {
      job = fetchRows(code)
        .then((list) => { if (rev != null) cache.rows.set(code, { rev, rows: list }); return list; })
        .finally(() => rowJobs.delete(code));
      rowJobs.set(code, job);
    }
    return job;
  }

  let rowsAsk = 0;
  async function loadRows() {
    const ask = ++rowsAsk;
    const list = lang ? await rowsOf(lang, cur?.rev) : [];
    if (ask !== rowsAsk) return; // another language was picked meanwhile
    rows = list;
    edits = {};
    shown = PAGE;
    delArmed = false;
    renameName = cur?.name ?? '';
    renameNative = cur?.native ?? '';
  }

  /** Runs a load with the "Loading texts…" line, and keeps its error for the Try again button. */
  async function loadWith(job: () => Promise<void>) {
    loading = true;
    loadFail = '';
    loadNo++;
    got = total = lists = sized = 0;
    try {
      await job();
    } catch (e) {
      loadFail = errText(e as RpcError) || 'No answer from the server';
    } finally {
      loading = false;
    }
  }

  const byCatText = (list: [string, string, string][]) => {
    const col = new Intl.Collator('en');
    return list.sort((a, b) => col.compare(a[0], b[0]) || col.compare(a[1], b[1]));
  };

  /**
   * The list of game texts is stored on the server and shown as stored. This brings it up to date (a new
   * announcement, a guild's name on a land, a new item) and puts just the changes into the list on screen.
   */
  async function syncContent() {
    try {
      const r = await read<{ n: number; changed: number; added: [string, string, string][] | null; removed: string[] | null }>(
        'admin_tr_content_sync', {}, 1);
      if (!r?.changed || !content) return;
      if (r.added && r.removed) {
        const drop = new Set([...r.removed, ...r.added.map((x) => x[1])]);
        content = byCatText([...content.filter((c) => !drop.has(c[1])), ...r.added]);
      } else {
        content = await fetchContent(false);
      }
      cache.content = content;
    } catch {
      cache.synced = 0; // the stored list is still good; the next visit tries again
    }
  }

  /** The server rebuilds its whole list of game texts for this, so it is asked at most once in ten minutes. */
  const SYNC_EVERY = 600_000;
  async function loadAll() {
    await loadWith(async () => {
      // Asked every time: it tells which of the copies are still current.
      await loadLangs();
      renameName = cur?.name ?? '';
      renameNative = cur?.native ?? '';
      lists = (cache.content ? 0 : 1) + (lang && cache.rows.get(lang)?.rev !== cur?.rev ? 1 : 0);
      // (The requests of the admin tools leave one at a time: net.ts.)
      const [cat0, cont] = await Promise.all([
        catalog ?? loadPhrases().then(() => fetch('/i18n-catalog.json')).then((r) => (r.ok ? (r.json() as Promise<Catalog>) : null)).catch(() => null),
        contentList(),
        loadRows(),
      ]);
      if (!cat0) loadErr = 'Could not load the list of interface texts (/i18n-catalog.json).';
      else cache.catalog = cat0;
      catalog = cat0 ?? { ui: [], code: [] };
      content = cont;
    });
    if (!loadFail && Date.now() - cache.synced > SYNC_EVERY) {
      cache.synced = Date.now();
      void syncContent();
    }
  }

  onMount(() => void loadAll());

  async function pickLang(code: string) {
    if (dirty.length) { toast('Save or discard your changes first', 'error'); return; }
    lang = code;
    store.set(LS_ADMIN_LANG, code);
    await loadAll();
  }

  async function addLang() {
    const r = await adminCall<LangInfo[]>('admin_tr_lang_save',
      { p_code: addCode, p_name: addName, p_native: addNative, p_public: false }, 'Language added (hidden until you publish it)');
    if (!r) return;
    langs = r;
    lang = addCode.trim().toLowerCase();
    addOpen = false;
    addCode = addName = addNative = '';
    await loadAll();
  }

  async function saveLang(published: boolean) {
    if (!cur) return;
    const r = await adminCall<LangInfo[]>('admin_tr_lang_save',
      { p_code: cur.code, p_name: renameName || cur.name, p_native: renameNative || cur.native, p_public: published },
      published === cur.published ? 'Saved' : published ? 'Published: players can pick it in Settings' : 'Hidden from players');
    if (r) langs = r;
  }

  async function deleteLang() {
    if (!cur) return;
    if (!delArmed) { delArmed = true; return; }
    const code = cur.code;
    const r = await adminCall<LangInfo[]>('admin_tr_lang_delete', { p_code: code }, 'Language deleted');
    if (!r) return;
    cache.rows.delete(code);
    langs = r;
    lang = langs[0]?.code ?? '';
    await loadAll();
  }

  /**
   * v0.22.18: what was just saved goes into the list here, the way the server stored it, instead of downloading
   * every translation of the language again after each save.
   */
  function applySaved(list: { s: Section; k: string; t: string; src: string }[]) {
    const m = new Map(rows.map((r) => [`${r.s}\u0001${r.k}`, r]));
    const by = game.me?.character.name ?? 'admin';
    const at = new Date().toISOString();
    for (const x of list) {
      const id = `${x.s}\u0001${x.k}`;
      const was = m.get(id);
      if (!x.t.trim()) m.delete(id);
      else if (!was || was.t !== x.t || was.src !== x.src) m.set(id, { s: x.s, k: x.k, t: x.t, src: x.src, by, at });
    }
    rows = [...m.values()];
  }

  /** Sends rows in chunks; returns how many were saved / removed. */
  async function send(list: { s: Section; k: string; t: string; src: string }[]) {
    let done = 0, removed = 0;
    const code = lang;
    for (let i = 0; i < list.length; i += 2000) {
      const part = list.slice(i, i + 2000);
      const r = await adminCall<{ saved: number; removed: number; rev: number }>('admin_tr_set', { p_lang: code, p_rows: part });
      if (!r) { cache.rows.delete(code); return null; }   // it may have been done all the same
      if (lang === code) { applySaved(part); keepSaved(code, r.rev, r.saved + r.removed > 0); }
      else cache.rows.delete(code);                       // another language is on screen by now
      done += r.saved; removed += r.removed;
    }
    return { saved: done, removed };
  }

  /** The kept copy goes on only when the one change since it was read is ours; otherwise somebody else has saved too. */
  function keepSaved(code: string, rev: number, changed: boolean) {
    const have = cache.rows.get(code);
    if (have && rev === have.rev + (changed ? 1 : 0)) cache.rows.set(code, { rev, rows });
    else cache.rows.delete(code);
  }

  async function saveEdits() {
    const list = dirty.map((id) => {
      const e = byId.get(id)!;
      return { s: e.s, k: e.k, t: (edits[id] ?? '').trim(), src: e.en };
    });
    if (!list.length) return;
    saving = true;
    try {
      const r = await send(list);
      if (r) {
        toast(`Saved ${r.saved}${r.removed ? `, removed ${r.removed}` : ''}`);
        edits = {};
      }
    } finally {
      saving = false;
    }
  }

  /** Marks an outdated translation as still right for today's English. */
  function confirmCurrent(e: Entry) {
    void send([{ s: e.s, k: e.k, t: e.tr, src: e.en }]);
  }

  async function dropUnused() {
    const list = entries.filter((e) => e.status === 'unused').map((e) => ({ s: e.s, k: e.k, t: '', src: e.en }));
    const r = await send(list);
    if (r) toast(`Removed ${r.removed}`);
  }

  function download(name: string, data: unknown) {
    const blob = new Blob([JSON.stringify(data, null, 1)], { type: 'application/json' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = name;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }

  /** The texts in the current filter, as a file to translate elsewhere and import back. */
  function exportFile() {
    download(`thornvale-${lang}-${status}${cat ? '-' + cat.replace(/\W+/g, '_') : ''}.json`, {
      thornvale: 'translations', lang, note: 'Fill in "translation" for each entry and import the file back. Keep {0}, {1}… as they are.',
      entries: filtered.map((e) => ({ id: `${e.s}:${e.k}`, category: e.cat, english: e.en, translation: e.tr })),
    });
  }

  async function importFile(ev: Event) {
    const f = (ev.target as HTMLInputElement).files?.[0];
    (ev.target as HTMLInputElement).value = '';
    if (!f) return;
    let data: unknown;
    try { data = JSON.parse(await f.text()); } catch { importNote = 'That file is not JSON.'; importRows = []; return; }
    const byId = new Map(entries.map((e) => [`${e.s}:${e.k}`, e]));
    const byEn = new Map<string, Entry[]>();
    for (const e of entries) if (e.status !== 'unused') byEn.set(e.en, [...(byEn.get(e.en) ?? []), e]);
    const out: { s: Section; k: string; t: string; src: string }[] = [];
    let unknown = 0, same = 0;
    const take = (e: Entry | undefined, t: unknown) => {
      if (!e || typeof t !== 'string') { unknown++; return; }
      const v = t.trim();
      if (!v || v === e.tr) { same++; return; }
      out.push({ s: e.s, k: e.k, t: v, src: e.en });
    };
    const d = data as { entries?: { id?: string; english?: string; translation?: string }[] };
    if (Array.isArray(d.entries)) {
      for (const x of d.entries) {
        const e = (x.id && byId.get(x.id)) || undefined;
        if (e) take(e, x.translation);
        else if (x.english && byEn.has(x.english)) for (const y of byEn.get(x.english)!) take(y, x.translation);
        else unknown++;
      }
    } else if (data && typeof data === 'object') {
      // A plain {"English text": "translation"} dictionary.
      for (const [en, t] of Object.entries(data as Record<string, unknown>)) {
        const list = byEn.get(en);
        if (list) for (const y of list) take(y, t); else unknown++;
      }
    }
    importRows = out;
    importNote = `${out.length} translations to save` + (same ? `, ${same} empty or unchanged` : '') + (unknown ? `, ${unknown} not found in the game` : '') + '.';
  }

  async function applyImport() {
    saving = true;
    try {
      const r = await send(importRows);
      if (r) { toast(`Imported ${r.saved}`); importRows = []; importNote = ''; edits = {}; }
    } finally {
      saving = false;
    }
  }

  function setFilter(c: string, s: Status | 'all' = status) {
    cat = cat === c && s === status ? '' : c;
    status = s;
    shown = PAGE;
  }
</script>

<div class="panel stack">
  <h3>Localization<Info>English is the source. Players see a language once it is published; untranslated text falls back to English.</Info></h3>
  {#if loadErr}<p class="small bad">{loadErr}</p>{/if}

  <div class="row wrap">
    {#each langs as l (l.code)}
      <button class:active={lang === l.code} onclick={() => void pickLang(l.code)}>
        {l.native} <span class="muted small">{l.code}{l.published ? '' : ' · hidden'}</span>
      </button>
    {/each}
    <button onclick={() => (addOpen = !addOpen)}>+ Add language</button>
  </div>

  {#if addOpen}
    <form class="row wrap" onsubmit={(e) => { e.preventDefault(); void addLang(); }}>
      <input placeholder="Code (de, pt-br)" bind:value={addCode} style="width:8rem" maxlength="12" />
      <input placeholder="Name in English (German)" bind:value={addName} maxlength="40" />
      <input placeholder="Own name (Deutsch)" bind:value={addNative} maxlength="40" />
      <button class="primary" disabled={!addCode.trim() || !addName.trim() || !addNative.trim()}>Add</button>
    </form>
  {/if}

  {#if cur}
    <Fold id="admlang" title="Name, publish, delete" note={cur.name} plain>
      <div class="row wrap">
        <input bind:value={renameName} maxlength="40" aria-label="Name in English" style="width:9rem" />
        <input bind:value={renameNative} maxlength="40" aria-label="Own name" style="width:9rem" />
        <button onclick={() => void saveLang(cur.published)} disabled={renameName === cur.name && renameNative === cur.native}>Rename</button>
        {#if cur.published}
          <button onclick={() => void saveLang(false)}>Hide from players</button>
        {:else}
          <button class="primary" onclick={() => void saveLang(true)}>Publish</button>
        {/if}
        {#if i18n.lang !== cur.code}<button onclick={() => setLang(cur.code)}>Play in {cur.native}</button>{/if}
        <button class:danger={delArmed} onclick={() => void deleteLang()}>{delArmed ? `Delete ${cur.name} and all its translations?` : 'Delete'}</button>
      </div>
    </Fold>
  {/if}
</div>

{#if loading}
  <div class="panel stack">
    {#if lists && sized >= lists && total}
      <p class="muted">Loading texts: {got.toLocaleString()} of {total.toLocaleString()}</p>
      <span class="meter"><span style="width:{pct(got, total)}%"></span></span>
    {:else}
      <p class="muted">Loading texts…</p>
    {/if}
  </div>
{:else if loadFail}
  <div class="panel stack">
    <p class="bad">The texts did not load: <span data-noi18n>{loadFail}</span></p>
    <p class="small muted">Nothing is lost. If the server was too busy to answer in time, try again in a moment.</p>
    <div class="row"><button class="primary" onclick={() => void loadAll()}>Try again</button></div>
  </div>
{:else if cur}
  <div class="panel stack">
    <div class="spread">
      <strong>{cur.name}: {pct(stats.all.done, stats.all.total)}% translated</strong>
      <span class="small muted">{stats.all.done.toLocaleString()} of {stats.all.total.toLocaleString()} · {(stats.all.total - stats.all.done).toLocaleString()} missing · {stats.all.outdated} outdated</span>
    </div>
    <Fold id="admcats" title="Progress by category" plain>
      <div class="cats">
        {#each stats.cats as c (c.cat)}
          <button class="cat" class:active={cat === c.cat} onclick={() => setFilter(c.cat)}>
            <span class="spread"><span>{c.cat}</span><span class="small muted">{c.done}/{c.total}</span></span>
            <span class="meter"><span style="width:{pct(c.done, c.total)}%"></span></span>
            {#if c.outdated}<span class="small warn">{c.outdated} outdated</span>{/if}
          </button>
        {/each}
      </div>
    </Fold>
    {#if unusedCount}
      <p class="small muted">{unusedCount} saved translations are for English text that is no longer in the game (changed or removed).
        <button class="link" onclick={() => setFilter('', 'unused')}>Show them</button></p>
    {/if}
  </div>

  <div class="panel stack">
    <div class="row wrap">
      <div class="row seg">
        {#each STATUS_TABS as [id, label] (id)}
          <button class:active={status === id} onclick={() => { status = id; shown = PAGE; }}>{label}</button>
        {/each}
      </div>
      <select bind:value={cat} onchange={() => (shown = PAGE)} aria-label="Category">
        <option value="">All categories</option>
        {#each stats.cats as c (c.cat)}<option value={c.cat}>{c.cat}</option>{/each}
      </select>
      <input placeholder="Search English or translation" bind:value={search} oninput={() => (shown = PAGE)} style="flex:1;min-width:10rem" />
    </div>
    <div class="row wrap">
      <span class="small muted">{filtered.length.toLocaleString()} texts</span>
      <button onclick={exportFile} disabled={!filtered.length}>Export these ({filtered.length})</button>
      <label class="filebtn">Import file<input type="file" accept=".json,application/json" onchange={(e) => void importFile(e)} /></label>
      {#if status === 'unused' && unusedCount}<button onclick={() => void dropUnused()}>Remove all {unusedCount}</button>{/if}
    </div>
    {#if importNote}
      <div class="row wrap note">
        <span class="small">{importNote}</span>
        {#if importRows.length}<button class="primary" disabled={saving} onclick={() => void applyImport()}>Save {importRows.length}</button>{/if}
        <button onclick={() => { importRows = []; importNote = ''; }}>Cancel</button>
      </div>
    {/if}

    <ul class="list">
      {#each page as e (e.id)}
        {@const val = edits[e.id] ?? e.tr}
        {@const problem = check(e, val)}
        <li class:changed={edits[e.id] !== undefined && edits[e.id] !== e.tr}>
          <div class="en">
            <div class="src" data-noi18n>{e.en}</div>
            <div class="small muted">{e.cat} · {e.where}{e.by ? ` · by ${e.by}` : ''}</div>
            {#if e.status === 'outdated'}
              <div class="small warn">The English changed. It was: <span data-noi18n>{e.src}</span></div>
            {/if}
            {#if hint(e)}<div class="small muted">{hint(e)}</div>{/if}
          </div>
          <div class="tr">
            <textarea
              rows={Math.min(6, Math.max(1, Math.ceil(e.en.length / 60)))}
              value={val}
              placeholder={e.status === 'unused' ? '' : 'Translation'}
              oninput={(ev) => (edits[e.id] = (ev.target as HTMLTextAreaElement).value)}
              onkeydown={(ev) => { if (ev.key === 'Enter' && (ev.ctrlKey || ev.metaKey)) { ev.preventDefault(); void saveEdits(); } }}
            ></textarea>
            <div class="row small">
              {#if problem}<span class="warn">{problem}</span>{/if}
              {#if !val}<button class="link" onclick={() => (edits[e.id] = e.en)}>Same as English</button>{/if}
              {#if e.status === 'outdated' && edits[e.id] === undefined}<button class="link" onclick={() => confirmCurrent(e)}>Still right</button>{/if}
            </div>
          </div>
        </li>
      {/each}
    </ul>
    {#if filtered.length > shown}<button onclick={() => (shown += PAGE * 2)}>Show more ({(filtered.length - shown).toLocaleString()} left)</button>{/if}
    {#if !filtered.length}<p class="muted small">Nothing here.</p>{/if}
  </div>

  {#if dirty.length}
    <div class="savebar panel row">
      <span>{dirty.length} unsaved</span>
      <button class="primary" disabled={saving} onclick={() => void saveEdits()}>Save (Ctrl+Enter)</button>
      <button onclick={() => (edits = {})}>Discard</button>
    </div>
  {/if}
{:else if !langs.length}
  <div class="panel"><p class="muted">No languages yet. Add one above.</p></div>
{/if}

<style>
  .wrap { flex-wrap: wrap; }
  button.active { border-color: var(--accent); color: var(--accent); }
  .cats { display: grid; grid-template-columns: repeat(auto-fill, minmax(9rem, 1fr)); gap: 0.4rem; }
  .cat { display: flex; flex-direction: column; gap: 0.25rem; text-align: left; }
  .meter { display: block; height: 5px; background: rgba(255, 255, 255, 0.1); border-radius: 3px; overflow: hidden; }
  .meter span { display: block; height: 100%; background: var(--accent); }
  .warn { color: #e0a84a; }
  .seg { gap: 0.25rem; }
  .list { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.5rem; }
  .list li { display: grid; grid-template-columns: 1fr 1fr; gap: 0.6rem; padding: 0.5rem; border: 1px solid rgba(255, 255, 255, 0.08); border-radius: 6px; }
  .list li.changed { border-color: var(--accent); }
  .src { white-space: pre-wrap; word-break: break-word; }
  textarea { width: 100%; box-sizing: border-box; resize: vertical; font: inherit; }
  .filebtn { position: relative; overflow: hidden; display: inline-block; cursor: pointer; padding: 0.35rem 0.7rem; border: 1px solid rgba(255, 255, 255, 0.2); border-radius: 6px; }
  .filebtn input { position: absolute; inset: 0; opacity: 0; cursor: pointer; }
  .link { background: none; border: none; padding: 0; color: var(--accent); text-decoration: underline; cursor: pointer; }
  .danger { border-color: #c55; color: #f88; }
  .note { padding: 0.4rem; border: 1px dashed rgba(255, 255, 255, 0.2); border-radius: 6px; }
  .savebar { position: sticky; bottom: 0.5rem; z-index: 5; justify-content: flex-end; gap: 0.5rem; }
  @media (max-width: 640px) {
    .list li { grid-template-columns: 1fr; }
  }
</style>
