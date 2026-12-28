<script lang="ts">
  // The Guild page. v0.42.2: what waits for an answer stands on top, one line each; then the members, the lands and the settings side by side. Treasury,
  // diplomacy and the kingdom are pages of their own. The rare and costly steps lie in the closed last part and ask with their price and what follows.
  // A hero without a guild gets GuildFinder.
  import { onMount } from 'svelte';
  import Diplomacy from './Diplomacy.svelte';
  import Fold from './Fold.svelte';
  import GuildFinder from './GuildFinder.svelte';
  import GuildHall from './GuildHall.svelte';
  import GuildMembers from './GuildMembers.svelte';
  import GuildTreasury from './GuildTreasury.svelte';
  import KingdomPanel from './KingdomPanel.svelte';
  import LoadLine from './LoadLine.svelte';
  import OneLine from './OneLine.svelte';
  import Price from './Price.svelte';
  import ScreenHead from './ScreenHead.svelte';
  import Tabs from './Tabs.svelte';
  import Why from './Why.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { city, loadCity } from '../lib/city.svelte';
  import { diplo, loadDiplo } from '../lib/diplomacy.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { answerRequest, declareIndependence, disbandGuild, guild, guildSettings, guildView, joinKingdom, leaveGuild, loadGuild, RANK_NAMES, type GuildTab } from '../lib/guild.svelte';
  import { loadWars, wars } from '../lib/guildwar.svelte';
  import { __t, dateLocale, plural, trData } from '../lib/i18n/index.svelte';
  import { kingdom, loadKingdom } from '../lib/kingdom.svelte';
  import { num } from '../lib/num';
  import { screen } from '../lib/screen.svelte';
  import { settle, settlementsIn } from '../lib/settlement.svelte';
  import { loadSides, sideName, sideOf, sides } from '../lib/sides.svelte';
  import { countdown, phase, siege } from '../lib/siege.svelte';
  import { className, type ClassId } from '../lib/types';

  let { embedded = false }: { embedded?: boolean } = $props();

  onMount(() => {
    void loadGuild();
    if (!city.spots.length) void loadCity();
    void loadSides();
    void loadKingdom(); // the lines on top and the tabs name what waits for an answer
    void loadDiplo();
    void loadWars();
  });

  const c = $derived(game.me!.character);
  const mine = $derived(guild.mine);
  const g = $derived(mine?.guild ?? null);
  const rank = $derived(mine?.rank ?? 'member');
  const leads = $derived(rank === 'leader'), officer = $derived(leads || rank === 'officer');
  const lands = $derived(mine?.lands ?? []);
  const landName = (id: string) => game.regions.find((r) => r.id === id)?.name ?? id;
  const royal = $derived(!!kingdom.data?.reqs?.royal);
  const upkeep = $derived((settle.data?.settlements ?? []).reduce((a, x) => a + (g && x.guild_id === g.id ? x.soldiers : 0), 0) * (settle.data?.upkeep ?? 0));
  function map(land: string) { game.mapLand = land; game.mapOpen = true; game.wantTab = 'adventure'; }

  // What waits: heroes at the door first, then walls under attack, then what only the leader can answer.
  const requests = $derived(officer ? mine?.requests ?? [] : []);
  const hero = (r: { name: string; hero_name?: string }) => r.hero_name ?? r.name;
  interface Waits { key: string; bad?: boolean; title: string; sub?: string; tab?: GuildTab; land?: string }
  const sieges = $derived((siege.data?.sieges ?? []).filter((x) => x.status === 'pending' && g && (x.attacker === g.id || x.defender_ref === g.id)).map((x): Waits => ({
    key: `s${x.id}`, bad: x.attacker !== g!.id, land: x.region, title: x.attacker === g!.id ? __t('We besiege {0}', [landName(x.region)]) : __t('{0} besieges our land {1}', [x.attacker_name, landName(x.region)]),
    sub: phase(x) === 'warning' ? __t('assault opens in {0}', [countdown(x.starts_at)]) : __t('assault under way, {0} left', [countdown(x.ends_at)]) })));
  const letters = $derived.by((): Waits[] => {
    if (!leads || !g) return [];
    const out: Waits[] = (diplo.data?.offers_in ?? []).map((o) => ({ key: `o${o.id}`, tab: 'diplomacy', title: o.kind === 'alliance' ? __t('{0} offers an alliance for {1} days', [o.name, o.days]) : __t('{0} offers a pact for {1} days', [o.name, o.days]) }));
    for (const w of wars.data?.wars ?? []) {
      const foe = w.sides.find((x) => x.guild === (w.attacker === g.id ? w.defender : w.attacker))?.name ?? '';
      if (w.status === 'mobilising' && !w.my_joined) out.push({ key: `w${w.id}`, tab: 'diplomacy', bad: true, title: __t('An ally calls you to war'), sub: w.sides.filter((x) => x.guild === w.attacker || x.guild === w.defender).map((x) => x.name).join(' ⚔ ') });
      else if (w.status !== 'ended' && w.peace_from && w.peace_from !== g.id && (w.attacker === g.id || w.defender === g.id)) out.push({ key: `p${w.id}`, tab: 'diplomacy', title: __t('{0} offers peace', [foe]) });
    }
    if (royal && kingdom.data?.pledges?.length) out.push({ key: 'pledge', tab: 'hall', title: plural(kingdom.data.pledges.length, 'guild wants to serve your crown', 'guilds want to serve your crown') });
    return out;
  });
  const waits = $derived([...sieges, ...letters]);
  let allAsk = $state(false);

  const tabs = $derived([
    { id: 'guild' as const, label: 'Members', n: requests.length },
    { id: 'stores' as const, label: 'Treasury', n: 0 },
    { id: 'diplomacy' as const, label: 'Diplomacy', n: letters.filter((x) => x.tab === 'diplomacy').length },
    { id: 'hall' as const, label: 'Kingdom', n: royal && leads ? kingdom.data?.pledges?.length ?? 0 : 0 },
  ]);

  // v0.20.0: guilds of a kingdom, and independent ones.
  const side = $derived(g && !g.independent ? sideOf(g.side) : null);
  const strangers = $derived(side ? (mine?.members ?? []).filter((m) => m.side !== g!.side).length : 0);
  const rejoinLeft = $derived(mine?.rejoin_at ? Math.max(0, Math.ceil((new Date(mine.rejoin_at).getTime() - serverNow()) / 86400e3)) : 0);
  const crown = $derived(sideOf(c.side)?.kind === 'kingdom');
  const alone = $derived((mine?.members?.length ?? 0) < 2);

  let editing = $state(false), motto = $state(''), color = $state('#c9a14a'), open = $state(false);
  function startEdit() { if (g) { motto = g.motto; color = g.color; open = g.open; editing = true; } }
  async function saveEdit() { if (await guildSettings(motto, open, color)) editing = false; }

  async function breakAway() {
    const cost = mine?.independence_cost ?? 5000, from = sideName(g!.side);
    const ask = cost ? __t('Break away from {0} for {1} gold? The treasury pays first, then your purse.', [from, num(cost)]) : __t('Break away from {0}? It is free for you.', [from]);
    if (await confirm(`${ask} ${__t('Your guild then answers to no crown, takes heroes of every side and keeps all it earns in its lands. It can swear to a kingdom again after 7 days.')}`, { yes: 'Break away' })) void declareIndependence();
  }
  async function swear() { if (await confirm(`Swear ${g!.name} to ${sideName(c.side)} for 5,000 gold? Every member must belong to it.`, { yes: 'Swear' })) void joinKingdom(); }
  /** What else goes with the guild, as the end of the question: its lands and every building on them. */
  function ruin(): string {
    if (!lands.length) return '';
    const n = (settle.data?.settlements ?? []).filter((x) => x.guild_id === g!.id).length, names = lands.map((l) => trData(l.name)).join(', ');
    return ' ' + (n ? __t('Its lands are lost too ({0}), and with them {1}.', [names, plural(n, 'building', 'buildings')]) : __t('Its lands are lost too ({0}).', [names]));
  }
  async function leave() {
    if (await confirm(alone ? __t('You are the last member. Leaving disbands {0}: its treasury and everything in the storehouse are gone.', [g!.name]) + ruin() : `Leave ${g!.name}? What you gave stays with the guild. You can ask any guild again at once.`, { yes: 'Leave', danger: true })) void leaveGuild();
  }
  async function disband() {
    if (await confirm(__t('Disband {0} for good? Every member is let go. The treasury, everything in the storehouse and the founding fee are gone; gold set aside for open orders goes back to those who posted them.', [g!.name]) + ruin(), { yes: 'Disband', danger: true })) void disbandGuild();
  }
</script>

<div class="stack">
  {#if !mine}
    {#if !embedded}<ScreenHead title="Guild" art="scene-guild" />{/if}
    <div class="panel"><LoadLine of="my_guild" again={loadGuild}>Reading the guild rolls…</LoadLine></div>
  {:else if !g}
    <GuildFinder {mine} {embedded} />
  {:else}
    <ScreenHead title={`[${g.tag}] ${g.name}`} art={embedded ? null : 'scene-guild'}>
      {#snippet sub()}{#if g.motto}<div class="motto">“{g.motto}”</div>{/if}{RANK_NAMES[rank]} · {mine.members?.length ?? 0}/{mine.max_members} members{#if side}{' '}· {side.crest} {trData(side.name)}{:else if g.independent}{' '}· ⚖ independent{/if}{/snippet}
      {#snippet right()}{#if !screen.phone && g.treasury !== undefined}
        <dl><div><dt>Treasury</dt><dd><Price n={g.treasury} /></dd></div>{#if upkeep}<div><dt>Upkeep a day</dt><dd><Price n={upkeep} /></dd></div>{/if}<div><dt>Lands</dt><dd>{lands.length}</dd></div></dl>{/if}{/snippet}
    </ScreenHead>
    <Tabs label="Guild page" value={guildView.tab} onpick={(v) => (guildView.tab = v as typeof guildView.tab)} tabs={tabs.map((t) => ({ id: t.id, label: t.label, points: t.n || undefined }))} />

    {#if guildView.tab === 'stores'}
      <GuildTreasury {g} {mine} />
    {:else if guildView.tab === 'diplomacy'}
      <Diplomacy />
    {:else if guildView.tab === 'hall'}
      <GuildHall />
      <KingdomPanel />
    {:else}
      {#if screen.phone && requests.length}<h3>{plural(requests.length, 'hero asks to join', 'heroes ask to join')}</h3>{/if}
      {#each allAsk ? requests : requests.slice(0, 3) as r, i (r.id)}
        <OneLine tone="accent" title={screen.phone ? hero(r) : __t('{0} asks to join', [hero(r)])} sub={__t('level {0} {1}', [r.level, className(r.class as ClassId | null)])}>
          {#snippet act()}<button class:primary={!i} disabled={game.busy} aria-label={__t('Accept: {0}', [hero(r)])} onclick={() => answerRequest(r.id, true)}>Accept</button><button disabled={game.busy} aria-label={__t('Refuse: {0}', [hero(r)])} title="Refuse" onclick={() => answerRequest(r.id, false)}>{#if screen.phone}✕{:else}Refuse{/if}</button>{/snippet}
        </OneLine>
      {/each}
      {#if requests.length > 3}<button class="link small all" onclick={() => (allAsk = !allAsk)}>{allAsk ? 'Show the first 3' : __t('Show all {0} who ask', [requests.length])}</button>{/if}
      {#each waits as x (x.key)}
        <OneLine tone={x.bad ? 'bad' : 'accent'} title={x.title} sub={x.sub ?? ''}>
          {#snippet act()}{#if x.land}<button onclick={() => map(x.land!)}>Show on the map</button>{:else}<button onclick={() => (guildView.tab = x.tab!)}>Look at it</button>{/if}{/snippet}
        </OneLine>
      {/each}

      <div class="gw">
        <div class="cols">
          <GuildMembers {g} members={mine.members ?? []} {rank} />
          <div class="side">
            <section class="panel stack">
              <h3>Lands {#if lands.length}<span class="muted">{lands.length}</span>{/if}</h3>
              {#if lands.length}
                <ul>
                  {#each lands as l (l.id)}
                    {@const has = settlementsIn(l.id)}
                    <li><span class="grow"><strong>{trData(l.name)}</strong>{#if has.length}<span class="small muted">{has.map((x) => x.name).join(', ')}</span>{:else}<span class="small muted">Nothing is built here yet</span>{/if}</span>
                      <button class="small" aria-label={__t('Show on the map: {0}', [trData(l.name)])} onclick={() => map(l.id)}>Map</button></li>
                  {/each}
                </ul>
              {:else}
                <p class="muted">Your guild holds no land yet. Officers can declare a siege on a land from the World map.</p>
              {/if}
            </section>

            <section class="panel stack">
              <h3>Settings</h3>
              {#if editing}
                <label>Motto <input bind:value={motto} maxlength="140" /></label>
                <label class="in"><input type="color" bind:value={color} /> Banner colour</label>
                <label class="in"><input type="checkbox" bind:checked={open} /> Open: anyone can join without asking</label>
                <div class="row"><button class="primary" disabled={game.busy} onclick={saveEdit}>Save</button><button onclick={() => (editing = false)}>Cancel</button></div>
              {:else}
                <p>{g.open ? 'Open: anyone can join without asking.' : 'Whoever wants to join needs the yes of an officer.'}</p>
                <p class="small muted">{#if side}A guild of {trData(side.name)}: it takes only heroes of this side.{:else if g.independent}Independent: it answers to no crown and takes heroes of every side.{:else}No side yet: the guild takes its side when its leader chooses one.{/if}{' '}Founded on {new Date(g.created_at).toLocaleDateString(dateLocale(), { day: 'numeric', month: 'long', year: 'numeric' })}.</p>
                {#if strangers}<p class="small bad">Members who belong to another side: {strangers}</p>{/if}
                {#if officer}<div class="row"><button onclick={startEdit}>Change motto, colour and joining</button></div>{/if}
              {/if}
            </section>

            <Fold id="guild-rare" title={leads ? __t('Independence, leaving, disbanding') : __t('Leave the guild')}>
              {#if leads && g.side}
                {#if !g.independent && royal}<p class="small muted">Your guild wears the crown: it cannot break away from its own kingdom.</p>
                {:else if !g.independent}
                  <div class="rare"><p>An independent guild answers to no crown, takes heroes of every side and keeps all its land income.</p>
                    <span class="row"><button disabled={game.busy} onclick={breakAway}>Declare independence</button> {#if mine.independence_cost === 0}<span class="muted">free</span>{:else}<Price n={mine.independence_cost ?? 5000} />{/if}</span></div>
                {:else if crown}
                  <div class="rare"><p>A guild of a kingdom fights under its banner. Every member must belong to {sideName(c.side)}.</p>
                    <Why text={rejoinLeft ? __t('Possible again in {0}', [plural(rejoinLeft, 'day', 'days')]) : null}>{#snippet children(by)}<span class="row"><button disabled={game.busy || rejoinLeft > 0} aria-describedby={by} onclick={swear}>{sides.list.find((x) => x.id === c.side)?.crest ?? '⚑'} Swear to {sideName(c.side)}</button> <Price n={5000} /></span>{/snippet}</Why></div>
                {/if}
              {/if}
              <div class="rare">
                {#if leads && !alone}<p class="small muted">To leave, make someone else leader first, or disband the guild.</p>
                {:else}<div class="row"><button disabled={game.busy} onclick={leave}>Leave guild</button></div>{/if}
                {#if leads}<div class="row"><button class="danger" disabled={game.busy} onclick={disband}>Disband the guild</button></div>{/if}
              </div>
            </Fold>
          </div>
        </div>
      </div>
    {/if}
  {/if}
</div>

<style>
  h3, p, ul, dl, dd { margin: 0; }
  .stack > :global(* + *) { margin-top: var(--s-3); }
  .panel.stack > :global(* + *) { margin-top: var(--s-2); }
  h3 .muted { font-weight: 400; }
  .motto { font-style: italic; }
  dl { display: flex; gap: var(--s-5); text-align: right; }
  dt { font-size: var(--fs-1); color: var(--muted); }
  dd { font-size: var(--fs-5); font-weight: 600; font-variant-numeric: tabular-nums; }
  .all { justify-self: start; }
  .gw { container-type: inline-size; }
  .cols, .side { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-4); align-items: start; }
  @container (min-width: 700px) { .cols { grid-template-columns: minmax(0, 1.9fr) minmax(0, 1fr); } }
  ul { padding: 0; list-style: none; }
  li { display: flex; align-items: center; gap: var(--s-2); padding: var(--s-2) 0; border-top: 1px solid var(--line); }
  li:first-child { border-top: 0; padding-top: 0; }
  .grow { flex: 1; display: grid; min-width: 0; overflow-wrap: anywhere; }
  li button { min-height: var(--h-2); }
  label { display: grid; gap: var(--s-1); }
  label.in { display: flex; align-items: center; gap: var(--s-2); }
  .rare { display: grid; gap: var(--s-2); justify-items: start; padding-bottom: var(--s-3); }
  .rare + .rare { padding-top: var(--s-3); border-top: 1px solid var(--line); }
  .bad { color: var(--bad-text); }
  button.danger { border-color: var(--bad); color: var(--bad-text); }
  @media (pointer: coarse) { li button { min-height: var(--h-3); } }
</style>
