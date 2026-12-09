<script lang="ts">
  // Settlements and strategic points of one land (v0.4.6): on the World map for the selected land,
  // and on the Adventure tab for the land you stand in.
  import { game, liveHp, travel } from '../lib/game.svelte';
  import { guild } from '../lib/guild.svelte';
  import {
    build,
    collect,
    demolish,
    guardMult,
    maxSoldiers,
    upgrade,
    raid,
    resting,
    setGarrison,
    settle,
    settlementsIn,
    typeOf,
    type Settlement,
  } from '../lib/settlement.svelte';
  import type { Region } from '../lib/types';

  let { land, compact = false }: { land: Region; compact?: boolean } = $props();

  const c = $derived(game.me!.character);
  const d = $derived(settle.data);
  const list = $derived(settlementsIn(land.id));
  const myGuild = $derived(guild.mine?.guild?.id ?? null);
  const officer = $derived(guild.mine?.rank === 'leader' || guild.mine?.rank === 'officer');
  const holds = $derived(land.owner_kind === 'guild' && !!myGuild && land.owner_ref === myGuild);
  const inLand = $derived(game.zones.find((z) => z.id === c.location)?.region === land.id);
  const busy = $derived(game.busy || !!c.action || !!c.auto_monster || !!game.me?.battle);
  const treasury = $derived(d?.treasury ?? 0);

  let building = $state(false);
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
    if (!confirm(`Build a ${t.name.toLowerCase()} in ${land.name} for ${t.cost.toLocaleString()} gold from the treasury?`)) return;
    if (await build(pick, bname.trim() || null, spot)) {
      building = false;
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
  function doUpgrade(s: Settlement) {
    if (s.upgrade_cost == null) return;
    if (confirm(`Raise ${s.name} to level ${(s.level ?? 1) + 1} for ${s.upgrade_cost.toLocaleString()} gold from the treasury?`)) void upgrade(s.id);
  }

  const left = (iso: string | null) => {
    if (!iso) return '';
    const ms = new Date(iso).getTime() - Date.now();
    const h = Math.floor(ms / 3600000), m = Math.ceil((ms % 3600000) / 60000);
    return h > 0 ? `${h}h ${m}m` : `${m}m`;
  };
  function soldiers(s: Settlement, n: number) {
    const t = typeOf(s.type)!;
    const k = Math.max(0, Math.min(maxSoldiers(s), n));
    if (k === s.soldiers) return;
    const extra = k - s.soldiers;
    if (extra > 0 && !confirm(`Hire ${extra} soldier${extra === 1 ? '' : 's'} for ${s.name}? ${(extra * (d?.upkeep ?? 60)).toLocaleString()} gold now, then ${(k * (d?.upkeep ?? 60)).toLocaleString()} gold a day from the treasury for the whole garrison.`)) return;
    void setGarrison(s.id, k);
  }
  function doRaid(s: Settlement) {
    if (confirm(`Raid ${s.name}? You fight ${s.soldiers ? `its garrison of ${s.soldiers}` : 'its settlers'} (×${guardMult(s).toFixed(2)} the land's guards). Win and you carry off half its stash.`))
      void raid(s.id);
  }
</script>

{#if d && !settle.missing && land.open && (list.length || (!compact && holds))}
  <div class="settle" class:compact>
    <div class="spread">
      <strong>Settlements{compact ? ` in ${land.name}` : ''}</strong>
      <span class="small muted">{list.length}/{d.max_per_land}</span>
    </div>
    {#if !list.length}
      <p class="small muted">Your guild has built nothing here yet.</p>
    {/if}
    {#each list as s (s.id)}
      {@const t = typeOf(s.type)}
      {@const ours = s.guild_id === myGuild}
      {@const rest = resting(s)}
      <div class="item" class:here={atPlace(s)} style="--g:{s.color}">
        <span class="icon" title={t?.name}>{t?.icon}</span>
        <div class="grow">
          <div><strong>{s.name}</strong> <span class="tag">{s.guild_tag}</span> <span class="muted small">{t?.name} · level {s.level ?? 1}{t?.kind === 'strategic' ? ' · strategic point' : ''}</span>{#if atPlace(s)}<span class="small good">&nbsp;· you are here</span>{/if}</div>
          <div class="small muted">
            {#if t?.kind === 'settlement'}Stash {s.stash.toLocaleString()}/{(s.stash_cap ?? t.stash_cap).toLocaleString()} gold ({s.gold_hour ?? t.gold_hour}/h) · {/if}
            {#if t?.garrison_pct}+{Math.round(Number(s.garrison_pct ?? t.garrison_pct) * 100)}% siege garrison · {/if}
            garrison {s.soldiers}/{maxSoldiers(s)}
            {#if s.raids} · raided {s.raids}×{/if}
          </div>
          {#if s.raided_now}<div class="small bad">Under attack right now.</div>
          {:else if rest}<div class="small warn">{t?.kind === 'strategic' ? 'Burned' : 'Plundered'}, recovering for {left(s.rest_until)}.</div>{/if}
          {#if ours && officer && !compact}
            <div class="row small garrison">
              <span class="muted">Soldiers</span>
              <button class="tiny" disabled={game.busy || s.soldiers <= 0} onclick={() => soldiers(s, s.soldiers - 1)}>−</button>
              <strong>{s.soldiers}</strong>
              <button class="tiny" disabled={game.busy || s.soldiers >= maxSoldiers(s)} onclick={() => soldiers(s, s.soldiers + 1)}>+</button>
              <span class="muted">{(d.upkeep).toLocaleString()} gold/day each · guards ×{guardMult(s).toFixed(2)}</span>
            </div>
          {/if}
        </div>
        <div class="acts">
          {#if !atPlace(s) && inLand && pathTo(s)}
            <button class="tiny" disabled={busy} onclick={() => travel(s.zone!)} title="Travel to it">Go there ({Math.max(1, Math.round(pathTo(s)!.seconds / 60))}m)</button>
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
              <button class="tiny ghost" disabled={game.busy} onclick={() => { if (confirm(`Tear down ${s.name}? Its stash goes to the treasury; the building cost is lost.`)) void demolish(s.id); }}>Tear down</button>
            {/if}
          {:else}
            <button class="tiny raid" disabled={busy || !atPlace(s) || rest || s.raided_now || liveHp() < 1}
              title={!atPlace(s) ? `Go to ${s.name} to raid it` : ''} onclick={() => doRaid(s)}>⚔ Raid</button>
          {/if}
        </div>
      </div>
    {/each}
    {#if !compact && list.some((s) => s.guild_id !== myGuild) && !inLand}
      <p class="small muted">Every building is a place in {land.name}: travel there to raid it. Anyone outside the owning guild can raid at any time; settlements recover for 6 hours after a raid.</p>
    {/if}

    {#if holds && officer && !compact}
      {#if building}
        <div class="build stack">
          <div class="spread"><strong class="small">Build in {land.name}</strong><span class="small">Treasury <strong class="gold">{treasury.toLocaleString()}</strong></span></div>
          <div class="types">
            {#each d.types as t (t.id)}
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
              {#if t.gold_hour}Fills {t.gold_hour} gold an hour, up to {t.stash_cap.toLocaleString()}. {/if}
              Up to {t.max_soldiers} soldiers. Unguarded, only settlers defend it.
            </p>
            <input bind:value={bname} maxlength="32" placeholder="Name (optional)" />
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
            <button onclick={() => { building = false; settle.picking = null; settle.spot = null; }}>Cancel</button>
            {#if !inLand}<span class="small muted">Stand in {land.name} to build.</span>
            {:else if pick && treasury < (typeOf(pick)?.cost ?? 0)}<span class="small bad">The treasury is short. Members give gold on the Guild tab.</span>{/if}
          </div>
        </div>
      {:else if list.length < d.max_per_land}
        <div class="row"><button onclick={() => (building = true)}>🏗 Build a settlement or strategic point</button></div>
      {/if}
    {/if}
  </div>
{/if}

<style>
  .settle { border-left: 3px solid var(--line); padding: 0.4rem 0 0.4rem 0.6rem; margin: 0.5rem 0; }
  .settle > * + * { margin-top: 0.4rem; }
  .settle.compact { background: var(--panel); border: 1px solid var(--line); border-radius: 12px; padding: 0.75rem 1rem; margin: 0; }
  .item { display: flex; gap: 0.6rem; align-items: flex-start; padding: 0.4rem 0; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .item.here { background: rgba(201, 161, 74, 0.08); }
  .tiny.picked { border-color: var(--accent); color: var(--accent); }
  .icon { font-size: 1.4rem; width: 2rem; height: 2rem; display: grid; place-items: center; border-radius: 50%;
          background: #f3e6c4; border: 2px solid var(--g); flex: none; }
  .grow { flex: 1; min-width: 12rem; }
  .acts { display: flex; gap: 0.4rem; flex-wrap: wrap; }
  .tag { display: inline-block; font-size: 0.7rem; font-weight: 700; padding: 0 0.3rem; border-radius: 4px; background: var(--g); color: #14110a; }
  button.tiny { min-height: 30px; padding: 0.2rem 0.6rem; font-size: 0.85rem; }
  button.ghost { opacity: 0.8; }
  button.raid { border-color: var(--bad); color: var(--bad); }
  .garrison { gap: 0.4rem; margin-top: 0.25rem; }
  .types { display: grid; grid-template-columns: repeat(auto-fill, minmax(7rem, 1fr)); gap: 0.4rem; }
  .type { display: flex; flex-direction: column; align-items: center; gap: 0.1rem; padding: 0.4rem; }
  .type.picked { border-color: var(--accent); background: var(--panel); }
  .ticon { font-size: 1.4rem; }
  .gold { color: var(--accent); }
  .warn { color: var(--accent); }
  input { width: 100%; }
</style>
