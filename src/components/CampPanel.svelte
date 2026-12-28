<script lang="ts">
  // v0.33.9: the Camp tab of the Cooking & camp window. Everything about your camp in one place: making it, the fire,
  // who may sit at it, the Camp kit, and for every kind of camp gear what you have, what the next tier does and how to
  // get it (the Toolmaker's tier 1, the General Workshop's recipe with your materials). Arsen: "it's not at all clear
  // where or how to go about making upgrades to your camp".
  import { num } from '../lib/num';
  import Fold from './Fold.svelte';
  import Info from './Info.svelte';
  import { onMount } from 'svelte';
  import { act, buyItem, game, serverNow } from '../lib/game.svelte';
  import { city, loadTown, walkTo } from '../lib/city.svelte';
  import {
    CAMP_MAX_H, CAMP_WOOD, campFeed, campLeave, campMake, campOpen, campPack, campSit, campStrike, campTab, camps, campUnpack,
    loadCampInfo, loadCampsHere, logMinutes, OPEN_TO, type CampRung, type MyCamp,
  } from '../lib/clime.svelte';
  import { __t, fmtDur, trData } from '../lib/i18n/index.svelte';
  import { shapeIn } from '../lib/shapes';
  import { CAMP_INFO, describeBonus, PROF_LABEL, type BonusKey, type CampKind, tierName, TIERS } from '../lib/types';

  let now = $state(serverNow());
  onMount(() => {
    void loadCampInfo();
    void loadCampsHere();
    const t = setInterval(() => (now = serverNow()), 1000);
    return () => clearInterval(t);
  });
  const info = $derived(campTab.info);
  const here = $derived(game.me?.character.location ?? '');
  $effect(() => { void here; void loadCampInfo(); void loadCampsHere(); });
  $effect(() => { if (info?.in_city) void loadTown(); });

  const camp = $derived(info?.camp ?? null);
  const logs = $derived(info?.logs ?? 0);
  const left = (at: string) => Math.max(0, Math.round((new Date(at).getTime() - now) / 1000));
  const kit = $derived(info?.kit ?? []);
  /** How long one log burns with the packed gear. */
  const burns = $derived(logMinutes(kit));
  const toFull = $derived(camp ? Math.max(0, Math.floor((CAMP_MAX_H * 3600 - (camp.lit ? left(camp.lit_until) : 0)) / (burns * 60))) : 0);
  const others = $derived(camps.here.filter((k) => !k.mine && k.lit));
  const gearHere = $derived(Object.entries(info?.gear_here ?? {}).filter(([k]) => k in CAMP_INFO) as [CampKind, number][]);

  async function run(f: () => Promise<unknown>) {
    await f();
    await Promise.all([loadCampInfo(), loadCampsHere()]);
  }

  // Where to go in this city.
  const spots = $derived(city.spots.filter((s) => s.city === here));
  const toolmaker = $derived(spots.find((s) => s.npc === 'toolmaker'));
  const workshop = $derived(spots.find((s) => s.station === 'general'));
  const at = $derived(game.me?.character.city_spot ?? '');
  const matName = (id: string) => trData(game.resources[id]?.name ?? id);
  const enough = (r: NonNullable<CampRung['recipe']>) => Object.entries(r.inputs).every(([k, n]) => (r.held[k] ?? 0) >= n);
  async function craftNext(r: NonNullable<CampRung['recipe']>) { await run(() => act('craft', { p_recipe: r.id, p_times: 1 })); }
  async function buyFirst(kind: string) { await run(() => buyItem(`camp_${kind}_1`, 1)); }
  const packedOf = (k: string) => kit.find((x) => x.kind === k && x.packed);
  const hs = $derived(kit.find((x) => x.kind === 'hearth'));
  const spareOf = (k: string) => kit.filter((x) => x.kind === k && !x.packed).slice(0, 3);
  /** v0.38.5: what the shape of a piece does for the whole camp. */
  const extras = (item: string) => Object.entries(shapeIn(item)?.mods ?? {}).map(([k, v]) => describeBonus(k as BonusKey, Number(v)));
  /** The kind of gear whose details are open. */
  let openRung = $state<string | null>(null);
</script>

<div class="stack camp">
  <!-- How it works, in three steps -->
  <Fold id="campsteps" title="How a camp works" note={`${[logs >= CAMP_WOOD || !!camp, !!camp, gearHere.length > 0].filter(Boolean).length}/3`} start={!camp} plain>
  <ol class="steps small">
    <li class:done={logs >= CAMP_WOOD || !!camp}><strong>Firewood.</strong> {CAMP_WOOD} logs make a camp; each log burns {Math.round(burns * 10) / 10} minutes. Any log will do: chop wood, or buy Birch Logs at any Grocer. <span class="muted">{__t('You carry {0}.', [logs.toLocaleString()])}</span></li>
    <li class:done={!!camp}><strong>Make camp</strong> in any wild place (not a city, village, hearth place or dungeon). While you stay and the fire burns, the night takes a quarter instead of half, you heal at 75% at least, the dark finds you three times less often, and every pot you cook there comes out a little better.</li>
    <li class:done={gearHere.length > 0}><strong>Upgrade it with camp gear</strong> (below): pack one piece of each kind into your Camp kit and it works at your camp for you and your guests.</li>
  </ol>
  </Fold>

  <!-- Your camp -->
  <div class="card">
    <span class="big" aria-hidden="true">⛺</span>
    <div class="grow">
      {#if camp}
        <strong>{camp.here ? 'Your camp' : `Your camp at ${trData(camp.zone_name)}`}</strong>
        <div class="small">{camp.lit ? `The fire burns for ${fmtDur(left(camp.lit_until))} more.` : 'The fire is out. Feed it to light it again.'}</div>
        {#if !camp.here}<div class="small muted">A camp only helps while you are there.</div>{/if}
        {#if camp.guests}<div class="small">{camp.guests === 1 ? '1 guest sits at your fire.' : `${camp.guests} guests sit at your fire.`} <span>You learn a little Cooking for every hour they spend there.</span></div>{/if}
        <div class="row small camprow">
          {#if camp.here}
            <button disabled={game.busy || logs < 1 || toFull < 1} onclick={() => run(() => campFeed(Math.min(5, logs)))}>Add 5 logs (+1 h)</button>
            <button disabled={game.busy || logs < 1 || toFull < 1} onclick={() => run(() => campFeed(Math.min(toFull, logs)))}>Stack to {CAMP_MAX_H} h</button>
          {:else if info?.wild}
            <button disabled={game.busy || logs < CAMP_WOOD} onclick={() => run(() => campMake())}>Make camp here instead</button>
          {/if}
          <button disabled={game.busy} onclick={() => run(() => campStrike())}>Strike camp</button>
          <select class="small" aria-label="Who may sit at your fire" value={camp.open_to}
            onchange={(e) => run(() => campOpen((e.currentTarget as HTMLSelectElement).value as MyCamp['open_to']))}>
            {#each Object.entries(OPEN_TO) as [k, f] (k)}<option value={k}>{f()}</option>{/each}
          </select>
        </div>
      {:else}
        <strong>No camp</strong>
        {#if info?.wild}
          <div class="small muted">Make camp here with {CAMP_WOOD} logs ({Math.round(CAMP_WOOD * burns / 6) / 10} hours of fire, up to {CAMP_MAX_H} hours).</div>
          <div class="row small camprow">
            <button class="primary" disabled={game.busy || logs < CAMP_WOOD} onclick={() => run(() => campMake())}>⛺ Make camp</button>
            {#if logs < CAMP_WOOD}<span class="warn">{__t('You need {0} more logs.', [CAMP_WOOD - logs])}</span>{/if}
          </div>
        {:else}
          <div class="small muted">You can make camp only in the wild. Leave the city or village and come back here.</div>
        {/if}
      {/if}
      {#if gearHere.length}
        <div class="small">Gear at this fire: {gearHere.map(([k, t]) => `${CAMP_INFO[k].icon} ${CAMP_INFO[k].name}${k === 'hearth' ? '' : ` (${tierName(t)})`}`).join(' · ')}</div>
      {/if}
    </div>
  </div>

  <!-- Upgrades: every kind of gear -->
  <h4>Camp upgrades<Info>Each kind of gear comes in all 18 tiers, from Copper to Worldsteel. The Toolmaker in every city sells the Copper one; the General Workshop makes every tier (one tier above your best). Pack the best one: it leaves your bag and works at your camp. Its tier and its shape count, not its quality.</Info></h4>
  {#each info?.ladder ?? [] as r (r.kind)}
    {@const ci = CAMP_INFO[r.kind as CampKind]}
    {@const packed = packedOf(r.kind)}
    {@const opened = openRung === r.kind}
    <div class="rung">
      <button class="rh" aria-expanded={opened} onclick={() => (openRung = opened ? null : r.kind)}><span class="ic" aria-hidden="true">{ci.icon}</span>
        <strong class="grow">{ci.name}</strong>
        {#if packed}<span class="good small">{__t('Packed: {0}', [tierName(packed.tier)])}</span>{:else if r.have}<span class="warn small">Not packed</span>{:else}<span class="muted small">None yet</span>{/if}<span class="muted" aria-hidden="true">{opened ? '▴' : '▾'}</span>
      </button>
      {#if opened || (!packed && r.have)}
      <div class="small">{#if packed}{ci.does(packed.tier, shapeIn(packed.item_id)?.k)}{#each extras(packed.item_id) as x}<br />{x}{/each}{:else}<span class="muted">{ci.does(r.next)}</span>{/if}</div>
      <div class="row small camprow">
        {#if packed}<button class="small" disabled={game.busy} onclick={() => run(() => campUnpack(packed.id))}>Take out</button>{/if}
        {#each spareOf(r.kind) as x (x.id)}
          {#if !packed || x.tier > packed.tier || (x.tier === packed.tier && x.item_id !== packed.item_id)}<button class="small" class:primary={!packed || x.tier > packed.tier} disabled={game.busy} onclick={() => run(() => campPack(x.id))}>{packed ? __t('Swap for {0}', [trData(x.name)]) : __t('Pack {0}', [trData(x.name)])}</button>{/if}
        {/each}
      </div>
      {#if r.have === 0 && r.shop}
        <div class="small how">🛒 {__t('Buy the Copper one from the Toolmaker for {0} gold.', [num(r.shop)])}
          {#if toolmaker && at === toolmaker.id}<button class="small primary" disabled={game.busy || (game.me?.character.gold ?? 0) < r.shop} onclick={() => buyFirst(r.kind)}>Buy</button>
          {:else if toolmaker}<button class="small" disabled={game.busy} onclick={() => walkTo(toolmaker)}>Walk to the Toolmaker</button>{/if}
        </div>
      {/if}
      {#if r.recipe}
        {@const rc = r.recipe}
        <div class="small how">🔨 {__t('{0}: {1} at the General Workshop, {2} level {3} (yours: {4}), {5} gold.', [tierName(r.next), trData(rc.name), PROF_LABEL[rc.prof] ?? rc.prof, rc.prof_level, rc.my_level, num(rc.gold)])}
          <span class="mats">{#each Object.entries(rc.inputs) as [k, n] (k)}<span class:bad={(rc.held[k] ?? 0) < n}>{matName(k)} {rc.held[k] ?? 0}/{n}</span>{/each}</span>
          {#if workshop && at === workshop.id}<button class="small primary" disabled={game.busy || !enough(rc) || rc.my_level < rc.prof_level} onclick={() => craftNext(rc)}>Craft</button>
          {:else if workshop}<button class="small" disabled={game.busy} onclick={() => walkTo(workshop)}>Walk to the General Workshop</button>{/if}
        </div>
      {:else if r.have >= TIERS}<div class="small good how">Worldsteel: the best there is.</div>{/if}
      {/if}
    </div>
  {/each}
  <div class="rung">
    <div class="row nowrap"><span class="ic" aria-hidden="true">{CAMP_INFO.hearth.icon}</span><strong class="grow">{CAMP_INFO.hearth.name}</strong>
      {#if hs?.packed}<span class="good small">Packed</span>{:else if hs}<span class="warn small">Not packed</span>{:else}<span class="muted small">None yet</span>{/if}</div>
    <div class="small">{CAMP_INFO.hearth.does(1)} <span class="muted">Found only in the last chest of a dungeon (10%, the first time you reach the bottom), or bought from another player.</span></div>
    {#if hs && !hs.packed}<div class="row small camprow"><button class="small primary" disabled={game.busy} onclick={() => run(() => campPack(hs.id))}>{__t('Pack {0}', [trData(hs.name)])}</button></div>{/if}
  </div>

  {#if others.length}
    <h4>Other fires here<Info>Sitting at a burning camp gives you its night rules, its gear and its cooking fire while you stay in this place. Walking off gets you up.</Info></h4>
    {#each others as k (k.id)}
      <div class="row small camprow">
        <span class="grow">{k.owner}'s camp · {fmtDur(left(k.lit_until))} of fire{k.guests ? ` · ${k.guests} sitting` : ''}</span>
        {#if k.sitting}<span class="good">You sit here</span><button class="small" disabled={game.busy} onclick={() => run(() => campLeave())}>Get up</button>
        {:else if k.may_sit}<button class="small" disabled={game.busy} onclick={() => run(() => campSit(k.id))}>Sit at the fire</button>
        {:else}<span class="muted">{k.open_to === 'me' ? 'kept to the owner' : 'for their party, guild and friends'}</span>{/if}
      </div>
    {/each}
  {/if}
</div>

<style>
  .rh { display: flex; align-items: center; gap: 0.5rem; width: 100%; min-height: 2.4rem; padding: 0; background: none; border: 0; text-align: left; }
  .camp { gap: 0.6rem; }
  .steps { margin: 0; padding-left: 1.2rem; display: grid; gap: 0.3rem; }
  .steps li.done::marker { color: var(--good, #8cc06a); }
  .steps li.done strong::after { content: ' ✓'; color: var(--good, #8cc06a); }
  .card { display: flex; gap: 0.6rem; align-items: flex-start; border: 1px solid var(--line); border-radius: 10px; padding: 0.5rem 0.6rem; }
  .big { font-size: 1.6rem; line-height: 1; }
  .grow { flex: 1; min-width: 0; }
  .camprow { flex-wrap: wrap; align-items: center; gap: 0.35rem; margin-top: 0.3rem; }
  h4 { margin: 0.3rem 0 0; }
  .rung { border: 1px solid var(--line); border-radius: 10px; padding: 0.45rem 0.6rem; display: grid; gap: 0.2rem; }
  .rung .ic { font-size: 1.2rem; }
  .nowrap { flex-wrap: nowrap; gap: 0.45rem; align-items: center; }
  .how { display: flex; flex-wrap: wrap; gap: 0.35rem; align-items: center; }
  .mats { display: inline-flex; flex-wrap: wrap; gap: 0.5rem; }
  .bad { color: var(--bad-text); }
  .warn { color: var(--accent); }
  .good { color: var(--good, #8cc06a); }
</style>
