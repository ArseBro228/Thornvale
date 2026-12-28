<script lang="ts">
  // v0.33.1: one live war on the Diplomacy page: the war score, what earned it, peace terms and enforced terms.
  import { num } from '../lib/num';
  import { __t } from '../lib/i18n/index.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game } from '../lib/game.svelte';
  import { left } from '../lib/diplomacy.svelte';
  import {
    answerPeace, callOffWar, enforceTerms, joinWar, offerPeace, starText,
    type GuildWar, type PeaceTerms, type WarEvent, type WarState,
  } from '../lib/guildwar.svelte';

  let { war, guild, leader, ws, gold: golden = false }: { war: GuildWar; guild: string; leader: boolean; ws: WarState | null; /** Its answer is the gold button of the page. */ gold?: boolean } = $props();

  const mine = $derived(war.attacker === guild || war.defender === guild);
  const side = $derived<'a' | 'd' | null>(war.attacker === guild ? 'a' : war.defender === guild ? 'd' : war.my_side);
  const sa = $derived(war.score_a ?? 0);
  const sd = $derived(war.score_d ?? 0);
  const pctA = $derived(sa + sd > 0 ? Math.round((sa / (sa + sd)) * 100) : 50);
  const lead = $derived(side === 'a' ? sa - sd : side === 'd' ? sd - sa : 0);
  const needLead = $derived(ws?.enforce_lead ?? 100);
  const needLand = $derived(ws?.enforce_land_lead ?? 150);

  const sideName = (s: 'a' | 'd') => {
    const x = war.sides.find((y) => y.guild === (s === 'a' ? war.attacker : war.defender));
    return x ? `${x.name} [${x.tag}]${x.stars ? ` ${starText(x.stars)}` : ''}` : '?';
  };
  const us = (s: 'a' | 'd' | null) => s !== null && s === side;
  const landName = (id: string | null) => war.claims.find((c) => c.id === id)?.name ?? id ?? '';
  // Claimed lands a side holds now (what it could hand over).
  const holds = (s: 'a' | 'd') => war.claims.filter((c) => (s === 'd' ? c.held : c.taken));

  function eventText(e: WarEvent): string {
    const who = sideName(e.side);
    switch (e.kind) {
      case 'kill': return `${e.data.winner} beat ${e.data.loser} in the field.`;
      case 'siege_won': if (e.data.back) return `${who} won back ${e.data.land} in a siege.`;
        return `${who} took ${e.data.land} in a siege.`;
      case 'siege_held': return `${who} held ${e.data.land} against a siege.`;
      case 'held': return `${who} still holds ${e.data.lands} claimed lands at the end of day ${e.data.day}.`;
      case 'raid': return `${e.data.hero} plundered ${e.data.place}.`;
      case 'contract': return `${e.data.hero} finished a contract on ${e.data.front}.`;
      case 'terms': return `Peace terms: ${who} receives ${num(e.data.gold)} gold${e.data.land ? __t(' and {0}', [e.data.land]) : ''}.`;
      case 'enforced': return `${who} enforced its terms: ${num(e.data.gold)} gold${e.data.land ? __t(' and {0}', [e.data.land]) : ''}.`;
      default: return '';
    }
  }
  function termsText(t: PeaceTerms | null | undefined): string {
    if (!t) return 'No terms: a draw.';
    const parts: string[] = [];
    if (t.payer && (t.gold > 0 || t.land)) {
      const we = us(t.payer);
      if (t.gold > 0) parts.push(we ? `We pay ${num(t.gold)} gold` : `They pay ${num(t.gold)} gold`);
      if (t.land) parts.push(we ? `We hand over ${landName(t.land)}` : `They hand over ${landName(t.land)}`);
    }
    if (t.pact_days) parts.push(`then a pact of ${t.pact_days} days`);
    return parts.length ? `${parts.join('; ')}.` : 'No terms: a draw.';
  }

  // The terms form, for an offer or a counter-offer.
  let drafting = $state(false);
  let payer = $state<'none' | 'us' | 'them'>('none');
  let gold = $state(0);
  let land = $state('');
  let pactDays = $state(0);
  const payerSide = $derived<'a' | 'd' | null>(payer === 'none' || !side ? null : payer === 'us' ? side : side === 'a' ? 'd' : 'a');
  const landsFor = $derived(payerSide ? holds(payerSide) : []);
  function startTerms() {
    payer = 'none';
    gold = 0;
    land = '';
    pactDays = 0;
    drafting = true;
  }
  async function sendTerms() {
    const t: PeaceTerms | null = payerSide || pactDays
      ? { gold: payerSide ? Math.max(0, Math.floor(gold || 0)) : 0, payer: payerSide, land: payerSide && land ? land : null, pact_days: pactDays }
      : null;
    const msg = war.peace_from && war.peace_from !== guild
      ? `Answer their offer with these terms? ${termsText(t)}`
      : `Offer peace? ${termsText(t)} The war ends only if the other side accepts.`;
    if (!(await confirm(msg))) return;
    if ((await offerPeace(war, t)) !== null) drafting = false;
  }
  async function join() {
    const foes = war.sides.filter((x) => x.side !== war.my_side && x.joined).map((x) => x.name).join(', ');
    if (await confirm(`Join the war against ${foes}? You are at war with them until it ends, for at most ${ws?.days ?? 7} days.`, { yes: 'Join the war' })) void joinWar(war, true);
  }
  async function acceptPeace() {
    if (await confirm(`Accept peace on these terms? ${termsText(war.peace_terms)}`)) void answerPeace(war, true);
  }
  async function callOff() {
    if (await confirm(`Call the war off? Half the cost (${num(Math.floor(war.cost / 2))} gold) comes back, and your Standing drops by 5.`, { yes: 'Call it off', danger: true })) void callOffWar(war);
  }

  // Enforced terms.
  let takeLand = $state('');
  const loserLands = $derived(side ? holds(side === 'a' ? 'd' : 'a') : []);
  async function enforce() {
    const pct = Math.round((ws?.enforce_pct ?? 0.2) * 100);
    const msg = `End the war on our terms? We take ${pct}% of their treasury` +
      (takeLand ? __t(' and {0}', [landName(takeLand)]) : '') + '. A truce follows.';
    if (await confirm(msg)) void enforceTerms(war, takeLand || null);
  }
</script>

<div class="war stack">
  <div class="spread">
    <strong>{sideName('a')} ⚔ {sideName('d')}</strong>
    {#if war.status === 'mobilising'}
      <span class="small warn">Mobilising · opens in {left(war.opens_at)}</span>
    {:else}
      <span class="small bad">Open · ends in {left(war.ends_at)}</span>
    {/if}
  </div>
  {#if war.status === 'open'}
    <div class="score small">
      <span class:me={side === 'a'}>Attackers {sa}</span>
      <div class="bar" title="War score"><div class="fill" style="width:{pctA}%"></div></div>
      <span class:me={side === 'd'}>{sd} Defenders</span>
    </div>
    {#if side && lead > 0}
      <div class="small muted">We lead by {lead} points. {lead >= needLead ? 'We can enforce terms.' : `At ${needLead} we can enforce terms.`}</div>
    {/if}
  {/if}
  <div class="small">
    Claims:
    {#each war.claims as c, i (c.id)}{i ? ', ' : ''}<span class:muted={!c.held}>{c.name} (grade {c.tier}){c.held ? '' : ` · held by ${c.owner ?? 'no one'}`}</span>{/each}
  </div>
  {#if war.status === 'open' && side === 'd' && war.my_joined && war.claims.some((c) => !c.held)}
    <p class="small muted">A claimed land the attackers took can be besieged back 12 hours after it fell. Won back, it returns to {war.sides.find((x) => x.guild === war.defender)?.name ?? '?'}, whoever leads the siege.</p>
  {/if}
  <div class="small muted">
    Attackers: {war.sides.filter((x) => x.side === 'a').map((x) => `${x.tag}${x.joined ? '' : ' (called)'}`).join(', ')}
    · Defenders: {war.sides.filter((x) => x.side === 'd').map((x) => `${x.tag}${x.joined ? '' : ' (called)'}`).join(', ')}
  </div>
  {#if war.events?.length}
    <details class="small">
      <summary>What happened ({war.events.length})</summary>
      {#each war.events as e, i (i)}
        <div class:good={us(e.side)} class:bad={!us(e.side)}>{e.pts > 0 ? `+${e.pts} · ` : ''}{eventText(e)}</div>
      {/each}
    </details>
  {/if}
  {#if war.status === 'mobilising' && !war.my_joined}
    {#if war.my_side === 'a'}
      <p class="small">Call to arms: our ally asks us to join its attack. Answer before the war opens.</p>
    {:else}
      <p class="small">Call to arms: our ally asks us to help defend it. Answer before the war opens.</p>
    {/if}
  {/if}
  {#if war.peace_from && mine}
    <p class="small">
      {war.peace_from === guild ? 'We offered peace; waiting for their answer.' : 'They offer peace.'}
      <span class="muted">{termsText(war.peace_terms)}</span>
    </p>
  {/if}
  {#if leader}
    <div class="row">
      {#if war.status === 'mobilising' && !war.my_joined}
        <button class="small" class:primary={golden} disabled={game.busy} onclick={join}>Join the war</button>
        <button class="small" disabled={game.busy} onclick={() => joinWar(war, false)}>Stay out</button>
      {/if}
      {#if mine}
        {#if war.peace_from && war.peace_from !== guild}
          <button class="small" class:primary={golden && !drafting} disabled={game.busy} onclick={acceptPeace}>Accept peace</button>
          <button class="small" disabled={game.busy} onclick={() => answerPeace(war, false)}>Refuse</button>
          <button class="small" disabled={game.busy} onclick={startTerms}>Other terms</button>
        {:else}
          <button class="small" disabled={game.busy} onclick={startTerms}>{war.peace_from ? 'Change our terms' : 'Offer peace'}</button>
        {/if}
        {#if war.attacker === guild && war.status === 'mobilising'}
          <button class="small danger" disabled={game.busy} onclick={callOff}>Call off</button>
        {/if}
      {/if}
    </div>
    {#if mine && drafting}
      <div class="terms stack small">
        <label>Who pays
          <select bind:value={payer}>
            <option value="none">Nobody (a draw)</option>
            <option value="us">We pay</option>
            <option value="them">They pay</option>
          </select>
        </label>
        {#if payerSide}
          <label>Gold <input type="number" min="0" step="100" bind:value={gold} style="width:7rem" /></label>
          <label>Land
            <select bind:value={land}>
              <option value="">None</option>
              {#each landsFor as c (c.id)}<option value={c.id}>{c.name}</option>{/each}
            </select>
          </label>
          <span class="muted">The paying side's treasury must hold the gold when the peace is made. Only a claimed land it holds can be handed over.</span>
        {/if}
        <label>Pact afterwards
          <select bind:value={pactDays}>
            <option value={0}>None</option>
            <option value={3}>3 days</option>
            <option value={7}>7 days</option>
          </select>
        </label>
        <div class="row">
          <button class="small" class:primary={golden} disabled={game.busy} onclick={sendTerms}>{war.peace_from && war.peace_from !== guild ? 'Send our terms' : 'Offer peace'}</button>
          <button class="small" onclick={() => (drafting = false)}>Cancel</button>
        </div>
      </div>
    {/if}
    {#if mine && war.status === 'open' && lead >= needLead}
      <div class="terms stack small">
        <div>We lead by {lead}: we may end the war on our terms and take {Math.round((ws?.enforce_pct ?? 0.2) * 100)}% of their treasury.{lead >= needLand ? ' We may also take one claimed land they hold.' : ` At ${needLand} points we could also take a land.`}</div>
        {#if lead >= needLand && loserLands.length}
          <label>Take
            <select bind:value={takeLand}>
              <option value="">No land</option>
              {#each loserLands as c (c.id)}<option value={c.id}>{c.name}</option>{/each}
            </select>
          </label>
        {/if}
        <div class="row"><button class="small danger" disabled={game.busy} onclick={enforce}>Enforce terms</button></div>
      </div>
    {/if}
  {/if}
</div>

<style>
  .war { border-left: 4px solid var(--bad); padding-left: 0.6rem; }
  .score { display: flex; align-items: center; gap: 0.5rem; }
  .score .me { font-weight: 700; }
  .bar { flex: 1; height: 8px; border-radius: 4px; background: var(--good); overflow: hidden; min-width: 4rem; }
  .fill { height: 100%; background: var(--bad); }
  .terms { padding: 0.5rem 0.6rem; border: 1px dashed var(--line); border-radius: 6px; }
  .bad { color: var(--bad-text); }
  .good { color: var(--good); }
  .warn { color: var(--accent); }
  button.small { min-height: var(--h-2); padding: 0.3rem 0.6rem; font-size: var(--fs-2); }
  @media (pointer: coarse) { button.small { min-height: var(--h-3); } }
  button.danger { border-color: var(--bad); color: var(--bad-text); }
  label { display: flex; gap: 0.4rem; align-items: center; flex-wrap: wrap; }
  input { min-width: 0; }
</style>
