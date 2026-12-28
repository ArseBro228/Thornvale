<script lang="ts">
  // v0.40.0: somebody of your party, your guild or your friends calls for help. The card says who, against what and where;
  // it joins the fight when you stand there and leads the way when you do not.
  // v0.40.6: the guild's news that wait for an answer stand here too: an invite, and a land just taken.
  import { game, liveHp } from '../lib/game.svelte';
  import { whileSeen } from '../lib/seen';
  import { helpCalls, joinFight, loadHelp } from '../lib/social.svelte';
  import { goTo, secondsTo, trail } from '../lib/nextstep.svelte';
  import { fmtDur, plural, trData } from '../lib/i18n/index.svelte';
  import { PARTY_MAX } from '../lib/types';
  import { answerGuild } from '../lib/social.svelte';
  import { guild, guildView } from '../lib/guild.svelte';
  import { freshLands } from '../lib/siege.svelte';
  import { buildIn, settle, settlementsIn } from '../lib/settlement.svelte';
  import { store, visit } from '../lib/store';
  import NavIcon from './NavIcon.svelte';

  const c = $derived(game.me!.character);
  const me = $derived(game.me!);
  const calls = $derived(me.battle ? [] : helpCalls.list.filter((h) => !helpCalls.hidden.includes(h.id)).slice(0, 2));
  const stuck = $derived(game.busy || !!c.action || !!c.auto_monster || !!me.battle || liveHp() < 1);
  // While a card is up it is looked after: a fight that is over takes its card along.
  const any = $derived(calls.length > 0);
  $effect(() => {
    if (any) return whileSeen(loadHelp, 20_000);
  });
  // An invite put aside stays on the Guild page; a land's card that was closed does not come back on this device.
  let later = $state<string[]>(JSON.parse(visit.get('tv-ginv') ?? '[]'));
  let seenLands = $state<string>(store.get('tv-taken') ?? '');
  const invites = $derived(me.battle ? [] : (guild.mine?.invites ?? []).filter((g) => !later.includes(g.guild_id + g.at)).slice(0, 2));
  const taken = $derived(me.battle || !settle.data ? [] : freshLands(guild.mine?.guild?.id, (r) => settlementsIn(r).length > 0).filter((s) => !seenLands.split(',').includes(String(s.id))).slice(0, 1));
  const officer = $derived(guild.mine?.rank === 'leader' || guild.mine?.rank === 'officer');
  function put(k: string) { later = [...later, k]; visit.set('tv-ginv', JSON.stringify(later)); }
  function read(id: number) { seenLands = [...seenLands.split(',').filter(Boolean).slice(-9), id].join(','); store.set('tv-taken', seenLands); }
  const hide = (id: number) => (helpCalls.hidden = [...helpCalls.hidden, id]);
  async function join(id: number) { if (await joinFight(id)) { hide(id); game.wantTab = 'adventure'; } else void loadHelp(); }
</script>

{#if any || invites.length || taken.length}
  <div class="calls" role="status">
    {#each calls as h (h.id)}
      {@const here = h.zone === c.location}
      {@const secs = here ? null : secondsTo({ zone: h.zone })}
      <div class="panel call">
        <div class="grow"><strong>{h.by} calls for help</strong>
          <div class="small">{h.monster} <span class="muted">lv {h.level}{h.kind === 'boss' ? ' · boss' : ''}</span> · 📍 {trData(game.zones.find((z) => z.id === h.zone)?.name ?? h.zone)}</div></div>
        {#if here}<button class="primary small" disabled={stuck || h.n >= PARTY_MAX} onclick={() => join(h.id)}>Join fight</button>
        {:else if secs !== null}<button class="small" disabled={stuck || trail.to?.zone === h.zone} onclick={() => goTo({ zone: h.zone })}><NavIcon name="walk" size={18} /> Take me there · {fmtDur(secs)}</button>{/if}
        <button class="link" onclick={() => hide(h.id)} aria-label="Close">✕</button>
      </div>
    {/each}
    {#each invites as g (g.guild_id)}
      <div class="panel call guild">
        <div class="grow"><strong>{g.by} invites you to join {g.name} [{g.tag}]</strong>
          <div class="small muted">{plural(g.members, 'member', 'members')}{g.motto ? ` · “${g.motto}”` : ''}</div></div>
        <button class="primary small" disabled={game.busy} onclick={() => answerGuild(g, true)}>Join</button>
        <button class="small" disabled={game.busy} onclick={() => answerGuild(g, false)}>No thanks</button>
        <button class="link" onclick={() => put(g.guild_id + g.at)} aria-label="Close">✕</button>
      </div>
    {/each}
    {#each taken as s (s.id)}
      {@const name = game.regions.find((r) => r.id === s.region)?.name ?? s.region}
      <div class="panel call guild">
        <div class="grow"><strong>{name} belongs to your guild now</strong>
          <div class="small muted">Give gold to the treasury, then build there: buildings bring gold and goods, and soldiers guard the land.</div></div>
        <button class="small" onclick={() => { guildView.tab = 'stores'; game.wantTab = 'guild'; read(s.id); }}>Give gold</button>
        {#if officer}<button class="primary small" onclick={() => { buildIn(s.region); read(s.id); }}>Build there</button>{/if}
        <button class="link" onclick={() => read(s.id)} aria-label="Close">✕</button>
      </div>
    {/each}
  </div>
{/if}

<style>
  .calls { position: fixed; left: 50%; transform: translateX(-50%); top: 4.2rem; z-index: 55; width: min(460px, calc(100% - 1rem)); display: grid; gap: 0.4rem; }
  :global(body:has(.more-back)) .calls { display: none; }   /* not over the phone's "More" */
  .call { display: flex; flex-wrap: wrap; align-items: center; gap: 0.5rem; margin: 0; padding: 0.5rem 0.65rem; border-left: 4px solid var(--bad); box-shadow: 0 4px 18px rgba(0, 0, 0, 0.5); }
  .guild { border-left-color: var(--accent); }
  .guild > .grow { flex-basis: 100%; }
  .guild > .link { margin-left: auto; }
  .grow { flex: 1 1 12rem; min-width: 0; }
  .call button { display: inline-flex; align-items: center; justify-content: center; gap: 0.35rem; }
  .call .link { min-width: 2rem; min-height: 2rem; }
  @media (max-width: 860px) { .calls { top: 6.3rem; } .call button, .call .link { min-width: 2.6rem; min-height: 2.6rem; } }
</style>
