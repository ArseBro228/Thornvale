<script lang="ts">
  // v0.16.7: the leader's start window for Group Auto-Battle.
  import { holdFocus } from '../lib/modal';
  import Info from './Info.svelte';
  import { game, groupAutoStart } from '../lib/game.svelte';
  import { autoKills, GROUP_ROLES, OFFLINE_HOURS, type Monster } from '../lib/types';

  let { monster, onclose }: { monster: Monster; onclose: () => void } = $props();
  const me = $derived(game.me!);
  const c = $derived(me.character);
  const kills = $derived(me.records[monster.id]?.kills ?? 0);
  const needKills = $derived(autoKills(monster, game.zones));
  const unlocked = $derived(kills >= needKills);
  const zone = $derived(game.zones.find((z) => z.id === monster.zone_id));
  const members = $derived(game.party?.party?.members ?? []);
  const ready = $derived(members.filter((m) => m.id === c.id || (m.location === c.location && !m.action && !m.auto && m.hp > 0 && m.level >= (zone?.min_level ?? 1))));
  const myRole = $derived(GROUP_ROLES.find((r) => r.id === (game.party?.auto?.style.role ?? 'damage'))!);
  let rest_at = $state(60);
  let keep_going = $state(false);

  async function start() {
    if (await groupAutoStart(monster.id, { rest_at, keep_going })) onclose();
  }
</script>

<div class="backdrop" role="presentation" onclick={onclose}>
  <div class="panel modal stack" role="dialog" aria-label="Group Auto-Battle against {monster.name}" tabindex="-1" {@attach holdFocus}
       onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && onclose()}>
    <div class="spread">
      <h2>Group Auto-Battle: {monster.name}<Info><p>Your party fights this monster together again and again, by the party fight rules (+75% monster HP per extra hero, +150% for each past the fourth, a second strike from 3 heroes and more from 6). A bigger group draws a bigger pack: one more monster comes for every hero past the first. Each hero follows their own group role and strategy, set in the Party panel. It keeps going with everyone offline, until you stop it, fewer than two are left, the group is beaten, or nobody has opened the game for {OFFLINE_HOURS} hours.</p><p>Everyone gets their own roll for drops, XP and 75% of the gold, times the group's farming efficiency: 0.95 for each hero in the group ({Math.round(Math.pow(0.95, Math.max(2, ready.length)) * 100)}% with {Math.max(2, ready.length)} heroes). The same efficiency lowers the chance of a drop. Past four heroes each finds fewer materials too: 5% less for every further hero. Each member sees their own share in the Party panel and in their Auto-Battle summaries.</p></Info></h2>
      <button onclick={onclose} aria-label="Close">✕</button>
    </div>
    {#if !unlocked}
      <p class="small">You, the leader, need {needKills} wins against the {monster.name} first ({kills} so far).</p>
    {/if}
    <div class="who small">
      {#each members as m (m.id)}
        {@const ok = ready.some((r) => r.id === m.id)}
        <span class="chip" class:no={!ok}>{ok ? '✓' : '✕'} {m.name}{m.id === c.id ? ` (${myRole.name})` : ''}</span>
      {/each}
    </div>
    <p class="muted small">✓ joins now. ✕ is elsewhere, busy, down, too low for this place, or has switched joining off.</p>
    <label>
      <span class="spread"><span>Rest between fights until everyone has at least</span><strong>{rest_at}%</strong></span>
      <input type="range" min="10" max="100" step="5" bind:value={rest_at} />
    </label>
    <label class="check">
      <input type="checkbox" bind:checked={keep_going} />
      Keep going after a defeat (everyone who falls loses 10% of their gold each time)
    </label>
    <div class="row">
      <button class="primary" disabled={game.busy || !unlocked || ready.length < 2} onclick={start}>⟳ Start with {ready.length} heroes</button>
      <button onclick={onclose}>Cancel</button>
    </div>
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; z-index: 60; background: rgba(0, 0, 0, 0.6); display: grid; place-items: center; padding: 1rem; }
  .modal { width: min(520px, 100%); max-height: 90dvh; overflow-y: auto; }
  .who { display: flex; flex-wrap: wrap; gap: 0.35rem; }
  .chip { padding: 0.15rem 0.5rem; border-radius: 999px; border: 1px solid #5b7d47; color: #b8e0a0; }
  .chip.no { border-color: var(--line); color: var(--muted); }
  label { display: grid; gap: 0.2rem; }
  label.check { display: flex; gap: 0.5rem; align-items: center; }
</style>
