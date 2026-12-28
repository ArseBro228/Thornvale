<script lang="ts">
  // v0.32.8: the Diplomacy part of the Guild page: our alliance, pacts, offers, and every other guild with our relation.
  import { num } from '../lib/num';
  import { guildColors } from '../lib/ink';
  import Info from './Info.svelte';
  import { onMount } from 'svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game } from '../lib/game.svelte';
  import { sideOf, sideName } from '../lib/sides.svelte';
  import { answer, cancelOffer, diplo, left, leaveAlliance, loadDiplo, offer, renameAlliance, type DiploGuild } from '../lib/diplomacy.svelte';
  import {
    declareWar, loadLadder, loadWars, starText, warCost, warQuote, wars,
    type GuildWar, type Ladder, type WarQuote,
  } from '../lib/guildwar.svelte';
  import WarCard from './WarCard.svelte';
  import { __t, dateLocale } from '../lib/i18n/index.svelte';
  import { showLadder } from '../lib/ladders.svelte';
  import { errText } from '../lib/logtext.svelte';

  onMount(() => {
    void loadDiplo();
    void loadWars();
  });

  const d = $derived(diplo.data);
  const leader = $derived(d?.rank === 'leader');
  const al = $derived(d?.alliance ?? null);
  const me = $derived(al?.members.find((m) => m.id === d?.guild) ?? null);
  const isHead = $derived(!!al && (al.founder && al.members.some((m) => m.id === al.founder) ? al.founder : al.members[0]?.id) === d?.guild);
  const sentTo = (id: string, kind: string) => d?.offers_out?.some((o) => o.guild === id && o.kind === kind) ?? false;

  let search = $state('');
  let showAll = $state(false);
  const list = $derived(
    (d?.guilds ?? []).filter((x) => !search.trim() || `${x.name} ${x.tag}`.toLowerCase().includes(search.trim().toLowerCase())),
  );
  const shown = $derived(showAll || search.trim() ? list : list.slice(0, 8));

  let allyDays = $state(7);
  let pactDays = $state(3);

  let naming = $state(false);
  let aname = $state('');
  let acolor = $state('#4a7fc9');
  function startName() {
    if (!al) return;
    aname = al.name;
    acolor = al.color;
    naming = true;
  }
  async function saveName() {
    if ((await renameAlliance(aname.trim(), acolor)) !== null) naming = false;
  }

  const REL: Record<string, string> = { allied: 'Allied', pact: 'Pact', neutral: 'Neutral', war: 'At war', truce: 'Truce' };

  // v0.32.9: wars
  const w = $derived(wars.data);
  const live = $derived((w?.wars ?? []).filter((x) => x.status !== 'ended'));
  const past = $derived((w?.wars ?? []).filter((x) => x.status === 'ended'));
  // One gold button on the page: the first war that waits for our word, else the first offer.
  const golden = $derived(leader ? live.find((x) => (x.status === 'mobilising' && !x.my_joined) || (x.peace_from && x.peace_from !== d?.guild && (x.attacker === d?.guild || x.defender === d?.guild)))?.id : undefined);
  const day = (iso: string) => new Date(iso).toLocaleString(dateLocale(), { day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit' });
  const gname = (war: GuildWar, id: string) => {
    const s = war.sides.find((x) => x.guild === id);
    return s ? `${s.name} [${s.tag}]` : '?';
  };
  const RESULT: Record<string, string> = {
    peace: 'ended in peace', time: 'ran its 7 days', called_off: 'was called off', unpaid: 'ended: the attacker could not pay',
    enforced: 'ended with terms enforced',
  };
  const winnerOf = (war: GuildWar) => (war.winner ? gname(war, war.winner === 'a' ? war.attacker : war.defender) : null);

  // v0.33.1: the guild ladder (Glory and stars)
  let ladder = $state<Ladder | null>(null);
  let ladderOpen = $state(false);
  async function toggleLadder() {
    ladderOpen = !ladderOpen;
    if (ladderOpen) ladder = await loadLadder();
  }

  let warOn = $state<string | null>(null);
  let quote = $state<WarQuote | null>(null);
  let claims = $state<string[]>([]);
  let hours = $state(3);
  let breakPact = $state(false);
  async function openWar(x: DiploGuild) {
    if (warOn === x.id) {
      warOn = null;
      return;
    }
    warOn = x.id;
    quote = null;
    claims = [];
    hours = w?.min_hours ?? 3;
    breakPact = false;
    quote = await warQuote(x.id);
  }
  function toggleClaim(id: string) {
    if (claims.includes(id)) claims = claims.filter((c) => c !== id);
    else if (claims.length < (quote?.max_claims ?? w?.max_claims ?? 3)) claims = [...claims, id];
  }
  const cost = $derived(quote ? warCost(quote, claims) : 0);
  async function declare(x: DiploGuild) {
    if (!quote || !claims.length) return;
    const msg = `Declare war on ${x.name} [${x.tag}]? It costs ${num(cost)} gold from the treasury and opens in ${hours} hours.` +
      __t(' While it is open it takes {0} gold a day from the treasury, for at most {1} days.', [num(w?.upkeep ?? 300), w?.days ?? 7]) +
      (quote.pact ? ' This breaks your pact: Standing -25 and you are marked Oathbreaker.' : '');
    if (!(await confirm(msg))) return;
    if ((await declareWar(x.id, claims, hours, breakPact)) !== null) warOn = null;
  }
  async function ally(x: DiploGuild) {
    if (await confirm(`Offer ${x.name} [${x.tag}] an alliance for ${allyDays} days?`)) void offer(x, 'alliance', allyDays);
  }
  async function pact(x: DiploGuild) {
    if (await confirm(`Offer ${x.name} [${x.tag}] a pact for ${pactDays} days? Neither guild can declare war on the other while it lasts.`)) void offer(x, 'pact', pactDays);
  }
</script>

{#if d?.guild}
  <div class="panel stack">
    <div class="spread">
      <h3>Diplomacy<Info>Every guild is your ally, under a pact with you, neutral, at war with you or in a truce. Allies stand together; a pact means no war between you while it lasts. A guild's lands can only be besieged in a war that claims them. Only the guild leader makes or answers offers; offers last a day.</Info></h3>
      <span class="small">
        <span title="Glory comes from sieges and wars won. Stars at 10, 30, 75, 150 and 300 Glory; it fades 10% a month.">{#if d.stars}<span class="stars">{starText(d.stars)}</span>{/if} Glory <strong>{d.glory ?? 0}</strong></span>
        · <span title="Standing goes up with kept pacts and alliances, and down for broken word. Low Standing will make wars dearer.">Standing <strong>{d.standing}</strong>/100</span>
      </span>
    </div>


    {#if w?.oathbreaker_until}<p class="small bad">⚠ Oathbreaker until {day(w.oathbreaker_until)}: we broke a pact.</p>{/if}
    {#if w?.alliance_ban_until}<p class="small bad">⚠ We left our allies mid-war: no alliance until {day(w.alliance_ban_until)}.</p>{/if}

    {#if live.length}
      <div class="stack">
        <h4>Wars</h4>
        {#each live as war (war.id)}
          <WarCard {war} guild={d.guild} {leader} ws={w} gold={war.id === golden} />
        {/each}
      </div>
    {/if}
    {#if past.length || w?.truces?.length}
      <div class="small muted">
        {#each past as war (war.id)}
          <div>
            {gname(war, war.attacker)} ⚔ {gname(war, war.defender)}: {RESULT[war.result ?? ''] ?? 'ended'}
            · {war.score_a ?? 0} to {war.score_d ?? 0} {#if winnerOf(war)}· won by {winnerOf(war)}{:else if war.result !== 'called_off'}· a draw{/if}
          </div>
        {/each}
        {#each w?.truces ?? [] as t (t.guild)}<div>🏳 Truce with [{t.tag}] {t.name}: {left(t.until)} left</div>{/each}
      </div>
    {/if}

    <div class="stack">
      <div class="row"><button class="link small" aria-expanded={ladderOpen} onclick={toggleLadder}>{ladderOpen ? 'Hide the guild ladder' : 'Guild ladder: Glory and war records'}</button>
        <button class="link small" onclick={() => showLadder('guilds')}>All ladders: the Hall of Names</button></div>
      {#if ladderOpen}
        {#if !ladder}
          <span class="small muted">Loading…</span>
        {:else if !ladder.guilds.length}
          <span class="small muted">No guild has won Glory yet.</span>
        {:else}
          <table class="ladder small">
            <thead><tr><th>#</th><th>Guild</th><th>Glory</th><th title="Wars won and lost">Wars</th><th title="Sieges won and held">Sieges</th><th title="Pacts kept and broken">Pacts</th><th>Standing</th></tr></thead>
            <tbody>
              {#each ladder.guilds as x, i (x.id)}
                <tr class:mine={x.id === ladder.me} style={guildColors(x.color)}>
                  <td>{i + 1}</td>
                  <td><span class="tag" class:charter={x.charter}>{x.tag}</span> {#if x.banner}<span title="War banner">⚑</span>{' '}{/if}{x.name} <span class="stars">{starText(x.stars)}</span></td>
                  <td>{x.glory}</td>
                  <td>{x.wars_won}/{x.wars_lost}</td>
                  <td>{x.sieges_won}/{x.sieges_held}</td>
                  <td>{x.pacts_kept}/{x.pacts_broken}</td>
                  <td>{x.standing}</td>
                </tr>
              {/each}
            </tbody>
          </table>
        {/if}
      {/if}
    </div>

    {#if d.offers_in?.length}
      <div class="stack">
        <h4>Offers to us</h4>
        {#each d.offers_in as o, i (o.id)}
          <div class="item" style={guildColors(o.color)}>
            <div class="grow small">
              <span class="tag">{o.tag}</span> <strong>{o.name}</strong>
              offers {o.kind === 'alliance' ? `an alliance for ${o.days} days` : `a pact for ${o.days} days`}
              <span class="muted">· Standing {o.standing} · {left(o.expires_at)} left to answer</span>
            </div>
            {#if leader}
              <button class="small" class:primary={golden === undefined && !i} disabled={game.busy} aria-label={__t('Accept: {0}', [o.name])} onclick={() => answer(o, true)}>Accept</button>
              <button class="small" disabled={game.busy} aria-label={__t('Refuse: {0}', [o.name])} onclick={() => answer(o, false)}>Refuse</button>
            {/if}
          </div>
        {/each}
      </div>
    {/if}

    {#if al}
      <div class="stack ally" style="--ac:{al.color}">
        <div class="spread">
          <h4>{al.name}</h4>
          <span class="small muted">ends in {left(al.ends_at)} · {al.members.length}/{d.alliance_max} guilds</span>
        </div>
        {#each al.members as m (m.id)}
          <div class="small" style={guildColors(m.color)}>
            <span class="tag">{m.tag}</span> {m.name}
            <span class="muted">· {#if m.independent}⚖ independent{:else if m.side}{sideOf(m.side)?.crest ?? ''} {sideName(m.side)}{/if} · Standing {m.standing}</span>
            {#if m.leaving_at}<span class="warn"> · leaves in {left(m.leaving_at)}</span>{/if}
          </div>
        {/each}
        {#if leader}
          {#if naming}
            <div class="row small">
              <input bind:value={aname} maxlength="40" placeholder="Alliance name (English letters)" aria-label="Alliance name" />
              <input type="color" bind:value={acolor} aria-label="Alliance colour" />
              <button class="small" disabled={game.busy} onclick={saveName}>Save</button>
              <button class="small" onclick={() => (naming = false)}>Cancel</button>
            </div>
          {/if}
          <div class="row">
            {#if isHead && !naming}<button class="small" onclick={startName}>Name and colour</button>{/if}
            {#if me?.leaving_at}
              <button class="small" disabled={game.busy} onclick={() => leaveAlliance(true)}>Stay in the alliance</button>
            {:else}
              <button class="small danger" disabled={game.busy}
                onclick={async () => { if (await confirm(`Leave the ${al.name}? You leave in ${d.leave_hours} hours and can change your mind until then.`, { yes: 'Leave', danger: true })) void leaveAlliance(); }}>Leave alliance</button>
            {/if}
          </div>
        {/if}
      </div>
    {/if}

    {#if d.pacts?.length}
      <div class="stack">
        <h4>Pacts</h4>
        {#each d.pacts as p (p.guild)}
          <div class="small" style={guildColors(p.color)}><span class="tag">{p.tag}</span> {p.name} <span class="muted">· ends in {left(p.ends_at)}</span></div>
        {/each}
      </div>
    {/if}

    {#if d.offers_out?.length}
      <div class="stack">
        <h4>Our offers</h4>
        {#each d.offers_out as o (o.id)}
          <div class="item" style={guildColors(o.color)}>
            <div class="grow small">
              {o.kind === 'alliance' ? `Alliance for ${o.days} days` : `Pact for ${o.days} days`} to <span class="tag">{o.tag}</span> {o.name}
              <span class="muted">· waiting, {left(o.expires_at)} left</span>
            </div>
            {#if leader}<button class="small" disabled={game.busy} onclick={() => cancelOffer(o)}>Withdraw</button>{/if}
          </div>
        {/each}
      </div>
    {/if}

    <div class="stack">
      <div class="spread">
        <h4>Other guilds</h4>
        <input bind:value={search} placeholder="Search" aria-label="Search for a guild" style="max-width:10rem" />
      </div>
      {#if leader}
        <div class="row small">
          <label>Alliance for <select bind:value={allyDays}><option value={7}>7 days</option><option value={14}>14 days</option></select></label>
          <label>Pact for <select bind:value={pactDays}><option value={3}>3 days</option><option value={7}>7 days</option></select></label>
        </div>
      {/if}
      {#if leader && list.some((x) => x.same_crown)}<p class="small muted">Guilds of one kingdom cannot go to war with each other.</p>{/if}
      {#if !list.length}<p class="small muted">{search ? 'No guild by that name.' : 'No other guilds yet.'}</p>{/if}
      {#each shown as x (x.id)}
        <div class="item" style={guildColors(x.color)}>
          <div class="grow">
            <div><span class="tag">{x.tag}</span> <strong>{x.name}</strong>{#if x.stars}{' '}<span class="stars" title="Guild stars">{starText(x.stars)}</span>{/if} <span class="rel {x.relation}">{REL[x.relation] ?? x.relation}</span></div>
            <div class="muted small">
              {#if x.independent}⚖ independent{:else if x.side}{sideOf(x.side)?.crest ?? ''} {sideName(x.side)}{/if}
              · members: {x.members} · lands: {x.lands} · Standing {x.standing} {#if x.alliance}· {x.alliance}{/if}
            </div>
          </div>
          {#if leader && x.relation !== 'allied' && x.relation !== 'war'}
            {#if x.front_clash}<span class="small muted">Your kingdoms are at war on a front</span>
            {:else if !sentTo(x.id, 'alliance')}<button class="small" disabled={game.busy} aria-label={__t('Offer an alliance: {0}', [x.name])} onclick={() => ally(x)}>Alliance</button>{/if}
            {#if !sentTo(x.id, 'pact')}<button class="small" disabled={game.busy} aria-label={__t('Offer a pact: {0}', [x.name])} onclick={() => pact(x)}>Pact</button>{/if}
            {#if sentTo(x.id, 'alliance') || sentTo(x.id, 'pact')}<span class="small muted">Offer sent</span>{/if}
            {#if x.lands > 0 && x.relation !== 'truce' && !x.same_crown}
              <button class="small danger" disabled={game.busy} aria-expanded={warOn === x.id} aria-label={__t('Declare war: {0}', [x.name])} onclick={() => openWar(x)}>War…</button>
            {/if}
          {/if}
        </div>
        {#if warOn === x.id}
          <div class="declare stack small">
            {#if !quote}
              <span class="muted">Loading…</span>
            {:else if quote.blocked}
              <span class="bad">{errText({ message: quote.blocked.x ?? 'You cannot declare war on them now', details: JSON.stringify(quote.blocked) })}</span>
            {:else}
              <div>Claim 1 to {quote.max_claims ?? w?.max_claims ?? 3} of their lands. Only claimed lands can be besieged in this war.</div>
              {#each quote.lands as l (l.id)}
                <label><input type="checkbox" checked={claims.includes(l.id)} onchange={() => toggleClaim(l.id)} /> {l.name} <span class="muted">· level {l.min_level} · grade {l.tier} · {num(l.cost)} gold</span></label>
              {/each}
              <label>Opens in
                <input type="number" min={w?.min_hours ?? 3} max={w?.max_hours ?? 48} bind:value={hours} style="width:4.5rem" /> hours
                <span class="muted">({w?.min_hours ?? 3} to {w?.max_hours ?? 48})</span>
              </label>
              <div class="muted">
                {quote.base} gold to declare + claims
                {#if quote.outnumber_x > 1} · ×{quote.outnumber_x} you outnumber them ({quote.a_heroes} heroes to {quote.d_heroes}){/if}
                {#if quote.standing_x > 1} · ×{quote.standing_x} low Standing{/if}
                {#if quote.front_x < 1} · ×{quote.front_x} your kingdoms fight on a front{/if}
                {#if (quote.chest_x ?? 1) < 1} · ×{quote.chest_x} War chest{/if}
                · upkeep {w?.upkeep ?? 300} gold a day · lasts at most {w?.days ?? 7} days
              </div>
              {#if quote.pact}
                <label class="bad"><input type="checkbox" bind:checked={breakPact} /> Break our pact with them (Standing -25, Oathbreaker)</label>
              {/if}
              <div class="row">
                <strong>Cost: {num(cost)} gold</strong> <span class="muted">· treasury {num(quote.treasury)}</span>
                <button class="small danger" disabled={game.busy || !claims.length || cost > quote.treasury || (quote.pact && !breakPact)}
                  onclick={() => declare(x)}>Declare war</button>
              </div>
            {/if}
          </div>
        {/if}
      {/each}
      {#if !showAll && !search.trim() && list.length > shown.length}
        <button class="link small" onclick={() => (showAll = true)}>Show all {list.length} guilds</button>
      {/if}
    </div>
  </div>
{/if}

<style>
  .item { display: flex; align-items: center; gap: 0.5rem; padding: 0.45rem 0; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .grow { flex: 1 1 15rem; min-width: 0; overflow-wrap: anywhere; }
  .tag {
    display: inline-block; font-size: max(0.75rem, var(--fs-min)); font-weight: 700; letter-spacing: 0.05em; padding: 0.05rem 0.35rem;
    border-radius: 4px; background: var(--gc, var(--accent)); color: var(--gi, #14110a); vertical-align: middle;
  }
  h4 { margin: 0; }
  .ally { border-left: 4px solid var(--ac, var(--accent)); padding-left: 0.6rem; }
  .rel { font-size: max(0.75rem, var(--fs-min)); padding: 0.05rem 0.4rem; border-radius: 999px; border: 1px solid var(--line); }
  .rel.allied { border-color: var(--good); color: var(--good); }
  .rel.pact { border-color: var(--accent); color: var(--accent); }
  .rel.neutral { color: var(--muted, inherit); }
  .rel.war { border-color: var(--bad); color: var(--bad-text); }
  .rel.truce { color: var(--accent); }
  .stars { color: var(--accent); letter-spacing: 0.05em; }
  .ladder { width: 100%; border-collapse: collapse; }
  .ladder th, .ladder td { text-align: left; padding: 0.25rem 0.3rem; border-top: 1px solid var(--line); }
  .ladder tr.mine td { font-weight: 700; }
  .tag.charter { outline: 2px solid #e8c25a; outline-offset: 1px; }
  .ladder { display: block; overflow-x: auto; }
  .declare { padding: 0.5rem 0.6rem; border: 1px dashed var(--bad); border-radius: 6px; }
  .bad { color: var(--bad-text); }
  .warn { color: var(--accent); }
  button.small { min-height: var(--h-2); padding: 0.3rem 0.6rem; font-size: var(--fs-2); }
  @media (pointer: coarse) { button.small { min-height: var(--h-3); } .declare label { min-height: var(--h-3); } }
  .row .link { margin-right: var(--s-2); }
  button.danger { border-color: var(--bad); color: var(--bad-text); }
  label { display: flex; gap: 0.4rem; align-items: center; }
  input { min-width: 0; }
</style>
