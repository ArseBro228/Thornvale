<script lang="ts">
  import { store } from '../lib/store';
  import { tick } from 'svelte';
  import Metal from './Metal.svelte';
  import Tabs from './Tabs.svelte';
  import Info from './Info.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  // v0.10.7: four workshops, each with its own trade (Arsen's update 6, point 12).
  // Enchanting and runes moved to the Enhancement Center (the old Smithy).
  // v0.15.3: jewelry has a workshop of its own, and alchemy is done at the Herb Garden.
  import { act, game, serverNow } from '../lib/game.svelte';
  import ProfProgress from './ProfProgress.svelte';
  import { __t, trObj } from '../lib/i18n/index.svelte';
  import { above, bench, canMake, dur, goldOf, have, lacks, loadQuality, needs } from '../lib/bench.svelte';
  import BrewBench from './BrewBench.svelte';
  import CraftActs from './CraftActs.svelte';
  import CraftOdds from './CraftOdds.svelte';
  import Forge from './Forge.svelte';
  import HScroll from './HScroll.svelte';
  import MadePieces from './MadePieces.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import { screen } from '../lib/screen.svelte';
  import ReforgeBench from './ReforgeBench.svelte';
  import TemperBench from './TemperBench.svelte';
  import TemperMark from './TemperMark.svelte';
  import TownOrders from './TownOrders.svelte';
  import { ownAt } from '../lib/homes.svelte';
  import { temperOf } from '../lib/temper';
  import { rarityName, PROF_LABEL, RESOURCE_KIND, profLevel, TIER_LEVELS, type ItemTemplate, type Recipe, type Station, tierName } from '../lib/types';

  let { npc = 'tilda', station: at = null, head = false }: { npc?: string | null; station?: Station | null; /** its own heading: it stands under something else */ head?: boolean } = $props();

  const me = $derived(game.me!);
  const resName = (id: string) => game.resources[id]?.name ?? id;

  type Kind = Recipe['kind'];
  const KIND_LABEL: Record<Kind, string> = trObj({ material: 'Materials', tool: 'Tools', medicine: '⚗ Alchemy', weapon: 'Weapons', armor: 'Armor', ammo: 'Arrows', gear: 'Belts and backpacks', jewelry: 'Jewelry' });
  const KIND_BLURB: Record<string, string> = {
    'general:material': 'Smelt ore into ingots, saw logs into planks, tan hides into leather, cut gems.',
    'alchemy:material': 'Transmute three herbs of a tier into one of the next.',
    'arcane:material': 'Weave rags into cloth. Fuse three essences into one of the next tier, or split one into two of the tier below.',
  };
  const STATIONS: Record<Station, { name: string; who: string; quote: string; kinds: Kind[] }> = {
    general: { name: 'General Workshop', who: 'Tilda Brandt', kinds: ['material', 'tool', 'gear'],
      quote: 'Bring me the stuff, pay for the coal, and use my benches. Peaceful work only: weapons are next door.' },
    melee: { name: 'Melee Workshop', who: 'Brann Ironhand', kinds: ['weapon', 'armor'],
      quote: 'Steel for people who like to stand close. Ingots in, edges out.' },
    ranged: { name: 'Ranged Workshop', who: 'Ysolde Quill', kinds: ['weapon', 'ammo', 'armor'],
      quote: 'A good bow is light, a good arrow is straight, and a good archer is somewhere else when the swinging starts.' },
    arcane: { name: 'Arcane Workshop', who: 'Orrin Vael', kinds: ['weapon', 'armor', 'material'],
      quote: 'Mind the essence. It remembers who spilled it.' },
    jewelry: { name: 'Jewelry Workshop', who: 'Linnea Goldwright', kinds: ['jewelry'],
      quote: 'Small work, steady hands. Bring ingots and cut gems, and do not breathe on the bench.' },
    alchemy: { name: 'Herb Garden', who: 'Alchemy bench', kinds: ['medicine', 'material'],
      quote: 'Pick it, dry it, boil it, bottle it. Mind the kettle, and do not step on the beds.' },
  };
  const NPC_STATION: Record<string, Station> = { tilda: 'general', brann: 'melee', ysolde: 'ranged', orrin: 'arcane', linnea: 'jewelry', herbalist: 'alchemy' };
  const station = $derived<Station>(at ?? NPC_STATION[npc ?? 'tilda'] ?? 'general');
  const S = $derived(STATIONS[station]);
  /** v0.36.5: the hero's own workshop: nobody's quote hangs there. */
  const own = $derived(ownAt(station));
  const mine = $derived(game.recipes.filter((r) => (r.station ?? 'general') === station));
  const kinds = $derived(S.kinds.filter((k) => mine.some((r) => r.kind === k)));

  // v0.36.4: weapons and armor are made in the forge window; the same three workshops temper gear you already have. v0.38.3: jewelry too, at its own workshop. v0.38.5: and tools,
  // belts, backpacks, camp gear and arrows. Only materials are still a list. v0.38.7: brews have a
  // window of their own (BrewBench.svelte).
  const FORGED = ['weapon', 'armor', 'jewelry', 'tool', 'gear', 'ammo', 'medicine'];
  const gearShop = $derived(['melee', 'ranged', 'arcane'].includes(station));
  type View = Kind | 'temper' | 'reforge';
  let picked = $state<View | null>(null);
  /** v0.37.8: what else a workshop does with gear you already have. */
  const extra = $derived([...(gearShop ? [{ id: 'temper', label: 'Temper and heart' }] : []), ...(station === 'jewelry' ? [{ id: 'temper', label: 'Stone and heart' }] : []), ...(station === 'general' ? [{ id: 'temper', label: 'Handle and lining' }] : []), ...(gearShop || station === 'jewelry' ? [{ id: 'reforge', label: 'Reforge' }] : [])]);
  const tab = $derived<View>(picked && (extra.some((x) => x.id === picked) || kinds.includes(picked as Kind)) ? picked : (kinds[0] ?? 'material'));
  $effect(() => {
    const saved = store.get(`tv-workshop-${station}`) as View | null;
    picked = saved;
  });
  function pick(k: View) { picked = k; store.set(`tv-workshop-${station}`, k); }

  // v0.15.4: what a recipe makes, in full, under its row.
  let openRecipe = $state<string | null>(null);
  let tier = $state<number | 0>(0);
  let group = $state('');
  let onlyCan = $state(false);

  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 500); return () => clearInterval(t); });
  const job = $derived(me.character.action === 'craft' ? me.character.craft_job ?? null : null);
  const jobStart = $derived(job && me.character.action_started_at ? new Date(me.character.action_started_at).getTime() : 0);
  const jobEnd = $derived(job && me.character.action_ends_at ? new Date(me.character.action_ends_at).getTime() : 0);
  const jobDone = $derived(job ? Math.min(job.n, Math.floor((now - jobStart) / 1000 / Math.max(1, job.secs))) : 0);
  const jobLeft = $derived(Math.max(0, (jobEnd - now) / 1000));
  // v0.39.3: on a phone the result takes a good part of the screen, so it can be put away.
  let put = $state(store.get('tv-craft-seen'));
  function putAway() { put = me.character.craft_last?.at ?? null; store.set('tv-craft-seen', put ?? ''); }
  const last = $derived(screen.phone && me.character.craft_last?.at === put ? null : (me.character.craft_last ?? null));
  $effect(loadQuality);
  /** The groups of the materials, in the order they stand in. */
  const MADE: Record<string, string> = trObj({ ingot: 'Ingots', plank: 'Planks', leather: 'Leather', cutgem: 'Cut gems', cloth: 'Cloth', up: 'Fuse essence', down: 'Split essence' });
  /** Group of a recipe inside its tab: the kind of material, or its tier. */
  function groupOf(r: Recipe): { key: string; label: string; order: number } {
    if (r.out_kind === 'resource') {
      const k = r.id.includes('_down_') ? 'down' : r.id.includes('_up_') ? 'up' : (game.resources[r.out_id]?.kind ?? 'other');
      return { key: k, label: MADE[k] ?? RESOURCE_KIND[k as keyof typeof RESOURCE_KIND] ?? k, order: Object.keys(MADE).indexOf(k) };
    }
    return { key: `t${r.tier}`, label: `${tierName(r.tier)} (lv ${TIER_LEVELS[r.tier - 1] ?? 1})`, order: r.tier };
  }
  const inTab = $derived(mine.filter((r) => r.kind === tab));
  // v0.37.1: "Make it" on a town order opens its pattern: the list shows only that group and tier; everything that is worn or used is set in Forge.svelte.
  let root = $state<HTMLElement>();
  $effect(() => () => { bench.order = null; });
  function toOrder(recipe: string) {
    const r = mine.find((x) => x.id === recipe);
    if (!r) return;
    pick(r.kind);
    if (!FORGED.includes(r.kind)) { group = groupOf(r).key; tier = r.tier; onlyCan = false; }
    if (screen.phone) { atBench = true; if (!FORGED.includes(r.kind)) openRecipe = r.id; return; }
    void tick().then(() => (root?.querySelector('.recipe.wanted') ?? root)?.scrollIntoView({ behavior: 'smooth', block: root?.querySelector('.recipe.wanted') ? 'center' : 'start' }));
  }
  const groupsAll = $derived.by(() => {
    const m = new Map<string, { key: string; label: string; order: number; n: number }>();
    for (const r of inTab) { const g = groupOf(r); const e = m.get(g.key); if (e) e.n++; else m.set(g.key, { ...g, n: 1 }); }
    return [...m.values()].sort((a, b) => a.order - b.order);
  });
  const groups = $derived.by(() => {
    const list = inTab.filter((r) => (!tier || r.tier === tier) && (!onlyCan || canMake(r) > 0) && (!group || groupOf(r).key === group));
    const m = new Map<string, { key: string; label: string; order: number; items: Recipe[] }>();
    for (const r of list) { const g = groupOf(r); const e = m.get(g.key); if (e) e.items.push(r); else m.set(g.key, { ...g, items: [r] }); }
    const out = [...m.values()].sort((a, b) => a.order - b.order);
    for (const g of out) g.items.sort((a, b) => a.tier - b.tier || a.sort - b.sort);
    return out;
  });
  const shownCount = $derived(groups.reduce((a, g) => a + g.items.length, 0));
  // v0.39.3: phones: the building shows what can be done here as tiles, and the work itself has the whole screen (PhoneSheet), one choice a line.
  let atBench = $state(false);
  interface Way { id: string; label: string; icon?: string; tint?: string; of?: ItemTemplate | null }
  /** What stands for a kind on its tile: a piece everybody knows, from the middle of the tiers. */
  const KNOWN = ['slash1', 'bow', 'staff', 'chest', 'pick', 'backpack', 'ring'];
  const sample = (k: Kind) => {
    const known = (t: ItemTemplate) => { const i = KNOWN.findIndex((x) => x === t.wtype || x === t.slot || x === t.tool_kind); return i < 0 ? 99 : i; };
    return mine.filter((r) => r.kind === k && r.tier <= 7).map((r) => ({ r, t: game.itemBrief[r.out_id] })).filter((x) => x.t).sort((a, b) => known(a.t) - known(b.t) || b.r.tier - a.r.tier || a.r.sort - b.r.sort)[0]?.t ?? null;
  };
  const ways = $derived<Way[]>([...kinds.map((k) => ({ id: k as string, label: KIND_LABEL[k].replace('⚗ ', ''), of: sample(k), icon: k === 'material' ? 'ingot' : k === 'medicine' ? 'potion' : undefined, tint: k === 'medicine' ? '#7fb069' : undefined })),
    ...extra.map((x) => ({ ...x, icon: x.id === 'temper' ? 'gem' : 'tool', tint: x.id === 'temper' ? '#b58cff' : '#e8973a' }))]);
  const place = $derived(own ? S.name : head && station === 'alchemy' ? __t('Alchemy') : S.name);
  /** The pattern whose sheet is open in the list of materials. */
  const opened = $derived(screen.phone ? (mine.find((r) => r.id === openRecipe) ?? null) : null);
  // The work has begun: what was chosen is behind us, the bar of the job is what counts.
  $effect(() => { if (job && screen.phone) openRecipe = null; });
  const outName = (r: Recipe) => (r.out_qty > 1 ? `${r.out_qty} × ${r.name}` : r.name);
</script>

{#snippet jobBox()}{#if job}
    <div class="job stack">
      <div class="spread"><strong>⚒ Making {job.name}{#if job.aim}{' '}<span class="aimed small">◆ aiming for {rarityName(job.aim)}</span>{/if}{#if temperOf(job.temper) || job.heart}{' '}<span class="small"><TemperMark e={{ temper: job.temper, heart: job.heart }} /></span>{/if}</strong><span>{jobLeft > 0 ? __t('{0} left', [dur(jobLeft)]) : 'finishing…'}</span></div>
      <div class="jbar"><i style:transform="scaleX({jobEnd > jobStart ? Math.max(0, Math.min(1, (now - jobStart) / (jobEnd - jobStart))) : 1})"></i></div>
      <div class="spread small"><span class="muted">Piece {Math.min(job.n, jobDone + 1)} of {job.n} · {dur(job.secs)} each. Materials are used and results rolled when the work ends.</span>
        <button disabled={game.busy} title="Finished pieces are made; the rest costs nothing" onclick={() => void act('craft_stop')}>Stop</button></div>
      {#if job.prof}<ProfProgress prof={job.prof} />{/if}
    </div>
{/if}{/snippet}
{#snippet lastBox()}{#if last}
    <div class="job stack" class:failed={!!last.error || ((last.ok ?? 0) === 0 && (last.failed ?? 0) > 0)}>
      {#if screen.phone}<button class="away" aria-label="Close" onclick={putAway}>✕</button>{/if}
      {#if last.error}
        <div><strong>{last.name}</strong>: the work came to nothing. <span class="muted">{last.error}</span></div>
      {:else}
        <div><strong>{last.name}</strong>{#if last.aim}{' '}<span class="muted">(aimed for {rarityName(last.aim)})</span>{/if}{#if temperOf(last.temper) || last.heart}{' '}<span class="small"><TemperMark e={{ temper: last.temper, heart: last.heart }} /></span>{/if}: {last.ok} of {last.n} came out{#if last.up}, <span class="good">◆ {last.up} rarer than the aim</span>{/if}{#if last.exc}, <span class="good">★ {last.exc} exceptional</span>{/if}{#if last.failed}, <span class="bad">{last.failed} failed</span>{#if last.junk}{' '}<span class="muted">({last.junk} left as junk in your bag)</span>{/if}{/if}{#if last.saved}, <span class="good">materials kept for {last.saved}</span>{/if}.</div>
        {#if last.made?.length}<MadePieces made={last.made} count={(last.units ?? 0) + (last.junk ?? 0)} />{/if}
      {/if}
      {#if last.prof}<ProfProgress prof={last.prof} />{/if}
    </div>
{/if}{/snippet}
{#snippet about()}
    <Info>{#if !own}<p><em>"{S.quote}"</em> {station === 'alchemy' && npc === 'mag' ? 'Old Mag\'s bench' : S.who}</p>{/if}
      <p>{KIND_BLURB[`${station}:${tab}`] ?? ''} Tap a recipe's name to see everything about what it makes.</p>
      <p>Other benches: {#each Object.entries(STATIONS).filter(([id]) => id !== station) as [id, o], i (id)}{i ? ' · ' : ''}<strong>{o.name}</strong> ({o.kinds.map((k) => KIND_LABEL[k].replace('⚗ ', '').toLowerCase()).join(', ')}){/each}. Enchanting, runes and upgrades are at the Enhancement Center.</p></Info>
{/snippet}
{#snippet takes(r: Recipe)}
        <div class="small inputs">
          {#each Object.entries(needs(r)) as [k, v] (k)}
            <span class:bad={have(k) < v} class:good={have(k) >= v}>{v} × {resName(k)} <span class="muted">({have(k)})</span></span>
          {/each}
          {#if above(r)}<span class="bad">needs a better workshop</span>{/if}
          {#if goldOf(r, '')}<span class:bad={me.character.gold < goldOf(r, '')}>{goldOf(r, '').toLocaleString()} gold</span>{/if}
          {#if r.prof}<span class:bad={lacks(r)} class:muted={!lacks(r)}>{PROF_LABEL[r.prof]} {r.prof_level ?? 0}{lacks(r) ? ` (you: ${profLevel(me.profs?.[r.prof])})` : ''}</span>{/if}
        </div>
{/snippet}
{#snippet tabRow()}
    <Tabs label="What to make" value={tab} onpick={(v) => { pick(v as typeof tab); group = ''; }} tabs={[...kinds.map((k) => ({ id: k as string, label: KIND_LABEL[k], count: FORGED.includes(k) ? undefined : mine.filter((r) => r.kind === k).length })), ...extra]} />
{/snippet}
{#snippet view()}
  {#if tab === 'temper'}
    <TemperBench {station} />
  {:else if tab === 'reforge'}
    <ReforgeBench {station} />
  {:else if tab === 'medicine'}
    <BrewBench working={!!job} />
  {:else if tab !== 'material'}
    {#key tab + station}<Forge {station} kind={tab} working={!!job} />{/key}
  {:else if screen.phone}
    <div class="chips">
      {#if groupsAll.length > 1}<HScroll role="group" label="Type"><button class="chip" class:on={!group} aria-pressed={!group} onclick={() => (group = '')}>All</button>{#each groupsAll as g (g.key)}<button class="chip" class:on={group === g.key} aria-pressed={group === g.key} onclick={() => (group = g.key)}>{g.label}</button>{/each}</HScroll>{/if}
      <div class="row"><button class="chip" class:on={onlyCan} aria-pressed={onlyCan} onclick={() => (onlyCan = !onlyCan)}>{onlyCan ? '✓ ' : ''}{__t('Only what I can make')}</button>
        <select bind:value={tier} aria-label="Tier"><option value={0}>Every tier</option>{#each TIER_LEVELS as lv, i (i)}<option value={i + 1}>{tierName(i + 1)} (lv {lv})</option>{/each}</select></div>
    </div>
    {#if !shownCount}<p class="small muted">Nothing here{onlyCan ? ' you can make with what you carry' : ''}.</p>{/if}
    <div class="lines">
    {#each groups as g (g.key)}
      {#if groups.length > 1 || !group}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
      {#each g.items as r (r.id)}
        {@const n = canMake(r)}{@const k = game.resources[r.out_id]?.kind ?? 'ore'}
        <button class="line" class:dim={!n} aria-haspopup="dialog" onclick={() => (openRecipe = r.id)}>
          <ItemIcon kind={RESOURCE_GLYPH[k] ?? 'ore'} tint={RESOURCE_TINT[k]} size={38} />
          <span class="tx"><strong>{outName(r)}</strong><span class="small"><Metal t={r.tier} coin /> {#each Object.entries(needs(r)) as [k, v], i (k)}{i ? ', ' : ''}<span class={have(k) < v ? 'bad' : 'muted'}>{v} × {resName(k)}</span>{/each}</span></span>
          <span class="small {n ? 'good' : 'muted'}">{n ? `× ${n.toLocaleString()}` : '–'}</span><span class="ch" aria-hidden="true">›</span>
        </button>
      {/each}
    {/each}
    </div>
    {#if opened}{@const r = opened}{@const k = game.resources[r.out_id]?.kind ?? 'ore'}
      <PhoneSheet title={outName(r)} onclose={() => (openRecipe = null)}>
        <div class="one stack">
          <div class="oh"><ItemIcon kind={RESOURCE_GLYPH[k] ?? 'ore'} tint={RESOURCE_TINT[k]} size={52} /><div><Metal t={r.tier} />{@render takes(r)}</div></div>
          <CraftOdds {r} />
          {#if r.out_kind === 'resource'}<ItemDetails resource={r.out_id} qty={r.out_qty} head={false} />{/if}
          <CraftActs {r} aim="" onaim={() => {}} working={!!job} />
        </div>
      </PhoneSheet>
    {/if}
  {:else}
  <div class="row small filters">
    {#if groupsAll.length > 1}
    <label>Type
      <select bind:value={group}>
        <option value="">All ({inTab.length})</option>
        {#each groupsAll as g (g.key)}<option value={g.key}>{g.label} ({g.n})</option>{/each}
      </select>
    </label>
    {/if}
    <label>Tier
      <select bind:value={tier}>
        <option value={0}>All</option>
        {#each TIER_LEVELS as lv, i (i)}<option value={i + 1}>{tierName(i + 1)} (lv {lv})</option>{/each}
      </select>
    </label>
    <label><input type="checkbox" bind:checked={onlyCan} /> Only what I can make</label>
    {@render about()}
  </div>

  {#if !shownCount}<p class="small muted">Nothing here{onlyCan ? ' you can make with what you carry' : ''}.</p>{/if}
  {#each groups as g (g.key)}
  {#if groups.length > 1 || !group}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
  {#each g.items as r (r.id)}
    {@const k = game.resources[r.out_id]?.kind ?? 'ore'}
    <div class="recipe" class:wanted={bench.order?.recipe === r.id}>
      <ItemIcon kind={RESOURCE_GLYPH[k] ?? 'ore'} tint={RESOURCE_TINT[k]} size={32} />
      <div class="grow">
        <button class="link name" title="Show all details" aria-expanded={openRecipe === r.id} onclick={() => (openRecipe = openRecipe === r.id ? null : r.id)}><strong>{outName(r)}</strong> <span class="muted">{openRecipe === r.id ? '▴' : '▾'}</span></button>
        <span class="small"><Metal t={r.tier} /></span>
        {@render takes(r)}
        <CraftOdds {r} />
      </div>
      <CraftActs {r} aim="" onaim={() => {}} working={!!job} />
      {#if openRecipe === r.id}
        <div class="full">
          {#if r.out_kind === 'resource'}<ItemDetails resource={r.out_id} qty={r.out_qty} head={false} />{/if}
        </div>
      {/if}
    </div>
  {/each}
  {/each}
  {/if}
{/snippet}

{#if screen.phone}
<div class="panel stack bench-door">
  <h3>{head && station === 'alchemy' ? __t('⚗ Alchemy') : __t('Workbench')}{@render about()}</h3>
  {#if job}{@render jobBox()}{:else if last}{@render lastBox()}{/if}
  <div class="ways">
    {#each ways as w (w.id)}<button onclick={() => { pick(w.id as View); group = ''; atBench = true; }}><ItemIcon of={w.icon ? null : w.of} kind={w.icon} tint={w.tint} size={36} /><span>{w.label}</span></button>{/each}
  </div>
</div>
{#if npc && !own}<TownOrders {station} onmake={(o) => toOrder(o.recipe)} />{/if}
{#if atBench}
  <PhoneSheet full at={tab} title={place} onclose={() => (atBench = false)}>
    {#snippet head()}{#if kinds.length + extra.length > 1}{@render tabRow()}{/if}{/snippet}
    {#if last && !job}<div class="was">{@render lastBox()}</div>{/if}
    {@render view()}
    {#snippet foot()}{#if job}{@render jobBox()}{/if}{/snippet}
  </PhoneSheet>
{/if}
{:else}
{#if npc && !own}<TownOrders {station} onmake={(o) => toOrder(o.recipe)} />{/if}
<div class="panel stack" bind:this={root}>
  {#if head}<h3>{station === 'alchemy' ? '⚗ Alchemy' : S.name}</h3>{/if}
  {#if job}
    {@render jobBox()}
  {:else if last}
    {@render lastBox()}
  {/if}
  {#if kinds.length + extra.length > 1}
    {@render tabRow()}
  {/if}
  {@render view()}
</div>

{/if}

<style>
  .filters { gap: 0.5rem 1rem; align-items: center; }
  .filters label { display: inline-flex; gap: 0.4rem; align-items: center; }
  .filters select { max-width: 11rem; }
  @media (max-width: 860px) { .filters select { max-width: 7rem; } }
  .recipe { display: flex; gap: 0.6rem; align-items: center; padding: 0.45rem 0; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .recipe.wanted { padding-left: 0.6rem; box-shadow: inset 3px 0 0 var(--accent); background: color-mix(in srgb, var(--accent) 7%, transparent); }
  /* v0.39.3: phones */
  .bench-door h3 { margin: 0; }
  .ways { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.5rem; }
  .ways button { display: flex; align-items: center; gap: 0.5rem; min-height: 4rem; padding: 0.4rem 0.3rem 0.4rem 0.45rem; font-size: 0.95rem; border-radius: 12px; text-align: left; font-weight: 600; line-height: 1.2; white-space: normal; overflow-wrap: anywhere; }
  @media (max-width: 380px) { .ways button { font-size: 0.88rem; gap: 0.4rem; } }
  .ways button:last-child:nth-child(odd) { grid-column: 1 / -1; }
  .was { flex: none; margin-bottom: 0.6rem; }
  .chips { display: grid; gap: 0.5rem; grid-template-columns: minmax(0, 1fr); }
  .chips select { flex: 1; min-width: 8rem; }
  .lines { display: grid; gap: 0.35rem; margin-top: 0.4rem; }
  .line { display: flex; align-items: center; gap: 0.6rem; width: 100%; min-height: 3.5rem; padding: 0.35rem 0.6rem; border-radius: 10px; text-align: left; line-height: 1.3; white-space: normal; }
  .line.dim strong, .line.dim :global(.tile) { opacity: 0.6; }
  .tx { flex: 1; min-width: 0; display: grid; overflow-wrap: anywhere; }
  .ch { font-size: 1.35rem; line-height: 1; color: var(--accent); }
  .oh { display: flex; gap: 0.8rem; align-items: center; }
  .grow { flex: 1; min-width: 12rem; }
  .inputs { display: flex; flex-wrap: wrap; gap: 0.2rem 0.8rem; margin-top: 0.15rem; }
  .aimed { color: #b58cff; }
  .name { text-decoration: none; color: var(--text); text-align: left; padding: 0; min-height: 0; }
  .full { flex-basis: 100%; }
  .job { border: 1px solid var(--accent, #c9a14a); border-radius: 8px; padding: 0.55rem 0.7rem; background: var(--panel-2); }
  .job:has(.away) { position: relative; padding-right: 2.9rem; }
  .away { position: absolute; right: 0; top: 0; width: 2.8rem; height: 2.8rem; min-height: 0; padding: 0; border: 0; background: none; color: var(--muted); }
  .job.failed { border-color: var(--danger, #c0564b); }
  .jbar { height: 9px; border-radius: 5px; background: var(--bg); border: 1px solid var(--border); overflow: hidden; }
  .jbar i { display: block; height: 100%; background: var(--good); transform-origin: left; transition: transform 0.5s linear; will-change: transform; } /* see TurnClock */
</style>
