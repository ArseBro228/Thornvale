<script lang="ts">
  import { errText } from '../lib/logtext.svelte';
  // Rune crafting at the Workshop (v0.7.6): inscribe, combine, refine and socket runes.
  import { game, refresh, toast } from '../lib/game.svelte';
  import { supabase } from '../lib/supabase';

  interface RuneKind { id: string; name: string; stat: string; base: number; glyph: string; blurb: string; sort: number }
  interface Rune {
    id: number; kind: string; rank: number; refine: number; socketed_in: number | null; value: number; next_value: number;
    refine_cost: { gold: number; essence: number; essence_tier: number };
    combine_essence: { tier: number; qty: number };
  }
  interface RItem { id: number; name: string; slot: string; rarity: string; equipped: boolean; sockets: number; used: number }
  interface State {
    level: number; max_rank: number; inscribe: { essence: number; cutgem: number; gold: number }; rank_need: number[];
    runes: Rune[]; items: RItem[];
  }

  const me = $derived(game.me!);
  const have = (id: string) => me.resources?.[id] ?? 0;
  const resName = (id: string) => game.resources[id]?.name ?? id;

  let kinds = $state<RuneKind[]>([]);
  let st = $state<State | null>(null);
  let sel = $state<number | null>(null);
  let newKind = $state('uruz');

  async function load() {
    const [a, b] = await Promise.all([
      kinds.length ? Promise.resolve({ data: kinds }) : supabase.from('rune_kinds').select('*').order('sort'),
      supabase.rpc('rune_state'),
    ]);
    if (a.data) kinds = a.data as RuneKind[];
    st = b.data as State;
  }
  $effect(() => { void load(); });

  const kindOf = (id: string) => kinds.find((k) => k.id === id);
  const pct = (stat: string) => !['str', 'agi', 'intellect', 'vit', 'dex', 'spirit', 'resolve', 'mana', 'atk', 'def'].includes(stat);
  const valText = (r: { kind: string }, v: number) => {
    const k = kindOf(r.kind);
    if (!k) return String(v);
    return `${k.blurb} ${pct(k.stat) ? `+${(v * 100).toFixed(2).replace(/\.?0+$/, '')}%` : `+${Math.round(v)}`}`;
  };
  const itemName = (id: number | null) => st?.items.find((i) => i.id === id)?.name ?? 'an item';
  const loose = $derived((st?.runes ?? []).filter((r) => r.socketed_in === null));
  const set = $derived((st?.runes ?? []).filter((r) => r.socketed_in !== null));
  const twins = (r: Rune) => loose.filter((x) => x.kind === r.kind && x.rank === r.rank).length;
  const rune = $derived(st?.runes.find((r) => r.id === sel) ?? null);
  const roman = (n: number) => ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X'][n - 1] ?? String(n);

  async function run(fn: string, args: Record<string, unknown>, ok: string) {
    game.busy = true;
    try {
      const { error } = await supabase.rpc(fn, args);
      if (error) return toast(errText(error), 'error');
      toast(ok);
      await Promise.all([load(), refresh()]);
    } finally {
      game.busy = false;
    }
  }
  const canInscribe = $derived(!!st && have('essence_1') >= st.inscribe.essence && have('cutgem_1') >= st.inscribe.cutgem && me.character.gold >= st.inscribe.gold);
</script>

{#if st}
  <p class="small muted">
    Runecrafting <strong>{st.level}</strong>. Combine 3 identical loose runes into the next rank (each rank about 2.2× stronger, up to {roman(st.max_rank)}; rank N needs Runecrafting (N − 1) × 8).
    Refine without limit, +10% each. Set runes into gear here at the Enhancement Center: no socket on junk, 1 on common and uncommon gear, 2 on rare, 3 on epic and better.
  </p>

  <div class="inscribe">
    <label class="small">Inscribe a rank I rune
      <select bind:value={newKind}>
        {#each kinds as k (k.id)}<option value={k.id}>{k.glyph} {k.name} · {k.blurb}</option>{/each}
      </select>
    </label>
    <span class="small cost">
      <span class:bad={have('essence_1') < st.inscribe.essence}>{st.inscribe.essence} × {resName('essence_1')} ({have('essence_1')})</span>
      <span class:bad={have('cutgem_1') < st.inscribe.cutgem}>{st.inscribe.cutgem} × {resName('cutgem_1')} ({have('cutgem_1')})</span>
      <span class:bad={me.character.gold < st.inscribe.gold}>{st.inscribe.gold} gold</span>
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
        <span class="small muted">{valText(r, r.value)}</span>
        {#if r.socketed_in !== null}<span class="small in">in {itemName(r.socketed_in)}</span>{/if}
      </button>
    {/each}
  </div>

  {#if rune}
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
              <button class="small" disabled={game.busy || i.used >= i.sockets} onclick={() => run('rune_socket', { p_rune: rune.id, p_inv: i.id }, `Set into ${i.name}.`)}>
                <span class={i.rarity}>{i.name}</span> <span class="muted">{i.used}/{i.sockets}{i.equipped ? ' · worn' : ''}</span>
              </button>
            {/each}
            {#if !st.items.length}<span class="small muted">No gear with sockets.</span>{/if}
          </div>
        </div>
      {:else}
        <div class="act">
          <span class="small">In {itemName(rune.socketed_in)}. Prising it out costs {10 * rune.rank} gold.</span>
          <button disabled={game.busy || me.character.gold < 10 * rune.rank} onclick={() => run('rune_unsocket', { p_rune: rune.id }, 'Rune taken out.')}>Take out</button>
        </div>
      {/if}
    </div>
  {/if}
{:else}
  <p class="small muted">The rune carver fetches the chisels…</p>
{/if}

<style>
  p { margin: 0; }
  h4 { margin: 0.4rem 0 0; }
  .inscribe { display: flex; flex-wrap: wrap; gap: 0.5rem 0.8rem; align-items: center; padding: 0.5rem 0; border-top: 1px solid var(--line); }
  .inscribe select { margin-left: 0.3rem; max-width: 100%; }
  .cost { display: flex; flex-wrap: wrap; gap: 0.2rem 0.8rem; }
  .runes { display: grid; grid-template-columns: repeat(auto-fill, minmax(140px, 1fr)); gap: 0.4rem; }
  .rune { display: grid; justify-items: center; gap: 0.1rem; padding: 0.5rem 0.3rem; text-align: center; border-radius: 10px; min-height: 44px; }
  .rune.on { border-color: var(--accent); }
  .rune.set { background: rgba(224, 194, 106, 0.06); }
  .glyph { font-size: calc(1.2rem + var(--rk) * 0.08rem); color: #e0c26a; text-shadow: 0 0 calc(var(--rk) * 1.5px) rgba(224, 194, 106, 0.8); line-height: 1.2; }
  .in { color: #e0c26a; }
  .box { padding: 0.6rem; border: 1px solid var(--accent); border-radius: 10px; gap: 0.5rem; }
  .act { display: flex; flex-wrap: wrap; gap: 0.4rem 0.8rem; align-items: center; }
  .items { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .bad { color: var(--bad, #e06c5a); }
</style>
