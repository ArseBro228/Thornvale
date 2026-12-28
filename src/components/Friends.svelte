<script lang="ts">
  import Fold from './Fold.svelte';
  import OneLine from './OneLine.svelte';
  import ScreenHead from './ScreenHead.svelte';
  import Info from './Info.svelte';
  // v0.19.7: friends list, friend requests and the block list.
  import { onMount } from 'svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { lookAt } from '../lib/herolook.svelte';
  import { className, type ClassId } from '../lib/types';
  import { raceName, loadRaces } from '../lib/races.svelte';
  import { trade, tradeWith } from '../lib/trade.svelte';
  import { mail } from '../lib/mail.svelte';
  import { trData, U } from '../lib/i18n/index.svelte';
  import {
    friends, loadFriends, addFriend, answerFriend, cancelFriend, removeFriend, blockHero, unblockHero, inviteFriend, isOnline,
    type FriendCard,
  } from '../lib/friends.svelte';

  let name = $state('');
  let blockName = $state('');
  let picked = $state<string | null>(null);
  let confirmRemove = $state<string | null>(null);

  onMount(() => {
    void loadRaces();
    void loadFriends();
  });

  const sorted = $derived([...friends.list].sort((a, b) => Number(isOnline(b)) - Number(isOnline(a)) || a.name.localeCompare(b.name)));
  const onlineCount = $derived(friends.list.filter(isOnline).length);

  function lastSeen(f: FriendCard): string {
    if (!f.seen_at) return '';
    const s = Math.max(0, (serverNow() - new Date(f.seen_at).getTime()) / 1000);
    if (s < 3600) return U(Math.max(1, Math.round(s / 60)), 'm');
    if (s < 86400) return U(Math.round(s / 3600), 'h');
    return U(Math.round(s / 86400), 'd');
  }
  function write(f: FriendCard) { mail.composeTo = f.name; mail.social = 'mail'; }
  const here = (f: FriendCard) => !!game.me && f.zone === game.me.character.location;
</script>

<div class="stack">
  <ScreenHead title="Friends" art="scene-friends">
    {#snippet sub()}{friends.list.length}/{friends.max} · {onlineCount} online{/snippet}
  </ScreenHead>
  <div class="panel stack">
  <form class="row" onsubmit={async (e) => { e.preventDefault(); if (await addFriend(name)) name = ''; }}>
    <input bind:value={name} maxlength="16" placeholder="Hero name" aria-label="Hero name to add as a friend" style="flex:1;min-width:0" />
    <button type="submit" disabled={game.busy || !name.trim()}>➕ Add friend</button>
  </form>

  {#if friends.incoming.length}
    <h3>Friend requests</h3>
    <ul class="rows">
      {#each friends.incoming as f (f.id)}
        <li class="req">
          <span><strong>{f.name}</strong> <span class="muted small">lv {f.level} {#if f.race}{raceName(f.race)}{" "}{/if}{className(f.class as ClassId)}</span></span>
          <span class="row">
            <button class:primary={friends.incoming.length === 1} disabled={game.busy} onclick={() => answerFriend(f, true)}>Accept</button>
            <button disabled={game.busy} onclick={() => answerFriend(f, false)}>Decline</button>
          </span>
        </li>
      {/each}
    </ul>
  {/if}

  {#if !friends.loaded}
    <p class="muted">Loading…</p>
  {:else if friends.list.length === 0}
    <OneLine title="No friends yet." sub="Add a hero by name, or tap one who stands where you are.">{#snippet act()}<button onclick={() => (game.wantTab = 'adventure')}>Find heroes near you</button>{/snippet}</OneLine>
  {:else}
    <ul class="rows">
      {#each sorted as f (f.id)}
        {@const on = isOnline(f)}
        <li class="fr" class:on={picked === f.id}>
          <button class="friend" onclick={() => (picked = picked === f.id ? null : f.id)} aria-expanded={picked === f.id}>
            <span class="dot" class:live={on} title={on ? 'Online' : 'Offline'}></span>
            <span class="who">
              <strong>{f.name}</strong>
              {#if f.guild}<span class="tag" style="color:{f.guild_color ?? 'inherit'}" title={f.guild_name ?? ''}>[{f.guild}]</span>{/if}
              <span class="muted small">lv {f.level} {#if f.race}{raceName(f.race)}{" "}{/if}{className(f.class as ClassId)}</span>
            </span>
            <span class="muted small where">
              {#if f.land}{trData(f.land)}{#if f.zone_name && f.zone_name !== f.land}{' '}· {trData(f.zone_name)}{/if}{/if}
              {#if !on && f.seen_at} · seen {lastSeen(f)} ago{/if}
            </span>
          </button>
          <span class="quick">
            <button class="small" disabled={game.busy} title="Invite to party" aria-label="Invite {f.name} to your party" onclick={() => inviteFriend(f)}>Invite</button>
            <button class="small" aria-label="Write to {f.name}" onclick={() => write(f)}>Mail</button>
          </span>
          {#if picked === f.id}
            <div class="acts">
              <button onclick={() => lookAt(f.name)}>👤 See the hero</button>
              <button disabled={game.busy} onclick={() => inviteFriend(f)}>⚔ Invite to party</button>
              <button onclick={() => write(f)}>✉ Mail</button>
              <button disabled={game.busy || !here(f) || !!trade.current} title={here(f) ? 'Swap items and gold; both of you confirm' : 'You must be in the same place to trade'}
                onclick={() => tradeWith(f.id, f.name)}>🤝 Trade</button>
              {#if confirmRemove === f.id}
                <button disabled={game.busy} onclick={() => { confirmRemove = null; void removeFriend(f); }}>Yes, remove {f.name}</button>
                <button onclick={() => (confirmRemove = null)}>Keep as a friend</button>
              {:else}
                <button disabled={game.busy} onclick={() => (confirmRemove = f.id)}>✕ Remove</button>
              {/if}
            </div>
          {/if}
        </li>
      {/each}
    </ul>
  {/if}

  {#if friends.outgoing.length}
    <h3>Waiting for an answer</h3>
    <ul class="rows">
      {#each friends.outgoing as f (f.id)}
        <li class="req">
          <span><strong>{f.name}</strong> <span class="muted small">lv {f.level}</span></span>
          <button disabled={game.busy} onclick={() => cancelFriend(f)}>Cancel</button>
        </li>
      {/each}
    </ul>
  {/if}

  <Fold id="blocked" title="Blocked" note={friends.blocked.length ? String(friends.blocked.length) : ''} plain>
    {#snippet info()}<Info>A blocked hero's chat lines are hidden from you, and neither of you can send the other friend requests, party or guild invites, trades or duel challenges.</Info>{/snippet}
  <form class="row" onsubmit={async (e) => { e.preventDefault(); if (blockName.trim() && (await blockHero(blockName))) blockName = ''; }}>
    <input bind:value={blockName} maxlength="16" placeholder="Hero name" aria-label="Hero name to block" style="flex:1;min-width:0" />
    <button type="submit" disabled={game.busy || !blockName.trim()}>Block</button>
  </form>
  {#if friends.blocked.length}
    <ul class="rows">
      {#each friends.blocked as b (b.id)}
        <li class="req">
          <strong>{b.name}</strong>
          <button disabled={game.busy} onclick={() => unblockHero(b.id, b.name)}>Unblock</button>
        </li>
      {/each}
    </ul>
  {/if}
  </Fold>
  </div>
</div>

<style>
  .rows { list-style: none; margin: 0.6rem 0 0; padding: 0; display: flex; flex-direction: column; gap: 0.35rem; }
  .req { display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; flex-wrap: wrap; padding: 0.4rem 0.6rem; border: 1px solid var(--line); border-radius: 8px; }
  .rows { container-type: inline-size; }
  .fr { display: grid; grid-template-columns: minmax(0, 1fr) auto; align-items: center; border: 1px solid var(--line); border-radius: var(--r-2); }
  .fr:hover { border-color: var(--accent); }
  .fr.on { border-color: var(--accent); background: var(--chosen); }
  /* The dot stays beside the name, however long it is; where they are stands under it, or at the right end. */
  .friend { min-width: 0; display: grid; grid-template-columns: 9px minmax(0, 1fr); align-items: center; gap: 0 0.6rem; text-align: left; padding: 0.45rem 0.6rem; border: 0; background: transparent; color: inherit; }
  .where { grid-column: 2; }
  .quick { display: none; gap: var(--s-1); padding-right: 0.5rem; }
  .quick button { min-height: var(--h-1); padding: 0 0.6rem; }
  .fr .acts { grid-column: 1 / -1; padding-inline: 0.6rem; padding-bottom: 0.5rem; }
  /* With a mouse and room: seen in the row under it, in the one with the focus and in the chosen one. */
  @container (min-width: 620px) {
    .friend { grid-template-columns: 9px auto minmax(0, 1fr); }
    .where { grid-column: auto; text-align: right; }
    @media (hover: hover) { .quick { display: flex; opacity: 0; } }
    .fr:is(:hover, :focus-within, .on) .quick { opacity: 1; }
  }
  .who { display: flex; gap: 0.4rem; align-items: baseline; flex-wrap: wrap; }
  .dot { width: 9px; height: 9px; border-radius: 50%; background: var(--line); flex: none; }
  .dot.live { background: var(--good); }
  .tag { font-size: 0.85em; font-weight: 600; }
  .acts { display: flex; gap: 0.4rem; flex-wrap: wrap; padding: 0.4rem 0.2rem 0.2rem; }
  h3 { margin: 0.4rem 0 0; }
</style>
