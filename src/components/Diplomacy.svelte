<script lang="ts">
  // v0.32.8: the Diplomacy part of the Guild page: our alliance, pacts, offers, and every other guild with our relation.
  import { onMount } from 'svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game } from '../lib/game.svelte';
  import { sideOf, sideName } from '../lib/sides.svelte';
  import { answer, cancelOffer, diplo, left, leaveAlliance, loadDiplo, offer, renameAlliance, type DiploGuild } from '../lib/diplomacy.svelte';

  onMount(() => void loadDiplo());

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

  const REL: Record<string, string> = { allied: 'Allied', pact: 'Pact', neutral: 'Neutral' };
  async function ally(x: DiploGuild) {
    if (await confirm(`Offer ${x.name} [${x.tag}] an alliance for ${allyDays} days?`)) void offer(x, 'alliance', allyDays);
  }
  async function pact(x: DiploGuild) {
    if (await confirm(`Offer ${x.name} [${x.tag}] a pact for ${pactDays} days? Neither guild can declare war on the other while it lasts.`)) void offer(x, 'pact', pactDays);
  }
</script>

{#if diplo.missing}
  <!-- The server has no diplomacy yet (older database): show nothing. -->
{:else if d?.guild}
  <div class="panel stack">
    <div class="spread">
      <h3>Diplomacy</h3>
      <span class="small" title="Standing goes up with kept pacts and alliances, and down for broken word. Low Standing will make wars dearer.">Standing <strong>{d.standing}</strong>/100</span>
    </div>
    <p class="small muted tuck">
      Every guild is your ally, under a pact with you, or neutral. Allies stand together; a pact means no war between you while it lasts.
      Only the guild leader makes or answers offers; offers last a day.
    </p>

    {#if d.offers_in?.length}
      <div class="stack">
        <h4>Offers to us</h4>
        {#each d.offers_in as o (o.id)}
          <div class="item" style="--gc:{o.color}">
            <div class="grow small">
              <span class="tag">{o.tag}</span> <strong>{o.name}</strong>
              offers {o.kind === 'alliance' ? `an alliance for ${o.days} days` : `a pact for ${o.days} days`}
              <span class="muted">· Standing {o.standing} · {left(o.expires_at)} left to answer</span>
            </div>
            {#if leader}
              <button class="small primary" disabled={game.busy} onclick={() => answer(o, true)}>Accept</button>
              <button class="small" disabled={game.busy} onclick={() => answer(o, false)}>Refuse</button>
            {/if}
          </div>
        {/each}
      </div>
    {/if}

    {#if al}
      <div class="stack ally" style="--ac:{al.color}">
        <div class="spread">
          <h4>🤝 {al.name}</h4>
          <span class="small muted">ends in {left(al.ends_at)} · {al.members.length}/{d.alliance_max} guilds</span>
        </div>
        {#each al.members as m (m.id)}
          <div class="small" style="--gc:{m.color}">
            <span class="tag">{m.tag}</span> {m.name}
            <span class="muted">· {#if m.independent}⚖ independent{:else if m.side}{sideOf(m.side)?.crest ?? ''} {sideName(m.side)}{/if} · Standing {m.standing}</span>
            {#if m.leaving_at}<span class="warn"> · leaves in {left(m.leaving_at)}</span>{/if}
          </div>
        {/each}
        {#if leader}
          {#if naming}
            <div class="row small">
              <input bind:value={aname} maxlength="40" placeholder="Alliance name (English letters)" />
              <input type="color" bind:value={acolor} aria-label="Alliance colour" />
              <button class="small primary" disabled={game.busy} onclick={saveName}>Save</button>
              <button class="small" onclick={() => (naming = false)}>Cancel</button>
            </div>
          {/if}
          <div class="row">
            {#if isHead && !naming}<button class="small" onclick={startName}>Name and colour</button>{/if}
            {#if me?.leaving_at}
              <button class="small" disabled={game.busy} onclick={() => leaveAlliance(true)}>Stay in the alliance</button>
            {:else}
              <button class="small danger" disabled={game.busy}
                onclick={async () => { if (await confirm(`Leave the ${al.name}? You leave in ${d.leave_hours} hours and can change your mind until then.`)) void leaveAlliance(); }}>Leave alliance</button>
            {/if}
          </div>
        {/if}
      </div>
    {/if}

    {#if d.pacts?.length}
      <div class="stack">
        <h4>Pacts</h4>
        {#each d.pacts as p (p.guild)}
          <div class="small" style="--gc:{p.color}"><span class="tag">{p.tag}</span> {p.name} <span class="muted">· ends in {left(p.ends_at)}</span></div>
        {/each}
      </div>
    {/if}

    {#if d.offers_out?.length}
      <div class="stack">
        <h4>Our offers</h4>
        {#each d.offers_out as o (o.id)}
          <div class="item" style="--gc:{o.color}">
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
        <input bind:value={search} placeholder="Search" style="max-width:10rem" />
      </div>
      {#if leader}
        <div class="row small">
          <label>Alliance for <select bind:value={allyDays}><option value={7}>7 days</option><option value={14}>14 days</option></select></label>
          <label>Pact for <select bind:value={pactDays}><option value={3}>3 days</option><option value={7}>7 days</option></select></label>
        </div>
      {/if}
      {#if !list.length}<p class="small muted">{search ? 'No guild by that name.' : 'No other guilds yet.'}</p>{/if}
      {#each shown as x (x.id)}
        <div class="item" style="--gc:{x.color}">
          <div class="grow">
            <div><span class="tag">{x.tag}</span> <strong>{x.name}</strong> <span class="rel {x.relation}">{REL[x.relation] ?? x.relation}</span></div>
            <div class="muted small">
              {#if x.independent}⚖ independent{:else if x.side}{sideOf(x.side)?.crest ?? ''} {sideName(x.side)}{/if}
              · {x.members} members · {x.lands} lands · Standing {x.standing}{#if x.alliance} · {x.alliance}{/if}
            </div>
          </div>
          {#if leader && x.relation !== 'allied'}
            <button class="small" disabled={game.busy || sentTo(x.id, 'alliance') || x.front_clash}
              title={x.front_clash ? 'Your kingdoms are at war on a front' : sentTo(x.id, 'alliance') ? 'Offer sent' : ''}
              onclick={() => ally(x)}>🤝 Alliance</button>
            <button class="small" disabled={game.busy || sentTo(x.id, 'pact')} title={sentTo(x.id, 'pact') ? 'Offer sent' : ''}
              onclick={() => pact(x)}>📜 Pact</button>
          {/if}
        </div>
      {/each}
      {#if !showAll && !search.trim() && list.length > shown.length}
        <button class="link small" onclick={() => (showAll = true)}>Show all {list.length} guilds</button>
      {/if}
    </div>
  </div>
{/if}

<style>
  .item { display: flex; align-items: center; gap: 0.5rem; padding: 0.45rem 0; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .grow { flex: 1; min-width: 10rem; }
  .tag {
    display: inline-block; font-size: max(0.75rem, var(--fs-min)); font-weight: 700; letter-spacing: 0.05em; padding: 0.05rem 0.35rem;
    border-radius: 4px; background: var(--gc, var(--accent)); color: #14110a; vertical-align: middle;
  }
  h4 { margin: 0; }
  .ally { border-left: 4px solid var(--ac, var(--accent)); padding-left: 0.6rem; }
  .rel { font-size: max(0.75rem, var(--fs-min)); padding: 0.05rem 0.4rem; border-radius: 999px; border: 1px solid var(--line); }
  .rel.allied { border-color: var(--good); color: var(--good); }
  .rel.pact { border-color: var(--accent); color: var(--accent); }
  .rel.neutral { color: var(--muted, inherit); }
  .warn { color: var(--accent); }
  button.small { min-height: 32px; padding: 0.3rem 0.6rem; font-size: 0.85rem; }
  button.danger { border-color: var(--bad); color: var(--bad); }
  label { display: flex; gap: 0.4rem; align-items: center; }
  input { min-width: 0; }
</style>
