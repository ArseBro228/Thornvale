<script lang="ts" module>
  /** v0.42.1: phones: the bench that is open, or was when its place was built anew. A page that still loads does that once: first the city comes, then its quarters. */
  let left: { station: string; gone: number } | null = null;
</script>

<script lang="ts">
  import { store } from '../lib/store';
  import { tick } from 'svelte';
  import Metal from './Metal.svelte';
  import Tabs from './Tabs.svelte';
  import Info from './Info.svelte';
  import JobXp from './JobXp.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  // v0.10.7: four workshops, each with its own trade (Arsen's update 6, point 12).
  // Enchanting and runes moved to the Enhancement Center (the old Smithy).
  // v0.15.3: jewelry has a workshop of its own, and alchemy is done at the Herb Garden.
  import { act, game, serverNow } from '../lib/game.svelte';
  import ProfProgress from './ProfProgress.svelte';
  import { __t, fmtDur, trObj } from '../lib/i18n/index.svelte';
  import { above, bench, benchTab, canMake, goldOf, have, loadQuality, needs } from '../lib/bench.svelte';
  import BrewBench from './BrewBench.svelte';
  import CraftActs from './CraftActs.svelte';
  import CraftOdds from './CraftOdds.svelte';
  import Forge from './Forge.svelte';
  import BenchCost from './BenchCost.svelte';
  import HScroll from './HScroll.svelte';
  import MadePieces from './MadePieces.svelte';
  import OneLine from './OneLine.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import RunBar from './RunBar.svelte';
  import { splitRecipes, type RecipeRow } from '../lib/recipelist';
  import { screen } from '../lib/screen.svelte';
  import ReforgeBench from './ReforgeBench.svelte';
  import TemperBench from './TemperBench.svelte';
  import TemperMark from './TemperMark.svelte';
  import TownOrders from './TownOrders.svelte';
  import { ownAt } from '../lib/homes.svelte';
  import { temperOf } from '../lib/temper';
  import { rarityName, PROF_LABEL, RESOURCE_KIND, profLevel, profXpFor, TIER_LEVELS, type ItemTemplate, type Recipe, type Station, tierName } from '../lib/types';

  let { npc = 'tilda', station: at = null, head = false }: { npc?: string | null; station?: Station | null; /** its own heading: it stands under something else */ head?: boolean } = $props();

  const me = $derived(game.me!);
  const resName = (id: string) => game.resources[id]?.name ?? id;

  type Kind = Recipe['kind'];
  const KIND_LABEL: Record<Kind, string> = trObj({ material: 'Materials', tool: 'Tools', medicine: 'Alchemy', weapon: 'Weapons', armor: 'Armor', ammo: 'Ammunition', gear: 'Belts and backpacks', jewelry: 'Jewelry' });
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
  const kinds = $derived(S.kinds.filter((k) => mine.some((r) => benchTab(r) === k)));

  // v0.36.4: weapons and armor are made in the forge window; the same three workshops temper gear you already have. v0.38.3: jewelry too, at its own workshop. v0.38.5: and tools,
  // belts, backpacks, camp gear and arrows. Only materials are still a list. v0.38.7: brews have a
  // window of their own (BrewBench.svelte).
  const FORGED = ['weapon', 'armor', 'jewelry', 'tool', 'gear', 'ammo', 'medicine'];
  const gearShop = $derived(['melee', 'ranged', 'arcane'].includes(station));
  type View = Kind | 'temper' | 'reforge';
  let picked = $state<View | null>(null);
  /** v0.37.8: what else a workshop does with gear you already have. */
  const extra = $derived([...(gearShop ? [{ id: 'temper', label: 'Temper and heart' }] : []), ...(station === 'jewelry' ? [{ id: 'temper', label: 'Stone and heart' }] : []), ...(station === 'general' ? [{ id: 'temper', label: 'Handle and lining' }] : []), ...(gearShop || station === 'jewelry' || station === 'general' ? [{ id: 'reforge', label: 'Reforge' }] : [])]);
  const tab = $derived<View>(picked && (extra.some((x) => x.id === picked) || kinds.includes(picked as Kind)) ? picked : (kinds[0] ?? 'material'));
  $effect(() => {
    const saved = store.get(`tv-workshop-${station}`) as View | null;
    picked = saved;
  });
  function pick(k: View) { picked = k; store.set(`tv-workshop-${station}`, k); }

  /** The recipe that is shown with all it takes. null: none was picked yet, '': it was closed again. */
  let openRecipe = $state<string | null>(null);
  let tier = $state<number | 0>(0);
  let group = $state('');

  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 500); return () => clearInterval(t); });
  const job = $derived(me.character.action === 'craft' ? me.character.craft_job ?? null : null);
  const jobStart = $derived(job && me.character.action_started_at ? new Date(me.character.action_started_at).getTime() : 0);
  const jobEnd = $derived(job && me.character.action_ends_at ? new Date(me.character.action_ends_at).getTime() : 0);
  const jobDone = $derived(job ? Math.min(job.n, Math.floor((now - jobStart) / 1000 / Math.max(1, job.secs))) : 0);
  const jobLeft = $derived(Math.max(0, (jobEnd - now) / 1000));
  // v0.39.3: what came of the last job can be put away.
  let put = $state(store.get('tv-craft-seen'));
  function putAway() { put = me.character.craft_last?.at ?? null; store.set('tv-craft-seen', put ?? ''); }
  const last = $derived(me.character.craft_last?.at === put ? null : (me.character.craft_last ?? null));
  // v0.42.1: one line says what came out. The pieces themselves stand under it when they are new: made while the bench is open, or in the minute before.
  const came = serverNow();
  let made = $state<Record<string, boolean>>({});
  const showMade = $derived(!!last && (made[last.at ?? ''] ?? new Date(last.at ?? 0).getTime() > came - 60_000));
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
  const inTab = $derived(mine.filter((r) => benchTab(r) === tab));
  // v0.37.1: "Make it" on a town order opens its pattern: the list shows only that group and tier; everything that is worn or used is set in Forge.svelte.
  let root = $state<HTMLElement>();
  $effect(() => () => { bench.order = null; });
  function toOrder(recipe: string) {
    const r = mine.find((x) => x.id === recipe);
    if (!r) return;
    pick(benchTab(r));
    if (!FORGED.includes(r.kind)) { group = ''; tier = 0; openRecipe = r.id; }
    if (screen.phone) { atBench = true; return; }
    void tick().then(() => { const row = root?.querySelector('.ln.on'); (row ?? root)?.scrollIntoView({ behavior: 'smooth', block: row ? 'center' : 'start' }); });
  }
  const groupsAll = $derived.by(() => {
    const m = new Map<string, { key: string; label: string; order: number; n: number }>();
    for (const r of inTab) { const g = groupOf(r); const e = m.get(g.key); if (e) e.n++; else m.set(g.key, { ...g, n: 1 }); }
    return [...m.values()].sort((a, b) => a.order - b.order);
  });
  /** v0.42.1: what can be made now comes first, whatever its kind; the rest under it, in the order of a book. */
  const lists = $derived(splitRecipes(inTab.filter((r) => (!tier || r.tier === tier) && (!group || groupOf(r).key === group)), canMake, (r) => groupOf(r).order));
  const shownCount = $derived(lists.now.length + lists.missing.length);
  /** The panel is wide enough for the list and the recipe beside it. */
  let roomy = $state(0);
  const beside = $derived(roomy >= 600);
  const sel = $derived(openRecipe === '' && !beside ? null : inTab.find((r) => r.id === openRecipe) ?? (screen.phone ? null : (lists.now[0] ?? lists.missing[0])?.r ?? null));
  let allOf = $state(false);
  // v0.39.3: phones: the building shows what can be done here as tiles, and the work itself has the whole screen (PhoneSheet), one choice a line.
  // svelte-ignore state_referenced_locally
  let atBench = $state(left?.station === station && (!left.gone || Date.now() - left.gone < 5000));
  $effect(() => {
    if (!atBench) { left = null; return; }
    const open = left = { station: station as string, gone: 0 };
    return () => { open.gone = Date.now(); };
  });
  interface Way { id: string; label: string; icon?: string; tint?: string; of?: ItemTemplate | null }
  /** What stands for a kind on its tile: a piece everybody knows, from the middle of the tiers. */
  const KNOWN = ['slash1', 'bow', 'staff', 'chest', 'pick', 'backpack', 'ring'];
  const sample = (k: Kind) => {
    const known = (t: ItemTemplate) => { const i = KNOWN.findIndex((x) => x === t.wtype || x === t.slot || x === t.tool_kind); return i < 0 ? 99 : i; };
    return mine.filter((r) => benchTab(r) === k && r.tier <= 7).map((r) => ({ r, t: game.itemBrief[r.out_id] })).filter((x) => x.t).sort((a, b) => known(a.t) - known(b.t) || b.r.tier - a.r.tier || a.r.sort - b.r.sort)[0]?.t ?? null;
  };
  const ways = $derived<Way[]>([...kinds.map((k) => ({ id: k as string, label: KIND_LABEL[k], of: sample(k), icon: k === 'material' ? 'ingot' : k === 'medicine' ? 'potion' : undefined, tint: k === 'medicine' ? '#7fb069' : undefined })),
    ...extra.map((x) => ({ ...x, icon: x.id === 'temper' ? 'gem' : 'tool', tint: x.id === 'temper' ? '#b58cff' : '#e8973a' }))]);
  const place = $derived(own ? S.name : head && station === 'alchemy' ? __t('Alchemy') : S.name);
  /** The pattern whose sheet is open in the list of materials. */
  const opened = $derived(screen.phone ? sel : null);
  // The work has begun: what was chosen is behind us, the bar of the job is what counts.
  $effect(() => { if (job && screen.phone) openRecipe = null; });
  const outName = (r: Recipe) => (r.out_qty > 1 ? `${r.out_qty} × ${r.name}` : r.name);
</script>

{#snippet stop()}<button disabled={game.busy} title="Finished pieces are made; the rest costs nothing" onclick={() => void act('craft_stop')}>Stop</button>{/snippet}
{#snippet jobBox()}{#if job}
    <div class="job stack">
      <div class="jl"><strong>Making {job.name}{#if job.aim}{' '}<span class="aimed small">◆ aiming for {rarityName(job.aim)}</span>{/if}{#if temperOf(job.temper) || job.heart}{' '}<span class="small"><TemperMark e={{ temper: job.temper, heart: job.heart }} /></span>{/if}</strong><span class="jt">{jobLeft > 0 ? __t('{0} left', [fmtDur(jobLeft)]) : 'finishing…'}{#if !screen.phone}{@render stop()}{/if}</span></div>
      <RunBar from={jobStart} to={jobEnd} high={9} />
      <div class="jl small"><span class="muted">Piece {Math.min(job.n, jobDone + 1)} of {job.n} · {fmtDur(job.secs)} each. Materials are used and results rolled when the work ends.</span>{#if screen.phone}{@render stop()}{/if}</div>
      <JobXp {job} />
      {#if job.prof && screen.phone}<ProfProgress prof={job.prof} />{/if}
    </div>
{/if}{/snippet}
{#snippet lastBox()}{#if last}{@const lost = !!last.error || ((last.ok ?? 0) === 0 && (last.failed ?? 0) > 0)}
    <div class="last">
      <OneLine tone={lost ? 'bad' : 'good'} onclose={putAway}>
        {#if last.error}<strong>{last.name}</strong>: the work came to nothing. <span class="muted">{last.error}</span>
        {:else}<strong>{last.name}</strong>{#if last.aim}{' '}<span class="muted">(aimed for {rarityName(last.aim)})</span>{/if}{#if temperOf(last.temper) || last.heart}{' '}<span class="small"><TemperMark e={{ temper: last.temper, heart: last.heart }} /></span>{/if}: {last.ok} of {last.n} came out{#if last.up}, <span class="good">◆ {last.up} rarer than the aim</span>{/if}{#if last.exc}, <span class="good">★ {last.exc} exceptional</span>{/if}{#if last.failed}, <span class="bad">{last.failed} failed</span>{#if last.junk}{' '}<span class="muted">({last.junk} left as junk in your bag)</span>{/if}{/if}{#if last.saved}, <span class="good">materials kept for {last.saved}</span>{/if}{#if last.waiting}, <span class="bad">{last.waiting} waiting for room</span>{/if}.{/if}
        {#if last.prof}{@const lv = profLevel(me.profs?.[last.prof])}{' '}<span class="muted small">{PROF_LABEL[last.prof] ?? last.prof} {lv}{#if lv < 100}{' '}· {((me.profs?.[last.prof] ?? 0) - profXpFor(lv)).toLocaleString()} / {(profXpFor(lv + 1) - profXpFor(lv)).toLocaleString()} XP{/if}</span>{/if}
        {#snippet act()}{#if last.made?.length}<button aria-expanded={showMade} onclick={() => (made = { ...made, [last.at ?? '']: !showMade })}>{showMade ? 'Hide' : 'Show'}</button>{/if}{/snippet}
      </OneLine>
      {#if last.made?.length && showMade}<MadePieces made={last.made} count={(last.units ?? 0) + (last.junk ?? 0)} />{/if}
    </div>
{/if}{/snippet}
{#snippet about()}
    <Info>{#if !own}<p><em>"{S.quote}"</em> {station === 'alchemy' && npc === 'mag' ? 'Old Mag\'s bench' : S.who}</p>{/if}
      <p>{KIND_BLURB[`${station}:${tab}`] ?? ''} Tap a recipe's name to see everything about what it makes.</p>
      <p>Other benches: {#each Object.entries(STATIONS).filter(([id]) => id !== station) as [id, o], i (id)}{i ? ' · ' : ''}<strong>{o.name}</strong> ({o.kinds.map((k) => KIND_LABEL[k].toLowerCase()).join(', ')}){/each}. Enchanting, runes and upgrades are at the Enhancement Center.</p></Info>
{/snippet}
{#snippet takes(r: Recipe)}
        <BenchCost mats={Object.entries(needs(r)).map(([id, n]) => ({ id, n, color: RESOURCE_TINT[game.resources[id]?.kind ?? ''] }))} gold={goldOf(r, '')} skill={r.prof ? { name: PROF_LABEL[r.prof], need: r.prof_level ?? 0, have: profLevel(me.profs?.[r.prof]) } : null} above={above(r)} />
{/snippet}
<!-- v0.42.1: one recipe, one line: what it makes, what goes in (in red what is missing, with what you have of it), and how many it is enough for. -->
{#snippet row({ r, n }: RecipeRow<Recipe>)}
  {@const k = game.resources[r.out_id]?.kind ?? 'ore'}{@const fee = goldOf(r, '')}
  <button class="ln" class:on={!screen.phone && sel?.id === r.id} class:off={!n} aria-haspopup={screen.phone ? 'dialog' : undefined} aria-pressed={!screen.phone && beside ? sel?.id === r.id : undefined} aria-expanded={!screen.phone && !beside ? sel?.id === r.id : undefined}
    onclick={() => (openRecipe = !screen.phone && !beside && sel?.id === r.id ? '' : r.id)}>
    <ItemIcon kind={RESOURCE_GLYPH[k] ?? 'ore'} tint={RESOURCE_TINT[k]} size={screen.phone ? 38 : 32} />
    <span class="tx"><strong>{outName(r)}</strong><span class="small sub"><Metal t={r.tier} coin /> {#each Object.entries(needs(r)) as [id, v], i (id)}{i ? ', ' : ''}<span class={have(id) < v ? 'bad' : 'muted'}>{v} × {resName(id)}{have(id) < v ? ` (${have(id).toLocaleString()})` : ''}</span>{/each}{#if me.character.gold < fee}, <span class="bad">{fee.toLocaleString()} gold</span>{/if}</span></span>
    {#if n}<span class="small good nr">× {n.toLocaleString()}</span>{:else if above(r)}<span class="small bad nr">needs a better workshop</span>{/if}
    {#if screen.phone}<span class="ch" aria-hidden="true">›</span>{/if}
  </button>
{/snippet}
{#snippet recipe(r: Recipe)}
  {@const k = game.resources[r.out_id]?.kind ?? 'ore'}
  <div class="det">
    {#if beside}<div class="oh"><ItemIcon kind={RESOURCE_GLYPH[k] ?? 'ore'} tint={RESOURCE_TINT[k]} size={40} /><div><h4>{outName(r)}</h4><div class="small"><Metal t={r.tier} /> <span class="muted">you have {have(r.out_id).toLocaleString()}</span></div></div></div>{/if}
    {@render takes(r)}
    <CraftOdds {r} brief />
    <CraftActs {r} aim="" onaim={() => {}} onstart={() => (openRecipe = r.id)} working={!!job} blocked={above(r) ? __t('Your workshop is not good enough for this pattern yet') : null} />
    {#if r.out_kind === 'resource'}
      <button class="link small" aria-expanded={allOf} onclick={() => (allOf = !allOf)}>{allOf ? 'Hide details ▴' : 'All details ▾'}</button>
      {#if allOf}<ItemDetails resource={r.out_id} qty={r.out_qty} head={false} />{/if}
    {/if}
  </div>
{/snippet}
{#snippet rows()}
  <div class="lines">
    {#each [{ id: 'now', name: __t('You can make now'), list: lists.now }, { id: 'missing', name: __t('Something is missing'), list: lists.missing }] as part (part.id)}
      {#if part.list.length}
        <h5 class="ghead">{part.name} <span class="muted">{part.list.length}</span></h5>
        {#each part.list as x (x.r.id)}{@render row(x)}{#if !screen.phone && !beside && sel?.id === x.r.id}{@render recipe(x.r)}{/if}{/each}
      {/if}
    {/each}
  </div>
{/snippet}
{#snippet filters()}
  <div class="chips">
    {#if groupsAll.length > 1}<HScroll role="group" label="Type"><button class="chip" class:on={!group} aria-pressed={!group} onclick={() => (group = '')}>All</button>{#each groupsAll as g (g.key)}<button class="chip" class:on={group === g.key} aria-pressed={group === g.key} onclick={() => (group = g.key)}>{g.label}</button>{/each}</HScroll>{/if}
    <div class="row tierrow"><select bind:value={tier} aria-label="Tier"><option value={0}>Every tier</option>{#each TIER_LEVELS as lv, i (i)}<option value={i + 1}>{tierName(i + 1)} (lv {lv})</option>{/each}</select>{#if !screen.phone}{@render about()}{/if}</div>
  </div>
{/snippet}
{#snippet tabRow()}
    <Tabs label="What to make" value={tab} onpick={(v) => { pick(v as typeof tab); group = ''; }} tabs={[...kinds.map((k) => ({ id: k as string, label: KIND_LABEL[k], count: FORGED.includes(k) ? undefined : mine.filter((r) => benchTab(r) === k).length })), ...extra]} />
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
  {:else}
    {@render filters()}
    {#if !shownCount}<p class="small muted">Nothing here.</p>{/if}
    {#if screen.phone}
    {@render rows()}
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
    <div class="book" class:beside bind:clientWidth={roomy}>
      {@render rows()}
      {#if beside && sel}<aside>{@render recipe(sel)}</aside>{/if}
    </div>
    {/if}
  {/if}
{/snippet}

{#if screen.phone}
<div class="panel stack bench-door">
  <h3>{head && station === 'alchemy' ? __t('Alchemy') : __t('Workbench')}{@render about()}</h3>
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
  {#if head}<h3>{station === 'alchemy' ? __t('Alchemy') : S.name}</h3>{/if}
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
  /* v0.42.1: the recipes on a PC: lines, and the one that is chosen beside them (from 600 px) or right under its line. */
  .book.beside { display: grid; grid-template-columns: minmax(0, 1fr) 17rem; gap: 1rem; align-items: start; }
  aside { position: sticky; top: 0; }
  .det { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.5rem; padding: 0.7rem 0.75rem; border: 1px solid var(--line); border-radius: var(--r-3); background: var(--panel-2); }
  .det h4 { margin: 0; font-size: var(--fs-5); line-height: 1.2; overflow-wrap: anywhere; }
  .det > .link { justify-self: start; }
  .lines > .det { margin-bottom: 0.35rem; }
  .ghead { margin: 0.5rem 0 0.1rem; font-size: var(--fs-4); }
  .ghead:first-child { margin-top: 0; }
  /* v0.39.3: phones */
  .bench-door h3 { margin: 0; }
  .ways { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.5rem; }
  .ways button { display: flex; align-items: center; gap: 0.5rem; min-height: 4rem; padding: 0.4rem 0.3rem 0.4rem 0.45rem; font-size: 0.95rem; border-radius: 12px; text-align: left; font-weight: 600; line-height: 1.2; white-space: normal; overflow-wrap: anywhere; }
  @media (max-width: 380px) { .ways button { font-size: 0.88rem; gap: 0.4rem; } }
  .ways button:last-child:nth-child(odd) { grid-column: 1 / -1; }
  .was { flex: none; margin-bottom: 0.6rem; }
  .chips { display: flex; align-items: center; gap: 0.5rem; }
  .chips > :global(.hs) { flex: 1; }
  .chips .chip { flex: none; white-space: nowrap; }
  .chips select { min-width: 0; max-width: 8.5rem; min-height: var(--h-2); }
  .tierrow { flex: none; margin-left: auto; flex-wrap: nowrap; }
  .lines { position: relative; display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.25rem; min-width: 0; }
  .ln { display: flex; align-items: center; gap: 0.6rem; width: 100%; min-height: var(--h-4); padding: 0.2rem 0.7rem 0.2rem 0.35rem; border-radius: var(--r-2); text-align: left; line-height: 1.25; white-space: normal; }
  .ln.on { border-color: var(--accent); background: var(--chosen); }
  .ln.off { border-style: dashed; }
  .ln.off > :global(.tile) { opacity: 0.5; filter: grayscale(0.65); }
  .ln.off strong { color: var(--muted); }
  .nr { flex: none; max-width: 34%; text-align: right; font-variant-numeric: tabular-nums; }
  @media (max-width: 860px) {
    .chips { display: grid; grid-template-columns: minmax(0, 1fr); }
    .tierrow { margin: 0; }
    .chips select { flex: 1; max-width: none; min-height: var(--h-3); }
    .lines { gap: 0.35rem; margin-top: 0.4rem; }
    .ln { min-height: 3.5rem; padding: 0.35rem 0.6rem; border-radius: 10px; line-height: 1.3; }
  }
  .tx { flex: 1; min-width: 0; display: grid; overflow-wrap: anywhere; }
  .ch { font-size: 1.35rem; line-height: 1; color: var(--accent); }
  .oh { display: flex; gap: 0.8rem; align-items: center; }
  .aimed { color: #b58cff; }
  .job { border: 1px solid var(--accent); border-radius: 8px; padding: 0.55rem 0.7rem; background: var(--panel-2); }
  .jl { display: flex; align-items: center; justify-content: space-between; gap: 0.6rem; }
  .jt { flex: none; display: flex; align-items: center; gap: 0.7rem; }
  /* On a PC the bench stands right under it, so it is two lines and the bar. */
  @media (min-width: 861px) { .job { padding: 0.35rem 0.7rem 0.45rem; } .job > :global(* + *) { margin-top: 0.3rem; } }
  .last { display: grid; gap: 0.5rem; grid-template-columns: minmax(0, 1fr); }
  .last :global(.ol > p) { white-space: normal; line-height: 1.35; }
  @media (max-width: 860px) { .last :global(.ol > p) { display: block; } }
</style>
