<script lang="ts">
  import { addFriend, blockHero, isFriend } from '../lib/friends.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { guild } from '../lib/guild.svelte';
  import { trade, tradeWith } from '../lib/trade.svelte';
  import { PARTY_MAX, className, type ClassId } from '../lib/types';
  import {
    KIND_TEXT, acceptChallenge, answerGuild, cancelChallenge, challenge, declineChallenge, inviteGuild, inviteParty,
    social, watchNearby, type HeroHere,
  } from '../lib/social.svelte';
  import { openLadder, pvp, watchFight } from '../lib/pvp.svelte';
  import PvpLadder from './PvpLadder.svelte';

  const me = $derived(game.me!);
  const d = $derived(social.data);
  const here = $derived(d?.here ?? []);
  const party = $derived(game.party?.party ?? null);
  const canParty = $derived(!party || (party.leader_id === me.character.id && party.members.length < PARTY_MAX));
  const myGuild = $derived(!!guild.mine?.guild);

  let open = $state(localStorage.getItem('tv-here-open') !== '0');
  let picked = $state<string | null>(null);
  let stake = $state(0);
  let now = $state(Date.now());

  $effect(() => watchNearby());
  $effect(() => {
    const t = setInterval(() => (now = Date.now()), 1000);
    return () => clearInterval(t);
  });
  $effect(() => localStorage.setItem('tv-here-open', open ? '1' : '0'));

  const left = (iso: string, _t: number) => Math.max(0, Math.round((new Date(iso).getTime() - serverNow()) / 1000));
  const mmss = (s: number) => `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
  const busy = (h: HeroHere) => (h.action === 'pvp' ? 'in the ring' : h.action === 'fight' ? 'fighting' : h.action === 'gather' ? 'gathering' : h.action === 'hunt' ? 'hunting' : h.action === 'group' ? 'hunting in a group' : h.action === 'walk' ? 'walking' : null);

  function pick(h: HeroHere) {
    picked = picked === h.id ? null : h.id;
    stake = 0;
  }
  async function fight(h: HeroHere) {
    if (await challenge(h, Math.max(0, Math.floor(stake || 0)))) picked = null;
  }
</script>

{#if d}
  <div class="panel stack heroes">
    <div class="spread">
      <h3>Heroes here <span class="muted small">({here.length})</span></h3>
      <span class="row">
        <button class="link small" onclick={openLadder} title="The best duellists of Thornvale">🏆 Duel ladder{d.rating != null ? ` · ${d.rating}` : ''}</button>
        <button class="link small" onclick={() => (open = !open)}>{open ? 'Hide' : 'Show'}</button>
      </span>
    </div>

    {#each d.guild_invites as g (g.guild_id)}
      <div class="note">
        <span class="grow"><strong>{g.by}</strong> invites you to join <strong>{g.name}</strong> [{g.tag}].</span>
        <button class="primary" disabled={game.busy} onclick={() => answerGuild(g, true)}>Join</button>
        <button disabled={game.busy} onclick={() => answerGuild(g, false)}>No thanks</button>
      </div>
    {/each}

    {#each d.challenges as f (f.id)}
      {@const s = left(f.expires_at, now)}
      <div class="note duel">
        <span class="grow">
          ⚔ <strong>{KIND_TEXT[f.kind]}</strong>:
          {#if f.mine}you challenged <strong>{f.side_b}</strong>{:else}<strong>{f.side_a}</strong> challenge{f.side_a.includes(',') ? '' : 's'} {f.side_b.includes(',') ? 'your party' : 'you'}{/if}{#if f.stake}, stake {f.stake.toLocaleString()} gold each{/if}.
          <span class="muted small">{mmss(s)} left</span>
        </span>
        {#if f.mine}
          <button disabled={game.busy} onclick={() => cancelChallenge(f.id)}>Cancel</button>
        {:else}
          <button class="primary" disabled={game.busy || !!me.battle} onclick={() => acceptChallenge(f.id)}>Fight</button>
          <button disabled={game.busy} onclick={() => declineChallenge(f.id)}>Refuse</button>
        {/if}
      </div>
    {/each}

    {#each (d.live ?? []).filter((l) => !l.mine) as l (l.id)}
      <div class="note duel">
        <span class="grow">⚔ <strong>{l.side_a}</strong> and <strong>{l.side_b}</strong> are fighting here{l.stake ? ` for ${l.stake.toLocaleString()} gold each` : ''}. <span class="muted small">Round {l.round}</span></span>
        <button disabled={!!pvp.fight} onclick={() => watchFight(l.id)}>👁 Watch</button>
      </div>
    {/each}

    {#if open}
      {#if !here.length}<p class="muted small">Nobody else is here right now.</p>{/if}
      <ul class="list">
        {#each here as h (h.id)}
          {@const b = busy(h)}
          <li>
            <button class="row" class:on={picked === h.id} onclick={() => pick(h)} aria-expanded={picked === h.id}>
              <span class="nm">
                {#if h.guild}<span class="tag" style:border-color={h.guild_color ?? undefined}>{h.guild}</span>{/if}
                <strong>{h.name}</strong>
                <span class="muted small">{className(h.class as ClassId | null)} {h.level}</span>
                {#if h.same_party}<span class="good small">your party</span>{:else if h.party}<span class="muted small">in a party</span>{/if}
              </span>
              <span class="muted small">{b ?? ''}{#if h.pvp_wins || h.pvp_losses} · {h.pvp_wins}W {h.pvp_losses}L{/if}</span>
            </button>
            {#if picked === h.id}
              <div class="acts">
                {#if !h.same_party}
                  <button disabled={game.busy || !canParty || h.party} title={h.party ? 'Already in a party' : !canParty ? 'Only your party leader can invite' : ''}
                    onclick={() => inviteParty(h)}>👥 Invite to party</button>
                {/if}
                <button disabled={game.busy || !!trade.current} title={trade.current ? 'Finish your open trade first' : 'Swap items and gold; both of you confirm'} onclick={() => tradeWith(h.id, h.name)}>🤝 Trade</button>
                {#if !isFriend(h.id)}
                  <button disabled={game.busy} onclick={() => addFriend(h.name)}>➕ Add friend</button>
                {/if}
                <button disabled={game.busy} title="Hide their chat and stop their invites, trades and challenges" onclick={() => blockHero(h.name)}>🚫 Block</button>
                {#if myGuild && d.can_invite_guild && !h.guild}
                  <button disabled={game.busy} onclick={() => inviteGuild(h)}>🛡 Invite to guild</button>
                {/if}
                {#if !h.same_party}
                  <div class="fight">
                    <label class="small">Stake <input type="number" min="0" step="10" bind:value={stake} inputmode="numeric" /></label>
                    <button class="primary" disabled={game.busy || !!me.battle || !!me.character.action || !!b} onclick={() => fight(h)}>
                      ⚔ Challenge{party && party.members.length > 1 ? ' with party' : ''}
                    </button>
                  </div>
                  <p class="muted small">Your side is you{party && party.members.length > 1 ? ' and your party members here' : ''}; theirs is {h.name}{h.party ? ' and their party members here' : ''}. The fight is played live, turn by turn, 30 seconds a turn, with your skills and belt. Nobody is hurt for real: you leave with the health and mana you came with. Each hero puts in the stake and the winners share the pot.</p>
                {/if}
              </div>
            {/if}
          </li>
        {/each}
      </ul>
      {#if d.recent.length}
        <div class="recent small">
          <span class="muted">Your last fights:</span>
          {#each d.recent as f (f.id)}
            <button class="link small" onclick={() => (f.live ? watchFight(f.id) : (social.viewing = f))}>{f.side_a} vs {f.side_b}</button>
          {/each}
        </div>
      {/if}
    {/if}
  </div>
{/if}

{#if pvp.ladderOpen}<PvpLadder />{/if}

{#if social.viewing}
  {@const f = social.viewing}
  {@const meSide = f.result?.find((r) => r.name === me.character.name)?.side}
  <div class="backdrop" role="presentation" onclick={() => (social.viewing = null)}>
    <div class="panel stack modal" role="dialog" aria-label="Fight log" tabindex="-1" onclick={(e) => e.stopPropagation()}
      onkeydown={(e) => e.key === 'Escape' && (social.viewing = null)}>
      <div class="spread">
        <h2>{f.winner === 'draw' ? 'A draw' : meSide ? (meSide === f.winner ? 'Victory!' : 'Defeat') : 'Fight'}</h2>
        <button class="x" onclick={() => (social.viewing = null)} aria-label="Close">✕</button>
      </div>
      <p class="muted small">{KIND_TEXT[f.kind]} · {f.rounds} rounds{f.stake ? ` · stake ${f.stake.toLocaleString()} gold each` : ''}</p>
      {#if f.result}
        <div class="sides">
          {#each ['a', 'b'] as side (side)}
            <div class="side" class:won={f.winner === side}>
              {#each f.result.filter((r) => r.side === side) as r (r.name)}
                <div class="hp small">
                  <span>{r.name}</span>
                  <span class="muted">{Math.max(1, Math.round(r.hp))}/{r.max}</span>
                  <span class="meter"><span style:width="{Math.max(0, (100 * r.hp) / r.max)}%"></span></span>
                </div>
              {/each}
            </div>
          {/each}
        </div>
      {/if}
      <ol class="log small">
        {#each f.log as l, i (i)}<li>{l}</li>{/each}
      </ol>
    </div>
  </div>
{/if}

<style>
  .heroes h3 { margin: 0; }
  .note { display: flex; flex-wrap: wrap; align-items: center; gap: 0.4rem; padding: 0.45rem 0.55rem; border-radius: 8px; background: rgba(255, 255, 255, 0.04); }
  .note.duel { border-left: 3px solid #c0392b; }
  .list { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.2rem; }
  .row { width: 100%; display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; text-align: left;
    background: transparent; border: 1px solid transparent; padding: 0.4rem 0.5rem; border-radius: 8px; min-height: 40px; }
  .row:hover, .row.on { border-color: rgba(255, 255, 255, 0.12); background: rgba(255, 255, 255, 0.03); }
  .nm { display: flex; flex-wrap: wrap; align-items: baseline; gap: 0.35rem; min-width: 0; }
  .tag { font-size: 0.7rem; padding: 0 0.3rem; border: 1px solid #888; border-radius: 4px; }
  .acts { display: grid; gap: 0.4rem; padding: 0.4rem 0.5rem 0.6rem; }
  .acts > button { justify-self: start; }
  .fight { display: flex; flex-wrap: wrap; gap: 0.5rem; align-items: center; }
  .fight input { width: 6.5rem; margin-left: 0.3rem; }
  .acts p { margin: 0; }
  .recent { display: flex; flex-wrap: wrap; gap: 0.3rem 0.6rem; align-items: baseline; }
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 25; padding: 1rem; }
  .modal { max-width: 520px; width: 100%; max-height: 88vh; overflow: auto; }
  .x { background: transparent; border: none; font-size: 1.1rem; }
  .sides { display: grid; grid-template-columns: 1fr 1fr; gap: 0.6rem; }
  .side { display: grid; gap: 0.3rem; padding: 0.4rem; border-radius: 8px; border: 1px solid rgba(255, 255, 255, 0.08); }
  .side.won { border-color: #c9a227; }
  .hp { display: grid; grid-template-columns: 1fr auto; gap: 0 0.4rem; }
  .meter { grid-column: 1 / -1; height: 5px; background: rgba(255, 255, 255, 0.08); border-radius: 3px; overflow: hidden; }
  .meter span { display: block; height: 100%; background: #b33; }
  .log { margin: 0; padding-left: 1.4rem; max-height: 45vh; overflow: auto; display: grid; gap: 0.1rem; }
  @media (max-width: 420px) { .sides { grid-template-columns: 1fr; } }
</style>
