<script lang="ts">
  import LoadLine from './LoadLine.svelte';
  import { loadInto } from '../lib/loading.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { errText } from '../lib/logtext.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  // Rune crafting at the Workshop (v0.7.6): inscribe, combine, refine and socket runes. v0.34.8: letters, rune words
  // and Sigils bound from two runes.
  import { screen } from '../lib/screen.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import Fold from './Fold.svelte';
  import Info from './Info.svelte';
  import { ROMAN, magicKind, wordText, type RuneWord } from '../lib/magic';
  import { game, refresh, toast } from '../lib/game.svelte';
  import { supabase } from '../lib/supabase';

  interface RuneKind { id: string; name: string; stat: string; base: number; glyph: string; blurb: string; sort: number; letter?: string | null; means?: string | null }
  interface Rune {
    id: number; kind: string; rank: number; refine: number; socketed_in: number | null; pos?: number | null; value: number; next_value: number;
    refine_cost: { gold: number; essence: number; essence_tier: number };
    combine_essence: { tier: number; qty: number };
  }
  interface RItem { id: number; name: string; slot: string; rarity: string; equipped: boolean; sockets: number; used: number }
  interface State {
    level: number; max_rank: number; inscribe: { essence: number; cutgem: number; gold: number }; rank_need: number[];
    runes: Rune[]; items: RItem[];
    /** v0.34.8 */
    bind_cost?: { essence: number; cutgem: number; gold: number; tier: number; rank: number };
    bound?: string[]; found?: Record<string, string[]>; firsts?: Record<string, { hero_name: string }>;
  }

  const me = $derived(game.me!);
  const have = (id: string) => me.resources?.[id] ?? 0;
  const resName = (id: string) => game.resources[id]?.name ?? id;

  let kinds = $state<RuneKind[]>([]);
  let st = $state<State | null>(null);
  let sel = $state<number | null>(null);
  let newKind = $state('uruz');

  async function load() {
    const [a] = await Promise.all([
      kinds.length ? Promise.resolve({ data: kinds }) : supabase.from('rune_kinds').select('*').order('sort'),
      loadInto<State>('rune_state', (d) => { st = d; }),
    ]);
    if (a.data) kinds = a.data as RuneKind[];
  }
  $effect(() => { void load(); });

  const kindOf = (id: string) => kinds.find((k) => k.id === id);
  const glyphs = (ks: string[]) => ks.map((k) => kindOf(k)?.glyph ?? '?').join('');
  const pct = (stat: string) => !['str', 'agi', 'intellect', 'vit', 'dex', 'spirit', 'resolve', 'mana', 'atk', 'def'].includes(stat);
  const valText = (r: { kind: string }, v: number) => {
    const k = kindOf(r.kind);
    if (!k) return String(v);
    return `${k.blurb} ${pct(k.stat) ? `${v < 0 ? '−' : '+'}${(Math.abs(v) * 100).toFixed(2).replace(/\.?0+$/, '')}%` : `+${Math.round(v)}`}`;
  };
  const itemName = (id: number | null) => st?.items.find((i) => i.id === id)?.name ?? __t('an item');
  const loose = $derived((st?.runes ?? []).filter((r) => r.socketed_in === null));
  const set = $derived((st?.runes ?? []).filter((r) => r.socketed_in !== null));
  const twins = (r: Rune) => loose.filter((x) => x.kind === r.kind && x.rank === r.rank).length;
  const rune = $derived(st?.runes.find((r) => r.id === sel) ?? null);
  const roman = (n: number) => ROMAN[n] ?? String(n);

  // Rune words: three runes in the right order in one item.
  const inside = (id: number) => set.filter((r) => r.socketed_in === id).sort((a, b) => (a.pos ?? 9) - (b.pos ?? 9) || a.id - b.id);
  const recipe = (w: RuneWord) => w.runes ?? st?.found?.[w.id] ?? null;
  /** The runes of an item in socket order, with this one added to the first free socket. */
  function withRune(id: number, r: Rune): string[] {
    const at: (string | null)[] = [null, null, null];
    for (const x of inside(id)) at[(x.pos ?? at.indexOf(null) + 1) - 1] = x.kind;
    const free = at.indexOf(null);
    if (free >= 0) at[free] = r.kind;
    return at.filter((x): x is string => !!x);
  }
  /** The word this rune would complete there, if you know its recipe. */
  function spells(i: RItem, r: Rune): RuneWord | null {
    const ks = withRune(i.id, r), kind = magicKind(i.slot);
    return ks.length === 3 ? game.runeWords.find((w) => w.kind === kind && recipe(w)?.join() === ks.join()) ?? null : null;
  }
  const foundCount = $derived(Object.keys(st?.found ?? {}).length);
  const KIND_ON = { weapon: 'on a weapon', armor: 'on armor or a shield', jewelry: 'on a ring, necklace, artifact or belt' };
  const words = $derived([...game.runeWords].sort((a, b) => Number(a.secret) - Number(b.secret) || a.sort - b.sort));

  // Sigils bound from two loose runes.
  const boundable = $derived(game.sigils.filter((g) => g.bind).sort((a, b) => a.sort - b.sort));
  const knows = (id: string) => (st?.bound ?? []).includes(id);
  const looseOf = (kind: string) => loose.filter((r) => r.kind === kind && r.rank >= (st?.bind_cost?.rank ?? 2)).length;
  const bindCostOk = $derived.by(() => {
    const c = st?.bind_cost;
    return !!c && have(`essence_${c.tier}`) >= c.essence && have(`cutgem_${c.tier}`) >= c.cutgem && me.character.gold >= c.gold;
  });
  async function bind(g: (typeof boundable)[number]) {
    const names = g.bind!.runes.map((k) => kindOf(k)?.name ?? k);
    if (!await confirm(__t('Bind {0} and {1} into the {2}? Both runes are used up, the weakest loose ones that will do.', [names[0], names[1], g.name]), { yes: 'Bind' })) return;
    await run('sigil_bind', { p_sigil: g.id }, __t('You know the {0} now. Put it into a skill on the Skills page.', [g.name]));
  }

  async function run(fn: string, args: Record<string, unknown>, ok: string | ((d: unknown) => string)) {
    game.busy = true;
    try {
      const { data, error } = await supabase.rpc(fn, args);
      if (error) return toast(errText(error), 'error');
      toast(typeof ok === 'string' ? ok : ok(data));
      await Promise.all([load(), refresh()]);
    } finally {
      game.busy = false;
    }
  }
  const canInscribe = $derived(!!st && have('essence_1') >= st.inscribe.essence && have('cutgem_1') >= st.inscribe.cutgem && me.character.gold >= st.inscribe.gold);
</script>

<!-- What can be done with one rune: under the pouch on a PC, a sheet of its own on a phone (v0.39.3). -->
{#snippet work(rune: Rune, st: State)}
    {@const k = kindOf(rune.kind)}
    {@const t = twins(rune)}
    <div class="box stack">
      <strong>{k?.glyph} {k?.name} {roman(rune.rank)}{rune.refine ? ` +${rune.refine}` : ''} <span class="muted small">· {valText(rune, rune.value)}</span></strong>
      <div class="act">
        <span class="small">Refine to +{rune.refine + 1} ({valText(rune, rune.next_value)}):
          <span class:bad={have(`essence_${rune.refine_cost.essence_tier}`) < rune.refine_cost.essence}>{rune.refine_cost.essence} × {resName(`essence_${rune.refine_cost.essence_tier}`)} ({have(`essence_${rune.refine_cost.essence_tier}`)})</span>,
          <span class:bad={me.character.gold < rune.refine_cost.gold}>{rune.refine_cost.gold.toLocaleString()} gold</span></span>
        <button disabled={game.busy || have(`essence_${rune.refine_cost.essence_tier}`) < rune.refine_cost.essence || me.character.gold < rune.refine_cost.gold}
          onclick={() => run('rune_refine', { p_rune: rune.id }, 'Refined.')}>Refine</button>
      </div>
      {#if rune.socketed_in === null && rune.rank < st.max_rank}
        <div class="act">
          <span class="small">Combine 3 × {k?.name} {roman(rune.rank)} into {roman(rune.rank + 1)} ({t}/3 loose):
            <span class:bad={have(`essence_${rune.combine_essence.tier}`) < rune.combine_essence.qty}>{rune.combine_essence.qty} × {resName(`essence_${rune.combine_essence.tier}`)}</span>
            {#if st.level < st.rank_need[rune.rank]}<span class="bad"> · needs Runecrafting {st.rank_need[rune.rank]}</span>{/if}</span>
          <button disabled={game.busy || t < 3 || st.level < st.rank_need[rune.rank] || have(`essence_${rune.combine_essence.tier}`) < rune.combine_essence.qty}
            onclick={async () => { await run('rune_combine', { p_rune: rune.id }, 'Three runes fuse into one.'); sel = null; }}>Combine</button>
        </div>
      {/if}
      {#if rune.socketed_in === null}
        <div class="act">
          <span class="small">Set into:</span>
          <div class="items">
            {#each st.items as i (i.id)}
              {@const w = i.used < i.sockets ? spells(i, rune) : null}
              <button class="small" disabled={game.busy || i.used >= i.sockets} onclick={() => run('rune_socket', { p_rune: rune.id, p_inv: i.id }, (w) => (w ? __t('Your runes spell a word: {0}!', [game.runeWords.find((x) => x.id === w)?.name ?? '?']) : __t('Set into {0}.', [i.name])))}>
                <span class={i.rarity}>{i.name}</span> <span class="muted">{i.used}/{i.sockets}{i.equipped ? ' · worn' : ''}</span>
                {#if i.used}<span class="seq" title="The runes in it, in order">{glyphs(inside(i.id).map((x) => x.kind))}</span>{/if}
                {#if w}<span class="spells">ᛟ {w.name}</span>{/if}
              </button>
            {/each}
            {#if !st.items.length}<span class="small muted">No gear with sockets.</span>{/if}
          </div>
        </div>
      {:else}
        <div class="act">
          <span class="small">In {itemName(rune.socketed_in)} <span class="seq">{glyphs(inside(rune.socketed_in).map((x) => x.kind))}</span>. Prising it out costs {10 * rune.rank} gold.</span>
          <button disabled={game.busy || me.character.gold < 10 * rune.rank} onclick={() => run('rune_unsocket', { p_rune: rune.id }, 'Rune taken out.')}>Take out</button>
        </div>
      {/if}
    </div>
{/snippet}

{#if st}
  <p class="small muted">
    Runecrafting <strong>{st.level}</strong><Info>Combine 3 identical loose runes into the next rank (each rank about 2.2× stronger, up to {roman(st.max_rank)}; rank N needs Runecrafting (N − 1) × 8).
    Refine without limit, +10% each. Set runes into gear here at the Enhancement Center: no socket on junk, 1 on common and uncommon gear, 2 on rare, 3 on epic and better. Three runes in the right order spell a rune word.</Info>
  </p>

  <div class="inscribe">
    <label class="small">Inscribe a rank I rune
      <select bind:value={newKind}>
        {#each kinds as k (k.id)}<option value={k.id}>{k.glyph} {k.name}{k.letter ? ` (${k.letter})` : ''} · {k.blurb}</option>{/each}
      </select>
    </label>
    <span class="small cost">
      <span class:bad={have('essence_1') < st.inscribe.essence}>{st.inscribe.essence} × {resName('essence_1')} ({have('essence_1')})</span>
      <span class:bad={have('cutgem_1') < st.inscribe.cutgem}>{st.inscribe.cutgem} × {resName('cutgem_1')} ({have('cutgem_1')})</span>
      <span class:bad={me.character.gold < st.inscribe.gold}>{st.inscribe.gold.toLocaleString()} gold</span>
    </span>
    <button class="primary" disabled={game.busy || !canInscribe} onclick={() => run('rune_inscribe', { p_kind: newKind }, 'Rune inscribed.')}>ᚱ Inscribe</button>
  </div>

  <h4>Rune pouch <span class="muted small">({loose.length} loose, {set.length} set in gear)</span></h4>
  {#if !st.runes.length}<p class="small muted">No runes yet. Inscribe one, or beat bosses: they sometimes leave one.</p>{/if}
  <div class="runes">
    {#each st.runes as r (r.id)}
      {@const k = kindOf(r.kind)}
      <button class="rune" class:on={sel === r.id} class:set={r.socketed_in !== null} onclick={() => (sel = sel === r.id ? null : r.id)}>
        <span class="glyph" style:--rk={r.rank}>{k?.glyph ?? '?'}</span>
        <span class="small"><strong>{k?.name} {roman(r.rank)}</strong>{r.refine ? ` +${r.refine}` : ''}</span>
        {#if k?.letter}<span class="small means">{k.letter} · {k.means}</span>{/if}
        <span class="small muted">{valText(r, r.value)}</span>
        {#if r.socketed_in !== null}<span class="small in">in {itemName(r.socketed_in)}</span>{/if}
      </button>
    {/each}
  </div>

  {#if rune}
    {#if screen.phone}<PhoneSheet title={__t('Rune')} onclose={() => (sel = null)}>{@render work(rune, st)}</PhoneSheet>{:else}{@render work(rune, st)}{/if}
  {/if}

  {#if words.length}
    <Fold id="rune-words" plain title="Rune words" note={__t('{0} of {1} found', [foundCount, words.length])}>
      {#snippet info()}<Info>Every rune is a letter. Three of them in one item, in the right order from the first socket to the third, can spell an old name, and the item gains its power on top of what the runes give. The weakest rune decides how strong the word is: half at rank I, 80% at rank II, 110% at rank III, and 30% more with every rank after that. Some powers only wake at rank III. The same word on two items works once. Eight words are written here, eight more are secrets with a riddle: spell one and you will know it.</Info>{/snippet}
      <div class="words">
        {#each words as w (w.id)}
          {@const ks = recipe(w)}
          {@const got = !!st.found?.[w.id]}
          <div class="word" class:got class:secret={w.secret && !ks}>
            <strong>{got ? '✓ ' : ''}{w.name}</strong>
            <span class="small muted">{KIND_ON[w.kind]}</span>
            {#if ks}
              <span class="letters">
                {#each ks as k, n (n)}{@const rk = kindOf(k)}<span class="lt" class:have={loose.some((r) => r.kind === k)} title={rk?.means}><b>{rk?.glyph}</b><i>{rk?.letter} · {rk?.name}</i></span>{/each}
              </span>
              <span class="small">Rank III: {wordText(w, 3).join(', ')}</span>
              <span class="small line">{w.line}</span>
            {:else}
              <span class="small line">{w.riddle}</span>
            {/if}
            {#if st.firsts?.[w.id]}<span class="small muted">First spelled by {st.firsts[w.id].hero_name}</span>{/if}
          </div>
        {/each}
      </div>
    </Fold>
  {/if}

  {#if boundable.length && st.bind_cost}
    {@const bc = st.bind_cost}
    <Fold id="rune-sigils" plain title="Sigils from two runes" note={__t('{0} of {1} known', [boundable.filter((g) => knows(g.id)).length, boundable.length])}>
      {#snippet info()}<Info>Two loose runes of rank {roman(bc.rank)} or better lock into a Sigil that no node of the Thornweb holds. You keep it for good and put it into the sockets of your skills on the Skills page, like any other Sigil. The two runes are used up.</Info>{/snippet}
      <div class="cost small">
        <span>Each one costs</span>
        <span class:bad={have(`essence_${bc.tier}`) < bc.essence}>{bc.essence} × {resName(`essence_${bc.tier}`)} ({have(`essence_${bc.tier}`)})</span>
        <span class:bad={have(`cutgem_${bc.tier}`) < bc.cutgem}>{bc.cutgem} × {resName(`cutgem_${bc.tier}`)} ({have(`cutgem_${bc.tier}`)})</span>
        <span class:bad={me.character.gold < bc.gold}>{bc.gold.toLocaleString()} gold</span>
      </div>
      <div class="words">
        {#each boundable as g (g.id)}
          {@const b = g.bind!}
          <div class="word" class:got={knows(g.id)}>
            <strong>◆ {g.name}</strong>
            <span class="small">{g.description}</span>
            <span class="small muted">{g.fits}</span>
            <span class="letters">
              {#each b.runes as k (k)}{@const rk = kindOf(k)}<span class="lt" class:have={looseOf(k) > 0}><b>{rk?.glyph}</b><i>{rk?.name} {roman(bc.rank)}</i></span>{/each}
            </span>
            {#if knows(g.id)}
              <span class="small good">✓ You know it</span>
            {:else}
              <button class="small" disabled={game.busy || st.level < b.level || !bindCostOk || !b.runes.every((k) => looseOf(k) > 0)} onclick={() => bind(g)}>{st.level < b.level ? __t('Runecrafting {0}', [b.level]) : __t('Bind')}</button>
            {/if}
          </div>
        {/each}
      </div>
    </Fold>
  {/if}
{:else}
  <LoadLine of="rune_state" again={load}>The rune carver fetches the chisels…</LoadLine>
{/if}

<style>
  p { margin: 0; }
  h4 { margin: 0.4rem 0 0; }
  .inscribe { display: flex; flex-wrap: wrap; gap: 0.5rem 0.8rem; align-items: center; padding: 0.5rem 0; border-top: 1px solid var(--line); }
  .inscribe select { margin-left: 0.3rem; max-width: 100%; }
  .cost { display: flex; flex-wrap: wrap; gap: 0.2rem 0.8rem; }
  .runes { display: grid; grid-template-columns: repeat(auto-fill, minmax(140px, 1fr)); gap: 0.4rem; }
  .rune { display: grid; justify-items: center; gap: 0.1rem; padding: 0.5rem 0.3rem; text-align: center; border-radius: 10px; min-height: 44px; align-content: start; }
  .rune.on { border-color: var(--accent); }
  .rune.set { background: rgba(224, 194, 106, 0.06); }
  .glyph { font-size: calc(1.2rem + var(--rk) * 0.08rem); color: #e0c26a; text-shadow: 0 0 calc(var(--rk) * 1.5px) rgba(224, 194, 106, 0.8); line-height: 1.2; }
  .in { color: #e0c26a; }
  .box { padding: 0.6rem; border: 1px solid var(--accent); border-radius: 10px; gap: 0.5rem; }
  .act { display: flex; flex-wrap: wrap; gap: 0.4rem 0.8rem; align-items: center; }
  .items { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .bad { color: var(--bad, #e06c5a); }
  .good { color: var(--good, #7fbf6a); }
  .means { color: #c9b78a; }
  .seq { color: #e0c26a; letter-spacing: 0.08em; }
  .spells { color: #f0c45c; display: block; }
  .words { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 210px), 1fr)); gap: 0.4rem; }
  .word { display: grid; gap: 0.2rem; align-content: start; justify-items: start; padding: 0.6rem 0.7rem; border: 1px solid var(--line); border-radius: 10px; min-width: 0; overflow-wrap: anywhere; }
  .word strong { color: #e0c26a; }
  .word.got { border-color: rgba(224, 194, 106, 0.6); background: rgba(224, 194, 106, 0.05); }
  .word.secret { border-style: dashed; }
  .line { font-style: italic; color: var(--muted); }
  .letters { display: flex; flex-wrap: wrap; gap: 0.3rem 0.7rem; padding: 0.15rem 0; }
  .lt { display: inline-grid; justify-items: center; color: var(--muted); }
  .lt b { font-size: 1.35rem; font-weight: 400; line-height: 1.15; }
  .lt i { font-style: normal; font-size: max(0.72rem, var(--fs-min)); }
  .lt.have { color: #e0c26a; }
  /* v0.39.3: phones */
  @media (max-width: 860px) {
    .inscribe label { flex-basis: 100%; min-width: 0; }
    .inscribe select { display: block; width: 100%; margin: 0.3rem 0 0; }
    .inscribe .primary { flex: 1 1 100%; min-height: 3rem; }
    .runes { grid-template-columns: repeat(2, minmax(0, 1fr)); }
    .box { padding: 0; border: 0; gap: 1rem; }
    .act button { flex: 1 1 100%; min-height: 3rem; white-space: normal; }
    .items { flex: 1 1 100%; }
  }
</style>
