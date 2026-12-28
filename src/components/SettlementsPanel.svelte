<script lang="ts">
  import Info from './Info.svelte';
  import { inkOn } from '../lib/ink';
  import { confirm } from '../lib/ask.svelte';
  import { U, __t, fmtDur } from '../lib/i18n/index.svelte';
  // Settlements and strategic points of one land (v0.4.6) on the World map: a line for each, with what can be done behind "Manage" (SettlementActs), and the list of what can be built.
  // The page of one building is SettlementInside.
  import { onDestroy, untrack } from 'svelte';
  import { game, travel, serverNow } from '../lib/game.svelte';
  import { guild } from '../lib/guild.svelte';
  import { num } from '../lib/num';
  import { waiting } from '../lib/settleview';
  import { build, freshSettlements, maxSoldiers, resting, settle, settlementsIn, typeOf, type Settlement } from '../lib/settlement.svelte';
  import type { Region } from '../lib/types';
  import Granary from './Granary.svelte';
  import Price from './Price.svelte';
  import SettlementActs from './SettlementActs.svelte';

  let { land }: { land: Region } = $props();

  const c = $derived(game.me!.character);
  $effect(() => { void land.id; untrack(freshSettlements); });
  const d = $derived(settle.data);
  const list = $derived(settlementsIn(land.id));
  const myGuild = $derived(guild.mine?.guild?.id ?? null);
  // v0.22.11: works that are founded at a resource site, not on a free plot (none on a server from before it).
  const siteTypes = $derived(d?.site_rules ? Object.values(d.site_rules.types) : []);
  const officer = $derived(guild.mine?.rank === 'leader' || guild.mine?.rank === 'officer');
  const holds = $derived(land.owner_kind === 'guild' && !!myGuild && land.owner_ref === myGuild);
  const inLand = $derived(game.zones.find((z) => z.id === c.location)?.region === land.id);
  const busy = $derived(game.busy || !!c.action || !!c.auto_monster || !!game.me?.battle);
  const treasury = $derived(d?.treasury ?? 0);
  // v0.7.1: the land's economy, and each building's goods and improvements.
  const eco = $derived(d?.lands?.[land.id] ?? null);
  const eff = $derived(eco && eco.jobs > 0 ? Math.min(1, eco.population / eco.jobs) : 1);
  /** The building whose deeds are open; the one you stand in is open from the start. */
  let openId = $state<number | null>(null);

  const building = $derived(settle.building === land.id);
  // The list closes with its panel, but not when buildIn() has just opened it and one panel takes the place of another.
  onDestroy(() => { if (!settle.picking && Date.now() - settle.buildAt > 3000) settle.building = null; });
  /** The list stands at the end of a long panel: it comes to the top, once now and once when the pictures above it are there. */
  function show(el: HTMLElement) {
    const waits = [50, 500].map((ms) => setTimeout(() => el.scrollIntoView({ block: 'start' }), ms));
    return () => waits.forEach(clearTimeout);
  }
  let pick = $state<string | null>(null);
  let bname = $state('');
  const canBuild = (id: string) => {
    const t = typeOf(id);
    if (!t || !d) return false;
    return list.length < d.max_per_land && list.filter((s) => s.type === id).length < t.max_per_land;
  };
  const spot = $derived(settle.picking === land.id ? settle.spot : null);
  async function doBuild() {
    if (!pick) return;
    const t = typeOf(pick)!;
    if (!await confirm(`Build a ${t.name.toLowerCase()} in ${land.name} for ${t.cost.toLocaleString()} gold from the treasury?`)) return;
    if (await build(pick, bname.trim() || null, spot)) {
      settle.building = null;
      pick = null;
      bname = '';
      settle.picking = null;
      settle.spot = null;
    }
  }
  function choose() {
    settle.picking = settle.picking === land.id ? null : land.id;
    settle.spot = null;
  }
  // v0.6.1: each building is a place. You act on it standing there.
  const atPlace = (s: Settlement) => !!s.zone && c.location === s.zone;
  const pathTo = (s: Settlement) => game.paths.find((p) => (p.a === c.location && p.b === s.zone) || (p.b === c.location && p.a === s.zone));
  const left = (iso: string | null) => {
    if (!iso) return '';
    const ms = new Date(iso).getTime() - serverNow();
    return fmtDur(Math.ceil(ms / 60000) * 60);
  };
  /** The main facts of a line, in a few words. */
  const facts = (s: Settlement) => {
    const w = waiting(s, s.stash_cap ?? typeOf(s.type)?.stash_cap ?? 0);
    return [w.gold >= 1 ? __t('{0} gold waits', [num(w.gold)]) : '', w.goods.length ? __t('goods in storage') : '', __t('garrison {0}/{1}', [s.soldiers, maxSoldiers(s)])].filter(Boolean).join(' · ');
  };
</script>


{#if d && land.open && (list.length || holds)}
  <div class="settle">
    <div class="spread">
      <strong>Settlements<Info>Every building is a place in {land.name}: travel there to raid it. Anyone outside the owning guild can raid at any time; settlements recover for 6 hours after a raid.</Info></strong>
      <span class="small muted">{list.length}/{d.max_per_land}</span>
    </div>
    {#if !list.length}
      <p class="small muted">Your guild has built nothing here yet.</p>
    {/if}
    {#if eco && list.length}
      <div class="eco small">
        <span title="People living here / housing">👥 {eco.population}/{eco.housing}</span>
        <span title="Food in the granary, made and eaten per hour" class:bad={eco.food < 1 && eco.food_hour < eco.eats}>🌾 {eco.food} (+{eco.food_hour}{__t('/h')}, −{eco.eats}{__t('/h')})</span>
        <span title="Stability: output and taxes ×{(0.5 + eco.stability / 100).toFixed(2)}">⚖ {eco.stability}</span>
        {#if eco.jobs}<span title="Jobs filled: people / jobs" class:bad={eff < 1}>⚒ {Math.round(eff * 100)}% staffed</span>{/if}
        {#if eco.castle > 1}<span title="Castles: garrison HP">🏰 +{Math.round((eco.castle - 1) * 100)}% HP</span>{/if}
        {#if eco.tower > 1}<span title="Archer towers: garrison damage">🏹 +{Math.round((eco.tower - 1) * 100)}% dmg</span>{/if}
      </div>
      <Granary {eco} here={inLand} />
    {/if}
    {#each list as s (s.id)}
      {@const t = typeOf(s.type)}
      {@const ours = s.guild_id === myGuild}
      {@const shown = openId === s.id || (openId == null && atPlace(s))}
      <div class="item" class:here={atPlace(s)} style="--g:{s.color};--gi:{inkOn(s.color)}">
        <span class="icon" title={t?.name}>{t?.icon}</span>
        <div class="grow">
          <div><strong>{s.name}</strong> <span class="tag">{s.guild_tag}</span>{#if atPlace(s)}{' '}<span class="small good">you are here</span>{/if}</div>
          <div class="small muted">{t?.name} · level {s.level ?? 1}{t?.kind === 'strategic' ? ' · strategic point' : ''} · {facts(s)}</div>
          {#if s.raided_now}<div class="small bad">Under attack right now.</div>
          {:else if resting(s)}<div class="small warn">{t?.kind === 'strategic' ? 'Burned' : 'Plundered'}, recovering for {left(s.rest_until)}.</div>{/if}
        </div>
        <div class="to">
          {#if !atPlace(s) && inLand && pathTo(s)}
            <button class="small" disabled={busy} onclick={() => travel(s.zone!)} title="Travel to it">Go there ({U(Math.max(1, Math.round(pathTo(s)!.seconds / 60)), 'm')})</button>
          {:else if !atPlace(s) && inLand && land.entry}
            <span class="small muted">Path from {game.zones.find((z) => z.id === land.entry)?.name}</span>
          {/if}
          <button class="small" aria-expanded={shown} onclick={() => (openId = shown ? -1 : s.id)}>{ours ? 'Manage' : 'More'} {shown ? '▴' : '▾'}</button>
        </div>
        {#if shown}<div class="deeds"><SettlementActs {s} /></div>{/if}
      </div>
    {/each}

    {#if holds && officer}
      {#if building}
        <div class="build stack" {@attach show}>
          <div class="spread"><strong class="small">Build in {land.name}{#if d.site_rules}<Info>⛏ Mines, sawmills, gardens and fishing huts are founded at resource sites: walk to a wild mine, timberwood, herb glade or fishing spot of this land, clear its lair, and found the works there.</Info>{/if}</strong><span class="small">Treasury <strong class="gold">{treasury.toLocaleString()}</strong></span></div>
          <div class="types">
            {#each d.types.filter((t) => !siteTypes.includes(t.id)) as t (t.id)}
              <button class="type" class:picked={pick === t.id} disabled={!canBuild(t.id)} onclick={() => (pick = t.id)}>
                <span class="ticon">{t.icon}</span>
                <strong>{t.name}</strong>
                <span class="small"><Price n={t.cost} /></span>
              </button>
            {/each}
          </div>
          {#if pick}
            {@const t = typeOf(pick)!}
            <p class="small">{t.blurb}</p>
            <p class="small muted">
              {#if t.gold_hour}Fills {t.gold_hour} gold an hour, up to {t.stash_cap.toLocaleString()}, times its people (×1, +1 per 6 residents). {/if}
              {#if t.housing}Houses {t.housing}.{' '}{/if}{#if t.workers}Needs {t.workers} workers.{' '}{/if}{#if t.food_hour}{t.food_hour} food an hour.{' '}{/if}{#if t.res_hour}{t.res_hour} {t.res_kind} an hour for the storehouse. {/if}
              Up to {t.max_soldiers} soldiers. Unguarded, only settlers defend it. No level limit.
            </p>
            <input bind:value={bname} maxlength="32" placeholder="Name (optional)" />
            <p class="small en-note">Names must be written in English (Latin letters A-Z).</p>
            <div class="row small">
              <button class="tiny" class:picked={settle.picking === land.id} onclick={choose}>
                {settle.picking === land.id ? '✕ Stop choosing' : '📍 Choose the spot on the map'}
              </button>
              {#if spot}<span class="good">Spot chosen. Tap the map again to move it.</span>
              {:else if settle.picking === land.id}<span class="muted">Tap a spot inside {land.name} on the map above.</span>
              {:else}<span class="muted">Or leave it to the builders.</span>{/if}
            </div>
          {/if}
          <div class="row">
            <button class="primary" disabled={!pick || game.busy || !inLand || treasury < (typeOf(pick)?.cost ?? 0)} onclick={doBuild}>Build</button>
            <button onclick={() => { settle.building = null; settle.picking = null; settle.spot = null; }}>Cancel</button>
            {#if !inLand}<span class="small muted">Stand in {land.name} to build.</span>
            {:else if pick && treasury < (typeOf(pick)?.cost ?? 0)}<span class="small bad">The treasury is short. Members give gold on the Guild page, under Treasury.</span>{/if}
          </div>
        </div>
      {:else if list.length < d.max_per_land}
        <div class="row"><button onclick={() => (settle.building = land.id)}>🏗 Build a settlement or strategic point</button></div>
      {/if}
    {/if}
  </div>
{/if}

<style>
  .settle { border-left: 3px solid var(--line); padding: var(--s-2) 0 var(--s-2) var(--s-2); margin: var(--s-2) 0; }
  .settle > * + * { margin-top: var(--s-2); }
  .eco { display: flex; flex-wrap: wrap; gap: var(--s-1) var(--s-3); padding: var(--s-2); background: var(--panel-2); border-radius: var(--r-2); }
  .eco .bad, .bad { color: var(--bad-text); }
  .item { display: grid; grid-template-columns: 2rem minmax(0, 1fr); gap: var(--s-1) var(--s-2); align-items: start; padding: var(--s-2) 0; border-top: 1px solid var(--line); }
  .item.here { border-left: 2px solid var(--good); padding-left: var(--s-2); }
  .icon { color: #2a2016; font-size: var(--fs-6); width: 2rem; height: 2rem; display: grid; place-items: center; border-radius: 50%;
          background: #f3e6c4; border: 2px solid var(--g); }
  .grow { min-width: 0; line-height: 1.35; overflow-wrap: anywhere; }
  .to { grid-column: 2; display: flex; gap: var(--s-1) var(--s-2); flex-wrap: wrap; align-items: center; }
  .to button { min-height: var(--h-2); }
  .deeds { grid-column: 1 / -1; padding-top: var(--s-1); }
  .tag { display: inline-block; font-size: var(--fs-1); font-weight: 700; padding: 0 0.3rem; border-radius: var(--r-1); background: var(--g); color: var(--gi); }
  .picked { border-color: var(--accent); color: var(--accent); }
  .types { display: grid; grid-template-columns: repeat(auto-fill, minmax(7rem, 1fr)); gap: var(--s-2); }
  .type { display: flex; flex-direction: column; align-items: center; gap: 0.1rem; padding: var(--s-2); }
  .type.picked { background: var(--chosen); }
  .ticon { font-size: var(--fs-6); }
  .gold, .warn { color: var(--accent); }
  input { width: 100%; }
  @media (max-width: 860px) { .to button { min-height: var(--h-3); } }
</style>
