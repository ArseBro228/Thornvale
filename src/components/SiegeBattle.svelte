<script lang="ts">
  // v0.16.6: the report of a battle for the land, replayed round by round.
  import type { Siege } from '../lib/siege.svelte';

  let { siege, landName }: { siege: Siege; landName: string } = $props();
  const b = $derived(siege.battle!);
  const last = $derived(b.rounds.length);
  /** The round shown: 0 = before the first blow. */
  let at = $state(-1);
  let playing = $state(false);
  const shown = $derived(at < 0 ? last : Math.min(at, last));
  $effect(() => {
    if (!playing) return;
    const t = setInterval(() => {
      if (at >= last) { playing = false; return; }
      at += 1;
    }, 650);
    return () => clearInterval(t);
  });
  function play() {
    at = 0;
    playing = true;
  }
  const hpOf = (i: number) => (shown === 0 ? b.units[i].max : (b.rounds[shown - 1]?.hp[i] ?? b.units[i].hp));
  const total = (side: 'a' | 'd') => b.units.reduce((n, u, i) => n + (u.side === side ? hpOf(i) : 0), 0);
  const pct = (v: number, max: number) => Math.max(0, Math.min(100, (v / Math.max(1, max)) * 100));
  const menLeft = (i: number) => {
    const u = b.units[i];
    return u.kind === 'company' ? Math.ceil((hpOf(i) / Math.max(1, u.max)) * u.men) : hpOf(i) > 0 ? 1 : 0;
  };
  const sideUnits = (side: 'a' | 'd') => b.units.map((u, i) => ({ u, i })).filter((x) => x.u.side === side);
  const lines = $derived(shown > 0 ? (b.rounds[shown - 1]?.log ?? []) : []);
  // v0.16.8: a battle that was fought by hand keeps its final state and the log.
  const liveSide = (side: 'a' | 'd') => (b.units ?? []).filter((u) => u.side === side);
</script>

<div class="report small" style="--a:{siege.attacker_color}">
  <div class="spread">
    <strong>⚔ The battle for {landName}</strong>
    <span class={b.winner === 'a' ? 'bad' : 'good'}>{b.winner === 'a' ? `${siege.attacker_name} won` : `${siege.defender_name ?? 'The defenders'} held`}</span>
  </div>
  <p class="muted">{b.how}</p>
  {#if b.live && b.units?.length}
    <div class="sides">
      {#each ['a', 'd'] as const as side (side)}
        <div class="side">
          <strong>{side === 'a' ? `${siege.attacker_tag} besiegers` : 'Defenders'}</strong>
          {#each liveSide(side) as u, i (i)}
            <div class="unit" class:down={u.left <= 0}>
              <div class="spread">
                <span>{u.engine === 'ballista' ? '🏹' : u.engine ? '🐗' : u.kind === 'company' ? '🛡' : '🧝'} {u.name}{u.kind === 'hero' ? ` (${u.level})` : ''}</span>
                <span class="muted">{u.engine === 'ballista' ? (u.left > 0 ? 'back in the armoury' : 'destroyed') : u.kind === 'company' && !u.engine ? `${u.left}/${u.men}` : u.left > 0 ? Math.round(u.hp).toLocaleString() : 'down'}</span>
              </div>
              <div class="bar"><i class={side} style="width:{pct(u.hp, u.max)}%"></i></div>
            </div>
          {/each}
        </div>
      {/each}
    </div>
    <p class="muted">Most damage: {[...b.units].sort((x, y) => y.dealt - x.dealt).slice(0, 3).map((u) => `${u.name} ${Math.round(u.dealt).toLocaleString()}`).join(' · ')}.
      {#if b.soldiers}The regional garrison brought {b.soldiers} soldiers; {b.units.filter((u) => u.kind === 'company' && !u.engine).reduce((n, u) => n + u.left, 0)} were left standing.{/if}</p>
    {#if b.log?.length}
      <details><summary class="muted">The whole fight ({b.round} rounds)</summary><ul class="log scroll">{#each b.log as l, i (i)}<li>{l}</li>{/each}</ul></details>
    {/if}
  {:else if last > 0}
    <div class="ctl">
      <button class="tiny" onclick={play} disabled={playing}>▶ Replay</button>
      <input type="range" min="0" max={last} value={shown} oninput={(e) => { playing = false; at = Number((e.target as HTMLInputElement).value); }} aria-label="Round" />
      <span class="muted">{shown === 0 ? 'before the first blow' : `round ${shown} of ${last}`}</span>
    </div>
    <div class="sides">
      {#each ['a', 'd'] as const as side (side)}
        <div class="side">
          <div class="spread"><strong>{side === 'a' ? `${siege.attacker_tag} besiegers` : 'Defenders'}</strong><span>{Math.round(total(side)).toLocaleString()} HP</span></div>
          <div class="bar big"><i class={side} style="width:{pct(total(side), side === 'a' ? b.a_max : b.d_max)}%"></i></div>
          {#each sideUnits(side) as { u, i } (i)}
            <div class="unit" class:down={hpOf(i) <= 0}>
              <div class="spread">
                <span>{u.kind === 'company' ? '🛡' : '🧝'} {u.name}{u.kind === 'hero' ? ` (${u.level})` : ''}</span>
                <span class="muted">{u.kind === 'company' ? `${menLeft(i)}/${u.men}` : hpOf(i) > 0 ? Math.round(hpOf(i)).toLocaleString() : 'down'}</span>
              </div>
              <div class="bar"><i class={side} style="width:{pct(hpOf(i), u.max)}%"></i></div>
            </div>
          {/each}
        </div>
      {/each}
    </div>
    {#if lines.length}<ul class="log">{#each lines as l, i (i)}<li>{l}</li>{/each}</ul>{/if}
    {#if shown === last}
      <p class="muted">Most damage: {[...b.units].sort((x, y) => y.dealt - x.dealt).slice(0, 3).map((u) => `${u.name} ${u.dealt.toLocaleString()}`).join(' · ')}.
        {#if b.soldiers}The regional garrison brought {b.soldiers} soldiers; {b.units.filter((u) => u.kind === 'company' && !u.engine).reduce((n, u) => n + u.left, 0)} were left standing.{/if}</p>
    {/if}
  {/if}
</div>

<style>
  .report { border: 1px solid var(--line); border-radius: 8px; padding: 0.5rem 0.6rem; background: rgba(0, 0, 0, 0.18); }
  .report > * + * { margin-top: 0.35rem; }
  p { margin: 0; }
  .ctl { display: flex; align-items: center; gap: 0.5rem; }
  .ctl input { flex: 1; min-width: 60px; }
  .sides { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.6rem; }
  .side > * + * { margin-top: 0.25rem; }
  .bar { height: 5px; background: var(--bg); border: 1px solid var(--line); border-radius: 4px; overflow: hidden; }
  .bar.big { height: 9px; }
  .bar i { display: block; height: 100%; transition: width 0.45s ease; }
  .bar i.a { background: var(--a); }
  .bar i.d { background: #6f9b56; }
  .unit.down { opacity: 0.45; }
  .log { margin: 0; padding-left: 1.1rem; }
  .log.scroll { max-height: 260px; overflow-y: auto; }
  button.tiny { min-height: 28px; padding: 0.15rem 0.5rem; font-size: 0.8rem; }
  @media (max-width: 520px) { .sides { grid-template-columns: 1fr; } }
</style>
