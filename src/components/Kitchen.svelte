<script lang="ts">
  import ArtSlot from './ArtSlot.svelte';
  import QtyInput from './QtyInput.svelte';
  // v0.21.8: the pot (a city Kitchen, or a campfire in the wild) and the Larder.
  import { onMount } from 'svelte';
  import { act, game } from '../lib/game.svelte';
  import { supabase } from '../lib/supabase';
  import { cooking, cookPot, bonusText, dishName, eatDish, loadLarder, METHOD_INFO, METHODS, previewPot, TASTE, VIRTUE, type Method, type PotPreview } from '../lib/cooking.svelte';

  let { campfire = false, larderOnly = false }: { campfire?: boolean; larderOnly?: boolean } = $props();

  // v0.30.5: water you can draw where you stand (a city well, the water at a fishing spot, rain or snow).
  interface Water { id: string; name: string; tier: number; from: 'well' | 'spot' | 'weather'; water?: string; weather?: string }
  let waters = $state<Water[]>([]);
  let wantWater = $state(10);
  async function loadWater() {
    const { data } = await supabase.rpc('water_sources');
    waters = (data as Water[]) ?? [];
  }
  const WATER_FROM: Record<string, string> = { well: 'from the city well', spot: 'from the water here', weather: 'falling from the sky' };
  async function draw(w: Water, n: number) {
    const got = await act<number>('draw_water', { p_res: w.id, p_qty: n });
    if (got) game.toast = { text: `You draw ${got} × ${w.name}.`, kind: 'ok' };
  }
  onMount(() => void loadLarder());
  const here = $derived(game.me?.character.location ?? '');
  $effect(() => { void here; void loadWater(); });

  const have = $derived(
    Object.entries(game.me?.resources ?? {})
      .map(([id, qty]) => ({ id, qty: qty as number, r: game.resources[id], g: game.ingredients[id] }))
      .filter((x) => x.g && x.r && x.qty > 0)
      .sort((a, b) => a.r.tier - b.r.tier || a.r.name.localeCompare(b.r.name)),
  );
  let pot = $state<Record<string, number>>({});
  let method = $state<Method>('stew');
  let times = $state(1);
  // v0.30.5: a campfire cooks everything a Kitchen does.
  const methods = [...METHODS];
  $effect(() => { if (!methods.includes(method)) method = methods[0]; });
  const kinds = $derived(Object.keys(pot).length);
  function add(id: string) {
    const n = pot[id] ?? 0;
    if (n >= 5 || (!n && kinds >= 6)) return;
    pot = { ...pot, [id]: n + 1 };
  }
  function less(id: string) {
    const n = (pot[id] ?? 0) - 1;
    const p = { ...pot };
    if (n <= 0) delete p[id]; else p[id] = n;
    pot = p;
  }
  let preview = $state<PotPreview | null>(null);
  let why = $state('');
  let seq = 0;
  $effect(() => {
    const items = { ...pot };
    const m = method;
    if (Object.keys(items).length < 2) { preview = null; why = ''; return; }
    const my = ++seq;
    void previewPot(items, m).then((r) => { if (my !== seq) return; preview = r.dish ?? null; why = r.error ?? ''; });
  });
  const enough = $derived(Object.entries(pot).every(([id, q]) => ((game.me?.resources ?? {})[id] ?? 0) >= q * times));
  async function cook() {
    await cookPot({ ...pot }, method, times);
  }
  const pct = (x: number) => `${Math.round(x * 100)}%`;
  const L = $derived(cooking.larder);
  const tastes = (id: string) => Object.keys(game.ingredients[id]?.tastes ?? {}).map((t) => TASTE[t] ?? t).join(', ');
  const virtues = (id: string) => Object.entries(game.ingredients[id]?.virtues ?? {}).sort((a, b) => b[1] - a[1]).map(([v]) => VIRTUE[v] ?? v).join(', ');
  function reuse(d: { method: string; ingredients?: Record<string, number> }) {
    pot = { ...(d.ingredients ?? {}) };
    method = d.method as Method;
  }
  const left = (iso: string) => Math.max(0, Math.round((new Date(iso).getTime() - Date.now()) / 60000));
</script>

{#if !larderOnly}
<div class="panel stack">
  {#if campfire}<ArtSlot slot="scene-campfire" />{/if}
  <h3>{campfire ? '🔥 Campfire' : '🍲 Kitchen'}</h3>
  <p class="small muted tuck">
    {#if campfire}A campfire cooks anything a Kitchen does, wherever you are.{/if} Put 2 to 6 different ingredients in the pot (up to 5 of each), pick a method, and see what it makes before you cook. There is no recipe list: the same pot always gives the same dish, and the first cook of a pot discovers it.
    Cooking {L?.skill ?? 0}.
  </p>
  <div class="water">
    <h5>💧 Water here</h5>
    {#if waters.length}
      {#each waters as w (w.id)}
        <div class="row small"><span class="grow"><strong>{w.name}</strong> <span class="muted">· tier {w.tier} · {WATER_FROM[w.from]} · free{(game.me?.resources ?? {})[w.id] ? ` · you have ${(game.me?.resources ?? {})[w.id]}` : ''}</span></span>
          <QtyInput value={wantWater} max={500} label="How much {w.name}" onchange={(v) => (wantWater = v)} />
          <button class="small" disabled={game.busy} onclick={() => draw(w, wantWater)}>Draw</button>
        </div>
      {/each}
    {:else}
      <p class="small muted">No water to draw here. Water comes from city wells (Well Water), fishing spots (river, lake, sea, marsh or glacier water), rain and storms (Rainwater) and snow (Snowmelt). The Guide (Gathering and crafting) lists every source.</p>
    {/if}
  </div>
  <div class="cols">
    <div class="stack">
      <h5>Your ingredients</h5>
      <div class="ings">
      {#each have as x (x.id)}
        <button class="ing" class:on={!!pot[x.id]} onclick={() => add(x.id)} title={`${virtues(x.id)} · ${tastes(x.id)}`}>
          {x.r.name} <span class="muted small">t{x.r.tier} × {x.qty}</span>
        </button>
      {:else}
        <p class="small muted">No ingredients in your Resource Bag. Fish, hunt beasts, gather, or visit the Grocer.</p>
      {/each}
      </div>
    </div>
    <div class="stack">
      <h5>The pot</h5>
      {#each Object.entries(pot) as [id, q] (id)}
        <div class="potrow small"><button class="small" onclick={() => less(id)} aria-label="One less">−</button><span class="grow">{q} × {game.resources[id]?.name}</span><button class="small" onclick={() => add(id)} aria-label="One more">+</button></div>
      {:else}
        <p class="small muted">Empty. Click ingredients to add them.</p>
      {/each}
      <div class="methods">
        {#each methods as m (m)}
          <button class="chip" class:on={method === m} title={METHOD_INFO[m].does} onclick={() => (method = m)}>{METHOD_INFO[m].icon} {METHOD_INFO[m].name}</button>
        {/each}
      </div>
      <p class="small muted">{METHOD_INFO[method].does}</p>
      {#if preview}
        <div class="preview">
          <strong>{dishName(preview)}</strong>{#if preview.drink} <span class="muted small">(drink)</span>{/if}
          <div class="small">{bonusText(preview.bonus)} for {preview.minutes} min · strength {preview.strength}</div>
          <div class="small muted">Main: {VIRTUE[preview.main]}{preview.side ? `, then ${VIRTUE[preview.side]}` : ''} · tastes go together {preview.harmony >= 0.5 ? 'well' : preview.harmony >= 0 ? 'so-so' : 'badly'} ({preview.harmony})</div>
          <div class="small muted">{preview.portions} portion{preview.portions === 1 ? '' : 's'} a pot · {pct(preview.burn)} chance to burn · {preview.known ? (preview.mine ? 'in your Larder' : `discovered by ${preview.discovered_name}`) : 'nobody has cooked this yet'}</div>
        </div>
      {:else if why}
        <p class="small bad">{why}</p>
      {/if}
      <div class="row">
        <select class="small" aria-label="How many pots" bind:value={times}>{#each [1, 5, 10] as o (o)}<option value={o}>{o} pot{o === 1 ? '' : 's'}</option>{/each}</select>
        <button class="primary" disabled={game.busy || !preview || !enough} onclick={cook}>Cook</button>
      </div>
    </div>
  </div>
</div>
{/if}

<div class="panel stack">
  <h3>🥘 Larder</h3>
  {#if L}
    {#each L.active as a (a.slot)}
      <p class="small"><span class="good">{a.slot === 'drink' ? 'Drink' : 'Meal'}:</span> {dishName(a)} · {bonusText(a.bonus)} · {left(a.until)} min left</p>
    {:else}
      <p class="small muted">You have eaten nothing. One meal and one drink can work at a time, in every fight (Auto-Battle too).</p>
    {/each}
    {#each L.dishes.filter((d) => (d.qty ?? 0) > 0) as d (d.id)}
      <div class="item">
        <div class="grow"><strong>{dishName(d)}</strong> <span class="muted small">× {d.qty}{d.first ? ' · your discovery' : ''}</span>
          <div class="small">{bonusText(d.bonus)} for {d.minutes} min</div></div>
        <button class="small" disabled={game.busy} onclick={() => eatDish(d.id)}>{d.drink ? 'Drink' : 'Eat'}</button>
      </div>
    {:else}
      <p class="small muted">No dishes yet.</p>
    {/each}
    {#if !larderOnly && L.dishes.length}
      <h5>Your cookbook</h5>
      {#each L.dishes as d (d.id)}
        <div class="row small"><span class="grow">{dishName(d)} <span class="muted">· {METHOD_INFO[d.method as Method]?.name} · made {d.made}</span></span><button class="link small" onclick={() => reuse(d)}>Fill the pot</button></div>
      {/each}
    {/if}
    {#if !larderOnly}
      <h5>Latest discoveries in the world <span class="muted">({L.world_count} dishes known)</span></h5>
      {#each L.world.slice(0, 10) as w (w.id)}
        <div class="small">{dishName(w)} <span class="muted">· {VIRTUE[w.main]} · by {w.discovered_name ?? 'someone'}</span></div>
      {/each}
    {/if}
  {:else}
    <p class="small muted">Loading…</p>
  {/if}
</div>

<style>
  .cols { display: grid; gap: 0.75rem; }
  .water { display: grid; gap: 0.2rem; }
  .water .row { display: flex; gap: 0.3rem; align-items: center; flex-wrap: wrap; }
  .ings { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .ing { display: inline-flex; gap: 0.35rem; align-items: baseline; padding: 0.2rem 0.5rem; font-size: 0.85rem; }
  .potrow { display: flex; align-items: center; gap: 0.4rem; flex-wrap: nowrap; }
  .potrow button { min-width: 1.8rem; padding: 0.1rem 0.3rem; }
  .ing.on { outline: 1px solid var(--accent, #c9a46a); }
  .methods { display: flex; flex-wrap: wrap; gap: 0.25rem; }
  .preview { border: 1px solid var(--line, #444); border-radius: 6px; padding: 0.5rem; }
</style>
