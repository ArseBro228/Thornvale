<script lang="ts">
  import { num } from '../lib/num';
  import Info from './Info.svelte';
  import Why from './Why.svelte';
  import { heldBy } from '../lib/held';
  import { confirm } from '../lib/ask.svelte';
  import ArtSlot from './ArtSlot.svelte';
  import { __t, U, dateLocale, fmtDur, plural } from '../lib/i18n/index.svelte';
  // The siege of one land (v0.4.5): shown on the World map for the selected land, and on the
  // Adventure tab (compact) while a siege is under way in the land you stand in.
  import { game, liveHp } from '../lib/game.svelte';
  import {
    activeSiege,
    countdown,
    declareSiege,
    hireCrown,
    loadSieges,
    phase,
    recentSiege,
    serverMs,
    siege,
    siegeQuote,
    strike,
    strikeWith,
    trebuchet,
    type SiegeQuote,
  } from '../lib/siege.svelte';
  import { landSeconds } from '../lib/nextstep.svelte';
  import { engines, loadEngines } from '../lib/charters.svelte';
  import type { Region } from '../lib/types';
  import SiegeBattle from './SiegeBattle.svelte';
  import { watchFight } from '../lib/pvp.svelte';
  import { wars } from '../lib/guildwar.svelte';

  let { land, compact = false }: { land: Region; compact?: boolean } = $props();

  let now = $state(serverMs());
  $effect(() => {
    const t = setInterval(() => (now = serverMs()), 1000);
    return () => clearInterval(t);
  });

  // Reload when the assault opens or the window closes, so the server moves the siege on.
  let seen = '';
  $effect(() => {
    if (!s) return;
    const key = `${s.id}:${ph}`;
    if (seen && seen !== key) void loadSieges();
    seen = key;
  });

  const c = $derived(game.me!.character);
  const d = $derived(siege.data);
  const s = $derived(activeSiege(land.id));
  const past = $derived(s ? undefined : recentSiege(land.id));
  const ph = $derived(s ? phase(s, now) : 'over');
  const hereLand = $derived(game.zones.find((z) => z.id === c.location)?.region ?? null);
  const inLand = $derived(hereLand === land.id);
  const officer = $derived(d?.my_rank === 'leader' || d?.my_rank === 'officer');
  const mySide = $derived.by(() => {
    if (!s || !d?.my_guild) return null;
    if (s.attacker === d.my_guild) return 'attack';
    if (s.defender_kind === 'guild' && s.defender_ref === d.my_guild) return 'defend';
    return null;
  });
  // v0.33.8: our side in the siege, also when it is an ally's: allies who joined the war strike, repair and fight.
  const ourSide = $derived(mySide ?? s?.my_side ?? null);
  // The open war in which our guild may besiege this land: the attackers the claims the defender holds, the defending
  // side a claim it lost to the attackers.
  const warClaims = $derived((wars.data?.wars ?? []).some((x) => x.status === 'open' && x.my_joined && x.claims.some((k) => k.id === land.id)
    && (x.my_side === 'a' ? x.defender === land.owner_ref : x.sides.some((y) => y.side === 'a' && y.joined && y.guild === land.owner_ref))));
  const holdsIt = $derived(land.owner_kind === 'guild' && !!d?.my_guild && land.owner_ref === d.my_guild);
  const truce = $derived(d?.truces[land.id]);
  const ourSiegeElsewhere = $derived(d?.sieges.find((x) => x.status === 'pending' && x.attacker === d.my_guild && x.region !== land.id));
  const cooldownLeft = $derived(
    d?.my_last ? Math.max(0, Math.ceil((new Date(d.my_last).getTime() + d.cooldown_secs * 1000 - now) / 1000)) : 0,
  );
  const busy = $derived(game.busy || !!c.action || !!c.auto_monster || !!game.me?.battle);
  const pct = $derived(s ? Math.max(0, Math.min(100, (s.garrison_hp / s.garrison_max) * 100)) : 0);
  // v0.25.5: the guild armoury.
  $effect(() => {
    if (ourSide === 'attack' && ph === 'assault') void loadEngines();
  });
  const arm = $derived(engines.state?.armoury ?? {});
  // v0.33.8: a player kingdom's capital gets 3 hours' notice.
  const capital = $derived(d?.capitals?.includes(land.id) ?? false);
  const nextLand = $derived(!!hereLand && !inLand &&
    game.roads.some((rd) => (rd.a === hereLand && rd.b === land.id) || (rd.b === hereLand && rd.a === land.id)));

  let crownWant = $state(10);
  /** Whole soldiers: the server refuses half ones. */
  const crowns = $derived(Math.max(0, Math.floor(Number(crownWant) || 0)));

  /** Why this hero can't declare a siege here, or null. Mirrors siege_declare() on the server. */
  const declareBlock = $derived.by(() => {
    if (!d) return 'Loading…';
    if (!d.my_guild) return 'Join a guild to lay sieges';
    if (!officer) return 'Only guild officers and the leader can declare a siege';
    if (land.owner_kind === 'guild' && wars.data && !warClaims) return 'Your guild needs an open war that claims this land';
    if (ourSiegeElsewhere) return 'Your guild is already besieging another land';
    if (truce) return `Under truce until ${new Date(truce).toLocaleString(dateLocale(), { weekday: 'short', hour: '2-digit', minute: '2-digit' })}`;
    if (!inLand && !nextLand) return `Stand in ${land.name} or a land next to it by road to declare a siege on it`;
    if (c.level < land.min_level) return `Needs level ${land.min_level}`;
    if (c.gold < d.cost) return `Costs ${d.cost.toLocaleString()} gold`;
    if (d.quiet_now) return `Quiet hours: no battle for a land may start between ${String(d.quiet_from ?? 0).padStart(2, '0')}:00 and ${String(d.quiet_to ?? 8).padStart(2, '0')}:00 Kyiv time`;
    return null;
  });

  // v0.40.6: what waits behind the button, before it is paid for: the walls, your own strike, and the way there.
  let quote = $state<SiegeQuote | null>(null);
  const asks = $derived(!compact && !s && !!d?.my_guild && land.open && land.contestable && !holdsIt ? `${land.id}|${land.owner_ref}|${c.level}|${c.id}` : '');
  $effect(() => {
    if (!asks) return;
    const id = land.id;
    void siegeQuote(id).then((q) => { if (land.id === id) quote = q; });
  });
  const q = $derived(quote?.region === land.id ? quote : null);
  const mins = $derived(q ? Math.round(q.secs / 60) : capital ? d?.crown_notice_min ?? 180 : d?.notice_min ?? 30);
  const guildLand = $derived(q ? q.battle : land.owner_kind === 'guild');
  /** Heroes like you who bring the walls down in time, each striking from the first minute to the last. */
  const crew = $derived(q ? Math.max(1, Math.ceil(q.strikes / q.most)) : 1);
  const way = $derived(inLand ? 0 : landSeconds(land.id));
  const tooFar = $derived(!!q && way !== null && way >= q.secs);

  function ago(iso: string) {
    const m = Math.max(1, Math.round((now - new Date(iso).getTime()) / 60000));
    return m >= 60 ? U(Math.round(m / 60), 'h') : U(m, 'm');
  }

  /** v0.42.1: why nobody strikes or mends right now, in words. The pause of a minute stands on the button itself. */
  const noStrike = $derived(liveHp() < 1 ? __t('You have no health left.') : heldBy() ?? (ourSide === 'defend' && s && s.garrison_hp >= s.garrison_max ? __t('Nothing to mend: the walls are whole.') : null));

  async function doDeclare() {
    if (!d) return;
    const who = land.owner_name ?? 'its holders';
    const text = [
      __t('Declare a siege on {0} for {1} gold? {2} will be warned.', [land.name, d.cost.toLocaleString(), who]),
      guildLand ? __t('The battle for the land begins in {0} minutes: until then strike the walls, because what is left of them shields the defenders.', [mins])
        : __t('Its walls must fall within {0} minutes, or the siege is lost and the gold with it.', [mins]),
      !guildLand && crew > 1 ? __t('They are too strong for you alone: it takes {0} heroes like you.', [crew]) : '',
      tooFar ? __t('Mind the way: you need {0} to get there, longer than the siege lasts.', [fmtDur(way!)]) : '',
      d.min_members > 1 ? __t('Your guild needs {0}+ members.', [d.min_members]) : '',
    ].filter(Boolean).join(' ');
    if (await confirm(text, { yes: 'Declare it' })) void declareSiege(land);
  }
</script>

<!-- v0.27.5: the assault buttons; on the Adventure tab they come right under the garrison bar so phones see them first. -->
{#snippet actions()}
  {#if s}
      {#if ourSide}
        {#if ph === 'assault'}
          {#if inLand}
            <div class="row">
              <Why text={noStrike}>{#snippet children(by)}<button class="primary" disabled={busy || cooldownLeft > 0 || !!noStrike} aria-describedby={by} onclick={strike}>
                {ourSide === 'attack' ? 'Assault the walls' : 'Repair the walls'}{cooldownLeft > 0 ? ` (${fmtDur(cooldownLeft)})` : ''}
              </button>{/snippet}</Why>
              {#if !compact}<span class="muted small">Once a minute. {ourSide === 'attack' ? 'The walls hit back.' : 'Defenders mend 3/4 of what they would hit.'}</span>{/if}
            </div>
            {#if ourSide === 'attack' && ((arm.ram ?? 0) > 0 || (arm.fire_pot ?? 0) > 0)}
              <div class="row">
                {#if (arm.ram ?? 0) > 0}<button disabled={busy || cooldownLeft > 0 || liveHp() < 1} onclick={() => strikeWith('ram')}>🪵 Strike with a ram ({arm.ram})</button>{/if}
                {#if (arm.fire_pot ?? 0) > 0}<button disabled={busy || cooldownLeft > 0 || liveHp() < 1} onclick={() => strikeWith('fire_pot')}>🔥 Throw a fire pot ({arm.fire_pot})</button>{/if}
              </div>
            {/if}
          {:else}
            {#if mySide}
              <p class="small warn">Your guild {mySide === 'attack' ? 'is attacking' : 'is defending'} {land.name}. Travel there to take part.</p>
            {:else}
              <p class="small warn">{ourSide === 'attack' ? 'Our ally is attacking this land.' : 'Our ally is defending this land.'} Travel to {land.name} to strike or repair the walls and fight beside them.</p>
            {/if}
            {#if mySide === 'attack' && (arm.trebuchet ?? 0) > 0 && nextLand && !s.sfx?.treb}
              <div class="row"><button disabled={busy} onclick={() => trebuchet(land.id)}>🪨 Trebuchet strike from here ({arm.trebuchet})</button>
                <span class="muted small">Once per siege: 8% of the garrison.</span></div>
            {/if}
          {/if}
        {:else if ph === 'warning'}
          <p class="small muted">
            {ourSide === 'attack' ? 'Gather your guild in' : 'Your land is under threat. Be in'} {land.name} when the assault opens.
            {ourSide === 'attack' ? 'Members strike the walls until the battle for the land begins.' : 'Members repair the walls until the battle for the land begins: what is left of them shields you.'}
          </p>
        {/if}
      {:else if !compact}
        <p class="small muted">Only {s.attacker_name}{s.defender_kind === 'guild' ? ` and ${s.defender_name}` : ''} can take part.</p>
      {/if}
  {/if}
{/snippet}


{#snippet held()}
  {#if s}
      <p class="small">
        <span class="tag">{s.attacker_tag}</span> <strong>{s.attacker_name}</strong> besieges {land.name}, held by
        <strong>{s.defender_name ?? 'no one'}</strong>.
        {#if ph === 'warning'}The assault opens {new Date(s.starts_at).toLocaleString(dateLocale(), { weekday: 'short', hour: '2-digit', minute: '2-digit' })}.{:else if ph === 'assault' && s.defender_kind !== 'guild'}Break the walls before the time runs out, or the siege fails.{:else if ph === 'assault' && !compact}{@render rule()}{/if}
      </p>
  {/if}
{/snippet}

{#snippet openBattle()}
  {#if s?.battle?.live && s.battle.pvp_id && !s.battle.winner && inLand}
    <button class="primary" onclick={() => watchFight(s.battle!.pvp_id!)}>⚔ {ourSide ? 'Open the battle' : 'Watch the battle'}</button>
  {/if}
{/snippet}

{#snippet whereToBe()}
  {#if s && ourSide && s.breached_at && !s.battle?.live}
    <p class="small {inLand ? 'good' : 'warn'}">{inLand ? 'You are in the land: you will fight.' : `Travel to ${land.name} before the countdown ends to fight.`}</p>
  {/if}
{/snippet}

{#snippet rule()}The battle for the land begins when the time runs out, walls or no walls: what is left of them gives the defenders up to +25% armour, and walls broken to nothing give the attackers Breach.{/snippet}

{#snippet how()}<Info label="How a siege works">{#if capital}The capital of a player kingdom can be besieged only in a war that claims it. The battle begins 3 hours after the siege is declared, against its defenders and 30 crown soldiers; strike the walls until then.{:else if land.owner_kind === 'guild'}A guild's land can be besieged only in a war that claims it. 30 minutes after the siege is declared, the battle for the land begins against its defenders and the soldiers stationed there; strike the walls until then.{:else}No war is needed for this land, and no battle is fought for it. Declare the siege, go there and strike the walls once a minute. If they fall within 30 minutes, the land and everything in it belong to your guild at once. If they stand, the siege is lost.{/if}</Info>{/snippet}

{#if d && land.open}
  {#if !compact}<ArtSlot slot="scene-siege" top />{/if}
  <div class="siege" class:compact style="--a:{s?.attacker_color ?? 'var(--accent)'}">
    {#if s}
      <div class="spread">
        <strong class="grow">⚔ Siege of {land.name}</strong>
        <span class="small {ph === 'assault' ? 'bad' : 'muted'}">
          {ph === 'warning' ? `assault opens in ${countdown(s.starts_at, now)}` : ph === 'assault' ? `${countdown(s.ends_at, now)} left` : ph === 'muster' ? `battle in ${countdown(s.battle_at!, now)}` : s.breached_at ? 'the battle is being fought…' : 'ending…'}
        </span>
      </div>
      <!-- v0.40.6: on the card the button comes right under the name and the time. -->
      {#if compact}{@render actions()}{/if}
      {#if !compact}{@render held()}{/if}
      <div class="spread small"><span>{s.breached_at && s.garrison_hp <= 0 ? 'The walls are down' : 'Garrison (the walls)'}</span><span>{s.garrison_hp.toLocaleString()} / {s.garrison_max.toLocaleString()}</span></div>
      <div class="gbar"><div style="width:{pct}%"></div></div>
      <!-- On the Adventure tab the card keeps what is done here: the time, the button and the walls. Who besieges, the rule and who
           stands on the field fold into one line, so the card never pushes the place's own screen away. -->
      {#if compact && !(s.defender_kind === 'guild' && s.field)}{@render held()}{/if}
      {#if s.sfx && (s.sfx.burn_until || s.sfx.bastion || s.sfx.treb)}
        {@const burning = !!s.sfx.burn_until && new Date(s.sfx.burn_until).getTime() > now}
        {@const holding = !!s.sfx.bastion && new Date(s.sfx.bastion).getTime() > now}
        <div class="sfx small">
          {#if burning}<span class="fxchip hot" title="A fire pot set the walls burning: the defenders' repairs are halved while they burn.">🔥 The walls are burning: repairs halved for {countdown(s.sfx.burn_until!, now)}</span>{/if}
          {#if holding}<span class="fxchip hold" title="The defenders' Bastion Crystal: the garrison cannot drop below a tenth while it holds. Once per siege.">💎 Bastion Crystal holds the garrison at a tenth for {countdown(s.sfx.bastion!, now)}</span>
          {:else if s.sfx.bastion}<span class="fxchip" title="The defenders' Bastion Crystal has held once in this siege. It will not hold again.">💎 Bastion Crystal spent</span>{/if}
          {#if s.sfx.treb}<span class="fxchip" title="A trebuchet can strike only once per siege.">🪨 Trebuchet fired: no more trebuchet strikes in this siege</span>{/if}
        </div>
      {/if}
      {#if s.defender_kind === 'guild' && s.field}
        {@const f = s.field}
        {#if compact}{@render openBattle()}{@render whereToBe()}{/if}
        <svelte:element this={compact ? 'details' : 'div'} class="field small" class:hot={!!s.breached_at}>
          {#if compact}
            <summary><strong>The battle for the land</strong> <span class="muted">({f.attackers.length} vs {f.defenders.length}{f.soldiers ? ` + ${f.soldiers} ${f.soldiers === 1 ? 'soldier' : 'soldiers'}` : ''})</span></summary>
          {:else}
          <div class="spread"><strong>{s.breached_at ? '⚔ The battle for the land' : 'The battle for the land'}</strong>
            {#if ph === 'muster'}<span class="bad">{countdown(s.battle_at!, now)}</span>{/if}</div>
          {/if}
          {#if compact}
            {@render held()}
            {#if ph === 'assault'}<p class="small muted">{@render rule()}</p>{/if}
          {/if}
          <div class="sides">
            <div>
              <div class="muted">Besiegers on the field</div>
              <div>{f.attackers.length ? f.attackers.map((h) => `${h.name} (${h.level})`).join(', ') : 'nobody yet'}</div>
            </div>
            <div>
              <div class="muted">Defenders on the field</div>
              <div>{f.defenders.length ? f.defenders.map((h) => `${h.name} (${h.level})`).join(', ') : 'no heroes'}</div>
              <div>🛡 Regional garrison: <strong>{f.soldiers}</strong> {f.soldiers === 1 ? 'soldier' : 'soldiers'}{f.companies.length ? ` from ${f.companies.map((c) => `${c.icon} ${c.name} (${c.soldiers})`).join(', ')}` : ''}</div>
              {#if s.crown_soldiers}<div>👑 Crown soldiers: <strong>{s.crown_soldiers}</strong></div>{/if}
            </div>
          </div>
          <p class="muted">
            {#if s.battle?.live && !s.battle.winner}The battle is being fought by hand, turn by turn: every hero picks their target and skills, the garrison companies fight on their own.
            {:else if s.breached_at}Everyone of both sides standing in {land.name} when the countdown ends is called to a live, hand-played battle: the more heroes play, the shorter each turn (23 seconds for one, 8 for four). Heroes who are away fight on instinct until they come back. No more soldiers can be hired.
            {:else}When the time runs out, a live battle starts in {land.name}, played by hand turn by turn: the besiegers and their allies there against the defenders and their allies there and every soldier stationed in the land's buildings. What is left of the walls shields the defenders. The winner holds the land.{/if}
          </p>
          {#if !compact}{@render openBattle()}{/if}
          {#if mySide === 'defend' && s.crown_ok && officer && d}
            <div class="row small">
              <span>👑 The crown sends soldiers to a kingdom guild fighting another kingdom's guild: up to {d.crown_max ?? 30} for this siege, {num(d.crown_price)} gold each from the treasury.</span>
              <label>Total <input type="number" min={(s.crown_soldiers ?? 0) + 1} max={d.crown_max ?? 30} bind:value={crownWant} style="width:4.5rem" /></label>
              <button disabled={game.busy || crowns <= (s.crown_soldiers ?? 0)} onclick={() => hireCrown(s.id, crowns)}>Hire {Math.max(0, crowns - (s.crown_soldiers ?? 0))} ({(Math.max(0, crowns - (s.crown_soldiers ?? 0)) * (d.crown_price ?? 0)).toLocaleString()}g)</button>
            </div>
          {/if}
          {#if !compact}{@render whereToBe()}{/if}
        </svelte:element>
      {/if}

      {#if !compact}{@render actions()}{/if}

      {#if !compact && (s.attackers.length || s.defenders.length)}
        <div class="hands small">
          {#if s.attackers.length}<div><span class="muted">Attackers:</span> {s.attackers.map((h) => `${h.name} ${h.amount.toLocaleString()}`).join(' · ')}</div>{/if}
          {#if s.defenders.length}<div><span class="muted">Defenders:</span> {s.defenders.map((h) => `${h.name} ${h.amount.toLocaleString()}`).join(' · ')}</div>{/if}
        </div>
      {/if}
    {:else if !compact}
      {#if past}
        <p class="small {past.status === 'won' ? 'good' : 'muted'}">
          {past.status === 'won' ? `${past.attacker_name} took ${land.name} in a siege` : `${past.attacker_name}'s siege of ${land.name} failed`}
          {past.resolved_at ? ` ${ago(past.resolved_at)} ago` : ''}.
        </p>
        {#if past.battle}<SiegeBattle siege={past} landName={land.name} />{/if}
      {/if}
      {#if holdsIt && d.garrisons?.[land.id]}
        <p class="small">🛡 Regional garrison: <strong>{d.garrisons[land.id].soldiers}</strong> soldiers in {plural(d.garrisons[land.id].buildings, 'building', 'buildings')}. In a battle for the land they all fight beside you.</p>
      {/if}
      {#if !land.contestable}
        <p class="small muted">{land.id === 'hearthmoor_vale' ? 'The Watch will not give up the Vale. It cannot be besieged.' : 'This land cannot be besieged.'}</p>
      {:else if holdsIt}
        <p class="small good">Your guild holds {land.name}. A guild at war with you can besiege it if its war claims it. You get 30 minutes' warning, and no battle starts between 00:00 and 08:00 Kyiv time.</p>
      {:else}
        {#if d.my_guild}
          <div class="row">
            <button disabled={!!declareBlock || busy} onclick={doDeclare}>⚔ Declare a siege ({d.cost.toLocaleString()}g)</button>
            {#if declareBlock}<span class="small muted">{declareBlock}.</span>{/if}{@render how()}
          </div>
          {#if q}
            <p class="small walls">🧱 Walls {q.walls.toLocaleString()} · your strike about {q.hit.toLocaleString()}, once in {fmtDur(q.every)} · {fmtDur(q.secs)} for it.
              {#if q.battle}<span class="muted">What is left of them when the time is up shields the defenders.</span>
              {:else if crew > 1}<span class="warn">Alone you do not break them in time: it takes {crew} heroes like you, striking from the first minute to the last.</span>
              {:else}<span class="good">Alone you break them in about {fmtDur(Math.max(q.every, (q.strikes - 1) * q.every))}.</span>{/if}</p>
            {#if tooFar}<p class="small bad">⚠ You need {fmtDur(way!)} to get there, longer than the siege lasts. Go there first, then declare it.</p>
            {:else if way && !q.battle}<p class="small warn">You need {fmtDur(way)} to get there, and the time runs from the declaration on.</p>{/if}
          {/if}
        {:else}
          <p class="small muted">⚔ Guilds can besiege this land.{@render how()}</p>
        {/if}
      {/if}
    {/if}
  </div>
{/if}

<style>
  .siege { border-left: 3px solid var(--a); padding: 0.5rem 0 0.5rem 0.6rem; margin: 0.5rem 0; }
  .siege > * + * { margin-top: 0.4rem; }
  .siege.compact { background: var(--panel); border: 1px solid var(--line); border-left: 4px solid var(--a); border-radius: 12px; padding: 0.75rem 1rem; margin: 0; }
  @media (max-width: 860px) { .siege.compact { padding: 0.5rem 0.75rem; } .siege.compact > * + * { margin-top: 0.3rem; } .siege.compact .field { padding: 0.3rem 0.55rem; } }
  .tag { display: inline-block; font-size: max(0.75rem, var(--fs-min)); font-weight: 700; padding: 0.05rem 0.35rem; border-radius: 4px; background: var(--a); color: #14110a; }
  .gbar { height: 10px; background: var(--bg); border: 1px solid var(--line); border-radius: 6px; overflow: hidden; }
  .gbar > div { height: 100%; background: linear-gradient(90deg, #8a6d3b, #c9a14a); transition: width 0.4s ease; }
  .hands > div { margin-top: 0.2rem; }
  .field { border: 1px solid var(--line); border-radius: 8px; padding: 0.45rem 0.55rem; background: rgba(0, 0, 0, 0.15); }
  .field.hot { border-color: var(--a); }
  .field > * + * { margin-top: 0.3rem; }
  details.field > summary { cursor: pointer; }
  .sides { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.6rem; }
  .field p { margin: 0; }
  .warn { color: var(--accent); }
  button.small { min-height: 32px; padding: 0.3rem 0.6rem; font-size: 0.85rem; }
  .sfx { display: flex; flex-wrap: wrap; gap: 0.3rem; margin-top: 0.3rem; }
  .fxchip { border: 1px solid var(--line); border-radius: 999px; padding: 0.1rem 0.5rem; background: rgba(0, 0, 0, 0.2); overflow-wrap: anywhere; }
  .fxchip.hot { border-color: #d9692b; color: #f0a070; }
  .fxchip.hold { border-color: #6fa8dc; color: #a9cdf0; }
</style>
