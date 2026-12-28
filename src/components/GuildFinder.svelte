<script lang="ts">
  // v0.42.2: the Guild page of a hero without a guild: who invites them, whom they asked, and every guild with the day somebody was there last.
  // Asking and joining work from everywhere; a guild is founded at a Guild hall, and the way there is one tap.
  import { onMount } from 'svelte';
  import Fold from './Fold.svelte';
  import Info from './Info.svelte';
  import LoadLine from './LoadLine.svelte';
  import OneLine from './OneLine.svelte';
  import Price from './Price.svelte';
  import ScreenHead from './ScreenHead.svelte';
  import Why from './Why.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { askToJoin, foundGuild, guild, loadGuildList, withdrawRequest, type GuildListing, type MyGuild } from '../lib/guild.svelte';
  import { goldShort, heldBy } from '../lib/held';
  import { __t, dateLocale, fmtDur, plural, trData } from '../lib/i18n/index.svelte';
  import { guildColors } from '../lib/ink';
  import { daysSince, quietFor } from '../lib/lastseen';
  import { atTarget, goTo, nearestSpot, secondsTo } from '../lib/nextstep.svelte';
  import { num } from '../lib/num';
  import { sideName, sideOf } from '../lib/sides.svelte';
  import { answerGuild } from '../lib/social.svelte';

  let { mine, embedded = false }: { mine: MyGuild; embedded?: boolean } = $props();
  onMount(() => void loadGuildList(''));

  const c = $derived(game.me!.character);
  const hall = $derived(nearestSpot((s) => s.kind === 'guild'));   // here, or else the nearest by road
  const way = $derived(hall ? { zone: hall.city, spot: hall.id } : undefined);
  const atHall = $derived(!!way && atTarget(way) && !c.action);
  const hallCity = $derived(trData(game.zones.find((z) => z.id === hall?.city)?.name ?? 'Hearthmoor'));

  // founding
  let name = $state(''), tag = $state(''), motto = $state(''), form = $state(false);
  const lacks = $derived(c.level < mine.found_level ? __t('You need level {0}.', [mine.found_level]) : goldShort(mine.found_cost));
  async function found(e: SubmitEvent) {
    e.preventDefault();
    if (!await confirm(`Found ${name.trim()} [${tag.trim().toUpperCase()}] for ${num(mine.found_cost)} gold?`)) return;
    if (await foundGuild(name.trim(), tag.trim(), motto.trim())) { name = tag = motto = ''; form = false; }
  }

  // the list
  let search = $state('');
  let timer: ReturnType<typeof setTimeout> | undefined;
  function onSearch() { clearTimeout(timer); timer = setTimeout(() => void loadGuildList(search.trim()), 300); }
  const takesMe = (l: GuildListing) => !!l.independent || !l.side || l.side === c.side;
  const open = $derived(guild.list.filter(takesMe)), others = $derived(guild.list.filter((l) => !takesMe(l)));
  const asked = (id: string) => mine.my_requests.some((r) => r.guild_id === id);
  const why = (l: GuildListing) => (l.members >= l.max_members ? __t('No place is free.')
    : !l.open && mine.my_requests.length >= 3 ? __t('You asked three guilds already: withdraw a request first.') : null);
  function seen(l: GuildListing): string {
    const q = quietFor(daysSince(l.seen, serverNow()));
    switch (q.is) {
      case 'today': return __t('Somebody was here today');
      case 'week': return __t('Somebody was here this week');
      case 'weeks': return __t('Quiet for {0}', [plural(q.n, 'week', 'weeks')]);
      case 'months': return __t('Quiet for {0}', [plural(q.n, 'month', 'months')]);
      default: return __t('Quiet for a long time');
    }
  }
  const alive = (l: GuildListing) => (daysSince(l.seen, serverNow()) ?? 99) < 7;
  const until = (iso?: string) => (iso ? new Date(iso).toLocaleDateString(dateLocale(), { day: 'numeric', month: 'long' }) : '');
</script>

{#snippet row(l: GuildListing, mineToo: boolean)}
  <li style={guildColors(l.color)}>
    <span class="tag">{l.tag}</span>
    <div class="w">
      <p><strong>{l.name}</strong>{' '}<span class="muted small">{#if l.independent}⚖ independent{:else if l.side}{sideOf(l.side)?.crest ?? ''} {sideName(l.side)}{/if}</span></p>
      {#if l.motto}<p class="small"><em>“{l.motto}”</em></p>{/if}
      <p class="small muted">{l.members}/{l.max_members} members · led by {l.leader_name ?? l.leader ?? '—'} · average level {l.avg_level ?? '—'}{#if l.lands.length}{' '}· holds {l.lands.map((x) => trData(x)).join(', ')}{/if}</p>
      <p class="small" class:good={alive(l)} class:muted={!alive(l)}>{seen(l)}</p>
    </div>
    {#if mineToo}
      <div class="go">
        {#if asked(l.id)}<span class="small muted">You asked</span>
        {:else}<Why text={why(l)} end>{#snippet children(by)}<button disabled={game.busy || !!why(l)} aria-describedby={by} aria-label={__t(l.open ? 'Join {0}' : 'Ask to join {0}', [l.name])} onclick={() => askToJoin(l)}>{l.open ? 'Join' : 'Ask to join'}</button>{/snippet}</Why>{/if}
      </div>
    {/if}
  </li>
{/snippet}

{#snippet founding()}
  <section class="panel stack">
    <h3>A guild of your own</h3>
    {#if !atHall}
      <p>You found a guild at a Guild hall. It costs {num(mine.found_cost)} gold and needs level {mine.found_level}.</p>
      {#if way}<Why text={heldBy()}>{#snippet children(by)}<button disabled={game.busy || !!heldBy()} aria-describedby={by} onclick={() => goTo(way!)}>🚶 To the Guild hall in {hallCity}{secondsTo(way!) ? ` · ${fmtDur(secondsTo(way!) ?? 0)}` : ''}</button>{/snippet}</Why>{/if}
    {:else if form}
      <form class="stack" onsubmit={found}>
        <label>Name <input bind:value={name} maxlength="24" placeholder="Guild name (3-24 letters)" required /></label>
        <label>Tag <input bind:value={tag} maxlength="4" placeholder="Tag (2-4 letters or numbers)" required style="text-transform:uppercase" /></label>
        <label>Motto <input bind:value={motto} maxlength="140" placeholder="Motto (optional)" /></label>
        <p class="small muted">Names must be written in English (Latin letters A-Z). You become its leader.</p>
        <Why text={lacks}>{#snippet children(by)}<span class="row"><button class:primary={!mine.invites?.length} type="submit" disabled={game.busy || !!lacks} aria-describedby={by}>Found the guild</button> <Price n={mine.found_cost} short={c.gold < mine.found_cost} /> <button type="button" onclick={() => (form = false)}>Cancel</button></span>{/snippet}</Why>
      </form>
    {:else}
      <p>You are at the {hall?.name ?? 'Guild hall'}. Odile Varn has the rolls open.</p>
      <Why text={lacks}>{#snippet children(by)}<span class="row"><button class:primary={!mine.invites?.length} disabled={!!lacks} aria-describedby={by} onclick={() => (form = true)}>Found a guild</button> <Price n={mine.found_cost} short={c.gold < mine.found_cost} /></span>{/snippet}</Why>
    {/if}
  </section>
{/snippet}

{#if !embedded}
  <ScreenHead title="Guild" art="scene-guild">
    {#snippet info()}<Info>Guilds are companies of adventurers. Members share a guild chat and a storehouse, besiege the lands of the valley, hold them, and raise farms, mines, castles and whole cities in them. An officer who stands where you stand can also invite you: the invite comes to this page, and you can answer it from anywhere.</Info>{/snippet}
    {#snippet sub()}{#if c.side}You can ask any guild to take you, from wherever you are.{:else}Companies of heroes who share a chat, a storehouse and lands.{/if}{/snippet}
  </ScreenHead>
{/if}
{#each mine.invites ?? [] as i, n (i.guild_id)}
  <OneLine tone="accent" whole title={__t('{0} invites you', [i.name])} sub={`${plural(i.members, 'member', 'members')} · ${__t('from {0}', [i.hero_name ?? i.by])}${i.motto ? ` · “${i.motto}”` : ''}`}>
    {#snippet act()}<button class:primary={!n} disabled={game.busy} aria-label={__t('Join {0}', [i.name])} onclick={() => answerGuild(i, true)}>Join</button><button disabled={game.busy} onclick={() => answerGuild(i, false)}>No thanks</button>{/snippet}
  </OneLine>
{/each}
{#each mine.my_requests as r (r.guild_id)}
  <OneLine title={__t('You asked {0}', [r.name])} sub={r.until ? __t('waiting for an officer, until {0}', [until(r.until)]) : __t('waiting for an officer')}>
    {#snippet act()}<button disabled={game.busy} onclick={() => withdrawRequest(r.guild_id)}>Withdraw</button>{/snippet}
  </OneLine>
{/each}

{#if atHall}{@render founding()}{/if}
<section class="panel stack">
  <div class="spread">
    <h3>Guilds of the valley</h3>
    <input class="find" bind:value={search} oninput={onSearch} placeholder="Search" aria-label="Search for a guild" />
  </div>
  {#if !guild.listed}<LoadLine of="guild_list" again={() => loadGuildList(search.trim())} />
  {:else if !guild.list.length}<p class="muted">{search ? 'No guild by that name.' : 'No guilds yet. Be the first to found one.'}</p>
  {:else}
    {#if !open.length}<p class="muted">{c.side ? 'None of them takes heroes of your side yet.' : 'First you choose a side. Then you can ask any guild of it.'}</p>{/if}
    <ul>{#each open as l (l.id)}{@render row(l, true)}{/each}</ul>
    {#if others.length}<Fold id="guilds-other" title={c.side ? __t('Guilds of other sides') : __t('Guilds of every side')} note={String(others.length)} plain><ul>{#each others as l (l.id)}{@render row(l, false)}{/each}</ul></Fold>{/if}
  {/if}
</section>
{#if !atHall}{@render founding()}{/if}

<style>
  p, h3, ul { margin: 0; }
  .panel.stack > :global(* + *) { margin-top: var(--s-2); }
  ul { padding: 0; list-style: none; }
  li { display: grid; grid-template-columns: 3.4rem minmax(0, 1fr) auto; gap: var(--s-1) var(--s-3); align-items: start; padding: var(--s-3) 0; border-top: 1px solid var(--line); }
  li:first-child { border-top: 0; }
  .w { display: grid; gap: 2px; min-width: 0; overflow-wrap: anywhere; }
  .go { align-self: center; max-width: 13rem; }
  .tag { justify-self: start; font-size: var(--fs-1); font-weight: 700; letter-spacing: 0.05em; padding: 0.1rem 0.4rem; border-radius: var(--r-1); background: var(--gc, var(--accent)); color: var(--gi, #14110a); }
  .spread { flex-wrap: wrap; }
  .find { flex: 0 1 11rem; min-width: 7rem; }
  label { display: grid; gap: var(--s-1); }
  @media (max-width: 860px) {
    li { grid-template-columns: auto minmax(0, 1fr); }
    .go { grid-column: 1 / -1; max-width: none; }
    .go :global(button) { min-height: var(--h-4); }
  }
</style>
