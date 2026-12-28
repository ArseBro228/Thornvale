<script lang="ts">
  import Metal from './Metal.svelte';
  import ArtSlot from './ArtSlot.svelte';
  import Fold from './Fold.svelte';
  import Info from './Info.svelte';
  import FoodIcon from './FoodIcon.svelte';
  import HScroll from './HScroll.svelte';
  import NavIcon from './NavIcon.svelte';
  import QtyInput from './QtyInput.svelte';
  // v0.21.8: the pot (a city Kitchen, or a campfire in the wild) and the Larder.
  import { onMount } from 'svelte';
  import { act, game, serverNow } from '../lib/game.svelte';
  import { supabase } from '../lib/supabase';
  import { askHint, cookFeast, cooking, cookPot, bonusText, dishName, drinkWater, eatDish, FED_LINE, loadLarder, METHOD_INFO, METHODS, previewPot, QUALITY, TASTE, VIRTUE, VIRTUE_DOES, type Method, type PotPreview } from '../lib/cooking.svelte';
  import { HERB_COLOR } from '../lib/brewart';
  import { herbName, herbOf, HERBS } from '../lib/brews';
  import { screen } from '../lib/screen.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { EACH_MAX, fitsMethod, lacking, NEEDS, POT_MAX, POT_MIN, potTrouble } from '../lib/pot';
  import { CAMP_INFO, type CampKind } from '../lib/types';

  /** v0.34.0: `part` shows one half of it (the Cooking & camp window has a tab for each). */
  let { campfire = false, part }: { campfire?: boolean; part?: 'pot' | 'larder' } = $props();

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
  const uid = $props.id();
  onMount(() => void loadLarder());
  const here = $derived(game.me?.character.location ?? '');
  $effect(() => { void here; void loadWater(); });

  const have = $derived(
    Object.entries(game.me?.resources ?? {})
      .map(([id, qty]) => ({ id, qty: qty as number, r: game.resources[id], g: game.ingredients[id] }))
      .filter((x) => x.g && x.r && x.qty > 0)
      .sort((a, b) => a.r.tier - b.r.tier || a.r.name.localeCompare(b.r.name)),
  );
  // v0.39.4: ingredients by kind, each with a sign of its own (v0.43.0: FoodIcon.svelte).
  const KINDS: { id: string; name: string; of: string[] }[] = [
    { id: 'meat', name: __t('Meat'), of: ['meat', 'fat', 'bone', 'venom'] },
    { id: 'fish', name: __t('Fish'), of: ['fish', 'shellfish', 'roe', 'seaweed'] },
    { id: 'green', name: __t('Vegetables'), of: ['veg', 'greens', 'legume', 'mushroom'] },
    { id: 'sweet', name: __t('Fruit and nuts'), of: ['fruit', 'nut', 'honey', 'sap'] },
    { id: 'grain', name: __t('Grain, milk, eggs'), of: ['grain', 'dairy', 'egg'] },
    { id: 'spice', name: __t('Salt and spice'), of: ['salt', 'spice'] },
    { id: 'water', name: __t('Water'), of: ['water'] },
  ];
  const famOf = (id: string) => game.ingredients[id]?.family ?? '';
  const iconOf = (id: string) => KINDS.find((k) => k.of.includes(famOf(id)))?.id ?? '';
  let kind = $state('');
  const kindsHere = $derived(KINDS.map((k) => ({ ...k, n: have.filter((x) => k.of.includes(x.g.family)).length })).filter((k) => k.n > 0));
  const picked = $derived(kindsHere.find((k) => k.id === kind));
  const listed = $derived(picked ? have.filter((x) => picked.of.includes(x.g.family)) : have);
  let allIngs = $state(false);
  /** What stands in the pot stays in the list. */
  const few = $derived(allIngs || !screen.phone || listed.length <= 20 ? listed : listed.filter((x, i) => i < 12 || pot[x.id]));
  let pot = $state<Record<string, number>>({});
  /** v0.38.7: one extra herb for the whole pot. It is not one of the ingredients. */
  let herb = $state('');
  const herbs = $derived(HERBS.filter((h) => (game.me?.resources?.[h.id] ?? 0) > 0 || h.id === herb));
  const all = $derived(herb ? { ...pot, [herb]: 1 } : pot);
  let method = $state<Method>('stew');
  let times = $state(1);
  // v0.30.5: a campfire cooks everything a Kitchen does.
  const methods = [...METHODS];
  $effect(() => { if (!methods.includes(method)) method = methods[0]; });
  const kinds = $derived(Object.keys(pot).length);
  /** Why the last tap put nothing in. */
  let full = $state('');
  function add(id: string) {
    const n = pot[id] ?? 0;
    full = n >= EACH_MAX ? __t('Five of one kind are the most a pot takes.') : !n && kinds >= POT_MAX ? __t('The pot holds six different ingredients. Take one out first.') : '';
    if (full) return;
    pot = { ...pot, [id]: n + 1 };
  }
  function less(id: string) {
    full = '';
    const n = (pot[id] ?? 0) - 1;
    const p = { ...pot };
    if (n <= 0) delete p[id]; else p[id] = n;
    pot = p;
  }
  let preview = $state<PotPreview | null>(null);
  let why = $state('');
  let seq = 0;
  $effect(() => {
    const items = { ...all };
    const m = method;
    if (kinds < POT_MIN) { preview = null; why = ''; return; }
    const my = ++seq;
    void previewPot(items, m).then((r) => { if (my !== seq) return; preview = r.dish ?? null; why = r.error ?? ''; });
  });
  // v0.31.9: cooking takes a little time; while a pot is on, the hero is busy.
  const cookingNow = $derived(game.me?.character.action === 'craft' && !!(game.me?.character.craft_job as { cook?: unknown } | null | undefined)?.cook);
  const busyHero = $derived(!!game.me?.character.action);
  const fmtSecs = (s: number) => (s >= 120 ? __t('{0} min', [Math.round(s / 60)]) : `${Math.round(s)} s`);
  // the cookbook lists each dish once, whatever qualities you made of it (v0.38.7: and once more for each extra herb)
  const kindOf = (d: { id: number; base_id?: number; herb?: string | null }) => `${d.base_id ?? d.id}|${d.herb ?? ''}`;
  const book = $derived.by(() => {
    const seen = new Set<string>();
    return (L?.dishes ?? []).filter((d) => { const b = kindOf(d); if (seen.has(b)) return false; seen.add(b); return true; });
  });
  const madeAll = (d: { id: number; base_id?: number; herb?: string | null }) => (L?.dishes ?? []).filter((x) => kindOf(x) === kindOf(d)).reduce((a, x) => a + (x.made ?? 0), 0);
  // v0.32.0: water in the bag to sip, and the Master Cook's tips
  const waterInBag = $derived(Object.entries(game.me?.resources ?? {})
    .filter(([id, q]) => (q as number) > 0 && game.ingredients[id]?.family === 'water')
    .map(([id, q]) => ({ id, qty: q as number, name: game.resources[id]?.name ?? id })));
  const hintReady = $derived(!cooking.larder?.hint_at || new Date(cooking.larder.hint_at).getTime() <= serverNow());
  const ingName = (id: string) => game.resources[id]?.name ?? id;
  // v0.43.0: a button that is off says why, and what helps.
  const lack = (n: number) => lacking(all, game.me?.resources ?? {}, n).map(([id, q]) => `${q} × ${ingName(id)}`).join(', ');
  const short = $derived(lack(times));
  /** The method asks for something the pot does not have, but the bag does: one tap puts it in. */
  const helps = $derived(kinds > 0 && kinds < POT_MAX && !fitsMethod(method, Object.keys(pot).map(famOf)) ? have.filter((x) => NEEDS[method]!.includes(x.g.family)).slice(0, 2) : []);
  const trouble = $derived(potTrouble({ cooking: cookingNow, busy: busyHero, kinds, refused: !!why, short: !!short }));
  const whyNot = $derived(!trouble ? '' : trouble === 'cooking' ? __t('A pot is on the fire. The next one can begin when it is done.')
    : trouble === 'busy' ? __t('You are busy with something else. Cooking can start when it is done.')
    : trouble === 'empty' ? __t('The pot is empty: it takes two different ingredients or more.')
    : trouble === 'one' ? __t('One more: a pot takes at least two different ingredients.')
    : trouble === 'server' ? why : __t('You still lack: {0}', [short]));
  async function cook() {
    await cookPot({ ...all }, method, times);
  }
  // v0.32.3: a feast for everyone at the fire (or your party in a Kitchen).
  const feastShort = $derived(lack(3));
  async function feast() {
    const r = await cookFeast({ ...all }, method);
    if (r?.served) game.toast = { text: `The feast is served to ${r.served}.`, kind: 'ok' };
  }
  const pct = (x: number) => `${Math.round(x * 100)}%`;
  const L = $derived(cooking.larder);
  const tastes = (id: string) => Object.keys(game.ingredients[id]?.tastes ?? {}).map((t) => TASTE[t] ?? t).join(', ');
  const virtues = (id: string) => Object.entries(game.ingredients[id]?.virtues ?? {}).sort((a, b) => b[1] - a[1]).map(([v]) => VIRTUE[v] ?? v).join(', ');
  function reuse(d: { method: string; ingredients?: Record<string, number>; herb?: string | null }) {
    pot = Object.fromEntries(Object.entries(d.ingredients ?? {}).filter(([k]) => !herbOf(k)));
    herb = d.herb ?? '';
    method = d.method as Method;
  }
  const left = (iso: string) => Math.max(0, Math.round((new Date(iso).getTime() - serverNow()) / 60000));
</script>

{#if part !== 'larder'}
<div class="panel stack">
  {#if campfire}<ArtSlot slot="scene-campfire" />{/if}
  <div class="wrap"><div class="cols">
    <div class="stack">
      <h5>Your ingredients</h5>
      {#if kindsHere.length > 1 && have.length > 8}
        <HScroll role="group" label={__t('Kinds of ingredients')}>
          <button class="chip" class:on={!picked} aria-pressed={!picked} onclick={() => (kind = '')}>All <span class="muted">{have.length}</span></button>
          {#each kindsHere as k (k.id)}<button class="chip" class:on={picked?.id === k.id} aria-pressed={picked?.id === k.id} onclick={() => (kind = kind === k.id ? '' : k.id)}>{k.name} <span class="muted">{k.n}</span></button>{/each}
        </HScroll>
      {/if}
      <div class="ings">
      {#each few as x (x.id)}
        <button class="ing" class:on={!!pot[x.id]} onclick={() => add(x.id)} title={`${virtues(x.id)} · ${tastes(x.id)}`}>
          <span class="ic"><FoodIcon kind={iconOf(x.id)} />{#if pot[x.id]}<b>{pot[x.id]}</b>{/if}</span>
          <span class="nm">{x.r.name}<span class="muted small"><Metal t={x.r.tier} coin /> × {x.qty}</span></span>
        </button>
      {:else}
        <p class="small muted">No ingredients in your Resource Bag. Fish, hunt beasts, gather, or visit the Grocer.</p>
      {/each}
      </div>
      {#if few.length < listed.length}<button class="wide" onclick={() => (allIngs = true)}>{__t('Show all {0}', [listed.length])}</button>{/if}
    </div>
    <div class="pot">
      <h5>The pot<Info>{#if campfire}A campfire cooks anything a Kitchen does, wherever you are.{/if} Put 2 to 6 different ingredients in the pot (up to 5 of each), pick a method, and see what it makes before you cook. There is no recipe list: the same pot always gives the same dish, and the first cook of a pot discovers it. Cooking {L?.skill ?? 0}. Meals help in fights; drinks help gathering, crafting and travel. Your skill, a Chef's pot and a city Kitchen make better dishes: Good, Fine, even Masterwork (up to ×1.5 strength).</Info></h5>
      {#each Object.entries(pot) as [id, q] (id)}
        <div class="potrow small"><span class="ic"><FoodIcon kind={iconOf(id)} /></span><span class="grow">{game.resources[id]?.name}</span><button class="small" onclick={() => less(id)} aria-label="One less">−</button><strong>{q}</strong><button class="small" onclick={() => add(id)} aria-label="One more">+</button></div>
      {:else}
        <p class="small muted">Empty. Tap the ingredients to add them.</p>
      {/each}
      {#if full}<p class="small bad" role="status">{full}</p>{/if}
      {#if herbs.length && Object.keys(all).length}
        <div class="small">Extra herb<Info>One herb can go into a pot, on top of its ingredients. It adds a little of its own nature: what it gives stands in the preview. It counts as no ingredient, changes neither the taste nor the discovery, and one is enough for the whole pot.</Info></div>
        <div class="methods" role="group" aria-label="Extra herb">
          <button class="chip" class:on={!herb} aria-pressed={!herb} onclick={() => (herb = '')}>None</button>
          {#each herbs as h (h.id)}<button class="chip" class:on={herb === h.id} aria-pressed={herb === h.id} title={VIRTUE[h.virtue]} onclick={() => (herb = herb === h.id ? '' : h.id)}><i class="dot" style:background={HERB_COLOR[h.id]}></i>{herbName(h)} <span class="muted">× {(game.me?.resources ?? {})[h.id] ?? 0}</span></button>{/each}
        </div>
      {/if}
      <div class="methods" role="group" aria-label="Way to cook">
        {#each methods as m (m)}
          <button class="chip" class:on={method === m} aria-pressed={method === m} title={METHOD_INFO[m].does} onclick={() => (method = m)}>{METHOD_INFO[m].name}</button>
        {/each}
      </div>
      <p class="small muted">{METHOD_INFO[method].does}</p>
      {#if preview}
        <div class="preview">
          {#if preview.hidden}
          {#if preview.drink}<strong>An undiscovered drink</strong>{:else}<strong>An undiscovered dish</strong>{/if}
          <div class="small">Mostly {VIRTUE[preview.main]} ({preview.drink ? VIRTUE_DOES[preview.main]?.drink : VIRTUE_DOES[preview.main]?.meal}) · strength about {preview.strength_lo}–{preview.strength_hi}</div>
          <div class="small muted">Nobody has cooked this pot yet. Cook it to learn the rest, name it after yourself and learn five times as much from the first pot.</div>
          {:else}
          <strong>{dishName(preview)}</strong>{#if preview.drink}{' '}<span class="muted small">(drink)</span>{/if}
          <div class="small">{bonusText(preview.bonus)} for {preview.minutes} min · strength {preview.strength}</div>
          <div class="small muted">Main: {VIRTUE[preview.main]}{preview.side ? `, then ${VIRTUE[preview.side]}` : ''} · tastes go together {preview.harmony >= 0.5 ? 'well' : preview.harmony >= 0 ? 'so-so' : 'badly'} ({preview.harmony})</div>
          {/if}
          {#if preview.herb && herb}<div class="small good">{herbName(herbOf(herb)!)}: {bonusText(preview.herb)}</div>{/if}
          <div class="small muted">{preview.portions} portion{preview.portions === 1 ? '' : 's'} a pot · {pct(preview.burn)} chance to burn{preview.secs ? ` · ${fmtSecs(preview.secs)} a pot` : ''} · {preview.known ? (preview.mine ? 'in your Larder' : `discovered by ${preview.discovered_name}`) : 'nobody has cooked this yet'}</div>
          {#if preview.quality}
            <div class="small qline">{#each preview.quality as p, i (i)}{#if p > 0}<span class="q q{i}">{QUALITY[i]} {pct(p)}</span>{/if}{/each}
              <span class="muted">{preview.home ? '· bonus of your own Kitchen' : preview.kitchen ? '· Kitchen bonus' : preview.station === 'fire' ? __t('· camp fire bonus') : preview.station ? __t('· camp {0} bonus', [CAMP_INFO[preview.station as CampKind]?.name ?? preview.station]) : '· a Kitchen in a city cooks better'}</span></div>
          {/if}
        </div>
      {/if}
      {#if preview}
        <div class="row small feast"><button class="small" disabled={game.busy || busyHero || !!feastShort} aria-describedby={feastShort ? `${uid}-f` : undefined} onclick={feast}>Serve a feast</button>
          <span class="muted" id="{uid}-f">{feastShort ? __t('It takes three times as much. You still lack: {0}', [feastShort]) : __t('Three times the ingredients, served at once to everyone at your fire, or to your party in a Kitchen.')}</span></div>
      {/if}
      <!-- The button and why it is off stay at the lower edge while the ingredients are looked through. -->
      <div class="cook">
        <div class="row">
          <select aria-label="How many pots" bind:value={times}>{#each [1, 5, 10] as o (o)}<option value={o}>{o} pot{o === 1 ? '' : 's'}</option>{/each}</select>
          <button class="primary" disabled={game.busy || !!whyNot || !preview} aria-describedby={whyNot ? uid : undefined} onclick={cook}>Cook{#if preview?.secs}{' '}<span class="small time"><NavIcon name="clock" size={14} />{fmtSecs(preview.secs * times)}</span>{/if}</button>
        </div>
        {#if whyNot}<p class="small {trouble === 'cooking' || trouble === 'busy' || trouble === 'empty' ? 'muted' : 'bad'}" id={uid}>{whyNot}</p>{/if}
        {#if helps.length}<HScroll>{#each helps as x (x.id)}<button class="small help" onclick={() => add(x.id)}>{__t('Put in {0}', [x.r.name])}</button>{/each}</HScroll>{/if}
      </div>
    </div>
  </div></div>
  <Fold id="water" title="Water here" note={waters.length ? '' : __t('none')} plain>
    {#if waters.length}
      {#each waters as w (w.id)}
        <div class="row small"><span class="grow"><strong>{w.name}</strong> <span class="muted">· <Metal t={w.tier} /> · {WATER_FROM[w.from]} · free{(game.me?.resources ?? {})[w.id] ? ` · you have ${(game.me?.resources ?? {})[w.id]}` : ''}</span></span>
          <QtyInput value={wantWater} max={500} label="How much {w.name}" onchange={(v) => (wantWater = v)} />
          <button class="small" disabled={game.busy} onclick={() => draw(w, wantWater)}>Draw</button>
        </div>
      {/each}
    {:else}
      <p class="small muted">No water to draw here. Water comes from city wells (Well Water), fishing spots (river, lake, sea, marsh or glacier water), rain and storms (Rainwater) and snow (Snowmelt). The Guide (Gathering and crafting) lists every source.</p>
    {/if}
  </Fold>
  {#if L}
    {#if !campfire}
      <Fold id="cooktips" title="The Master Cook's tips" note={hintReady ? __t('One is ready') : ''} plain>
        <div class="row small"><button class="small" disabled={game.busy || !hintReady} onclick={() => askHint()}>Ask for a tip</button>
          <span class="muted">{hintReady ? 'One tip a day, in any city.' : `Next tip ${new Date(L.hint_at ?? '').toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}.`}</span></div>
        {#each (L.hints ?? []).slice(0, 5) as h (h.at)}
          <div class="row small"><span class="grow">For a {VIRTUE[h.virtue]} pot: {ingName(h.a)} with {ingName(h.b)}, {METHOD_INFO[h.method]?.name}.</span>
            <button class="link small" onclick={() => { pot = { [h.a]: 1, [h.b]: 1 }; herb = ''; method = h.method; }}>Fill the pot</button></div>
        {/each}
      </Fold>
    {/if}
    {#if book.length}
      <Fold id="cookbook" title="Your cookbook" note={String(book.length)} plain>
        {#each book as d (d.id)}
          <div class="row small"><span class="grow">{dishName(d)} <span class="muted">· {METHOD_INFO[d.method as Method]?.name} · made {madeAll(d)}</span></span><button class="link small" onclick={() => reuse(d)}>Fill the pot</button></div>
        {/each}
      </Fold>
    {/if}
    <Fold id="cookworld" title="Latest discoveries in the world" note={__t('{0} dishes known', [L.world_count])} plain>
      {#each L.world.slice(0, 10) as w (w.id)}
        <div class="small">{dishName(w)} <span class="muted">· {VIRTUE[w.main]} · by {w.discovered_name ?? 'someone'}</span></div>
      {/each}
    </Fold>
  {/if}
</div>
{/if}

{#if part !== 'pot'}
<div class="panel stack">
  {#if !part}<h3>Larder</h3>{/if}
  {#if L}
    <!-- v0.32.0: Hunger and Thirst -->
    <div class="meters">
      <div class="meter"><span>Hunger<Info>Eating fills both by what is in the dish; a sip of water fills Thirst. Each drops 10 an hour. At {FED_LINE} or more: <span class:good={(L.hunger ?? 0) >= FED_LINE}>a full stomach heals you 25% faster outside fights</span>, <span class:good={(L.thirst ?? 0) >= FED_LINE}>a full flask takes 10% off the night gloom and adds 5% to gathering</span>. Going empty costs nothing.</Info></span><span class="bar"><i class:full={(L.hunger ?? 0) >= FED_LINE} style:width="{Math.min(100, L.hunger ?? 0)}%"></i></span><b>{Math.round(L.hunger ?? 0)}</b></div>
      <div class="meter"><span>Thirst</span><span class="bar"><i class:full={(L.thirst ?? 0) >= FED_LINE} style:width="{Math.min(100, L.thirst ?? 0)}%"></i></span><b>{Math.round(L.thirst ?? 0)}</b></div>
      {#if waterInBag.length}
        <div class="row small">{#each waterInBag as w (w.id)}<button class="small" disabled={game.busy} onclick={() => drinkWater(w.id)}>Drink {w.name} <span class="muted">× {w.qty}</span></button>{/each}</div>
      {/if}
    </div>
    {#each L.active as a (a.slot)}
      <p class="small"><span class="good">{a.slot === 'drink' ? 'Drink' : 'Meal'}:</span> {dishName(a)}{#if a.quality}<span class="q q{a.quality}">{QUALITY[a.quality]}</span>{/if} · {bonusText(a.bonus)} · {left(a.until)} min left</p>
    {:else}
      <p class="small muted">You have eaten nothing. One meal and one drink can work at a time, in every fight (Auto-Battle too).</p>
    {/each}
    {#each L.dishes.filter((d) => (d.qty ?? 0) > 0) as d (d.id)}
      <div class="item">
        <div class="grow"><strong>{dishName(d)}</strong>{#if d.quality}<span class="q q{d.quality}">{QUALITY[d.quality]}</span>{/if} <span class="muted small">× {d.qty}{d.first ? ' · your discovery' : ''}</span>
          <div class="small">{bonusText(d.bonus)} for {d.minutes} min</div></div>
        <button class="small" disabled={game.busy} onclick={() => eatDish(d.id)}>{d.drink ? 'Drink' : 'Eat'}</button>
      </div>
    {:else}
      <p class="small muted">No dishes yet.</p>
    {/each}
  {:else}
    <p class="small muted">Loading…</p>
  {/if}
</div>
{/if}

<style>
  .dot { display: inline-block; width: 0.6em; height: 0.6em; border-radius: 50%; margin-right: 0.35em; }
  /* Narrow: one column, and the pot is no box of its own, so that its button can stay at the lower edge from the first ingredient on. From 600 px the pot stands beside the bag. */
  .wrap { container-type: inline-size; }
  .cols { display: flex; flex-direction: column; gap: 0.6rem; }
  .pot { display: contents; }
  .cols h5 { margin: 0; }
  .cook { position: sticky; bottom: 0; z-index: 2; display: grid; gap: 0.35rem; margin-top: 0.1rem; padding: 0.5rem 0 0.4rem; border-top: 1px solid var(--line); background: var(--panel); box-shadow: 0 0.9rem 0 0 var(--panel); }
  .cook p { margin: 0; }
  .help { flex: none; white-space: nowrap; }
  .feast { flex-wrap: nowrap; align-items: center; gap: 0.6rem; }
  .feast button { flex: none; }
  .cols .chip { flex: none; white-space: nowrap; }
  .cook .primary { flex: 1 1 7rem; }
  .cook select { min-height: var(--h-3); }
  .time { display: inline-flex; align-items: center; gap: 0.25rem; margin-left: 0.4rem; }
  @container (min-width: 600px) {
    .cols { display: grid; grid-template-columns: minmax(0, 1fr) 18rem; gap: 1rem; }
    .pot { display: flex; flex-direction: column; gap: 0.6rem; min-width: 0; }
    .cols .ings { max-height: none; overflow: visible; }
  }
  .wide { width: 100%; }
  /* The bag has a height of its own, so the pot below it stays close. On a phone it shows the first twelve instead (v0.41.0): a box
     that scrolls inside a window that scrolls caught the finger. */
  .ings { display: grid; grid-template-columns: repeat(auto-fill, minmax(max(8.2rem, 30%), 1fr)); gap: 0.35rem; max-height: 16.5rem; overflow-y: auto; overscroll-behavior: contain; padding: 1px; }
  @media (max-width: 860px) { .ings { max-height: none; overflow: visible; } }
  .ings > p { grid-column: 1 / -1; }
  .ing { display: flex; align-items: center; gap: 0.5rem; min-width: 0; padding: 0.3rem 0.5rem; font-size: 0.88rem; line-height: 1.2; text-align: left; }
  @media (max-width: 480px) { .ing { gap: 0.35rem; padding: 0.3rem 0.35rem; } }   /* "Очеретяний вугор" keeps its words whole at 360 */
  .ing.on { border-color: var(--accent); background: var(--chosen); }
  .ic { position: relative; flex: none; width: 1.9rem; height: 1.9rem; display: grid; place-items: center; border-radius: 8px; background: var(--bg); }
  .ic b { position: absolute; right: -0.35rem; top: -0.35rem; min-width: 1.15rem; padding: 0.1rem 0.2rem; border-radius: 999px; font-size: 0.72rem; line-height: 1; text-align: center; color: #1a1408; background: var(--accent); }
  .nm { min-width: 0; display: grid; overflow-wrap: anywhere; }
  .potrow { display: flex; align-items: center; gap: 0.5rem; flex-wrap: nowrap; }
  .potrow .grow { flex: 1; min-width: 0; }
  .potrow button { min-width: 2.4rem; padding: 0.1rem 0.3rem; }
  .potrow strong { min-width: 1.1rem; text-align: center; }
  .methods { display: flex; flex-wrap: wrap; gap: 0.25rem; }
  .q { font-size: 0.75rem; border: 1px solid var(--line, #444); border-radius: 4px; padding: 0 0.3rem; margin-left: 0.3rem; white-space: nowrap; }
  .q1 { color: #8fd18f; border-color: #4f7f4f; }
  .q2 { color: #7fb4ff; border-color: #3f6aa8; }
  .q3 { color: #e0b04f; border-color: #a07a2a; }
  .qline { display: flex; flex-wrap: wrap; gap: 0.25rem; align-items: center; }
  .qline .q { margin-left: 0; }
  .meters { display: grid; gap: 0.25rem; }
  .meter { display: grid; grid-template-columns: 6.5rem 1fr 2rem; gap: 0.4rem; align-items: center; font-size: 0.85rem; }
  .meter .bar { height: 0.5rem; border-radius: 4px; background: color-mix(in srgb, var(--line, #444) 60%, transparent); overflow: hidden; }
  .meter .bar i { display: block; height: 100%; background: #9a8b6a; }
  .meter .bar i.full { background: #7fbf6f; }
  .meter b { text-align: right; }
  .preview { border: 1px solid var(--line, #444); border-radius: 6px; padding: 0.5rem; }
</style>
