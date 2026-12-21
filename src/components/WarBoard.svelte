<script lang="ts">
  import ArtSlot from './ArtSlot.svelte';
  // v0.20.6: the war board: every front, its meter, recent flips and war contracts.
  import { __t, trData } from '../lib/i18n/index.svelte';
  import { game } from '../lib/game.svelte';
  import { sideOf } from '../lib/sides.svelte';
  import { dropContract, takeContract, wars, type WarFront } from '../lib/wars.svelte';
  import Granary from './Granary.svelte';

  const b = $derived(wars.board);
  const sideLabel = (id: string) => (id === 'thornwild' ? '🌿 The Thornwild' : `${sideOf(id)?.crest ?? ''} ${trData(sideOf(id)?.name ?? id)}`);
  const sideColor = (id: string) => (id === 'thornwild' ? '#5d7a3a' : sideOf(id)?.color ?? '#888');
  const when = (iso: string) => new Date(iso).toLocaleString([], { month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' });
  // v0.33.6: a front with a player kingdom has no name of its own in the dictionary: it is built from the two sides.
  const isCrown = (f: WarFront) => f.a.startsWith('crown_');
  const nameOf = (f: WarFront) => (isCrown(f) ? __t('{0} against {1}', [trData(sideOf(f.a)?.name ?? f.a), trData(sideOf(f.b)?.name ?? f.b)]) : trData(f.name));
  const frontName = (id: string) => { const f = b?.fronts.find((x) => x.id === id); return f ? nameOf(f) : id; };
  const leading = (f: WarFront) => (f.meter === 0 ? 'Even' : `${f.meter > 0 ? sideLabel(f.a) : sideLabel(f.b)} ahead`);
  function close() { wars.open = false; }
  // v0.21.9: standing in a land of the front of your supply contract: hand food over right here.
  const hereRegion = $derived(game.zones.find((z) => z.id === game.me?.character.location)?.region ?? null);
  const supplyHere = $derived(!!b?.contract && !!hereRegion && !!b.fronts.find((f) => f.id === b.contract!.front)?.lands.some((l) => l.id === hereRegion));
</script>

<div class="backdrop" role="presentation" onclick={close}>
  <div class="panel stack modal" role="dialog" aria-label="War board" tabindex="-1" onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && close()}>
    <ArtSlot slot="scene-war-board" />
    <div class="spread">
      <h2>⚔ War board</h2>
      <button class="x" onclick={close} aria-label="Close">✕</button>
    </div>
    {#if !b}
      <p class="muted">Loading…</p>
    {:else}
      <p class="muted small tuck">The crowns never stop fighting. Every 6 hours each front's meter moves a little by chance, and by what heroes did: monsters slain in front lands, open-world fights won against the other side and war contracts finished. When a meter is full, the loser's front land nearest the line falls to the winner. Next tick: {when(b.next_tick)}.</p>

      {#if b.contract}
        {@const k = b.contract}
        <div class="note">
          {#if k.kind === 'supply'}
            <span class="grow">🌾 Your supply contract on <strong>{frontName(k.front)}</strong>: {k.done}/{k.need} food delivered in its front lands. Reward {k.reward.toLocaleString()} gold. Ends {when(k.expires_at)}.</span>
          {:else}
            <span class="grow">📜 Your contract on <strong>{frontName(k.front)}</strong>: {k.done}/{k.need} monsters slain in its front lands. Reward {k.reward.toLocaleString()} gold. Ends {when(k.expires_at)}.</span>
          {/if}
          <button class="small" disabled={game.busy} onclick={dropContract}>Give up</button>
        </div>
        {#if k.kind === 'supply' && supplyHere}
          <Granary here />
        {/if}
      {:else if b.side && b.side !== 'ashcross'}
        <p class="small {b.at_capital ? 'good' : 'muted'}">{b.at_capital ? `You stand at your capital's war board: take a contract on one of your fronts (${b.need} monsters in its lands within 24 hours, ${b.reward.toLocaleString()} gold).` : 'War contracts are taken at the war board in your capital.'}</p>
      {:else if b.side === 'ashcross'}
        <p class="small {b.at_capital ? 'good' : 'muted'}">{b.at_capital ? `Ashcross answers to no crown, but it pays sellswords: take a contract on any front (${b.need} monsters in its lands within 24 hours, ${b.reward.toLocaleString()} gold). Your kills never move a meter.` : 'Ashcross answers to no crown and fights in no war, but its war board in Ashcross pays sellswords for contracts on any front.'}</p>
      {:else}
        <p class="muted small">Choose a side to fight in its wars.</p>
      {/if}

      {#each b.fronts as f (f.id)}
        {@const pct = (f.meter + 100) / 2}
        <div class="front" class:mine={f.mine}>
          <div class="spread">
            <strong>{nameOf(f)}</strong>
            <span class="muted small">{leading(f)} {#if f.meter !== 0}· {Math.abs(f.meter)}/100{/if}</span>
          </div>
          {#if isCrown(f)}
            <p class="muted small why">An old crown does not suffer a new one on its border. Lands held by guilds do not flip here: a full meter wins 5,000 gold in tribute from the other crown.</p>
          {:else}
            <p class="muted small why">{trData(f.why)}</p>
          {/if}
          <div class="meter-row small">
            <span style:color={sideColor(f.a)}>{sideLabel(f.a)}</span>
            <span class="bar" style="--ca:{sideColor(f.a)};--cb:{sideColor(f.b)}"><span class="mark" style:left="{100 - pct}%"></span></span>
            <span style:color={sideColor(f.b)}>{sideLabel(f.b)}</span>
          </div>
          <details>
            <summary class="small">{f.lands.length} front lands</summary>
            <div class="lands small">
              {#each f.lands as l (l.id)}<span class="land" style:border-color={sideColor(l.side)}>{l.name} <span class="muted">lv {l.level}</span></span>{/each}
            </div>
          </details>
          {#if (f.can_take ?? f.mine) && !b.contract && b.at_capital}
            <button class="small primary" disabled={game.busy} onclick={() => takeContract(f.id)}>📜 Take a contract here</button>
            {#if b.supply_need}
              <button class="small" disabled={game.busy} onclick={() => takeContract(f.id, 'supply')} title="Deliver {b.supply_need} food (ingredients or dishes) in this front's lands within 24 hours, for {b.reward.toLocaleString()} gold">🌾 Take a supply contract</button>
            {/if}
          {/if}
        </div>
      {/each}

      <h3>Recent battles won</h3>
      {#if !b.flips.length}<p class="muted small">No land has changed hands yet.</p>{/if}
      <ul class="flips small">
        {#each b.flips as x (x.at + x.region)}
          <li><span class="muted">{when(x.at)}</span> {x.name ?? x.region} fell to {sideLabel(x.to)} ({frontName(x.front)}).</li>
        {/each}
      </ul>
    {/if}
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 25; padding: 1rem; }
  .modal { max-width: 620px; width: 100%; max-height: 88vh; overflow: auto; }
  .x { background: transparent; border: none; font-size: 1.1rem; }
  .note { display: flex; flex-wrap: wrap; align-items: center; gap: 0.4rem; padding: 0.45rem 0.55rem; border-radius: 8px; background: rgba(255, 255, 255, 0.05); }
  .front { display: grid; gap: 0.3rem; padding: 0.55rem 0.65rem; border-radius: 8px; border: 1px solid rgba(255, 255, 255, 0.08); }
  .front.mine { border-color: rgba(201, 162, 39, 0.55); }
  .why { margin: 0; }
  .front > button { justify-self: start; }
  .meter-row { display: grid; grid-template-columns: auto 1fr auto; gap: 0.5rem; align-items: center; }
  .bar { position: relative; height: 10px; border-radius: 5px; background: linear-gradient(90deg, var(--ca), #333 50%, var(--cb)); }
  .mark { position: absolute; top: -3px; width: 4px; height: 16px; margin-left: -2px; background: #fff; border-radius: 2px; box-shadow: 0 0 4px #000; }
  .lands { display: flex; flex-wrap: wrap; gap: 0.25rem; padding-top: 0.3rem; }
  .land { border-left: 3px solid #888; padding: 0 0.35rem; background: rgba(255, 255, 255, 0.03); border-radius: 4px; }
  .flips { margin: 0; padding-left: 1.1rem; }
  h3 { margin: 0.4rem 0 0; }
</style>
