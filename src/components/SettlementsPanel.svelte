<script lang="ts">
  import Info from './Info.svelte';
  import { inkOn } from '../lib/ink';
  import { confirm } from '../lib/ask.svelte';
  import { U, __t, trData } from '../lib/i18n/index.svelte';
  // Settlements and strategic points of one land (v0.4.6): on the World map for the selected land,
  // and on the Adventure tab for the land you stand in.
  import { onDestroy, untrack } from 'svelte';
  import { game, liveHp, travel, serverNow } from '../lib/game.svelte';
  import { guild } from '../lib/guild.svelte';
  import {
    build,
    collect,
    demolish,
    freshSettlements,
    guardMult,
    improve,
    maxSoldiers,
    setPolicy,
    upgrade,
    raid,
    resting,
    setGarrison,
    settle,
    settlementsIn,
    typeOf,
    type CityPolicy,
    type Settlement,
  } from '../lib/settlement.svelte';
  import { guild as guildState } from '../lib/guild.svelte';
  import type { Region } from '../lib/types';
  import Granary from './Granary.svelte';

  // v0.16.6: `only` shows one building in full (the panel of its own area on the map).
  let { land, compact = false, only = null }: { land: Region; compact?: boolean; only?: number | null } = $props();

  const c = $derived(game.me!.character);
  $effect(() => { void land.id; void only; untrack(freshSettlements); });
  const d = $derived(settle.data);
  const all = $derived(settlementsIn(land.id));
  const list = $derived(only == null ? all : all.filter((s) => s.id === only));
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
  const resName = (id: string) => game.resources[id]?.name ?? id;
  const goods = (s: Settlement) => Object.entries(s.res_stash ?? {}).filter(([, n]) => n >= 1);
  let openId = $state<number | null>(null);
  let lawFor = $state<number | null>(null);
  let law = $state<CityPolicy>({ toll: 0, shop_tax: 0.05, auction_tax: 0.05, craft_tax: 0.05, governor_share: 0, open: true });
  let gov = $state<string>('');
  function editLaws(s: Settlement) {
    lawFor = lawFor === s.id ? null : s.id;
    if (s.policy) law = { ...s.policy, shop_tax: Number(s.policy.shop_tax), auction_tax: Number(s.policy.auction_tax), craft_tax: Number(s.policy.craft_tax), governor_share: Number(s.policy.governor_share) };
    gov = s.governor ?? '';
  }
  const canLaw = (s: Settlement) => s.type === 'city' && s.guild_id === myGuild && (officer || s.governor === c.id);
  const pctTxt = (v: number | undefined) => `${Math.round(Number(v ?? 0) * 1000) / 10}%`;
  async function doImprove(s: Settlement, k: string, name: string) {
    const cost = s.improve_costs?.[k];
    if (cost == null) return;
    if (await confirm(`${name} for ${s.name}: ${cost.toLocaleString()} gold from the treasury?`)) void improve(s.id, k, name);
  }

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
    return all.length < d.max_per_land && all.filter((s) => s.type === id).length < t.max_per_land;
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
  async function doUpgrade(s: Settlement) {
    if (s.upgrade_cost == null) return;
    if (await confirm(`Raise ${s.name} to level ${(s.level ?? 1) + 1} for ${s.upgrade_cost.toLocaleString()} gold from the treasury?`)) void upgrade(s.id);
  }

  const left = (iso: string | null) => {
    if (!iso) return '';
    const ms = new Date(iso).getTime() - serverNow();
    const h = Math.floor(ms / 3600000), m = Math.ceil((ms % 3600000) / 60000);
    return h > 0 ? `${U(h, 'h')} ${U(m, 'm')}` : U(m, 'm');
  };
  async function soldiers(s: Settlement, n: number) {
    const k = Math.max(0, Math.min(maxSoldiers(s), n));
    if (k === s.soldiers) return;
    const extra = k - s.soldiers;
    if (extra > 0 && !await confirm(`Hire ${extra} soldier${extra === 1 ? '' : 's'} for ${s.name}? ${(extra * (d?.upkeep ?? 60)).toLocaleString()} gold now, then ${(k * (d?.upkeep ?? 60)).toLocaleString()} gold a day from the treasury for the whole garrison.`)) return;
    void setGarrison(s.id, k);
  }
  // v0.30.0: the most soldiers the garrison holds that the treasury can pay to hire right now.
  const fillTo = (s: Settlement) => Math.max(s.soldiers, Math.min(maxSoldiers(s), s.soldiers + Math.floor(treasury / Math.max(1, d?.upkeep ?? 60))));
  async function doRaid(s: Settlement) {
    if (await confirm(`Raid ${s.name}? You fight ${s.soldiers ? __t('its garrison of {0}', [s.soldiers]) : __t('its settlers')} (×${guardMult(s).toFixed(2)} the land's guards). Win and you carry off half its stash.`))
      void raid(s.id);
  }
</script>

{#if d && land.open && (list.length || (!compact && holds))}
  <div class="settle" class:compact>
    {#if only == null}
    <div class="spread">
      <strong>Settlements{compact ? ` in ${land.name}` : ''}<Info>Every building is a place in {land.name}: travel there to raid it. Anyone outside the owning guild can raid at any time; settlements recover for 6 hours after a raid.</Info></strong>
      <span class="small muted">{list.length}/{d.max_per_land}</span>
    </div>
    {/if}
    {#if !list.length}
      <p class="small muted">Your guild has built nothing here yet.</p>
    {/if}
    {#if eco && list.length && only == null}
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
      {@const rest = resting(s)}
      <div class="item" class:here={atPlace(s)} style="--g:{s.color};--gi:{inkOn(s.color)}">
        <span class="icon" title={t?.name}>{t?.icon}</span>
        <div class="grow">
          <div><strong>{s.name}</strong> <span class="tag">{s.guild_tag}</span> <span class="muted small">{t?.name} · level {s.level ?? 1}{t?.kind === 'strategic' ? ' · strategic point' : ''}</span>{#if atPlace(s)}<span class="small good">&nbsp;· you are here</span>{/if}</div>
          <div class="small muted">
            {#if s.type === 'city'}City till {s.stash.toLocaleString()} gold ·
            {:else if t?.kind === 'settlement' && (s.stash > 0 || (s.stash_cap ?? t.stash_cap) > 0)}Stash {s.stash.toLocaleString()}{s.stash_cap ? `/${s.stash_cap.toLocaleString()}` : ''} gold{s.gold_hour ? ` (${s.gold_hour}${__t('/h')}${s.pop_mult != null && s.pop_mult > 1 ? ` ×${s.pop_mult}` : ''})` : ''} · {/if}
            {#if s.numbers?.housing}houses {s.numbers.housing} · {/if}
            {#if s.numbers?.food}{s.numbers.food} food/h · {/if}
            {#if s.numbers?.res && t?.res_kind}{s.numbers.res} {trData(t.res_kind, 'Resource')}{__t('/h')} · {/if}
            {#if s.numbers?.workers}{s.numbers.workers} jobs · {/if}
            {#if s.numbers?.castle}+{Math.round(s.numbers.castle * 100)}% garrison HP · {/if}
            {#if s.numbers?.tower}+{Math.round(s.numbers.tower * 100)}% garrison damage · {/if}
            garrison {s.soldiers}/{maxSoldiers(s)}
            {#if s.raids} · raided {s.raids}×{/if}
          </div>
          {#if goods(s).length}
            <div class="small goods">In storage: {goods(s).map(([k, n]) => `${n} ${resName(k)}`).join(', ')}{ours ? ' · Collect brings it to the guild storehouse' : ''}</div>
          {/if}
          {#if s.type === 'city' && s.policy}
            <div class="small law">⚖ Laws: toll {s.policy.toll}g · shop tax {pctTxt(s.policy.shop_tax)} · auction tax {pctTxt(s.policy.auction_tax)} · craft tax {pctTxt(s.policy.craft_tax)}{s.policy.open ? '' : ' · closed to outsiders'}{s.governor_name ? ` · governor ${s.governor_name}` : ''}{ours ? ' (your guild pays nothing)' : ''}</div>
          {/if}
          {#if ours && !compact && t?.tracks && Object.keys(t.tracks).length}
            <button class="link small" onclick={() => (openId = openId === s.id ? null : s.id)}>{openId === s.id ? '▴ Hide improvements' : '▾ Improvements'}</button>
            {#if openId === s.id}
              <div class="tracks">
                {#each Object.entries(t.tracks) as [k, tr] (k)}
                  {@const lvl = s.upgrades?.[k] ?? 0}
                  {@const cost = s.improve_costs?.[k]}
                  <div class="track small">
                    <span class="grow"><strong>{tr.name}</strong> {lvl} <span class="muted">· {tr.blurb} each</span></span>
                    {#if officer}
                      <button class="tiny" disabled={busy || !atPlace(s) || cost == null || treasury < (cost ?? 0)} title={atPlace(s) ? '' : `Go to ${s.name} to oversee the work`} onclick={() => doImprove(s, k, tr.name)}>+1 ({(cost ?? 0).toLocaleString()}g)</button>
                    {/if}
                  </div>
                {/each}
              </div>
            {/if}
          {/if}
          {#if canLaw(s) && !compact}
            <button class="link small" onclick={() => editLaws(s)}>{lawFor === s.id ? '▴ Close the laws' : '⚖ Set the laws of the city'}</button>
            {#if lawFor === s.id}
              <div class="laws small">
                <label>Road toll (gold per journey into {land.name}) <input type="number" min="0" max="1000" bind:value={law.toll} /></label>
                <label>Shop tax % <input type="number" min="0" max="25" step="0.5" value={law.shop_tax * 100} oninput={(e) => (law.shop_tax = Number((e.target as HTMLInputElement).value) / 100)} /></label>
                <label>Auction tax % <input type="number" min="0" max="25" step="0.5" value={law.auction_tax * 100} oninput={(e) => (law.auction_tax = Number((e.target as HTMLInputElement).value) / 100)} /></label>
                <label>Craft tax % <input type="number" min="0" max="25" step="0.5" value={law.craft_tax * 100} oninput={(e) => (law.craft_tax = Number((e.target as HTMLInputElement).value) / 100)} /></label>
                <label>Governor's share % <input type="number" min="0" max="100" step="5" value={law.governor_share * 100} oninput={(e) => (law.governor_share = Number((e.target as HTMLInputElement).value) / 100)} /></label>
                <label class="chk"><input type="checkbox" bind:checked={law.open} /> Outsiders may trade here</label>
                {#if officer}
                  <label>Governor
                    <select bind:value={gov}>
                      <option value="">(keep)</option>
                      {#each guildState.mine?.members ?? [] as mm (mm.id)}<option value={mm.id}>{mm.name}</option>{/each}
                    </select>
                  </label>
                {/if}
                <p class="muted">Higher taxes and tolls bring in more gold but lower the land's stability. Your guild never pays them.</p>
                <button class="primary tiny" disabled={game.busy} onclick={() => setPolicy(s.id, law, gov || null).then(() => (lawFor = null))}>Post the laws</button>
              </div>
            {/if}
          {/if}
          {#if s.raided_now}<div class="small bad">Under attack right now.</div>
          {:else if rest}<div class="small warn">{t?.kind === 'strategic' ? 'Burned' : 'Plundered'}, recovering for {left(s.rest_until)}.</div>{/if}
          {#if ours && officer && !compact}
            <div class="row small garrison">
              <span class="muted">Soldiers</span>
              <button class="tiny" disabled={game.busy || s.soldiers <= 0} onclick={() => soldiers(s, s.soldiers - 1)} aria-label="One soldier less">−</button>
              <!-- v0.30.0: type how many soldiers the garrison should have, or fill it up at once. -->
              <input class="num" type="number" min="0" max={maxSoldiers(s)} value={s.soldiers} disabled={game.busy}
                aria-label="Soldiers in the garrison" title="Type how many soldiers you want, then press Enter"
                onchange={async (e) => { const el = e.currentTarget; await soldiers(s, Math.floor(Number(el.value) || 0)); el.value = String(s.soldiers); }} />
              <button class="tiny" disabled={game.busy || s.soldiers >= maxSoldiers(s)} onclick={() => soldiers(s, s.soldiers + 1)} aria-label="One soldier more">+</button>
              <button class="tiny" disabled={game.busy || s.soldiers >= maxSoldiers(s)} onclick={() => soldiers(s, s.soldiers + 5)}>+5</button>
              <button class="tiny" disabled={game.busy || fillTo(s) <= s.soldiers} title="As many as the garrison holds and the treasury can pay for" onclick={() => soldiers(s, fillTo(s))}>Fill ({fillTo(s)})</button>
              <span class="muted">{(d.upkeep).toLocaleString()} gold/day each · guards ×{guardMult(s).toFixed(2)}</span>
            </div>
          {/if}
        </div>
        <div class="acts">
          {#if !atPlace(s) && inLand && pathTo(s)}
            <button class="tiny" disabled={busy} onclick={() => travel(s.zone!)} title="Travel to it">Go there ({U(Math.max(1, Math.round(pathTo(s)!.seconds / 60)), 'm')})</button>
          {/if}
          {#if !atPlace(s) && inLand && !pathTo(s) && land.entry}
            <span class="small muted">Path from {game.zones.find((z) => z.id === land.entry)?.name}</span>
          {/if}
          {#if ours}
            {#if t?.kind === 'settlement'}
              <button class="tiny" disabled={busy || !atPlace(s) || s.stash < 1} title={atPlace(s) ? '' : `Go to ${s.name} to collect`} onclick={() => collect(s.id)}>Collect</button>
            {/if}
            {#if officer && atPlace(s) && s.upgrade_cost != null}
              <button class="tiny" disabled={busy || treasury < s.upgrade_cost} onclick={() => doUpgrade(s)}>⬆ Level {(s.level ?? 1) + 1} ({s.upgrade_cost.toLocaleString()}g)</button>
            {/if}
            {#if officer && !compact}
              <button class="tiny ghost" disabled={game.busy} onclick={async () => { if (await confirm(`Tear down ${s.name}? Its stash goes to the treasury; the building cost is lost.`, { yes: 'Tear down', danger: true })) void demolish(s.id); }}>Tear down</button>
            {/if}
          {:else}
            <button class="tiny raid" disabled={busy || !atPlace(s) || rest || s.raided_now || liveHp() < 1}
              title={!atPlace(s) ? `Go to ${s.name} to raid it` : ''} onclick={() => doRaid(s)}>⚔ Raid</button>
          {/if}
        </div>
      </div>
    {/each}

    {#if holds && officer && !compact && only == null}
      {#if building}
        <div class="build stack" {@attach show}>
          <div class="spread"><strong class="small">Build in {land.name}{#if d.site_rules}<Info>⛏ Mines, sawmills, gardens and fishing huts are founded at resource sites: walk to a wild mine, timberwood, herb glade or fishing spot of this land, clear its lair, and found the works there.</Info>{/if}</strong><span class="small">Treasury <strong class="gold">{treasury.toLocaleString()}</strong></span></div>
          <div class="types">
            {#each d.types.filter((t) => !siteTypes.includes(t.id)) as t (t.id)}
              <button class="type" class:picked={pick === t.id} disabled={!canBuild(t.id)} onclick={() => (pick = t.id)}>
                <span class="ticon">{t.icon}</span>
                <strong>{t.name}</strong>
                <span class="small">{t.cost.toLocaleString()}g</span>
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
            <button class="primary" disabled={!pick || game.busy || !inLand || (pick ? treasury < (typeOf(pick)?.cost ?? 0) : true)} onclick={doBuild}>Build</button>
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
  .settle { border-left: 3px solid var(--line); padding: 0.4rem 0 0.4rem 0.6rem; margin: 0.5rem 0; }
  .settle > * + * { margin-top: 0.4rem; }
  .eco { display: flex; flex-wrap: wrap; gap: 0.3rem 0.8rem; padding: 0.35rem 0.5rem; background: var(--panel-2); border-radius: 8px; }
  .eco .bad, .bad { color: var(--bad-text); }
  .goods { color: #cdbf9c; }
  .law { color: var(--accent); }
  .tracks { display: grid; gap: 0.25rem; margin-top: 0.25rem; }
  .track { display: flex; gap: 0.4rem; align-items: center; }
  .laws { display: grid; gap: 0.35rem; margin-top: 0.3rem; padding: 0.5rem; background: var(--panel-2); border-radius: 8px; }
  .laws label { display: flex; justify-content: space-between; gap: 0.5rem; align-items: center; }
  .laws input[type='number'] { width: 6rem; }
  .laws .chk { justify-content: flex-start; }
  .settle.compact { background: var(--panel); border: 1px solid var(--line); border-radius: 12px; padding: 0.75rem 1rem; margin: 0; }
  .item { display: flex; gap: 0.6rem; align-items: flex-start; padding: 0.4rem 0; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .item.here { background: rgba(201, 161, 74, 0.08); }
  .tiny.picked { border-color: var(--accent); color: var(--accent); }
  .icon { color: #2a2016; font-size: 1.4rem; width: 2rem; height: 2rem; display: grid; place-items: center; border-radius: 50%;
          background: #f3e6c4; border: 2px solid var(--g); flex: none; }
  .grow { flex: 1; min-width: 12rem; }
  .acts { display: flex; gap: 0.4rem; flex-wrap: wrap; }
  .tag { display: inline-block; font-size: max(0.7rem, var(--fs-min)); font-weight: 700; padding: 0 0.3rem; border-radius: 4px; background: var(--g); color: var(--gi); }
  button.tiny { min-height: 30px; padding: 0.2rem 0.6rem; font-size: 0.85rem; }
  button.ghost { opacity: 0.8; }
  button.raid { border-color: var(--bad); color: var(--bad-text); }
  .garrison { gap: 0.4rem; margin-top: 0.25rem; flex-wrap: wrap; align-items: center; }
  .garrison .num { width: 4.2rem; padding: 0.15rem 0.3rem; text-align: center; }
  .types { display: grid; grid-template-columns: repeat(auto-fill, minmax(7rem, 1fr)); gap: 0.4rem; }
  .type { display: flex; flex-direction: column; align-items: center; gap: 0.1rem; padding: 0.4rem; }
  .type.picked { border-color: var(--accent); background: var(--panel); }
  .ticon { font-size: 1.4rem; }
  .gold { color: var(--accent); }
  .warn { color: var(--accent); }
  input { width: 100%; }
</style>
